import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../features/auth/providers/auth_provider.dart';
import '../../features/auth/ui/splash_screen.dart';
import '../../features/auth/ui/onboarding_screen.dart';
import '../../features/home/ui/home_screen.dart';
import '../../features/chat/ui/chat_screen.dart';
import '../../features/search/ui/search_screen.dart';
import '../../features/search/ui/friend_requests_screen.dart';
import '../../features/settings/ui/profile_settings_screen.dart';

/// Route names for type-safe navigation.
abstract final class AppRoutes {
  static const splash = '/';
  static const onboarding = '/onboarding';
  static const home = '/home';
  static const chat = '/chat';
  static const search = '/search';
  static const friendRequests = '/friend-requests';
  static const profileSettings = '/settings/profile';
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
      GoRoute(
        path: AppRoutes.home,
        name: 'home',
        builder: (context, state) => const HomeScreen(),
      ),
      GoRoute(
        path: AppRoutes.chat,
        name: 'chat',
        builder: (context, state) => const ChatScreen(),
      ),
      GoRoute(
        path: AppRoutes.search,
        name: 'search',
        builder: (context, state) => const SearchScreen(),
      ),
      GoRoute(
        path: AppRoutes.friendRequests,
        name: 'friendRequests',
        builder: (context, state) => const FriendRequestsScreen(),
      ),
      GoRoute(
        path: AppRoutes.profileSettings,
        name: 'profileSettings',
        builder: (context, state) => const ProfileSettingsScreen(),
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
