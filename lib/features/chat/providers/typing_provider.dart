import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../auth/providers/auth_provider.dart';
import '../providers/chat_provider.dart';

// ── Provider ─────────────────────────────────────────────────────────────────

final typingProvider =
    StateNotifierProvider<TypingNotifier, bool>((ref) => TypingNotifier(ref));

// ── Notifier ──────────────────────────────────────────────────────────────────

class TypingNotifier extends StateNotifier<bool> {
  TypingNotifier(this._ref) : super(false) {
    _subscribeToTyping();
  }

  final Ref _ref;
  RealtimeChannel? _channel;
  Timer? _stopTimer;

  // ── Typing broadcast (sender side) ──────────────────────────────────────────

  void onUserTyping() {
    final user = _ref.read(currentUserProvider);
    final contact = _ref.read(chatProvider).selectedContact;
    if (user == null || contact.isPlaceholder) return;

    _channel?.sendBroadcastMessage(
      event: 'typing',
      payload: {
        'sender_uid': user.uid,
        'receiver_uid': contact.uid,
        'is_typing': true,
      },
    );
  }

  void onUserStoppedTyping() {
    final user = _ref.read(currentUserProvider);
    final contact = _ref.read(chatProvider).selectedContact;
    if (user == null || contact.isPlaceholder) return;

    _channel?.sendBroadcastMessage(
      event: 'typing',
      payload: {
        'sender_uid': user.uid,
        'receiver_uid': contact.uid,
        'is_typing': false,
      },
    );
  }

  // ── Subscription (receiver side) ─────────────────────────────────────────────

  void _subscribeToTyping() {
    final user = _ref.read(currentUserProvider);
    if (user == null) return;

    _channel = Supabase.instance.client
        .channel('vibe_typing')
        .onBroadcast(
          event: 'typing',
          callback: (payload) {
            final myUid = _ref.read(currentUserProvider)?.uid;
            final contact = _ref.read(chatProvider).selectedContact;

            final receiverUid = payload['receiver_uid'] as String?;
            final senderUid = payload['sender_uid'] as String?;
            final isTyping = payload['is_typing'] as bool? ?? false;

            // Only show indicator if: this message is for me AND the sender is
            // the person I'm currently chatting with.
            if (receiverUid == myUid && senderUid == contact.uid) {
              _stopTimer?.cancel();
              state = isTyping;

              if (isTyping) {
                // Auto-hide after 4 seconds in case stop event is missed
                _stopTimer = Timer(const Duration(seconds: 4), () {
                  state = false;
                });
              }
            }
          },
        )
        .subscribe();
  }

  @override
  void dispose() {
    _stopTimer?.cancel();
    _channel?.unsubscribe();
    super.dispose();
  }
}
