import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';

/// Centered loading indicator with CyberPink color.
class VibeLoadingIndicator extends StatelessWidget {
  const VibeLoadingIndicator({super.key, this.size = 28});
  final double size;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SizedBox.square(
        dimension: size,
        child: const CircularProgressIndicator(
          color: AppColors.cyberPink,
          strokeWidth: 2.5,
        ),
      ),
    );
  }
}

/// Full-screen loading overlay.
class VibeLoadingOverlay extends StatelessWidget {
  const VibeLoadingOverlay({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.cosmicVoid.withValues(alpha: 0.85),
      child: const VibeLoadingIndicator(),
    );
  }
}
