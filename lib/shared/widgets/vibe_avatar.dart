import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:universal_io/io.dart';

/// Renders a user avatar — emoji, network image, data URI, or local file.
///
/// Priority:
/// 1. data:image/… → Image.memory (base64)
/// 2. https?:// → CachedNetworkImage
/// 3. Local paths (/, content://, custom_pfp) → Image.file
/// 4. Everything else → rendered as text (emoji)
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

  bool get _isDataUri => avatar.toLowerCase().startsWith('data:image/');
  bool get _isNetwork {
    final a = avatar.toLowerCase();
    return a.startsWith('https://') || a.startsWith('http://');
  }
  bool get _isLocalFile {
    final a = avatar.toLowerCase();
    return a.startsWith('/') ||
        a.startsWith('content://') ||
        a.contains('custom_pfp');
  }

  @override
  Widget build(BuildContext context) {
    if (_isDataUri) {
      final data = avatar.split(',').last;
      try {
        final bytes = base64Decode(data);
        return ClipOval(
          child: SizedBox.square(
            dimension: size,
            child: Image.memory(
              bytes,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => _emojiBox('👾'),
            ),
          ),
        );
      } catch (_) {
        return _emojiBox('👾');
      }
    }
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
