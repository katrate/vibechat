import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../shared/models/contact_model.dart';
import '../../../../shared/widgets/vibe_avatar.dart';

/// Shown when no messages exist yet with a contact.
/// Mirrors Android [OnboardingPlaceholder] composable.
class OnboardingPlaceholder extends StatelessWidget {
  const OnboardingPlaceholder({
    super.key,
    required this.contact,
  });

  final Contact contact;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Container(
          decoration: BoxDecoration(
            color: const Color(0xFF131524),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: AppColors.electricPurple.withValues(alpha: 0.6),
            ),
          ),
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Glowing avatar
              Container(
                width: 80,
                height: 80,
                decoration: BoxDecoration(
                  color: AppColors.avatarBg,
                  shape: BoxShape.circle,
                  border: Border.all(color: AppColors.electricPurple, width: 2),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.electricPurple.withValues(alpha: 0.4),
                      blurRadius: 16,
                      spreadRadius: 4,
                    ),
                  ],
                ),
                child: ClipOval(child: VibeAvatar(avatar: contact.avatar, size: 72, fontSize: 36)),
              ),
              const SizedBox(height: 16),
              Text(
                'Talking to ${contact.name.split(' ').first}',
                overflow: TextOverflow.ellipsis,
                maxLines: 1,
                style: const TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: 18,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                contact.welcomeMessage,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 13,
                  color: AppColors.textSecondary,
                  height: 1.5,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
