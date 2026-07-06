import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:universal_io/io.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../data/message_repository.dart';
import '../../voice/providers/audio_provider.dart';
import '../../auth/providers/auth_provider.dart';
import '../../home/providers/home_provider.dart';
import '../../home/providers/unread_provider.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/services/message_cache_service.dart';
import '../../../core/services/logger_service.dart';
import '../../../shared/models/contact_model.dart';
import '../../../shared/models/message_model.dart';
import '../../../shared/models/user_model.dart';
import '../../../core/services/realtime_sync_service.dart';

// ── Providers ──────────────────────────────────────────────────────────────

final messageRepositoryProvider = Provider<MessageRepository>((ref) {
  return MessageRepository();
});

// ── Chat State ─────────────────────────────────────────────────────────────

class ChatState {
  const ChatState({
    this.selectedContact = Contact.placeholder,
    this.messages = const [],
  });

  final Contact selectedContact;
  final List<VibeMessage> messages;

  ChatState copyWith({
    Contact? selectedContact,
    List<VibeMessage>? messages,
  }) {
    return ChatState(
      selectedContact: selectedContact ?? this.selectedContact,
      messages: messages ?? this.messages,
    );
  }
}

// ── Chat Notifier ──────────────────────────────────────────────────────────

class ChatNotifier extends StateNotifier<ChatState> {
  ChatNotifier(this._ref) : super(const ChatState()) {
    _ref.listen(currentUserProvider, (_, next) {
      if (next == null) {
        state = const ChatState();
      }
    });
  }

  final Ref _ref;

  MessageRepository get _repo => _ref.read(messageRepositoryProvider);

  void handleNewMessage(Map<String, dynamic> record) async {
    final currentUser = _ref.read(currentUserProvider);
    if (currentUser == null) return;

    final receiverUid = record['receiver_uid'] as String?;
    final senderUid = record['sender_uid'] as String?;

    // Skip our own messages — already handled by _insertAndSync
    if (senderUid == currentUser.uid) return;

    if (receiverUid == currentUser.uid || senderUid == currentUser.uid) {
      final contactUid = await _resolveContactUid(state.selectedContact.name);

      if (contactUid != null && (senderUid == contactUid || receiverUid == contactUid)) {
        await _loadMessages();

        if (senderUid == contactUid && receiverUid == currentUser.uid) {
          final msgId = record['id'] as int;
          
          _ref.read(realtimeSyncProvider).sendBroadcastStatus(msgId, 'delivered', contactUid, record['text'], record['created_at']);
          
          Future.delayed(const Duration(milliseconds: 300), () async {
            _ref.read(realtimeSyncProvider).sendBroadcastStatus(msgId, 'read', contactUid, record['text'], record['created_at']);
            
            try {
              await Supabase.instance.client
                  .from(kTableMessages)
                  .update({'status': 'read'})
                  .eq('id', msgId);
            } catch (_) {}
          });
        }
      } else if (receiverUid == currentUser.uid) {
        final msgId = record['id'] as int;
        _ref.read(realtimeSyncProvider).sendBroadcastStatus(msgId, 'delivered', senderUid!, record['text'], record['created_at']);
      }
    }
  }

  void handleUpdatedMessage(Map<String, dynamic> record) async {
    final currentUser = _ref.read(currentUserProvider);
    if (currentUser == null) return;

    final senderUid = record['sender_uid'] as String?;

    // Skip updates to our own messages — the local state is already correct
    // after _insertAndSync's status update flow.
    if (senderUid == currentUser.uid) {
      final remoteStatus = record['status'] as String?;
      if (remoteStatus != null) {
        final existing = state.messages.where((m) => m.id == (record['id'] as int?)).firstOrNull;
        if (existing != null && existing.status == remoteStatus) return;
      }
    }

    await _loadMessages();
  }

