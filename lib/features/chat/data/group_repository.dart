import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/services/logger_service.dart';
import '../../../shared/models/group_model.dart';
import '../../../shared/models/reaction_model.dart';

/// Repository for all group chat operations using Supabase.
class GroupRepository {
  GroupRepository();

  final _supabase = Supabase.instance.client;

  // ── Groups CRUD ──────────────────────────────────────────────────────────

  /// Fetch all groups the current user is a member of.
  Future<List<VibeGroup>> getMyGroups(String myUid) async {
    try {
      final memberRows = await _supabase
          .from(kTableGroupMembers)
          .select()
          .eq('user_id', myUid);

      if (memberRows.isEmpty) return [];

      final groupIds =
          memberRows.map((r) => (r['group_id'] as num).toInt()).toList();

      final groups = await _supabase
          .from(kTableChatGroups)
          .select()
          .inFilter('id', groupIds)
          .order('created_at', ascending: false);

      final enriched = <VibeGroup>[];
      for (final g in groups) {
        final gid = (g['id'] as num).toInt();

        // Get member count & last message for ordering
        final memberRowsForCount = await _supabase
            .from(kTableGroupMembers)
            .select('id')
            .eq('group_id', gid);
        final memberCount = memberRowsForCount.length;

        final lastMsgRes = await _supabase
            .from(kTableMessages)
            .select()
            .eq('group_id', gid)
            .order('created_at', ascending: false)
            .limit(1);

        enriched.add(VibeGroup(
          id: gid,
          name: g['name'] as String? ?? 'Group',
          description: g['description'] as String? ?? '',
          avatar: g['avatar'] as String? ?? '👥',
          createdBy: g['created_by'] as String? ?? '',
          createdAt: g['created_at'] != null
              ? DateTime.parse(g['created_at'] as String)
              : null,
          memberCount: memberCount,
          lastMessage: lastMsgRes.isNotEmpty
              ? (lastMsgRes.first['text'] as String? ?? '')
              : '',
          lastMessageTs: lastMsgRes.isNotEmpty && lastMsgRes.first['created_at'] != null
              ? DateTime.parse(lastMsgRes.first['created_at'] as String)
                  .millisecondsSinceEpoch
              : null,
        ));
      }

      // Sort by last message time (most recent first)
      enriched.sort((a, b) {
        final ta = a.lastMessageTs ?? a.createdAt?.millisecondsSinceEpoch ?? 0;
        final tb = b.lastMessageTs ?? b.createdAt?.millisecondsSinceEpoch ?? 0;
        return tb.compareTo(ta);
      });

      return enriched;
    } catch (e) {
      LoggerService.e('GroupRepository', 'getMyGroups error', e);
      return [];
    }
  }

  /// Get members of a group with user details.
  Future<List<VibeGroupMember>> getGroupMembers(int groupId) async {
    try {
      final memberRows = await _supabase
          .from(kTableGroupMembers)
          .select()
          .eq('group_id', groupId);

      if (memberRows.isEmpty) return [];

      final uids = memberRows.map((r) => r['user_id'] as String).toList();
      final users = await _supabase
          .from(kTableUsers)
          .select()
          .inFilter('uid', uids);

      final userMap = {for (final u in users) u['uid'] as String: u};
      final joinedMap = {
        for (final r in memberRows)
          r['user_id'] as String: r['joined_at'] as String?
      };

      return uids.map((uid) {
        final userData = userMap[uid];
        final now = DateTime.now().millisecondsSinceEpoch;
        final joinedAtRaw = joinedMap[uid];
        return VibeGroupMember(
          uid: uid,
          username: userData?['username'] as String? ?? 'Unknown',
          tag: userData?['tag'] as String? ?? '0000',
          avatar: userData?['avatar'] as String? ?? '👤',
          joinedAt: joinedAtRaw != null
              ? DateTime.parse(joinedAtRaw)
              : DateTime.fromMillisecondsSinceEpoch(now),
        );
      }).toList();
    } catch (e) {
      LoggerService.e('GroupRepository', 'getGroupMembers error', e);
      return [];
    }
  }

