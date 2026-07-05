import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/constants/app_constants.dart';
import '../../auth/providers/auth_provider.dart';
import '../../chat/providers/group_provider.dart';

/// Tracks unread message counts for each group (keyed by group id).
/// Follows the exact same pattern as [unreadCountsProvider] for 1-on-1 chats.
final groupUnreadCountsProvider =
    StateNotifierProvider<GroupUnreadCountsNotifier, Map<int, int>>(
  (ref) => GroupUnreadCountsNotifier(ref),
);

class GroupUnreadCountsNotifier extends StateNotifier<Map<int, int>> {
  GroupUnreadCountsNotifier(this._ref) : super({}) {
    // Load initial counts on first launch / user change
    _ref.listen(currentUserProvider, (_, next) {
      if (next == null) {
        state = {};
      } else {
        _loadInitialCounts();
      }
    });
  }

  final Ref _ref;
  final _supabase = Supabase.instance.client;

  /// Loads initial unread counts from the DB on app start.
  /// Uses the [kTableGroupMessageStatus] table which tracks per-user
  /// read status for every group message. Only messages where the
  /// current user's status is NOT 'read' are counted.
  Future<void> _loadInitialCounts() async {
    final currentUser = _ref.read(currentUserProvider);
    if (currentUser == null) return;
    final uid = currentUser.uid;

    try {
      // Get all unread status rows for the current user in groups
      final statusRows = await _supabase
          .from(kTableGroupMessageStatus)
          .select('message_id')
          .eq('user_id', uid)
          .neq('status', 'read');

      if (statusRows.isEmpty) {
        state = {};
        return;
      }

      // Get the message IDs and look up their group_id
      final unreadMsgIds = statusRows
          .map((r) => (r['message_id'] as num).toInt())
          .toList();

      final msgRows = await _supabase
          .from(kTableMessages)
          .select('group_id, id')
          .inFilter('id', unreadMsgIds);

      final counts = <int, int>{};
      for (final row in msgRows) {
        final gid = row['group_id'] as int?;
        if (gid != null) {
          counts[gid] = (counts[gid] ?? 0) + 1;
        }
      }
      if (counts.isNotEmpty) state = {...counts};
    } catch (e) {
      // Silently fail — counts will be built up via Realtime
    }
  }

  void increment(int groupId) {
    state = {...state, groupId: (state[groupId] ?? 0) + 1};
  }

  void reset(int groupId) {
    if ((state[groupId] ?? 0) > 0) {
      state = {...state, groupId: 0};
    }
  }

  /// Called when a new group message arrives via Realtime.
  /// Only increments if the message is from someone else and the group
  /// is not currently open.
  void handleIncomingMessage(Map<String, dynamic> record) {
    final currentUser = _ref.read(currentUserProvider);
    if (currentUser == null) return;

    final groupId = record['group_id'] as int?;
    final senderUid = record['sender_uid'] as String?;

    if (groupId == null || senderUid == null) return;
    if (senderUid == currentUser.uid) return; // skip own messages

    // Check if this group is currently open
    final currentGroup = _ref.read(groupChatProvider).selectedGroup;
    if (currentGroup?.id == groupId) return; // already viewing it

    increment(groupId);
  }

  /// Resets all counts — called on logout.
  Future<void> reloadCounts() async {
    state = {};
  }
}
