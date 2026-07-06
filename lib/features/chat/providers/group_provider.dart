import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:universal_io/io.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../data/group_repository.dart';
import '../../auth/providers/auth_provider.dart';
import '../../home/providers/group_unread_provider.dart';
import '../../voice/providers/audio_provider.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/services/logger_service.dart';
import '../../../core/services/message_cache_service.dart';
import '../../../shared/models/group_model.dart';
import '../../../shared/models/message_model.dart';

// ── Providers ──────────────────────────────────────────────────────────────

final groupRepositoryProvider = Provider<GroupRepository>((ref) {
  return GroupRepository();
});

// ── My Groups Provider ─────────────────────────────────────────────────────

final myGroupsProvider = FutureProvider<List<VibeGroup>>((ref) async {
  final currentUser = ref.watch(currentUserProvider);
  if (currentUser == null) return [];
  final repo = ref.read(groupRepositoryProvider);
  return repo.getMyGroups(currentUser.uid);
});

// ── Group Chat State ───────────────────────────────────────────────────────

class GroupChatState {
  const GroupChatState({
    this.selectedGroup,
    this.members = const [],
    this.messages = const [],
    this.isLoading = false,
    this.groupStatuses = const {},
    this.typingUsers = const {},
  });

  final VibeGroup? selectedGroup;
  final List<VibeGroupMember> members;
  final List<VibeMessage> messages;
  final bool isLoading;
  final Map<int, String> groupStatuses;
  final Map<String, String> typingUsers; // uid → username

  GroupChatState copyWith({
    VibeGroup? selectedGroup,
    List<VibeGroupMember>? members,
    List<VibeMessage>? messages,
    bool? isLoading,
    Map<int, String>? groupStatuses,
    Map<String, String>? typingUsers,
  }) {
    return GroupChatState(
      selectedGroup: selectedGroup ?? this.selectedGroup,
      members: members ?? this.members,
      messages: messages ?? this.messages,
      isLoading: isLoading ?? this.isLoading,
      groupStatuses: groupStatuses ?? this.groupStatuses,
      typingUsers: typingUsers ?? this.typingUsers,
    );
  }
}

// ── Group Chat Notifier ────────────────────────────────────────────────────

class GroupChatNotifier extends StateNotifier<GroupChatState> {
  GroupChatNotifier(this._ref) : super(const GroupChatState()) {
    _initRealtime();
    _ref.listen(currentUserProvider, (_, next) {
      if (next == null) {
        state = const GroupChatState();
      }
    });
  }

  final Ref _ref;
  RealtimeChannel? _channel;
  final Map<String, Timer> _typingTimers = {};

  GroupRepository get _repo => _ref.read(groupRepositoryProvider);

