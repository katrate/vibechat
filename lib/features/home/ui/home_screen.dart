import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../providers/home_provider.dart';
import '../providers/unread_provider.dart';
import '../../auth/providers/auth_provider.dart';
import '../../chat/providers/chat_provider.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/router/app_router.dart';
import '../../../core/services/realtime_sync_service.dart';
import '../../../core/services/presence_provider.dart';
import '../../../shared/models/contact_model.dart';
import '../../../shared/widgets/vibe_avatar.dart';
import '../../../shared/widgets/loading_indicator.dart';

/// Home screen — shows friends list and navigation to chat/search/settings.
/// Mirrors Android [VibeHomeScreen].
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(realtimeSyncProvider); // Initialize unified Realtime sync
    final currentUser = ref.watch(currentUserProvider);
    final contactsAsync = ref.watch(contactsProvider);
    final incomingAsync = ref.watch(incomingRequestsProvider);

    return Scaffold(
      backgroundColor: AppColors.cosmicVoid,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── Header ──────────────────────────────────────────────
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'VIBE SPACE',
                        style: TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 28,
                          letterSpacing: 2,
                          color: Colors.white,
                          shadows: [Shadow(color: AppColors.electricPurple, blurRadius: 12)],
                        ),
                      ),
                      if (currentUser != null)
                        Row(
                          children: [
                            const Text('logged as ', style: TextStyle(fontSize: 11, color: Colors.grey)),
                            Text(
                              currentUser.fullDisplayName,
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: AppColors.neonLime,
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                  Row(
                    children: [
                      // Friend Requests button with badge
                      incomingAsync.whenData((requests) {
                        final count = requests.length;
                        return GestureDetector(
                          onTap: () => context.push(AppRoutes.friendRequests),
                          child: Container(
                            width: 36,
                            height: 36,
                            decoration: const BoxDecoration(
                              color: Color(0xFF1E2235),
                              shape: BoxShape.circle,
                            ),
                            child: count > 0
                                ? Badge(
                                    label: Text(
                                      count.toString(),
                                      style: const TextStyle(fontSize: 9, fontWeight: FontWeight.bold),
                                    ),
                                    smallSize: 16,
                                    child: const Icon(Icons.person_add, color: AppColors.cyberPink, size: 18),
                                  )
                                : const Icon(Icons.person_add, color: Colors.grey, size: 18),
                          ),
                        );
                      }).value ?? const _CircleIconButton(
                        icon: Icons.person_add,
                        iconColor: Colors.grey,
                        onTap: null,
                      ),
                      const SizedBox(width: 8),
                      _CircleIconButton(
                        icon: Icons.settings,
                        iconColor: AppColors.iceCyan,
                        onTap: () => context.push(AppRoutes.profileSettings),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 6),

              // ── Subtitle + Logout ────────────────────────────────────
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  GestureDetector(
                    onTap: () => ref.read(authStateProvider.notifier).logout(),
                    child: Container(
                      decoration: BoxDecoration(
                        border: Border.all(color: AppColors.cyberPink.withValues(alpha: 0.5)),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      child: const Text(
                        'LOG OUT 💨',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w900,
                          color: AppColors.cyberPink,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // ── Search / Add Friend Banner ────────────────────────────
              GestureDetector(
                onTap: () => context.push(AppRoutes.search),
                child: Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFF1B1D30),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: AppColors.electricPurple.withValues(alpha: 0.6),
                    ),
                  ),
                  padding: const EdgeInsets.all(12),
                  child: const Row(
                    children: [
                      Icon(Icons.search, color: AppColors.neonLime, size: 22),
                      SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'FIND SOMEONE / ADD FRIEND ⚡',
                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.white),
                            ),
                            Text(
                              'Search by username or exact #code tag',
                              style: TextStyle(fontSize: 10, color: Colors.grey),
                            ),
                          ],
                        ),
                      ),
                      Icon(Icons.arrow_forward, color: Colors.grey, size: 16),
                    ],
                  ),
                ),
              ),



              const SizedBox(height: 14),


              // ── Friends Label ────────────────────────────────────────
              const Text(
                '✨ CHOOSE A FRIEND',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w900,
                  color: Colors.grey,
                  letterSpacing: 1,
                ),
              ),
              const SizedBox(height: 8),

              // ── Friends List ─────────────────────────────────────────
              Expanded(
                child: contactsAsync.when(
                  loading: () => const VibeLoadingIndicator(),
                  error: (e, _) => Center(
                    child: Text('Error: $e', style: const TextStyle(color: AppColors.cyberPink)),
                  ),
                  data: (contacts) {
                    final onlineUids = ref.watch(presenceProvider);
                    return ListView.separated(
                      itemCount: contacts.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (context, i) {
                        final contact = contacts[i];
                        final unread = ref.watch(unreadCountsProvider)[contact.name] ?? 0;
                        final isOnline = onlineUids.contains(contact.uid);
                        return _ContactCard(
                          contact: contact,
                          unreadCount: unread,
                          isOnline: isOnline,
                          onTap: () {
                            ref.read(chatProvider.notifier).selectContact(contact);
                            context.push(AppRoutes.chat);
                          },
                        );
                      },
                    );
                  },
                ),
              ),


            ],
          ),
        ),
      ),
    );
  }
}


