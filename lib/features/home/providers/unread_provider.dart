import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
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

    if (record['receiver_uid'] == currentUser.uid && record['group_id'] == null) {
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

  /// Reads the list of message IDs the user deleted "for me"
  /// from FlutterSecureStorage so they can be excluded from unread counts.
  Future<Set<int>> _getDeletedForMeIds() async {
    const storage = FlutterSecureStorage(
      aOptions: AndroidOptions(encryptedSharedPreferences: true),
    );
    final str = await storage.read(key: 'deleted_for_me_ids');
    if (str == null || str.isEmpty) return {};
    return str
        .split(',')
        .map((e) => int.tryParse(e))
        .whereType<int>()
        .toSet();
  }

  Future<void> _loadInitialCounts() async {
    final currentUser = _ref.read(currentUserProvider);
    if (currentUser == null) return;

    try {
      // Fetch unread messages (server-side filtered).
      // Uses .or() to handle BOTH non-NULL statuses AND NULL (old messages
      // that predate the status tracking feature).
      // In PostgREST: or=(status.neq.read,status.is.null) →
      // SQL: WHERE (status != 'read' OR status IS NULL)
      final msgs = await Supabase.instance.client
          .from(kTableMessages)
          .select('id, sender_uid')
          .eq('receiver_uid', currentUser.uid)
          .isFilter('group_id', null)
          .or('status.neq.read,status.is.null');

      if (msgs.isEmpty) {
        state = {};
        return;
      }

      // Exclude messages the user deleted "for me" — they're still in the DB
      // with non-read status but shouldn't count toward unread.
      final deletedIds = await _getDeletedForMeIds();

      // Count unread messages per sender, skipping deleted ones
      final countsBySenderId = <String, int>{};
      for (final m in msgs) {
        final msgId = m['id'] as int;
        if (deletedIds.contains(msgId)) continue;
        final sid = m['sender_uid'] as String;
        countsBySenderId[sid] = (countsBySenderId[sid] ?? 0) + 1;
      }

      // If all messages were deleted, return empty
      if (countsBySenderId.isEmpty) {
        state = {};
        return;
      }

      // Batch-fetch all sender username/tags in ONE query (fixes N+1)
      final allUids = countsBySenderId.keys.toList();
      final users = allUids.isNotEmpty
          ? await Supabase.instance.client
              .from(kTableUsers)
              .select('uid, username, tag')
              .inFilter('uid', allUids)
          : [];

      // Build a lookup: uid -> "username#tag"
      final nameLookup = <String, String>{};
      for (final u in users) {
        nameLookup[u['uid'] as String] =
            '${u['username']}#${u['tag']}';
      }

      // Map sender IDs to display names
      final finalCounts = <String, int>{};
      for (final entry in countsBySenderId.entries) {
        final name = nameLookup[entry.key];
        if (name != null) finalCounts[name] = entry.value;
      }

      state = finalCounts;
    } catch (_) {
      // Silently fail — counts will build up via Realtime as messages arrive
    }
  }
}
