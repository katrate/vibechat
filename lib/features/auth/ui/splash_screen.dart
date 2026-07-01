import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';

class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: AppColors.cosmicVoid,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              'VIBE',
              style: TextStyle(
                fontWeight: FontWeight.w900,
                fontSize: 48,
                letterSpacing: 4,
                color: Colors.white,
                shadows: [Shadow(color: AppColors.electricPurple, blurRadius: 20)],
              ),
            ),
            SizedBox(height: 24),
            CircularProgressIndicator(
              color: AppColors.neonLime,
            ),
            SizedBox(height: 16),
            Text(
              'Logging you in...',
              style: TextStyle(
                color: AppColors.textSecondary,
                fontSize: 16,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
