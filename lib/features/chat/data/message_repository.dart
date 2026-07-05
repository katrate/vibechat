import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/security/input_sanitizer.dart';
import '../../../core/services/logger_service.dart';
import '../../../shared/models/message_model.dart';
import '../../../shared/models/reaction_model.dart';

/// Repository for all chat message operations using Supabase.
class MessageRepository {
  MessageRepository();

  final _supabase = Supabase.instance.client;

  Future<List<VibeMessage>> getConversation(String contactName) async {
    final contact = await _resolveContactUid(contactName);
    if (contact == null) return [];

    final currentUser = await _getCurrentUserUid();
    if (currentUser == null) return [];

    if (!InputSanitizer.isSafeForFilter(currentUser) || !InputSanitizer.isSafeForFilter(contact)) {
      return [];
    }

    final deletedIds = await getDeletedForMeIds();
    final rows = await _supabase
        .from(kTableMessages)
        .select()
        .or('and(sender_uid.eq.$currentUser,receiver_uid.eq.$contact),and(sender_uid.eq.$contact,receiver_uid.eq.$currentUser)')
        .order('created_at', ascending: true);
        
    return rows
        .where((dto) => !deletedIds.contains(dto['id']))
        .map((dto) => dtoToMessage(dto, currentUser))
        .toList();
  }

  Future<List<VibeMessage>> getAllMessages() async {
    final currentUser = await _getCurrentUserUid();
    if (currentUser == null) return [];

    if (!InputSanitizer.isSafeForFilter(currentUser)) return [];
    
    final deletedIds = await getDeletedForMeIds();
    final rows = await _supabase
        .from(kTableMessages)
        .select()
        .or('sender_uid.eq.$currentUser,receiver_uid.eq.$currentUser')
        .order('created_at', ascending: true);
        
    return rows
        .where((dto) => !deletedIds.contains(dto['id']))
        .map((dto) => dtoToMessage(dto, currentUser))
        .toList();
  }

  Future<void> insertMessage(VibeMessage msg) async {
    final currentUser = await _getCurrentUserUid();
    if (currentUser == null) return;
    final contactUid = await _resolveContactUid(msg.sender == 'Me' ? '' : msg.sender);
    if (contactUid == null && msg.sender != 'Me') return;

    await _supabase.from(kTableMessages).insert(
      msg.toSupabaseDto(
        senderUid: currentUser,
        receiverUid: msg.sender == 'Me' ? (contactUid ?? '') : currentUser,
        senderName: msg.sender == 'Me' ? currentUser : msg.sender,
      ),
    );
  }

  Future<void> updateMessage(VibeMessage msg) async {
    if (msg.id <= 0) return;
    try {
      await _supabase
          .from(kTableMessages)
          .update({'text': msg.textContent})
          .eq('id', msg.id);
    } catch (_) {}
  }

  Future<void> deleteMessage(VibeMessage msg) async {
    if (msg.id <= 0) return;
    try {
      await _supabase.from(kTableMessages).delete().eq('id', msg.id);
    } catch (_) {}
  }

  Future<void> hideMessageForMe(int msgId) async {
    const storage = FlutterSecureStorage(aOptions: AndroidOptions(encryptedSharedPreferences: true));
    final str = await storage.read(key: 'deleted_for_me_ids');
    final List<int> ids = str != null && str.isNotEmpty 
        ? str.split(',').map((e) => int.tryParse(e)).whereType<int>().toList()
        : [];
    if (!ids.contains(msgId)) {
      ids.add(msgId);
      await storage.write(key: 'deleted_for_me_ids', value: ids.join(','));
    }
  }

  Future<void> hideMessagesForMe(List<int> msgIds) async {
    if (msgIds.isEmpty) return;
    const storage = FlutterSecureStorage(aOptions: AndroidOptions(encryptedSharedPreferences: true));
    final str = await storage.read(key: 'deleted_for_me_ids');
    final List<int> ids = str != null && str.isNotEmpty 
        ? str.split(',').map((e) => int.tryParse(e)).whereType<int>().toList()
        : [];
    
    bool changed = false;
    for (final id in msgIds) {
      if (!ids.contains(id)) {
        ids.add(id);
        changed = true;
      }
    }
    
    if (changed) {
      await storage.write(key: 'deleted_for_me_ids', value: ids.join(','));
    }
  }

