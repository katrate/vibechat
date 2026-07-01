import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/services/message_cache_service.dart';
import '../../../shared/models/user_model.dart';
import '../data/auth_repository.dart';
import '../../home/providers/home_provider.dart';

/// Provides the [AuthRepository] singleton.
final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return AuthRepository();
});

/// State notifier for authentication.
///
/// Holds the currently logged-in [VibeUser], or null if not authenticated.
class AuthNotifier extends AsyncNotifier<VibeUser?> {
  @override
  Future<VibeUser?> build() async {
    // Seed discoverable users on startup
    await ref.read(authRepositoryProvider).seedSearchableUsers();
    
    // Restore persisted session
    try {
      const storage = FlutterSecureStorage(aOptions: AndroidOptions(encryptedSharedPreferences: true));
      
      final session = Supabase.instance.client.auth.currentSession;
      if (session != null) {
        final lastEmail = await storage.read(key: 'last_logged_in_email');
        if (lastEmail != null) {
          final result = await Supabase.instance.client
              .from(kTableUsers)
              .select()
              .eq('email', lastEmail)
              .limit(1);
          if (result.isNotEmpty) {
            return VibeUser.fromSupabaseDto(result.first);
          }
        }
      }
    } catch (e) {
      // Ignore storage errors, fallback to null
    }
    
    return null; // Start as unauthenticated
  }

  Future<void> signUp({
    required String email,
    required String username,
    required String password,
  }) async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final repo = ref.read(authRepositoryProvider);
      final user = await repo.signUp(
        email: email,
        username: username,
        password: password,
      );
      return user;
    });
  }

  Future<void> signIn({
    required String email,
    required String password,
  }) async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final repo = ref.read(authRepositoryProvider);
      final user = await repo.signIn(email: email, password: password);
      return user;
    });
  }

  Future<void> logout() async {
    const storage = FlutterSecureStorage(aOptions: AndroidOptions(encryptedSharedPreferences: true));
    await storage.delete(key: 'last_logged_in_email');
    await MessageCacheService.clearAll();       // ← wipe persistent cache
    MessageCacheService.clearSessionCache();   // ← wipe in-memory session cache
    await Supabase.instance.client.auth.signOut();
    state = const AsyncData(null);

    ref.invalidate(contactsProvider);
    ref.invalidate(incomingRequestsProvider);
  }

  void updateUser(VibeUser user) {
    state = AsyncData(user);
  }
}

/// Provides the current user state (AsyncValue<VibeUser?>).
final authStateProvider = AsyncNotifierProvider<AuthNotifier, VibeUser?>(
  AuthNotifier.new,
);

/// Convenient synchronous accessor for the current user.
final currentUserProvider = Provider<VibeUser?>((ref) {
  return ref.watch(authStateProvider).value;
});
