import 'dart:io';
import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';

/// Renders a user avatar — emoji, local file, or network image.
///
/// - Network URLs (https://) → CachedNetworkImage
/// - Local paths (/, content://, custom_pfp) → Image.file
/// - Everything else → rendered as text (emoji)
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

  bool get _isNetwork => avatar.startsWith('https://') || avatar.startsWith('http://');
  bool get _isLocalFile =>
      avatar.startsWith('/') ||
      avatar.startsWith('content://') ||
      avatar.contains('custom_pfp');

  @override
  Widget build(BuildContext context) {
    if (_isNetwork) {
      return ClipOval(
        child: SizedBox.square(
          dimension: size,
          child: CachedNetworkImage(
            imageUrl: avatar,
            fit: BoxFit.cover,
            placeholder: (_, __) => _emojiBox('👾'),
            errorWidget: (_, __, ___) => _emojiBox('👾'),
          ),
        ),
      );
    }
    if (_isLocalFile) {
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
