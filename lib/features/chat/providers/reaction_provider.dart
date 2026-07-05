import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/services/logger_service.dart';
import '../../../shared/models/reaction_model.dart';
import '../../auth/providers/auth_provider.dart';

/// Manages emoji reactions for messages in both direct and group chat.
/// State is a map of messageId → list of reactions on that message.
final reactionProvider =
    StateNotifierProvider<ReactionNotifier, Map<int, List<MessageReaction>>>(
        (ref) => ReactionNotifier(ref));

class ReactionNotifier extends StateNotifier<Map<int, List<MessageReaction>>> {
  ReactionNotifier(this._ref) : super({});

  final Ref _ref;

  /// Load reactions for a set of message IDs.
  Future<void> loadForMessages(List<int> messageIds) async {
    if (messageIds.isEmpty) return;
    try {
      final rows = await Supabase.instance.client
          .from(kTableMessageReactions)
          .select()
          .inFilter('message_id', messageIds);
      final map = <int, List<MessageReaction>>{};
      for (final row in rows) {
        final r = MessageReaction.fromSupabaseDto(row);
        map.putIfAbsent(r.messageId, () => []).add(r);
      }
      state = {...state, ...map};
    } catch (e) {
      LoggerService.e('ReactionNotifier', 'loadForMessages error', e);
    }
  }

  /// Toggle a reaction on a message. If user already reacted with the same
  /// emoji, remove it. Otherwise upsert.
  Future<void> toggleReaction(int messageId, String emoji) async {
    final user = _ref.read(currentUserProvider);
    if (user == null) return;

    final existing = state[messageId]
        ?.where((r) => r.userId == user.uid)
        .firstOrNull;

    if (existing != null && existing.emoji == emoji) {
      try {
        await Supabase.instance.client
            .from(kTableMessageReactions)
            .delete()
            .eq('message_id', messageId)
            .eq('user_id', user.uid);
      } catch (_) {}
    } else {
      try {
        await Supabase.instance.client
            .from(kTableMessageReactions)
            .upsert(
              {'message_id': messageId, 'user_id': user.uid, 'emoji': emoji},
              onConflict: 'message_id,user_id',
            );
      } catch (_) {}
    }
    await loadForMessages([messageId]);
  }

  /// Get the current user's reaction emoji for a message (null if none).
  String? myReaction(int messageId) {
    final user = _ref.read(currentUserProvider);
    if (user == null) return null;
    return state[messageId]
        ?.where((r) => r.userId == user.uid)
        .firstOrNull
        ?.emoji;
  }

  /// Get aggregated reactions for a message grouped by emoji.
  /// Returns list of (emoji, count, isMe).
  List<(String emoji, int count, bool isMe)> aggregated(int messageId) {
    final user = _ref.read(currentUserProvider);
    final list = state[messageId] ?? [];
    final grouped = <String, int>{};
    String? myEmoji;
    for (final r in list) {
      grouped[r.emoji] = (grouped[r.emoji] ?? 0) + 1;
      if (user != null && r.userId == user.uid) {
        myEmoji = r.emoji;
      }
    }
    final result = <(String, int, bool)>[];
    for (final entry in grouped.entries) {
      result.add((entry.key, entry.value, entry.key == myEmoji));
    }
    return result;
  }
}
