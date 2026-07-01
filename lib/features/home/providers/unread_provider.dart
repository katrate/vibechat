import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/constants/app_constants.dart';
import '../../auth/providers/auth_provider.dart';
import '../../chat/providers/chat_provider.dart';

final unreadCountsProvider =
    StateNotifierProvider<UnreadCountsNotifier, Map<String, int>>(
  (ref) => UnreadCountsNotifier(ref),
);

class UnreadCountsNotifier extends StateNotifier<Map<String, int>> {
  UnreadCountsNotifier(this._ref) : super({}) {
    _loadInitialCounts();
    _ref.listen(currentUserProvider, (_, next) {
      if (next == null) {
        state = {};
      } else {
        _loadInitialCounts();
      }
    });
  }

  final Ref _ref;

  @override
  void dispose() {
    super.dispose();
  }

  void increment(String contactName) {
    state = {...state, contactName: (state[contactName] ?? 0) + 1};
  }

  void reset(String contactName) {
    state = {...state, contactName: 0};
  }

  int countFor(String contactName) => state[contactName] ?? 0;

  Future<void> _initRealtime() async {
    await _loadInitialCounts();
  }

  Future<void> reloadCounts() async {
    await _loadInitialCounts();
  }

  void handleIncomingMessage(Map<String, dynamic> record) async {
    final currentUser = _ref.read(currentUserProvider);
    if (currentUser == null) return;

    if (record['receiver_uid'] == currentUser.uid) {
      final senderUid = record['sender_uid'] as String;
      final results = await Supabase.instance.client
          .from(kTableUsers)
          .select('username,tag')
          .eq('uid', senderUid)
          .limit(1);
      
      if (results.isNotEmpty) {
        final contactName = '${results.first['username']}#${results.first['tag']}';
        
        // Check if this chat is currently open
        final currentChat = _ref.read(chatProvider).selectedContact.name;
        if (currentChat != contactName) {
          increment(contactName);
        }
      }
    }
  }

  Future<void> _loadInitialCounts() async {
    final currentUser = _ref.read(currentUserProvider);
    if (currentUser == null) return;

    try {
      final msgs = await Supabase.instance.client
          .from(kTableMessages)
          .select('sender_uid')
          .eq('receiver_uid', currentUser.uid)
          .neq('status', 'read');

      final countsBySenderId = <String, int>{};
      for (final m in msgs) {
        final sid = m['sender_uid'] as String;
        countsBySenderId[sid] = (countsBySenderId[sid] ?? 0) + 1;
      }

      final Map<String, int> finalCounts = {};
      for (final entry in countsBySenderId.entries) {
        final results = await Supabase.instance.client
            .from(kTableUsers)
            .select('username,tag')
            .eq('uid', entry.key)
            .limit(1);
        if (results.isNotEmpty) {
          final cname = '${results.first['username']}#${results.first['tag']}';
          finalCounts[cname] = entry.value;
        }
      }

      state = finalCounts;
    } catch (_) {}
  }
}
