import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../data/message_repository.dart';
import '../../voice/providers/audio_provider.dart';
import '../../auth/providers/auth_provider.dart';
import '../../home/providers/home_provider.dart';
import '../../home/providers/unread_provider.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/services/message_cache_service.dart';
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

    if (receiverUid == currentUser.uid || senderUid == currentUser.uid) {
      final contactUid = await _resolveContactUid(state.selectedContact.name);

      if (contactUid != null && (senderUid == contactUid || receiverUid == contactUid)) {
        await _loadMessages();

        if (senderUid == contactUid && receiverUid == currentUser.uid) {
          // Message received from the person we are currently chatting with
          final msgId = record['id'] as int;
          
          // Broadcast 'delivered' first for visual progression
          _ref.read(realtimeSyncProvider).sendBroadcastStatus(msgId, 'delivered', contactUid, record['text'], record['created_at']);
          
          Future.delayed(const Duration(milliseconds: 300), () async {
            _ref.read(realtimeSyncProvider).sendBroadcastStatus(msgId, 'read', contactUid, record['text'], record['created_at']);
            
            try {
              await Supabase.instance.client
                  .from(kTableMessages)
                  .update({'status': 'read'})
                  .eq('id', msgId);
            } catch (_) {
              // Ignore RLS errors
            }
          });
        }
      } else if (receiverUid == currentUser.uid) {
        // Message received from someone else, we are not in chat with them right now.
        // Broadcast 'delivered' back to them.
        final msgId = record['id'] as int;
        _ref.read(realtimeSyncProvider).sendBroadcastStatus(msgId, 'delivered', senderUid!, record['text'], record['created_at']);
      }
    }
  }

  void handleUpdatedMessage(Map<String, dynamic> record) async {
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

    // ── 1. Show cache instantly ───────────────────────────────────────────
    final cached = await MessageCacheService.load(currentUser.uid, contactUid);
    if (cached.isNotEmpty && state.messages.isEmpty) {
      state = state.copyWith(messages: cached);
    }

    // ── 2. Delta-fetch from Supabase (only messages newer than last cached) ─
    final latestTs = await MessageCacheService.latestTimestamp(currentUser.uid, contactUid);
    List<VibeMessage> fresh;
    if (latestTs != null) {
      // Only fetch messages newer than what we already have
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
      // No cache yet — full fetch
      fresh = await _repo.getConversation(state.selectedContact.name);
    }

    // ── 3. Merge fresh into cache ─────────────────────────────────────────
    if (fresh.isNotEmpty) {
      await MessageCacheService.merge(currentUser.uid, contactUid, fresh);
    }

    // ── 4. Load merged result from cache and apply status-downgrade protection
    final merged = await MessageCacheService.load(currentUser.uid, contactUid);
    final updatedMessages = merged.map((dbMsg) {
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
    state = state.copyWith(messages: updatedMessages);
  }

  Future<void> refreshMessages() async => _loadMessages();

  // ── Send Text ─────────────────────────────────────────────────────────────

  Future<void> sendTextMessage(String text) async {
    final msg = VibeMessage(
      sender: 'Me',
      senderAvatar: '👤',
      type: 'TEXT',
      textContent: text,
      timestamp: DateTime.now().millisecondsSinceEpoch,
      status: 'pending',
    );
    state = state.copyWith(messages: [...state.messages, msg]);

    await _insertAndSync(msg);
  }

  // ── Send Sticker ──────────────────────────────────────────────────────────

  Future<void> sendSticker(String stickerName) async {
    final msg = VibeMessage(
      sender: 'Me',
      senderAvatar: '👤',
      type: 'STICKER',
      stickerName: stickerName,
      textContent: 'Sent Sticker',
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

  Future<void> recordRelease() async {
    final result = await _ref.read(audioProvider.notifier).stopRecording();
    if (result == null) return;

    final msg = VibeMessage(
      sender: 'Me',
      senderAvatar: '👤',
      type: 'VOICE',
      audioPath: result.audioPath,
      audioDurationMs: result.durationMs,
      waveformData: result.waveformData,
      textContent: 'vibe recording',
      timestamp: DateTime.now().millisecondsSinceEpoch,
      status: 'pending',
    );
    await _insertAndSync(msg);
  }

  Future<void> cancelRecording() async {
    await _ref.read(audioProvider.notifier).stopRecording();
  }

  // ── Clear / Unfriend ─────────────────────────────────────────────────────

  Future<void> clearHistory() async {
    await _repo.clearExpired();
    final current = state.messages;
    final idsToHide = <int>[];
    for (final msg in current) {
      if (msg.isMe || msg.textContent != state.selectedContact.welcomeMessage) {
        if (msg.id > 0) {
          idsToHide.add(msg.id);
        }
      }
    }
    await _repo.hideMessagesForMe(idsToHide);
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
    
    await _repo.updateMessage(updatedMsg);
  }

  Future<void> deleteMessageForMe(int msgId) async {
    await _repo.hideMessageForMe(msgId);
    final updatedList = state.messages.where((m) => m.id != msgId).toList();
    state = state.copyWith(messages: updatedList);
  }

  Future<void> deleteMessageForEveryone(int msgId) async {
    final msg = state.messages.where((m) => m.id == msgId).firstOrNull;
    if (msg != null && msg.id > 0) {
      await _repo.deleteMessage(msg);
      final updatedList = state.messages.where((m) => m.id != msgId).toList();
      state = state.copyWith(messages: updatedList);
    }
  }

  Future<void> unfriend(Contact contact) async {
    final currentUser = _ref.read(currentUserProvider);
    final repo = _ref.read(friendRepositoryProvider);

    // Find the VibeUser by uid via Supabase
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
        await repo.unfriend(user, currentUser?.uid);
      }
    }

    // Delete messages
    if (currentUser != null) {
      final parts = contact.name.split('#');
      if (parts.length == 2) {
        final results = await Supabase.instance.client
            .from(kTableUsers)
            .select('uid')
            .eq('username', parts[0])
            .eq('tag', parts[1])
            .limit(1);
            
        if (results.isNotEmpty) {
          await Supabase.instance.client
              .from(kTableMessages)
              .delete()
              .or('and(sender_uid.eq.${currentUser.uid},receiver_uid.eq.${results.first['uid']}),and(sender_uid.eq.${results.first['uid']},receiver_uid.eq.${currentUser.uid})');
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

    final inserted = await _repo.sendToSupabase(
      senderUid: currentUser.uid,
      receiverUid: contactUid,
      senderName: currentUser.username,
      message: pendingMsg.copyWith(status: 'sent'),
    );

    if (inserted != null) {
      // Immediately mark as delivered (DB accepted it).
      String initialStatus = 'delivered';
      final localMsg = state.messages
          .where((m) => m.timestamp == pendingMsg.timestamp)
          .firstOrNull;
      if (localMsg?.status == 'read') initialStatus = 'read';

      // Persist status to DB
      try {
        await Supabase.instance.client
            .from(kTableMessages)
            .update({'status': initialStatus})
            .eq('id', inserted.id);
      } catch (_) {}

      final finalMsg = inserted.copyWith(status: initialStatus);

      // Update local UI
      final updatedLocal = state.messages.map((m) {
        if (m.timestamp == pendingMsg.timestamp) return finalMsg;
        return m;
      }).toList();
      state = state.copyWith(messages: updatedLocal);

      // Write to cache
      await MessageCacheService.merge(
        currentUser.uid, contactUid, [finalMsg]);
    }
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

  @override
  void dispose() {
    super.dispose();
  }
}

final chatProvider = StateNotifierProvider<ChatNotifier, ChatState>(
  (ref) => ChatNotifier(ref),
);