  void handleStatusBroadcast(Map<String, dynamic> payload) async {
    final currentUser = _ref.read(currentUserProvider);
    if (currentUser == null) return;

    final toUid = payload['to_uid'] as String?;
    if (toUid == currentUser.uid) {
      final msgId = payload['message_id'] as int?;
      final status = payload['status'] as String?;
      final text = payload['text'] as String?;
      
      if (status != null && msgId != null) {
        // Prevent downgrades locally
        final currentMsg = state.messages.where((m) => m.id == msgId || (m.id == 0 && m.textContent == text)).firstOrNull;
        if (currentMsg != null && currentMsg.status == 'read' && status != 'read') {
          return;
        }

        // Sender updates DB because receiver might lack RLS permissions
        try {
          await Supabase.instance.client
              .from(kTableMessages)
              .update({'status': status})
              .eq('id', msgId);
        } catch (_) {}

        // Update local UI directly
        final updatedLocal = state.messages.map((m) {
          if (m.id == msgId || (m.id == 0 && m.textContent == text)) {
            return m.copyWith(status: status, id: m.id == 0 ? msgId : m.id);
          }
          return m;
        }).toList();
        state = state.copyWith(messages: updatedLocal);
        _syncSessionFromState();
      }
    }
  }

  // ── Contact Selection ─────────────────────────────────────────────────────

  void selectContact(Contact contact) async {
    _ref.read(audioProvider.notifier).stopPlayback();
    _ref.read(unreadCountsProvider.notifier).reset(contact.name);
    state = state.copyWith(selectedContact: contact);
    await _loadMessages();

    // Now mark any unread messages from this contact as read
    final contactUid = await _resolveContactUid(contact.name);
    if (contactUid != null) {
      await _markAsReadAndBroadcast(contactUid);
    }
  }
  
  Future<void> _markAsReadAndBroadcast(String contactUid) async {
    final currentUser = _ref.read(currentUserProvider);
    if (currentUser == null) return;

    // Use the already-loaded local messages to find which ones are unread.
    // m.sender != 'Me' means it's an incoming message.
    final unreadMsgs = state.messages.where((m) => 
      m.sender != 'Me' && m.status != 'read'
    ).toList();

    if (unreadMsgs.isEmpty) return;

    // Send Broadcasts (slight delay ensures WebSocket is fully connected)
    Future.delayed(const Duration(milliseconds: 500), () async {
      for (final msg in unreadMsgs) {
        // Broadcast to sender FIRST so it's guaranteed to go through
        _ref.read(realtimeSyncProvider).sendBroadcastStatus(msg.id, 'read', contactUid, msg.textContent, msg.timestamp);

        try {
          await Supabase.instance.client
              .from(kTableMessages)
              .update({'status': 'read'})
              .eq('id', msg.id);
        } catch (_) {
          // Ignore RLS errors
        }
      }
      
      // Update local UI immediately so we don't have to wait for reload
      final updatedLocal = state.messages.map((m) {
        if (unreadMsgs.any((u) => u.id == m.id)) {
          return m.copyWith(status: 'read');
        }
        return m;
      }).toList();
      state = state.copyWith(messages: updatedLocal);
      _syncSessionFromState();
    });
  }

  void clearSelectedContact() {
    state = state.copyWith(selectedContact: Contact.placeholder, messages: []);
  }

