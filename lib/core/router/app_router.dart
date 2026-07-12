import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../features/auth/providers/auth_provider.dart';
import '../../features/auth/ui/splash_screen.dart';
import '../../features/auth/ui/onboarding_screen.dart';
import '../../features/home/ui/home_screen.dart';
import '../../features/home/ui/app_shell.dart';
import '../../features/chat/ui/chat_screen.dart';
import '../../features/search/ui/search_screen.dart';
import '../../features/search/ui/friend_requests_screen.dart';
import '../../features/settings/ui/profile_settings_screen.dart';
import '../../features/chat/ui/widgets/group/create_group_screen.dart';
import '../../features/chat/ui/widgets/group/group_chat_screen.dart';
import '../../features/status/ui/status_create_screen.dart';
import '../../features/status/ui/status_viewer_screen.dart';
import '../../features/status/ui/my_status_screen.dart';
import '../../shared/models/status_model.dart';

/// Route names for type-safe navigation.
abstract final class AppRoutes {
  static const splash = '/';
  static const onboarding = '/onboarding';
  static const home = '/home';
  static const chat = '/chat';
  static const search = '/search';
  static const friendRequests = '/friend-requests';
  static const profileSettings = '/settings/profile';
  static const createGroup = '/create-group';
  static const groupChat = '/group-chat';
  static const statusCreate = '/status-create';
  static const statusViewer = '/status-viewer';
  static const myStatus = '/my-status';
}

/// Provides the [GoRouter] instance to the widget tree.
final routerProvider = Provider<GoRouter>((ref) {
  final authState = ref.watch(authStateProvider);

  return GoRouter(
    initialLocation: AppRoutes.splash,
    redirect: (context, state) {
      final isLoading = authState.isLoading;
      final isLoggedIn = authState.value != null;
      final isSplash = state.matchedLocation == AppRoutes.splash;
      final isOnboarding = state.matchedLocation == AppRoutes.onboarding;

      if (isLoading) {
        return isSplash ? null : AppRoutes.splash;
      }

      if (!isLoggedIn && !isOnboarding) return AppRoutes.onboarding;
      if (isLoggedIn && (isOnboarding || isSplash)) return AppRoutes.home;
      return null;
    },
    routes: [
      GoRoute(
        path: AppRoutes.splash,
        name: 'splash',
        builder: (context, state) => const SplashScreen(),
      ),
      GoRoute(
        path: AppRoutes.onboarding,
        name: 'onboarding',
        builder: (context, state) => const OnboardingScreen(),
      ),

      // ── Persistent Shell (Bottom Nav) for main screens ──────────────
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) =>
            AppShell(navigationShell: navigationShell),
        branches: [
          // Tab 0 — Chats (Home)
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.home,
                name: 'home',
                builder: (context, state) => const HomeScreen(),
              ),
            ],
          ),
          // Tab 1 — Search
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.search,
                name: 'search',
                builder: (context, state) => const SearchScreen(),
              ),
            ],
          ),
        ],
      ),

      // ── Full-screen routes (no bottom nav) ──────────────────────────
      GoRoute(
        path: AppRoutes.profileSettings,
        name: 'profileSettings',
        builder: (context, state) => const ProfileSettingsScreen(),
      ),
      GoRoute(
        path: AppRoutes.chat,
        name: 'chat',
        builder: (context, state) => const ChatScreen(),
      ),
      GoRoute(
        path: AppRoutes.friendRequests,
        name: 'friendRequests',
        builder: (context, state) => const FriendRequestsScreen(),
      ),
      GoRoute(
        path: AppRoutes.createGroup,
        name: 'createGroup',
        builder: (context, state) => const CreateGroupScreen(),
      ),
      GoRoute(
        path: AppRoutes.groupChat,
        name: 'groupChat',
        builder: (context, state) => const GroupChatScreen(),
      ),
      GoRoute(
        path: AppRoutes.statusCreate,
        name: 'statusCreate',
        builder: (context, state) {
          final extra = state.extra as Map<String, dynamic>?;
          return StatusCreateScreen(repostData: extra);
        },
      ),
      GoRoute(
        path: AppRoutes.statusViewer,
        name: 'statusViewer',
        builder: (context, state) {
          final extra = state.extra as Map<String, dynamic>;
          return StatusViewerScreen(
            statuses: extra['statuses'] as List<StatusModel>,
            initialIndex: extra['initialIndex'] as int,
          );
        },
      ),
      GoRoute(
        path: AppRoutes.myStatus,
        name: 'myStatus',
        builder: (context, state) => const MyStatusScreen(),
      ),
    ],
    errorBuilder: (context, state) => Scaffold(
      backgroundColor: const Color(0xFF0A0B10),
      body: Center(
        child: Text(
          'Page not found: ${state.error}',
          style: const TextStyle(color: Colors.white),
        ),
      ),
    ),
  );
});
