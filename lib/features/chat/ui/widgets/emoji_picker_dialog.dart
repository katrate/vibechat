import 'package:flutter/material.dart';

/// A grid of common emojis for the "+" reaction picker.
class EmojiPickerDialog extends StatelessWidget {
  const EmojiPickerDialog({super.key, required this.onEmojiSelected});

  final void Function(String emoji) onEmojiSelected;

  static const List<String> _emojis = [
    '❤️', '🧡', '💛', '💚', '💙', '💜', '🖤', '🤍',
    '👍', '👎', '👏', '🙌', '🎉', '🔥', '💯', '✨',
    '😢', '😭', '🥺', '😤', '😡', '🤬', '😠', '💔',
    '😂', '🤣', '😍', '🥰', '😘', '😊', '🙏', '💪',
    '👀', '😱', '🤔', '🤨', '😎', '🥳', '🤩', '😈',
    '🫡', '🫠', '🥹', '🤝', '💀', '☠️', '👻', '⭐',
    '❓', '❗', '✅', '❌', '💤', '👋', '✌️', '🤙',
    '🐐', '🚀', '💣', '🔫', '🧠', '👑', '💎', '🌊',
  ];

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: const Color(0xFF131524),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      titlePadding: EdgeInsets.zero,
      contentPadding: const EdgeInsets.all(12),
      content: SizedBox(
        width: 320,
        child: Wrap(
          spacing: 4,
          runSpacing: 4,
          children: _emojis.map((emoji) {
            return Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () {
                  Navigator.of(context).pop();
                  onEmojiSelected(emoji);
                },
                child: Container(
                  width: 40,
                  height: 40,
                  alignment: Alignment.center,
                  child: Text(emoji, style: const TextStyle(fontSize: 24)),
                ),
              ),
            );
          }).toList(),
        ),
      ),
    );
  }
}