// ── Contact Card ───────────────────────────────────────────────────────────

class _ContactCard extends StatelessWidget {
  const _ContactCard({required this.contact, required this.onTap, this.unreadCount = 0, this.isOnline = false});
  final Contact contact;
  final VoidCallback onTap;
  final int unreadCount;
  final bool isOnline;

  @override
  Widget build(BuildContext context) {
    if (contact.isPlaceholder) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            'No friends yet 🪐\nTap the search banner to find people!',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.grey[600], fontSize: 13, height: 1.5),
          ),
        ),
      );
    }

    final gradientColors = [AppColors.neonLime, AppColors.electricPurple];

    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: const Color(0xFF131524),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: gradientColors.first.withValues(alpha: 0.5),
          ),
        ),
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            // Avatar
            Stack(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: AppColors.avatarBg,
                    shape: BoxShape.circle,
                    border: Border.all(color: gradientColors.first.withValues(alpha: 0.4), width: 1.5),
                  ),
                  child: ClipOval(
                    child: VibeAvatar(avatar: contact.avatar, size: 46, fontSize: 24),
                  ),
                ),
                if (unreadCount > 0)
                  Positioned(
                    right: -2,
                    top: -2,
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: const BoxDecoration(
                        color: AppColors.cyberPink,
                        shape: BoxShape.circle,
                      ),
                      constraints: const BoxConstraints(minWidth: 20, minHeight: 20),
                      child: Text(
                        unreadCount > 9 ? '9+' : '$unreadCount',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.w900,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(width: 14),
            // Info
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        contact.name,
                        style: const TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 15,
                          color: Colors.white,
                        ),
                      ),
                      if (isOnline) ...[
                        const SizedBox(width: 6),
                        Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(
                            color: AppColors.neonLime,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          decoration: BoxDecoration(
                            color: AppColors.electricPurple,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                          child: const Text(
                            'ONLINE',
                            style: TextStyle(fontSize: 8, fontWeight: FontWeight.w900, color: Colors.white),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    contact.bio,
                    style: const TextStyle(fontSize: 11, color: Colors.grey),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            const Icon(Icons.play_arrow, color: AppColors.neonLime, size: 20),
          ],
        ),
      ),
    );
  }
}

// ── Circle Icon Button ─────────────────────────────────────────────────────

class _CircleIconButton extends StatelessWidget {
  const _CircleIconButton({required this.icon, required this.onTap, this.iconColor = Colors.white});
  final IconData icon;
  final VoidCallback? onTap;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 36,
        height: 36,
        decoration: const BoxDecoration(color: Color(0xFF1E2235), shape: BoxShape.circle),
        child: Icon(icon, color: iconColor, size: 18),
      ),
    );
  }
}
