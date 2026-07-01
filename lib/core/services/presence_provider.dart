import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../features/auth/providers/auth_provider.dart';

final presenceProvider = StateNotifierProvider<PresenceNotifier, Set<String>>((ref) {
  return PresenceNotifier(ref);
});

class PresenceNotifier extends StateNotifier<Set<String>> {
  PresenceNotifier(this._ref) : super({}) {
    _initPresence();
    _ref.listen(currentUserProvider, (prev, next) {
      if (next == null) {
        _channel?.unsubscribe();
        _channel = null;
        state = {};
      } else if (prev?.uid != next.uid) {
        _initPresence();
      }
    });
  }

  final Ref _ref;
  RealtimeChannel? _channel;

  void _initPresence() {
    final user = _ref.read(currentUserProvider);
    if (user == null) return;

    if (_channel != null) {
      _channel!.unsubscribe();
    }

    _channel = Supabase.instance.client.channel('vibe_presence');
    _channel!.onPresenceSync((payload) {
      final presenceState = _channel!.presenceState();
      final onlineUids = <String>{};
      for (final singleState in presenceState) {
        for (final presence in singleState.presences) {
          final uid = presence.payload['uid'];
          if (uid != null) {
            onlineUids.add(uid as String);
          }
        }
      }
      state = onlineUids;
    }).subscribe((status, [error]) async {
      if (status == RealtimeSubscribeStatus.subscribed) {
        try {
          await _channel!.track({'uid': user.uid, 'online_at': DateTime.now().toIso8601String()});
        } catch (_) {}
      }
    });
  }

  @override
  void dispose() {
    _channel?.unsubscribe();
    super.dispose();
  }
}