  Future<List<int>> getDeletedForMeIds() async {
    const storage = FlutterSecureStorage(aOptions: AndroidOptions(encryptedSharedPreferences: true));
    final str = await storage.read(key: 'deleted_for_me_ids');
    if (str == null || str.isEmpty) return [];
    return str.split(',').map((e) => int.tryParse(e)).whereType<int>().toList();
  }

  // ── Reactions ──────────────────────────────────────────────────────────

  Future<void> addReaction(int messageId, String userId, String emoji) async {
    try {
      await _supabase.from(kTableMessageReactions).upsert(
        {'message_id': messageId, 'user_id': userId, 'emoji': emoji},
        onConflict: 'message_id,user_id',
      );
    } catch (e) {
      LoggerService.e('MessageRepository', 'addReaction error', e);
    }
  }

  Future<void> removeReaction(int messageId, String userId) async {
    try {
      await _supabase
          .from(kTableMessageReactions)
          .delete()
          .eq('message_id', messageId)
          .eq('user_id', userId);
    } catch (e) {
      LoggerService.e('MessageRepository', 'removeReaction error', e);
    }
  }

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
      LoggerService.e('MessageRepository', 'getReactionsForMessages error', e);
      return {};
    }
  }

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

  Future<void> clearExpired() async {
  }

  Future<VibeMessage?> sendToSupabase({
    required String senderUid,
    required String receiverUid,
    required String senderName,
    required VibeMessage message,
  }) async {
    try {
      final response = await _supabase.from(kTableMessages).insert(
        message.toSupabaseDto(
          senderUid: senderUid,
          receiverUid: receiverUid,
          senderName: senderName,
        ),
      ).select();
      
      if (response.isNotEmpty) {
        return dtoToMessage(response.first, senderUid);
      }
    } catch (e) {
      LoggerService.e('MessageRepository', 'sendToSupabase error', e);
    }
    return null;
  }

  Future<void> syncMessages({
    required String myUid,
    required String friendUid,
  }) async {
    try {
      final rows = await _supabase
          .from(kTableMessages)
          .select()
          .or('and(sender_uid.eq.$myUid,receiver_uid.eq.$friendUid),and(sender_uid.eq.$friendUid,receiver_uid.eq.$myUid)')
          .order('created_at', ascending: true);
      LoggerService.d('MessageRepository', 'Synced ${rows.length} messages');
    } catch (e) {
      LoggerService.e('MessageRepository', 'syncMessages error', e);
    }
  }

  Future<void> deleteMessagesBetween(String myUid, String friendUid) async {
    await _supabase
        .from(kTableMessages)
        .delete()
        .or('and(sender_uid.eq.$myUid,receiver_uid.eq.$friendUid),and(sender_uid.eq.$friendUid,receiver_uid.eq.$myUid)');
  }

  VibeMessage dtoToMessage(Map<String, dynamic> dto, String myUid) {
    final isMe = dto['sender_uid'] == myUid;
    
    // Parse historical timestamp
    int ts = DateTime.now().millisecondsSinceEpoch;
    if (dto['created_at'] != null) {
      ts = DateTime.parse(dto['created_at'] as String).toLocal().millisecondsSinceEpoch;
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
      status: dto['status'] as String? ?? (isMe ? 'sent' : 'delivered'),
    );
  }

  Future<String?> _getCurrentUserUid() async {
    try {
      final session = _supabase.auth.currentSession;
      if (session != null) {
        return session.user.id;
      }
      
      const storage = FlutterSecureStorage(aOptions: AndroidOptions(encryptedSharedPreferences: true));
      final email = await storage.read(key: 'last_logged_in_email');
      if (email == null) return null;
      final users = await _supabase.from(kTableUsers).select('uid').eq('email', email).limit(1);
      return users.isNotEmpty ? users.first['uid'] as String? : null;
    } catch (_) {
      return null;
    }
  }

  Future<String?> _resolveContactUid(String displayName) async {
    final parts = displayName.split('#');
    if (parts.length != 2) return null;
    final results = await _supabase
        .from(kTableUsers)
        .select('uid')
        .eq('username', parts[0])
        .eq('tag', parts[1])
        .limit(1);
    return results.isNotEmpty ? results.first['uid'] as String? : null;
  }
}
