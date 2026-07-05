import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../providers/unread_provider.dart';
import '../../home/providers/group_unread_provider.dart';
import '../../../core/theme/app_colors.dart';

/// Persistent shell with bottom navigation bar.
/// Wraps the main screens (Home, Search, Settings) so the nav bar
/// with unread badges is always visible.
class AppShell extends ConsumerWidget {
  const AppShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Compute total unread count from both 1-on-1 and group providers
    final oneOnOneUnread = ref.watch(unreadCountsProvider);
    final groupUnread = ref.watch(groupUnreadCountsProvider);

    int totalUnread = 0;
    for (final count in oneOnOneUnread.values) {
      if (count > 0) totalUnread++;
    }
    for (final count in groupUnread.values) {
      if (count > 0) totalUnread++;
    }

    final showBadge = totalUnread > 0;
    final badgeLabel = totalUnread > 99 ? '99+' : '$totalUnread';

    return Scaffold(
      backgroundColor: AppColors.cosmicVoid,
      body: navigationShell,
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          border: Border(
            top: BorderSide(color: Color(0xFF1E293B), width: 1),
          ),
        ),
        child: BottomNavigationBar(
          backgroundColor: const Color(0xFF0F1118),
          type: BottomNavigationBarType.fixed,
          selectedItemColor: AppColors.neonLime,
          unselectedItemColor: Colors.grey,
          selectedFontSize: 11,
          unselectedFontSize: 11,
          currentIndex: navigationShell.currentIndex,
          onTap: (index) => navigationShell.goBranch(
            index,
            initialLocation: index == navigationShell.currentIndex,
          ),
          items: [
            BottomNavigationBarItem(
              icon: showBadge
                  ? Badge(
                      isLabelVisible: true,
                      label: Text(badgeLabel,
                          style: const TextStyle(
                              fontSize: 9, fontWeight: FontWeight.w900)),
                      smallSize: 20,
                      child:
                          const Icon(Icons.chat_bubble_outline, size: 22),
                    )
                  : const Icon(Icons.chat_bubble_outline, size: 22),
              activeIcon: showBadge
                  ? Badge(
                      isLabelVisible: true,
                      label: Text(badgeLabel,
                          style: const TextStyle(
                              fontSize: 9, fontWeight: FontWeight.w900)),
                      smallSize: 20,
                      child: const Icon(Icons.chat_bubble, size: 22),
                    )
                  : const Icon(Icons.chat_bubble, size: 22),
              label: 'Chats',
            ),
            const BottomNavigationBarItem(
              icon: Icon(Icons.search, size: 22),
              label: 'Search',
            ),
          ],
        ),
      ),
    );
  }
}