  /// Create a new group.
  Future<VibeGroup?> createGroup({
    required String name,
    required String description,
    required String avatar,
    required String createdBy,
    required List<String> memberUids,
  }) async {
    try {
      // Create group
      final groupRes = await _supabase.from(kTableChatGroups).insert({
        'name': name,
        'description': description,
        'avatar': avatar,
        'created_by': createdBy,
      }).select();

      if (groupRes.isEmpty) return null;

      final group = VibeGroup.fromSupabaseDto(groupRes.first);

      // Add creator as first member
      final allMembers = {createdBy, ...memberUids};

      for (final uid in allMembers) {
        await _supabase.from(kTableGroupMembers).insert({
          'group_id': group.id,
          'user_id': uid,
        });
      }

      return group.copyWith(memberCount: allMembers.length);
    } catch (e) {
      LoggerService.e('GroupRepository', 'createGroup error', e);
      return null;
    }
  }

  // ── Group Messages ────────────────────────────────────────────────────────

  /// Fetch messages for a group.
  Future<List<Map<String, dynamic>>> getGroupMessages(int groupId) async {
    try {
      final rows = await _supabase
          .from(kTableMessages)
          .select()
          .eq('group_id', groupId)
          .order('created_at', ascending: true);
      return rows;
    } catch (e) {
      LoggerService.e('GroupRepository', 'getGroupMessages error', e);
      return [];
    }
  }

  // ── Member Management ────────────────────────────────────────────────────

  /// Permanently delete a group (creator only). Cascades to members & messages.
  Future<void> deleteGroup(int groupId) async {
    try {
      await _supabase
          .from(kTableChatGroups)
          .delete()
          .eq('id', groupId);
    } catch (e) {
      LoggerService.e('GroupRepository', 'deleteGroup error', e);
    }
  }

  /// Remove the current user from a group.
  Future<void> leaveGroup(int groupId, String userId) async {
    try {
      await _supabase
          .from(kTableGroupMembers)
          .delete()
          .eq('group_id', groupId)
          .eq('user_id', userId);
    } catch (e) {
      LoggerService.e('GroupRepository', 'leaveGroup error', e);
    }
  }

  /// Add multiple members to a group.
  Future<void> addMembers(int groupId, List<String> userIds) async {
    try {
      for (final uid in userIds) {
        await _supabase.from(kTableGroupMembers).insert({
          'group_id': groupId,
          'user_id': uid,
        });
      }
    } catch (e) {
      LoggerService.e('GroupRepository', 'addMembers error', e);
    }
  }

  /// Remove a specific member from a group.
  Future<void> removeMember(int groupId, String userId) async {
    try {
      await _supabase
          .from(kTableGroupMembers)
          .delete()
          .eq('group_id', groupId)
          .eq('user_id', userId);
    } catch (e) {
      LoggerService.e('GroupRepository', 'removeMember error', e);
    }
  }

  /// Get UIDs of all friends of the current user.
  Future<List<String>> getFriendUids(String myUid) async {
    try {
      final relations = await _supabase
          .from(kTableFriends)
          .select()
          .or('sender_uid.eq.$myUid,receiver_uid.eq.$myUid')
          .eq('status', 'ACCEPTED');

      return relations.map((r) {
        return r['sender_uid'] == myUid
            ? r['receiver_uid'] as String
            : r['sender_uid'] as String;
      }).toList();
    } catch (e) {
      LoggerService.e('GroupRepository', 'getFriendUids error', e);
      return [];
    }
  }

  // ── Group Message Status (Tick System) ────────────────────────────────

  /// Insert 'sent' status rows for all group members (excluding the sender).
  Future<void> insertGroupMessageStatus(int messageId, List<String> memberUids) async {
    try {
      final rows = memberUids.map((uid) => {
        'message_id': messageId,
        'user_id': uid,
        'status': 'sent',
      }).toList();
      await _supabase.from(kTableGroupMessageStatus).insert(rows);
    } catch (e) {
      LoggerService.e('GroupRepository', 'insertGroupMessageStatus error', e);
    }
  }

  /// Update a member's status for a specific message.
  Future<void> updateGroupMessageStatus({
    required int messageId,
    required String userId,
    required String status,
  }) async {
    try {
      await _supabase
          .from(kTableGroupMessageStatus)
          .upsert({
            'message_id': messageId,
            'user_id': userId,
            'status': status,
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          },
          onConflict: 'message_id,user_id');
    } catch (e) {
      LoggerService.e('GroupRepository', 'updateGroupMessageStatus error', e);
    }
  }