  Future<void> _loadMessages() async {
    if (state.selectedContact.name.isEmpty) return;
    final currentUser = _ref.read(currentUserProvider);
    if (currentUser == null) return;

    final contactUid = state.selectedContact.uid;
    final convoKey = '${currentUser.uid}_$contactUid';

    // ── 1. Show from session cache (instant, no disk I/O) ────────────────
    final deletedIds = await _repo.getDeletedForMeIds();
    final sessionMsgs = MessageCacheService.loadSession(convoKey);
    if (sessionMsgs != null) {
      state = state.copyWith(messages: sessionMsgs.where((m) => !deletedIds.contains(m.id)).toList());
    } else {
      // ── 2. First time this session — load from persistent cache ────────
      final cached = await MessageCacheService.load(currentUser.uid, contactUid);
      if (cached.isNotEmpty) {
        final filtered = cached.where((m) => !deletedIds.contains(m.id)).toList();
        state = state.copyWith(messages: filtered);
        MessageCacheService.saveSession(convoKey, filtered);
      }
    }

    // ── 3. Delta-fetch from Supabase (only messages newer than cached) ────
    final latestTs = MessageCacheService.getSessionLatestTs(convoKey) ??
        await MessageCacheService.latestTimestamp(currentUser.uid, contactUid);

    List<VibeMessage> fresh;
    if (latestTs != null) {
      final latestIso = DateTime.fromMillisecondsSinceEpoch(latestTs).toUtc().toIso8601String();
      final deletedIds = await _repo.getDeletedForMeIds();
      final rows = await Supabase.instance.client
          .from(kTableMessages)
          .select()
          .or('and(sender_uid.eq.${currentUser.uid},receiver_uid.eq.$contactUid),and(sender_uid.eq.$contactUid,receiver_uid.eq.${currentUser.uid})')
          .gt('created_at', latestIso)
          .order('created_at', ascending: true);
      fresh = rows
          .where((dto) => !deletedIds.contains(dto['id']))
          .map((dto) => _repo.dtoToMessage(dto, currentUser.uid))
          .toList();
    } else {
      // First-time load: fetch last 2 days only
      final cutoffIso = DateTime.now().subtract(const Duration(days: 2)).toUtc().toIso8601String();
      final deletedIds = await _repo.getDeletedForMeIds();
      final rows = await Supabase.instance.client
          .from(kTableMessages)
          .select()
          .or('and(sender_uid.eq.${currentUser.uid},receiver_uid.eq.$contactUid),and(sender_uid.eq.$contactUid,receiver_uid.eq.${currentUser.uid})')
          .gte('created_at', cutoffIso)
          .order('created_at', ascending: true);
      fresh = rows
          .where((dto) => !deletedIds.contains(dto['id']))
          .map((dto) => _repo.dtoToMessage(dto, currentUser.uid))
          .toList();
    }

    // ── 4. Merge fresh into both caches ───────────────────────────────────
    if (fresh.isNotEmpty) {
      await MessageCacheService.merge(currentUser.uid, contactUid, fresh);

      final existing = MessageCacheService.loadSession(convoKey) ?? [];
      final Map<int, VibeMessage> byId = {for (final m in existing) m.id: m};
      for (final m in fresh) {
        if (m.id > 0) byId[m.id] = m;
      }
      final merged = byId.values.toList()
        ..sort((a, b) => a.timestamp.compareTo(b.timestamp));
      MessageCacheService.saveSession(convoKey, merged);
    }

    // ── 5. Apply status-downgrade protection ──────────────────────────────
    final allMessages = (MessageCacheService.loadSession(convoKey) ?? []).map((dbMsg) {
      final localMsg = state.messages
          .where((m) => m.id == dbMsg.id || (m.id == 0 && m.textContent == dbMsg.textContent))
          .firstOrNull;
      if (localMsg != null) {
        if (localMsg.status == 'read') return dbMsg.copyWith(status: 'read');
        if (localMsg.status == 'delivered' && dbMsg.status == 'sent') {
          return dbMsg.copyWith(status: 'delivered');
        }
      }
      return dbMsg;
    }).toList();

    state = state.copyWith(messages: allMessages);
    MessageCacheService.saveSession(convoKey, allMessages);
  }

  Future<void> refreshMessages() async => _loadMessages();

  /// Fetches older messages (2-day chunks) when user scrolls to the top.
  /// Prepends them to the current list and updates session cache only.
  Future<void> loadMoreMessages() async {
    if (state.selectedContact.name.isEmpty) return;
    final currentUser = _ref.read(currentUserProvider);
    if (currentUser == null) return;
    if (state.messages.isEmpty) return;

    final contactUid = state.selectedContact.uid;
    final oldestTs = state.messages.first.timestamp;
    final cutoffTs = oldestTs - const Duration(days: 2).inMilliseconds;
    if (cutoffTs <= 0) return;

    final oldestIso = DateTime.fromMillisecondsSinceEpoch(oldestTs).toUtc().toIso8601String();
    final cutoffIso = DateTime.fromMillisecondsSinceEpoch(cutoffTs).toUtc().toIso8601String();

    try {
      final deletedIds = await _repo.getDeletedForMeIds();
      final rows = await Supabase.instance.client
          .from(kTableMessages)
          .select()
          .or('and(sender_uid.eq.${currentUser.uid},receiver_uid.eq.$contactUid),and(sender_uid.eq.$contactUid,receiver_uid.eq.${currentUser.uid})')
          .gte('created_at', cutoffIso)
          .lt('created_at', oldestIso)
          .order('created_at', ascending: true);

      final older = rows
          .where((dto) => !deletedIds.contains(dto['id']))
          .map((dto) => _repo.dtoToMessage(dto, currentUser.uid))
          .toList();

      if (older.isNotEmpty) {
        state = state.copyWith(messages: [...older, ...state.messages]);
        _syncSessionFromState();
      }
    } catch (_) {}
  }

