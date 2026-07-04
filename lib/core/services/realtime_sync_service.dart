import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../constants/app_constants.dart';
import '../../features/auth/providers/auth_provider.dart';
import '../../features/chat/providers/chat_provider.dart';
import '../../features/home/providers/unread_provider.dart';
import '../../features/home/providers/group_unread_provider.dart';

final realtimeSyncProvider = Provider<RealtimeSyncService>((ref) {
  final service = RealtimeSyncService(ref);
  ref.onDispose(() {
    service.dispose();
  });
  return service;
});

class RealtimeSyncService {
  RealtimeSyncService(this._ref) {
    _initRealtime();
    _ref.listen(currentUserProvider, (_, next) {
      if (next == null) {
        _channel?.unsubscribe();
        _channel = null;
      } else {
        _initRealtime();
      }
    });
  }

  final Ref _ref;
  RealtimeChannel? _channel;

  Future<void> _initRealtime() async {
    final user = _ref.read(currentUserProvider);
    if (user == null) return;

    if (_channel != null) {
      await _channel!.unsubscribe();
    }

    _channel = Supabase.instance.client
        .channel('public:vibe_messages')
        .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: kTableMessages,
            callback: (payload) {
              if (payload.eventType == PostgresChangeEvent.insert) {
                _ref.read(chatProvider.notifier).handleNewMessage(payload.newRecord);
                _ref.read(unreadCountsProvider.notifier).handleIncomingMessage(payload.newRecord);
                _ref.read(groupUnreadCountsProvider.notifier).handleIncomingMessage(payload.newRecord);
              } else if (payload.eventType == PostgresChangeEvent.update) {
                _ref.read(chatProvider.notifier).handleUpdatedMessage(payload.newRecord);
              } else if (payload.eventType == PostgresChangeEvent.delete) {
                _ref.read(chatProvider.notifier).refreshMessages();
                _ref.read(unreadCountsProvider.notifier).reloadCounts();
              }
            })
        .onBroadcast(
            event: 'message_status',
            callback: (payload) {
              _ref.read(chatProvider.notifier).handleStatusBroadcast(payload);
            })
        .subscribe();
  }

  void sendBroadcastStatus(int msgId, String status, String toUid, String? text, dynamic timestampStr) {
     _channel?.sendBroadcastMessage(
       event: 'message_status',
       payload: {
         'message_id': msgId,
         'status': status,
         'to_uid': toUid,
         'text': text,
         'timestamp': timestampStr,
       }
     );
  }

  void dispose() {
    _channel?.unsubscribe();
  }
}