  void _initRealtime() {
    _channel = Supabase.instance.client
        .channel('public:vibe_messages_group')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: kTableMessages,
          callback: (payload) {
            final newRecord = payload.newRecord;
            final groupId = newRecord['group_id'] as int?;
            if (groupId != null && groupId == state.selectedGroup?.id) {
              final currentUser = _ref.read(currentUserProvider);
              if (currentUser == null) return;
              final senderUid = newRecord['sender_uid'] as String?;
              if (senderUid == currentUser.uid) return; // skip own
              _loadMessages();
              // Mark as delivered for the current user
              final msgId = newRecord['id'] as int?;
              if (msgId != null) {
                _repo.updateGroupMessageStatus(
                  messageId: msgId,
                  userId: currentUser.uid,
                  status: 'delivered',
                );
              }
            }
          },
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: kTableMessages,
          callback: (payload) {
            final newRecord = payload.newRecord;
            final groupId = newRecord['group_id'] as int?;
            if (groupId != null && groupId == state.selectedGroup?.id) {
              _loadMessages();
            }
          },
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: kTableGroupMessageStatus,
          callback: (payload) {
            final record = payload.newRecord;
            final msgId = record['message_id'] as int?;
            if (msgId != null) {
              _recomputeStatusForMessage(msgId);
            }
          },
        )
        .onBroadcast(
          event: 'group_typing',
          callback: (payload) {
            final myUid = _ref.read(currentUserProvider)?.uid;
            final group = state.selectedGroup;
            final senderUid = payload['sender_uid'] as String?;
            final senderName = payload['sender_name'] as String? ?? 'Unknown';
            final groupId = payload['group_id'] as int?;
            final isTyping = payload['is_typing'] as bool? ?? false;

            if (myUid == null || group == null || senderUid == null ||
                groupId == null) return;
            if (senderUid == myUid) return;
            if (groupId != group.id) return;

            _typingTimers[senderUid]?.cancel();

            if (isTyping) {
              state = state.copyWith(
                typingUsers: {
                  ...state.typingUsers,
                  senderUid: senderName,
                },
              );
              _typingTimers[senderUid] =
                  Timer(const Duration(seconds: 4), () {
                if (state.typingUsers.containsKey(senderUid)) {
                  final updated = Map<String, String>.from(state.typingUsers);
                  updated.remove(senderUid);
                  state = state.copyWith(typingUsers: updated);
                }
                _typingTimers.remove(senderUid);
              });
            } else {
              if (state.typingUsers.containsKey(senderUid)) {
                final updated = Map<String, String>.from(state.typingUsers);
                updated.remove(senderUid);
                state = state.copyWith(typingUsers: updated);
              }
              _typingTimers.remove(senderUid);
            }
          },
        )
        .subscribe();
  }

  /// Cache key for a group conversation.
  String _groupCacheKey(int groupId) {
    final uid = _ref.read(currentUserProvider);
    return 'group_${uid?.uid ?? ''}_$groupId';
  }

  /// Select a group and load its messages.
  Future<void> selectGroup(VibeGroup group) async {
    _ref.read(audioProvider.notifier).stopPlayback();
    state = state.copyWith(
      selectedGroup: group,
      isLoading: true,
      groupStatuses: const {},
    );
    final members = await _repo.getGroupMembers(group.id);
    state = state.copyWith(members: members);
    await _loadMessages();
    // Mark all messages from others as read for this user
    _markAllAsRead();
    // Reset unread badge for this group
    _ref.read(groupUnreadCountsProvider.notifier).reset(group.id);
  }

  void clearSelectedGroup() {
    state = const GroupChatState();
  }

  Future<void> _loadMessages() async {
    final group = state.selectedGroup;
    if (group == null) return;

    final currentUser = _ref.read(currentUserProvider);
    if (currentUser == null) return;

    final cacheKey = _groupCacheKey(group.id);
    final String myUid = currentUser.uid;
    final deletedGroupIds = await _getDeletedGroupIds();

    // ── 1. Show from session cache (instant, no disk I/O) ────────────────
    final sessionMsgs = MessageCacheService.loadSession(cacheKey);
    if (sessionMsgs != null) {
      state = state.copyWith(
        messages: sessionMsgs
            .where((m) => !deletedGroupIds.contains(m.id))
            .toList(),
        isLoading: false,
      );
    } else {
      // ── 2. First time this session — load from persistent cache ────────
      final cached = await MessageCacheService.load(myUid, 'group_${group.id}');
      if (cached.isNotEmpty) {
        final filtered = cached
            .where((m) => !deletedGroupIds.contains(m.id))
            .toList();
        state = state.copyWith(messages: filtered, isLoading: false);
        MessageCacheService.saveSession(cacheKey, filtered);
      }
    }

    // ── 3. Delta-fetch from Supabase (only messages newer than cached) ────
    final latestTs = MessageCacheService.getSessionLatestTs(cacheKey) ??
        await MessageCacheService.latestTimestamp(myUid, 'group_${group.id}');

    if (latestTs != null) {
      final latestIso = DateTime.fromMillisecondsSinceEpoch(latestTs)
          .toUtc()
          .toIso8601String();
      try {
        final freshRows = await Supabase.instance.client
            .from(kTableMessages)
            .select()
            .eq('group_id', group.id)
            .gt('created_at', latestIso)
            .order('created_at', ascending: true);

        if (freshRows.isNotEmpty) {
          final fresh = freshRows
              .where((dto) => !deletedGroupIds.contains(dto['id']))
              .map((dto) => _dtoToMessage(dto, myUid))
              .toList();

          // Merge into persistent cache
          await MessageCacheService.merge(myUid, 'group_${group.id}', fresh);

          // Merge into session cache
          final existing = MessageCacheService.loadSession(cacheKey) ?? [];
          final Map<int, VibeMessage> byId = {
            for (final m in existing) m.id: m
          };
          for (final m in fresh) {
            if (m.id > 0) byId[m.id] = m;
          }
          final merged = byId.values.toList()
            ..sort((a, b) => a.timestamp.compareTo(b.timestamp));
          MessageCacheService.saveSession(cacheKey, merged);

          state = state.copyWith(messages: merged, isLoading: false);
        }
      } catch (_) {}
    } else {
      // First-time load: fetch all messages
      try {
        final rows = await _repo.getGroupMessages(group.id);
        final messages = rows
            .where((dto) => !deletedGroupIds.contains(dto['id']))
            .map((dto) => _dtoToMessage(dto, myUid))
            .toList();

        state = state.copyWith(messages: messages, isLoading: false);

        // Cache them
        await MessageCacheService.merge(myUid, 'group_${group.id}', messages);
        MessageCacheService.saveSession(cacheKey, messages);
      } catch (e) {
        LoggerService.e('GroupChatNotifier', 'loadMessages error', e);
        state = state.copyWith(isLoading: false);
      }
    }

    // ── 4. Refresh statuses for ALL loaded messages (not just fresh ones) ──
    // This ensures ticks show correct status even when messages come from cache.
    _refreshStatusesForMessages(state.messages);
  }

  /// Copies current [state.messages] into the in-memory session cache.
  void _syncSessionFromState() {
    final group = state.selectedGroup;
    if (group == null) return;
    MessageCacheService.saveSession(
      _groupCacheKey(group.id),
      state.messages,
    );
  }

  /// Fetches older messages (2-day chunks) and prepends them to the list.
  Future<void> loadMoreMessages() async {
    final group = state.selectedGroup;
    final currentUser = _ref.read(currentUserProvider);
    if (group == null || currentUser == null) return;
    if (state.messages.isEmpty) return;

    final oldestTs = state.messages.first.timestamp;
    final cutoffTs = oldestTs - const Duration(days: 2).inMilliseconds;
    if (cutoffTs <= 0) return;

    try {
      final rows = await _repo.getGroupMessagesBefore(group.id, oldestTs);
      final older = rows
          .map((dto) => _dtoToMessage(dto, currentUser.uid))
          .toList();

      if (older.isNotEmpty) {
        state = state.copyWith(messages: [...older, ...state.messages]);
        _refreshStatusesForMessages(older);
        // Cache them
        await MessageCacheService.merge(
            currentUser.uid, 'group_${group.id}', older);
        _syncSessionFromState();
      }
    } catch (_) {}
  }

  VibeMessage _dtoToMessage(Map<String, dynamic> dto, String myUid) {
    final isMe = dto['sender_uid'] == myUid;
    int ts = DateTime.now().millisecondsSinceEpoch;
    if (dto['created_at'] != null) {
      ts = DateTime.parse(dto['created_at'] as String)
          .toLocal()
          .millisecondsSinceEpoch;
    }
    return VibeMessage(
      id: (dto['id'] as num?)?.toInt() ?? 0,
      sender: isMe ? 'Me' : (dto['sender_name'] as String? ?? 'Unknown'),
      senderAvatar: (dto['sender_avatar'] as String? ?? '👤'),
      type: dto['type'] as String? ?? 'TEXT',
      textContent: dto['text'] as String?,
      audioPath: dto['audio_path'] as String?,
      audioDurationMs: (dto['audio_duration_ms'] as num?)?.toInt() ?? 0,
      waveformData: dto['waveform_data'] as String?,
      stickerName: dto['sticker_name'] as String?,
      timestamp: ts,
      status: dto['status'] as String? ?? 'sent',
      groupId: (dto['group_id'] as num?)?.toInt(),
    );
  }

  // ── Send Message ───────────────────────────────────────────────────────

  String get _myAvatar =>
      _ref.read(currentUserProvider)?.avatar ?? '👤';

  Future<void> sendTextMessage(String text) async {
    final msg = VibeMessage(
      sender: 'Me',
      senderAvatar: _myAvatar,
      type: 'TEXT',
      textContent: text,
      timestamp: DateTime.now().millisecondsSinceEpoch,
      status: 'pending',
      groupId: state.selectedGroup?.id,
    );
    state = state.copyWith(messages: [...state.messages, msg]);
    await _insertAndSync(msg);
  }

  Future<void> sendSticker(String stickerName, {String? replyPrefix}) async {
    final msg = VibeMessage(
      sender: 'Me',
      senderAvatar: _myAvatar,
      type: 'STICKER',
      stickerName: stickerName,
      textContent: '${replyPrefix ?? ''}Sent Sticker',
      timestamp: DateTime.now().millisecondsSinceEpoch,
      status: 'pending',
      groupId: state.selectedGroup?.id,
    );
    state = state.copyWith(messages: [...state.messages, msg]);
    await _insertAndSync(msg);
  }

  Future<void> sendImage(String mediaUrl) async {
    final msg = VibeMessage(
      sender: 'Me',
      senderAvatar: _myAvatar,
      type: 'IMAGE',
      textContent: mediaUrl,
      timestamp: DateTime.now().millisecondsSinceEpoch,
      status: 'pending',
      groupId: state.selectedGroup?.id,
    );
    state = state.copyWith(messages: [...state.messages, msg]);
    await _insertAndSync(msg);
  }

  // ── Group Typing (broadcast via existing channel) ─────────────────────────

  void onUserTyping() {
    final user = _ref.read(currentUserProvider);
    final group = state.selectedGroup;
    if (user == null || group == null) return;

    _channel?.sendBroadcastMessage(
      event: 'group_typing',
      payload: {
        'sender_uid': user.uid,
        'sender_name': user.username,
        'group_id': group.id,
        'is_typing': true,
      },
    );
  }

  void onUserStoppedTyping() {
    final user = _ref.read(currentUserProvider);
    final group = state.selectedGroup;
    if (user == null || group == null) return;

    _channel?.sendBroadcastMessage(
      event: 'group_typing',
      payload: {
        'sender_uid': user.uid,
        'sender_name': user.username,
        'group_id': group.id,
        'is_typing': false,
      },
    );
  }

  Future<void> recordPress() async {
    await _ref.read(audioProvider.notifier).startRecording();
  }

  Future<void> recordRelease({String? replyPrefix}) async {
    final result = await _ref.read(audioProvider.notifier).stopRecording();
    if (result == null) return;

    // Upload audio to Supabase Storage so it's accessible across devices
    // and survives restart.
    // On web, the recorder returns a blob: URL (browser memory), not a file path.
    // On native, it returns a real file path. Both need uploading to Supabase.
    String audioPath = result.audioPath;
    if (!audioPath.startsWith('mock://')) {
      // Ensure the bucket exists and is PUBLIC so receivers can play the audio.
      try {
        await Supabase.instance.client.storage.createBucket(
          'chat_media',
          const BucketOptions(public: true),
        );
      } catch (_) {
        // Bucket already exists — try to update it to public.
        try {
          await Supabase.instance.client.storage.updateBucket(
            'chat_media',
            const BucketOptions(public: true),
          );
        } catch (_) {}
      }
      try {
        Uint8List? bytes;

        if (kIsWeb) {
          // On web the recorder gives us a blob: URL — fetch its bytes via http.
          final response = await http.get(Uri.parse(audioPath));
          if (response.statusCode == 200) {
            bytes = response.bodyBytes;
          }
        } else {
          final file = File(audioPath);
          if (await file.exists()) {
            bytes = await file.readAsBytes();
          }
        }

        if (bytes != null && bytes.isNotEmpty) {
          final storagePath = 'voice_clips/${DateTime.now().millisecondsSinceEpoch}.m4a';
          await Supabase.instance.client.storage.from('chat_media').uploadBinary(
            storagePath,
            bytes,
            fileOptions: const FileOptions(
              upsert: true,
              contentType: 'audio/mp4',
            ),
          );
          audioPath = Supabase.instance.client.storage
              .from('chat_media')
              .getPublicUrl(storagePath);
          LoggerService.d('GroupChatNotifier', 'Audio uploaded, public URL: $audioPath');
        }
      } catch (e) {
        LoggerService.e('GroupChatNotifier', 'audio upload failed', e);
      }
    }

    final msg = VibeMessage(
      sender: 'Me',
      senderAvatar: _myAvatar,
      type: 'VOICE',
      audioPath: audioPath,
      audioDurationMs: result.durationMs,
      waveformData: result.waveformData,
      textContent: '${replyPrefix ?? ''}vibe recording',
      timestamp: DateTime.now().millisecondsSinceEpoch,
      status: 'pending',
      groupId: state.selectedGroup?.id,
    );
    state = state.copyWith(messages: [...state.messages, msg]);
    await _insertAndSync(msg);
  }

  Future<void> cancelRecording() async {
    await _ref.read(audioProvider.notifier).stopRecording();
  }

  Future<void> _insertAndSync(VibeMessage pendingMsg) async {
    final currentUser = _ref.read(currentUserProvider);
    final group = state.selectedGroup;
    if (currentUser == null || group == null) return;

    try {
      final response = await Supabase.instance.client
          .from(kTableMessages)
          .insert({
        'sender_uid': currentUser.uid,
        'sender_name': currentUser.username,
        'sender_avatar': currentUser.avatar,
        'type': pendingMsg.type,
        'text': pendingMsg.textContent,
        'audio_path': pendingMsg.audioPath,
        'audio_duration_ms': pendingMsg.audioDurationMs,
        'waveform_data': pendingMsg.waveformData,
        'sticker_name': pendingMsg.stickerName,
        'status': 'sent',
        'group_id': group.id,
        'receiver_uid': currentUser.uid, // placeholder
      }).select();

      if (response.isNotEmpty) {
        final inserted = response.first;
        final msgId = (inserted['id'] as num).toInt();

        // Insert status rows for all other members
        final otherMembers = state.members
            .where((m) => m.uid != currentUser.uid)
            .map((m) => m.uid)
            .toList();
        if (otherMembers.isNotEmpty) {
          await _repo.insertGroupMessageStatus(msgId, otherMembers);
        }

        // Compute initial status (likely 'sent')
        final initialStatus = otherMembers.isEmpty ? 'read' : 'sent';

        final finalMsg = pendingMsg.copyWith(
          id: msgId,
          status: 'sent',
        );

        final updatedLocal = state.messages.map((m) {
          if (m.timestamp == pendingMsg.timestamp) return finalMsg;
          return m;
        }).toList();
        state = state.copyWith(
          messages: updatedLocal,
          groupStatuses: {
            ...state.groupStatuses,
            msgId: initialStatus,
          },
        );

        // Update caches
        await MessageCacheService.merge(currentUser.uid, 'group_${group.id}', [finalMsg]);
        _syncSessionFromState();
      } else {
        LoggerService.e('GroupChatNotifier', '_insertAndSync returned empty response');
        // Mark the pending message as failed so the UI shows a failed state
        final updatedLocal = state.messages.map((m) {
          if (m.timestamp == pendingMsg.timestamp) return m.copyWith(status: 'failed');
          return m;
        }).toList();
        state = state.copyWith(messages: updatedLocal);
      }
    } catch (e) {
      LoggerService.e('GroupChatNotifier', '_insertAndSync error', e);
      // Mark the pending message as failed
      final updatedLocal = state.messages.map((m) {
        if (m.timestamp == pendingMsg.timestamp) return m.copyWith(status: 'failed');
        return m;
      }).toList();
      state = state.copyWith(messages: updatedLocal);
    }
  }

  // ── Group Message Status (Tick System) ─────────────────────────────────

  /// Recompute the aggregate status for a single message and update state.
  Future<void> _recomputeStatusForMessage(int messageId) async {
    final gs = await _repo.computeGroupMessageStatus(messageId);
    if (state.groupStatuses[messageId] != gs) {
      state = state.copyWith(
        groupStatuses: {...state.groupStatuses, messageId: gs},
      );
    }
  }

  /// Load statuses for a list of messages (called on initial load).
  Future<void> _refreshStatusesForMessages(List<VibeMessage> messages) async {
    final currentUser = _ref.read(currentUserProvider);
    if (currentUser == null) return;

    final myMsgIds = messages
        .where((m) => m.isMe && m.id > 0)
        .map((m) => m.id)
        .toList();
    if (myMsgIds.isEmpty) return;

    final statuses = <int, String>{};
    for (final msgId in myMsgIds) {
      try {
        final gs = await _repo.computeGroupMessageStatus(msgId);
        statuses[msgId] = gs;
      } catch (_) {
        statuses[msgId] = 'sent';
      }
    }
    if (statuses.isNotEmpty) {
      state = state.copyWith(
        groupStatuses: {...state.groupStatuses, ...statuses},
      );
    }
  }

  /// Refresh all statuses in the current message list.
  Future<void> refreshGroupStatuses() async {
    await _refreshStatusesForMessages(state.messages);
  }

  /// Mark all messages from other members as 'read' for the current user.
  Future<void> _markAllAsRead() async {
    final currentUser = _ref.read(currentUserProvider);
    if (currentUser == null) return;

    for (final msg in state.messages) {
      if (!msg.isMe && msg.id > 0) {
        _repo.updateGroupMessageStatus(
          messageId: msg.id,
          userId: currentUser.uid,
          status: 'read',
        );
      }
    }
  }

  /// Get detailed per-member status for a message (for the detail sheet).
  Future<List<Map<String, dynamic>>> getDetailedGroupMessageStatus(int messageId) async {
    return _repo.getDetailedGroupMessageStatus(messageId);
  }

  // ── Group Management (Leave / Add Members / Remove) ─────────────────────

  /// Permanently delete the group (creator only).
  Future<void> deleteGroup() async {
    final group = state.selectedGroup;
    if (group == null) return;

    await _repo.deleteGroup(group.id);
    state = const GroupChatState();
    _ref.invalidate(myGroupsProvider);
  }

  /// Leave the currently selected group.
  Future<void> leaveGroup() async {
    final group = state.selectedGroup;
    final currentUser = _ref.read(currentUserProvider);
    if (group == null || currentUser == null) return;

    await _repo.leaveGroup(group.id, currentUser.uid);
    state = const GroupChatState();
    _ref.invalidate(myGroupsProvider);
  }

  /// Add members to the currently selected group.
  Future<void> addMembers(List<String> uids) async {
    final group = state.selectedGroup;
    if (group == null || uids.isEmpty) return;

    await _repo.addMembers(group.id, uids);

    // Reload members
    final members = await _repo.getGroupMembers(group.id);
    state = state.copyWith(members: members);
    _ref.invalidate(myGroupsProvider);
  }

  /// Remove a member from the currently selected group.
  Future<void> removeMember(String uid) async {
    final group = state.selectedGroup;
    if (group == null) return;

    await _repo.removeMember(group.id, uid);

    // Reload members
    final members = await _repo.getGroupMembers(group.id);
    state = state.copyWith(members: members);
    _ref.invalidate(myGroupsProvider);
  }

  // ── Message Actions (Edit / Delete) ────────────────────────────────────

  Future<void> editMessage(int msgId, String newText) async {
    final index = state.messages.indexWhere((m) => m.id == msgId);
    if (index < 0) return;
    final updatedMsg = state.messages[index].copyWith(textContent: newText);
    final updatedList = List<VibeMessage>.from(state.messages);
    updatedList[index] = updatedMsg;
    state = state.copyWith(messages: updatedList);
    try {
      await Supabase.instance.client
          .from(kTableMessages)
          .update({'text': newText})
          .eq('id', msgId);
    } catch (_) {}
  }

  Future<void> deleteMessageForMe(int msgId) async {
    // Persist the deletion so it survives restart
    await _hideGroupMessageForMe(msgId);
    // Remove from persistent cache
    await _removeFromGroupCache(msgId);
    final updatedList = state.messages.where((m) => m.id != msgId).toList();
    state = state.copyWith(messages: updatedList);
    _syncSessionFromState();
  }

  Future<void> deleteMessageForEveryone(int msgId) async {
    try {
      await Supabase.instance.client
          .from(kTableMessages)
          .delete()
          .eq('id', msgId);
    } catch (_) {}
    // Also persist locally so it doesn't reappear from cache after restart
    await _hideGroupMessageForMe(msgId);
    await _removeFromGroupCache(msgId);
    final updatedList = state.messages.where((m) => m.id != msgId).toList();
    state = state.copyWith(messages: updatedList);
    _syncSessionFromState();
  }

  // ── Group Delete Persistence ──────────────────────────────────────────────

  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );

  Future<Set<int>> _getDeletedGroupIds() async {
    final group = state.selectedGroup;
    if (group == null) return {};
    final str = await _storage.read(key: 'deleted_group_${group.id}_ids');
    if (str == null || str.isEmpty) return {};
    return str.split(',').map((e) => int.tryParse(e)).whereType<int>().toSet();
  }

  Future<void> _hideGroupMessageForMe(int msgId) async {
    final deleted = await _getDeletedGroupIds();
    deleted.add(msgId);
    await _storage.write(
      key: 'deleted_group_${state.selectedGroup?.id}_ids',
      value: deleted.join(','),
    );
  }

  Future<void> _removeFromGroupCache(int msgId) async {
    final currentUser = _ref.read(currentUserProvider);
    final group = state.selectedGroup;
    if (currentUser == null || group == null) return;
    await MessageCacheService.removeOne(
      currentUser.uid, 'group_${group.id}', msgId,
    );
  }

  // ── Audio Playback ───────────────────────────────────────────────────────

  void playMessageAudio(VibeMessage msg) {
    if (msg.audioPath != null) {
      _ref.read(audioProvider.notifier).startPlayback(msg.audioPath!);
    }
  }

  @override
  void dispose() {
    for (final t in _typingTimers.values) {
      t.cancel();
    }
    _typingTimers.clear();
    _channel?.unsubscribe();
    super.dispose();
  }
}

final groupChatProvider =
    StateNotifierProvider<GroupChatNotifier, GroupChatState>(
        (ref) => GroupChatNotifier(ref));
