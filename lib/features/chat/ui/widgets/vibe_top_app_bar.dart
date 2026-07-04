import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../shared/models/contact_model.dart';

/// Top app bar for the chat screen.
/// Mirrors Android [VibeTopAppBar] composable.
class VibeTopAppBar extends StatelessWidget implements PreferredSizeWidget {
  const VibeTopAppBar({
    super.key,
    required this.activeContact,
    required this.onClearHistory,
    required this.onUnfriend,
    required this.onBack,
  });

  final Contact activeContact;
  final VoidCallback onClearHistory;
  final VoidCallback onUnfriend;
  final VoidCallback onBack;

  @override
  Size get preferredSize => const Size.fromHeight(72);

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.cosmicVoid,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: SafeArea(
        bottom: false,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            // ── Left: Back + Title ───────────────────────────────────
            Row(
              children: [
                _CircleIconButton(
                  icon: Icons.arrow_back,
                  color: AppColors.neonLime,
                  onTap: onBack,
                ),
                const SizedBox(width: 10),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'VIBE',
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 22,
                        letterSpacing: 2,
                        color: Colors.white,
                        shadows: [Shadow(color: AppColors.electricPurple, blurRadius: 10)],
                      ),
                    ),
                    Text(
                      'talking with ${activeContact.name.split(' ').first} fr',
                      style: const TextStyle(
                        fontSize: 11,
                        fontStyle: FontStyle.italic,
                        color: Colors.grey,
                      ),
                    ),
                  ],
                ),
              ],
            ),

            // ── Right: Actions ────────────────────────────────────────
            Row(
              children: [
                _CircleIconButton(
                  icon: Icons.delete_sweep,
                  color: AppColors.cyberPink,
                  onTap: onClearHistory,
                ),
                if (!activeContact.isPlaceholder) ...[
                  const SizedBox(width: 8),
                  _CircleIconButton(
                    icon: Icons.person_remove,
                    color: Colors.red,
                    onTap: onUnfriend,
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _CircleIconButton extends StatelessWidget {
  const _CircleIconButton({
    required this.icon,
    required this.color,
    required this.onTap,
  });
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
      onTap: onTap,
      child: Container(
        width: 36,
        height: 36,
        decoration: const BoxDecoration(
          color: Color(0xFF1E293B),
          shape: BoxShape.circle,
        ),
        child: Icon(icon, color: color, size: 18),
      ),
      ),
    );
  }
}