  /// Get detailed status for a message (all member statuses).
  Future<List<Map<String, dynamic>>> getDetailedGroupMessageStatus(int messageId) async {
    try {
      final rows = await _supabase
          .from(kTableGroupMessageStatus)
          .select()
          .eq('message_id', messageId);
      return rows;
    } catch (e) {
      LoggerService.e('GroupRepository', 'getDetailedGroupMessageStatus error', e);
      return [];
    }
  }

  /// Compute the aggregate status for a message based on all member statuses.
  /// Returns 'sent', 'delivered', or 'read'.
  Future<String> computeGroupMessageStatus(int messageId) async {
    try {
      final rows = await _supabase
          .from(kTableGroupMessageStatus)
          .select('status')
          .eq('message_id', messageId);

      if (rows.isEmpty) return 'sent';

      final statuses = rows.map((r) => r['status'] as String).toSet();

      // If all have 'read' → read
      if (statuses.every((s) => s == 'read')) return 'read';

      // If all have 'delivered' or 'read' → delivered
      if (statuses.every((s) => s == 'delivered' || s == 'read')) return 'delivered';

      // Otherwise → sent
      return 'sent';
    } catch (e) {
      LoggerService.e('GroupRepository', 'computeGroupMessageStatus error', e);
      return 'sent';
    }
  }

  // ── Reactions ────────────────────────────────────────────────────────────

  /// Add or update a reaction on a message (one per user per message).
  Future<void> addReaction(int messageId, String userId, String emoji) async {
    try {
      await _supabase.from(kTableMessageReactions).upsert(
        {'message_id': messageId, 'user_id': userId, 'emoji': emoji},
        onConflict: 'message_id,user_id',
      );
    } catch (e) {
      LoggerService.e('GroupRepository', 'addReaction error', e);
    }
  }

  /// Remove user's reaction from a message.
  Future<void> removeReaction(int messageId, String userId) async {
    try {
      await _supabase
          .from(kTableMessageReactions)
          .delete()
          .eq('message_id', messageId)
          .eq('user_id', userId);
    } catch (e) {
      LoggerService.e('GroupRepository', 'removeReaction error', e);
    }
  }

  /// Get all reactions for a set of message IDs.
  Future<Map<int, List<MessageReaction>>> getReactionsForMessages(
      List<int> messageIds) async {
    if (messageIds.isEmpty) return {};
    try {
      final rows = await _supabase
          .from(kTableMessageReactions)
          .select()
          .inFilter('message_id', messageIds);
      final map = <int, List<MessageReaction>>{};
      for (final row in rows) {
        final r = MessageReaction.fromSupabaseDto(row);
        map.putIfAbsent(r.messageId, () => []).add(r);
      }
      return map;
    } catch (e) {
      LoggerService.e('GroupRepository', 'getReactionsForMessages error', e);
      return {};
    }
  }

  /// Check if a user has reacted on a message and return the emoji.
  Future<String?> getUserReaction(int messageId, String userId) async {
    try {
      final rows = await _supabase
          .from(kTableMessageReactions)
          .select('emoji')
          .eq('message_id', messageId)
          .eq('user_id', userId)
          .limit(1);
      return rows.isNotEmpty ? rows.first['emoji'] as String : null;
    } catch (_) {
      return null;
    }
  }

  /// Fetch older group messages before [beforeTs] in a 2-day window.
  Future<List<Map<String, dynamic>>> getGroupMessagesBefore(
    int groupId,
    int beforeTs,
  ) async {
    final cutoffTs = beforeTs - const Duration(days: 2).inMilliseconds;
    if (cutoffTs <= 0) return [];

    final beforeIso =
        DateTime.fromMillisecondsSinceEpoch(beforeTs).toUtc().toIso8601String();
    final cutoffIso =
        DateTime.fromMillisecondsSinceEpoch(cutoffTs).toUtc().toIso8601String();

    try {
      final rows = await _supabase
          .from(kTableMessages)
          .select()
          .eq('group_id', groupId)
          .gte('created_at', cutoffIso)
          .lt('created_at', beforeIso)
          .order('created_at', ascending: true);
      return rows;
    } catch (e) {
      LoggerService.e('GroupRepository', 'getGroupMessagesBefore error', e);
      return [];
    }
  }
}
