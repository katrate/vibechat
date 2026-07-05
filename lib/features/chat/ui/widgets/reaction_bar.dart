import 'package:flutter/material.dart';

const List<String> kQuickEmojis = ['❤️', '👍', '😢', '😡', '😂'];

/// A horizontal row of quick-reaction emoji buttons + a plus button that opens
/// a full emoji picker.
class ReactionBar extends StatelessWidget {
  const ReactionBar({
    super.key,
    required this.messageId,
    this.myReaction,
    this.onReaction,
    this.onEmojiPicker,
  });

  final int messageId;
  final String? myReaction;
  final void Function(int messageId, String emoji)? onReaction;
  final VoidCallback? onEmojiPicker;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 48,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ...kQuickEmojis.map((emoji) => _EmojiButton(
                emoji: emoji,
                isActive: myReaction == emoji,
                onTap: () => onReaction?.call(messageId, emoji),
              )),
          const SizedBox(width: 4),
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: Colors.white10,
              borderRadius: BorderRadius.circular(20),
            ),
            child: IconButton(
              padding: EdgeInsets.zero,
              icon: const Icon(Icons.add, color: Colors.white70, size: 18),
              onPressed: onEmojiPicker,
            ),
          ),
        ],
      ),
    );
  }
}

class _EmojiButton extends StatelessWidget {
  const _EmojiButton({
    required this.emoji,
    required this.isActive,
    required this.onTap,
  });

  final String emoji;
  final bool isActive;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 2),
      decoration: BoxDecoration(
        color: isActive
            ? const Color(0xFF8A2BE2).withValues(alpha: 0.25)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(20),
        border: isActive
            ? Border.all(
                color: const Color(0xFF8A2BE2).withValues(alpha: 0.5))
            : null,
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(6),
            child: Text(emoji, style: const TextStyle(fontSize: 22)),
          ),
        ),
      ),
    );
  }
}
