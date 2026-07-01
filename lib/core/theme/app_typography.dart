import 'package:flutter/material.dart';
import 'app_colors.dart';

/// Typography system for Vibe Space.
/// Uses system sans-serif with heavy weights for the GenZ brand aesthetic.
abstract final class AppTypography {
  // ── Display / Branding ────────────────────────────────────────────────────

  /// "VIBE SPACE" hero title
  static const brandHero = TextStyle(
    fontWeight: FontWeight.w900,
    fontSize: 36,
    letterSpacing: 3,
    color: AppColors.textPrimary,
    shadows: [
      Shadow(color: AppColors.electricPurple, blurRadius: 16),
    ],
  );

  /// Section header title
  static const brandTitle = TextStyle(
    fontWeight: FontWeight.w900,
    fontSize: 28,
    letterSpacing: 2,
    color: AppColors.textPrimary,
    shadows: [
      Shadow(color: AppColors.electricPurple, blurRadius: 12),
    ],
  );

  /// Screen-level heading (e.g. "VIBE" in chat bar)
  static const screenHeading = TextStyle(
    fontWeight: FontWeight.w900,
    fontSize: 24,
    letterSpacing: 2,
    color: AppColors.textPrimary,
    shadows: [
      Shadow(color: AppColors.electricPurple, blurRadius: 10),
    ],
  );

  // ── Body ──────────────────────────────────────────────────────────────────

  /// Primary body text
  static const bodyLarge = TextStyle(
    fontWeight: FontWeight.w400,
    fontSize: 14,
    color: AppColors.textPrimary,
    height: 1.5,
  );

  /// Standard body
  static const bodyMedium = TextStyle(
    fontWeight: FontWeight.w400,
    fontSize: 13,
    color: AppColors.textPrimary,
  );

  /// Small body text
  static const bodySmall = TextStyle(
    fontWeight: FontWeight.w400,
    fontSize: 11,
    color: AppColors.textSecondary,
  );

  // ── Label / Caption ───────────────────────────────────────────────────────

  /// All-caps label (e.g. "ONLINE", "SENT")
  static const labelCaps = TextStyle(
    fontWeight: FontWeight.w900,
    fontSize: 8,
    letterSpacing: 1,
    color: AppColors.textPrimary,
  );

  /// Contact name label
  static const contactName = TextStyle(
    fontWeight: FontWeight.w900,
    fontSize: 15,
    color: AppColors.textPrimary,
  );

  /// Username / tag label
  static const usernameTag = TextStyle(
    fontWeight: FontWeight.bold,
    fontSize: 11,
    color: AppColors.neonLime,
  );

  /// Italic subtitle
  static const subtitleItalic = TextStyle(
    fontWeight: FontWeight.w400,
    fontSize: 11,
    fontStyle: FontStyle.italic,
    color: AppColors.textMuted,
  );
}
