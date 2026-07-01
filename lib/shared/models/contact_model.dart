import 'package:flutter/material.dart';
import '../models/user_model.dart';
import '../../core/constants/app_constants.dart';

/// A contact the current user can chat with.
///
/// Maps to the Android [Contact] data class.
class Contact {
  const Contact({
    required this.uid,
    required this.name,
    required this.avatar,
    required this.bio,
    required this.colorHex,
    required this.welcomeMessage,
  });

  /// The unique Supabase uid for this contact
  final String uid;

  /// Display name — "Username#Tag" for real users, special names for AI/placeholder.
  final String name;

  /// Emoji or file path for avatar.
  final String avatar;

  final String bio;

  /// Brand color for this contact's card.
  final int colorHex;

  /// Greeting shown when no messages exist yet.
  final String welcomeMessage;

  Color get color => Color(colorHex);

  bool get isPlaceholder => name == kPlaceholderContactName;

  /// Creates a Contact from a VibeUser.
  static Contact fromUser(VibeUser user) {
    final colorHex = switch (user.username) {
      'SlayQueen' => 0xFFFF007F,
      'FlexGamer' => 0xFF39FF14,
      'CozyLoFi' => 0xFF8A2BE2,
      'AstroGlow' => 0xFF00F0FF,
      _ => 0xFFF59E0B,
    };

    return Contact(
      uid: user.uid,
      name: user.fullDisplayName,
      avatar: user.avatar,
      bio: user.bio,
      colorHex: colorHex,
      welcomeMessage:
          "Hey! Let's chat right now. Send me some voice notes or stickers! ⚡📻",
    );
  }

  /// Placeholder contact when user has no friends.
  static const placeholder = Contact(
    uid: '',
    name: kPlaceholderContactName,
    avatar: '👾',
    bio: 'Tap the search icon in the top-right to find people in the metaverse! 💫',
    colorHex: 0xFF8A2BE2,
    welcomeMessage: 'Search for a username or tag to send a vibe request! 💅',
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Contact && runtimeType == other.runtimeType && name == other.name;

  @override
  int get hashCode => name.hashCode;
}