  // ── Send Text ─────────────────────────────────────────────────────────────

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
    );
    state = state.copyWith(messages: [...state.messages, msg]);

    await _insertAndSync(msg);
  }

  // ── Send Sticker ──────────────────────────────────────────────────────────

  Future<void> sendSticker(String stickerName, {String? replyPrefix}) async {
    final msg = VibeMessage(
      sender: 'Me',
      senderAvatar: _myAvatar,
      type: 'STICKER',
      stickerName: stickerName,
      textContent: '${replyPrefix ?? ''}Sent Sticker',
      timestamp: DateTime.now().millisecondsSinceEpoch,
      status: 'pending',
    );
    state = state.copyWith(messages: [...state.messages, msg]);

    await _insertAndSync(msg);
  }

  // ── Audio Playback ─────────────────────────────────────────────────────────

  void playMessageAudio(VibeMessage msg) {
    if (msg.audioPath != null) {
      _ref.read(audioProvider.notifier).startPlayback(msg.audioPath!);
    }
  }

  // ── Voice Recording ───────────────────────────────────────────────────────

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
          LoggerService.d('ChatNotifier', 'Audio uploaded, public URL: $audioPath');
        } else {
          LoggerService.w('ChatNotifier', 'Could not read audio bytes from: $audioPath');
        }
      } catch (e) {
        LoggerService.e('ChatNotifier', 'audio upload failed', e);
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
    );
    state = state.copyWith(messages: [...state.messages, msg]);
    await _insertAndSync(msg);
  }

  Future<void> cancelRecording() async {
    await _ref.read(audioProvider.notifier).stopRecording();
  }

  // ── Send Image ────────────────────────────────────────────────────────────

  Future<void> sendImage(String mediaUrl) async {
    final msg = VibeMessage(
      sender: 'Me',
      senderAvatar: _myAvatar,
      type: 'IMAGE',
      textContent: mediaUrl,
      timestamp: DateTime.now().millisecondsSinceEpoch,
      status: 'pending',
    );
    state = state.copyWith(messages: [...state.messages, msg]);
    await _insertAndSync(msg);
  }

  // ── Clear / Unfriend ─────────────────────────────────────────────────────

  Future<void> clearHistory() async {
    final currentUser = _ref.read(currentUserProvider);
    if (currentUser == null) return;
    final contactUid = state.selectedContact.uid;
    final convoKey = '${currentUser.uid}_$contactUid';

    final idsToHide = <int>[];
    for (final msg in state.messages) {
      if (msg.isMe || msg.textContent != state.selectedContact.welcomeMessage) {
        if (msg.id > 0) idsToHide.add(msg.id);
      }
    }
    await _repo.hideMessagesForMe(idsToHide);

    // Remove hidden messages from persistent cache individually
    for (final id in idsToHide) {
      await MessageCacheService.removeOne(currentUser.uid, contactUid, id);
    }

    // Wipe session cache
    MessageCacheService.removeSession(convoKey);

    await _loadMessages();
  }

  // ── Context Menu Actions ────────────────────────────────────────────────

  Future<void> editMessage(int msgId, String newText) async {
    final msgIndex = state.messages.indexWhere((m) => m.id == msgId);
    if (msgIndex < 0) return;
    
    final updatedMsg = state.messages[msgIndex].copyWith(textContent: newText);
    final updatedList = List<VibeMessage>.from(state.messages);
    updatedList[msgIndex] = updatedMsg;
    state = state.copyWith(messages: updatedList);
    _syncSessionFromState();
    
    await _repo.updateMessage(updatedMsg);
  }

  Future<void> deleteMessageForMe(int msgId) async {
    await _repo.hideMessageForMe(msgId);
    // Remove from persistent cache so it doesn't survive restart
    await _removeFromPersistentCache(msgId);
    final updatedList = state.messages.where((m) => m.id != msgId).toList();
    state = state.copyWith(messages: updatedList);
    _syncSessionFromState();
  }

  Future<void> deleteMessageForEveryone(int msgId) async {
    final msg = state.messages.where((m) => m.id == msgId).firstOrNull;
    if (msg != null && msg.id > 0) {
      await _repo.deleteMessage(msg);
      // Also add to deleted_for_me_ids and remove from persistent cache
      // so the message doesn't reappear from cache after restart
      await _repo.hideMessageForMe(msgId);
      await _removeFromPersistentCache(msgId);
      final updatedList = state.messages.where((m) => m.id != msgId).toList();
      state = state.copyWith(messages: updatedList);
      _syncSessionFromState();
    }
  }

  Future<void> unfriend(Contact contact) async {
    final currentUser = _ref.read(currentUserProvider);
    final repo = _ref.read(friendRepositoryProvider);

    final parts = contact.name.split('#');
    if (parts.length == 2) {
      final results = await Supabase.instance.client
          .from(kTableUsers)
          .select()
          .eq('username', parts[0])
          .eq('tag', parts[1])
          .limit(1);
          
      if (results.isNotEmpty) {
        final user = VibeUser.fromSupabaseDto(results.first);
        final contactUid = user.uid;
        await repo.unfriend(user, currentUser?.uid);

        if (currentUser != null) {
          // Remove from session cache
          MessageCacheService.removeSession('${currentUser.uid}_$contactUid');
          // Delete messages from Supabase
          await Supabase.instance.client
              .from(kTableMessages)
              .delete()
              .or('and(sender_uid.eq.${currentUser.uid},receiver_uid.eq.$contactUid),and(sender_uid.eq.$contactUid,receiver_uid.eq.${currentUser.uid})');
        }
      }
    }

    if (state.selectedContact == contact) {
      state = state.copyWith(
        selectedContact: Contact.placeholder,
        messages: [],
      );
    }
  }

  // ── Helpers ───────────────────────────────────────────────────────────────

  Future<void> _insertAndSync(VibeMessage pendingMsg) async {
    final currentUser = _ref.read(currentUserProvider);
    if (currentUser == null) return;
    final contactUid = await _resolveContactUid(state.selectedContact.name);
    if (contactUid == null) return;
    final convoKey = '${currentUser.uid}_$contactUid';

    final inserted = await _repo.sendToSupabase(
      senderUid: currentUser.uid,
      receiverUid: contactUid,
      senderName: currentUser.username,
      message: pendingMsg.copyWith(status: 'sent'),
    );

    if (inserted != null) {
      String initialStatus = 'delivered';
      final localMsg = state.messages
          .where((m) => m.timestamp == pendingMsg.timestamp)
          .firstOrNull;
      if (localMsg?.status == 'read') initialStatus = 'read';

      try {
        await Supabase.instance.client
            .from(kTableMessages)
            .update({'status': initialStatus})
            .eq('id', inserted.id);
      } catch (_) {}

      final finalMsg = inserted.copyWith(status: initialStatus);

      final updatedLocal = state.messages.map((m) {
        if (m.timestamp == pendingMsg.timestamp) return finalMsg;
        return m;
      }).toList();
      state = state.copyWith(messages: updatedLocal);

      // Write to persistent cache
      await MessageCacheService.merge(
        currentUser.uid, contactUid, [finalMsg]);
      // Write to session cache
      MessageCacheService.updateSession(convoKey, finalMsg);
    }
  }
  
  /// Removes a single message from the persistent (SharedPreferences) cache.
  Future<void> _removeFromPersistentCache(int msgId) async {
    final currentUser = _ref.read(currentUserProvider);
    if (currentUser == null) return;
    final contactUid = state.selectedContact.uid;
    if (contactUid.isEmpty) return;
    await MessageCacheService.removeOne(currentUser.uid, contactUid, msgId);
  }

  /// Copies current [state.messages] into the in-memory session cache.
  void _syncSessionFromState() {
    final currentUser = _ref.read(currentUserProvider);
    if (currentUser == null) return;
    final contactUid = state.selectedContact.uid;
    if (contactUid.isEmpty) return;
    MessageCacheService.saveSession(
      '${currentUser.uid}_$contactUid',
      state.messages,
    );
  }

  Future<String?> _resolveContactUid(String displayName) async {
    final parts = displayName.split('#');
    if (parts.length != 2) return null;
    final results = await Supabase.instance.client
        .from(kTableUsers)
        .select('uid')
        .eq('username', parts[0])
        .eq('tag', parts[1])
        .limit(1);
    return results.isNotEmpty ? results.first['uid'] as String? : null;
  }


}

final chatProvider = StateNotifierProvider<ChatNotifier, ChatState>(
  (ref) => ChatNotifier(ref),
);
