import 'package:flutter/material.dart';

/// Vibe Space color palette — migrated from the Android Color.kt theme.
/// All colors are defined as static constants on [AppColors].
abstract final class AppColors {
  // ── Primary Neon Palette ──────────────────────────────────────────────────
  /// Cyber Lime Green – used for "me" side, mic button, online dots
  static const neonLime = Color(0xFF39FF14);

  /// Neon Electric Purple – brand accent, AI contacts, selected states
  static const electricPurple = Color(0xFF8A2BE2);

  /// Hot Cyber Pink – burn-once, ephemeral, fire indicators
  static const cyberPink = Color(0xFFFF007F);

  /// Electric Ice Cyan – settings icon, secondary accent
  static const iceCyan = Color(0xFF00F0FF);

  // ── Backgrounds ───────────────────────────────────────────────────────────
  /// Deep Cosmic Black Void – primary app background
  static const cosmicVoid = Color(0xFF0A0B10);

  /// Deep Slate Surface – secondary surface
  static const slateSurface = Color(0xFF181D26);

  /// Tonal dark card background
  static const cardDark = Color(0xFF222B36);

  // ── Chat Bubble Backgrounds ───────────────────────────────────────────────
  /// Subdued neon green bubble – outgoing messages
  static const bubbleMe = Color(0xFF111E16);

  /// Subdued neon purple bubble – incoming messages
  static const bubbleThem = Color(0xFF181524);

  // ── UI Surface Colors ─────────────────────────────────────────────────────
  /// Card / input field dark surface
  static const surface1 = Color(0xFF131524);

  /// Slightly lighter surface
  static const surface2 = Color(0xFF1B1D30);

  /// Input / badge background
  static const surface3 = Color(0xFF1E293B);

  /// Dark nav/control background
  static const surface4 = Color(0xFF0F111E);

  /// Avatar background
  static const avatarBg = Color(0xFF1E2235);

  // ── Waveform ──────────────────────────────────────────────────────────────
  /// Inactive waveform bar color
  static const waveformInactive = Color(0xFF4A5568);

  // ── Text & Misc ───────────────────────────────────────────────────────────
  static const textPrimary = Colors.white;
  static const textSecondary = Color(0xFFCBD5E1);
  static const textMuted = Colors.grey;
  static const textPlaceholder = Colors.grey;
}
