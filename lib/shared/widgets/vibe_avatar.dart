import 'dart:io';
import 'package:flutter/material.dart';

/// Renders a user avatar — either an emoji or a local file image.
///
/// Mirrors Android [VibeAvatar] composable:
/// - If [avatar] starts with "/" or "content://", shows an image
/// - Otherwise renders the string as text (emoji)
class VibeAvatar extends StatelessWidget {
  const VibeAvatar({
    super.key,
    required this.avatar,
    this.size = 46,
    this.fontSize = 24,
  });

  final String avatar;
  final double size;
  final double fontSize;

  bool get _isImage =>
      avatar.startsWith('/') ||
      avatar.startsWith('content://') ||
      avatar.contains('custom_pfp');

  @override
  Widget build(BuildContext context) {
    if (_isImage) {
      return ClipOval(
        child: SizedBox.square(
          dimension: size,
          child: Image.file(
            File(avatar),
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => _emojiBox('👾'),
          ),
        ),
      );
    }
    return _emojiBox(avatar);
  }

  Widget _emojiBox(String emoji) {
    return SizedBox.square(
      dimension: size,
      child: Center(
        child: Text(
          emoji,
          style: TextStyle(fontSize: fontSize),
          textAlign: TextAlign.center,
        ),
      ),
    );
  }
}
