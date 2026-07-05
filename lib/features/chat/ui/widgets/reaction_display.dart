import 'package:flutter/material.dart';

/// Shows aggregated emoji reactions below a message bubble.
/// Displays emoji chips with count. Highlights the current user's reaction.
class ReactionDisplay extends StatelessWidget {
  const ReactionDisplay({
    super.key,
    required this.reactions,
    required this.onReactionTap,
  });

  /// List of (emoji, count, isMe)
  final List<(String emoji, int count, bool isMe)> reactions;
  final void Function(String emoji)? onReactionTap;

  @override
  Widget build(BuildContext context) {
    if (reactions.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Wrap(
        spacing: 2,
        runSpacing: 2,
        children: reactions.map((r) {
          final (emoji, count, isMe) = r;
          return Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => onReactionTap?.call(emoji),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: isMe
                      ? const Color(0xFF8A2BE2).withValues(alpha: 0.2)
                      : Colors.white.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(12),
                  border: isMe
                      ? Border.all(
                          color: const Color(0xFF8A2BE2)
                              .withValues(alpha: 0.4))
                      : null,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(emoji, style: const TextStyle(fontSize: 14)),
                    if (count > 1)
                      Padding(
                        padding: const EdgeInsets.only(left: 2),
                        child: Text(
                          '$count',
                          style: TextStyle(
                            fontSize: 11,
                            color: isMe
                                ? const Color(0xFF8A2BE2)
                                : Colors.white70,
                            fontWeight:
                                isMe ? FontWeight.bold : FontWeight.normal,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}
