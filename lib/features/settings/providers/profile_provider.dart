import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../auth/providers/auth_provider.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/security/password_validator.dart';
import '../../../core/security/input_sanitizer.dart';
import '../../../core/services/logger_service.dart';

/// State for profile settings screen.
class ProfileState {
  const ProfileState({
    this.isLoading = false,
    this.error,
    this.successMessage,
  });

  final bool isLoading;
  final String? error;
  final String? successMessage;

  ProfileState copyWith({
    bool? isLoading,
    String? error,
    String? successMessage,
    bool clearMessages = false,
  }) {
    return ProfileState(
      isLoading: isLoading ?? this.isLoading,
      error: clearMessages ? null : (error ?? this.error),
      successMessage: clearMessages ? null : (successMessage ?? this.successMessage),
    );
  }
}

/// Notifier for profile settings — update username, bio, avatar, password.
class ProfileNotifier extends StateNotifier<ProfileState> {
  ProfileNotifier(this._ref) : super(const ProfileState());

  final Ref _ref;

  Future<void> updateProfile({
    required String newUsername,
    required String newBio,
    required String newAvatar,
    String? newPassword,
  }) async {
    final usernameError = InputSanitizer.validateUsername(newUsername.trim());
    if (usernameError != null) {
      state = state.copyWith(error: usernameError);
      return;
    }

    state = state.copyWith(isLoading: true, clearMessages: true);

    try {
      final currentUser = _ref.read(currentUserProvider);
      if (currentUser == null) {
        state = state.copyWith(isLoading: false, error: 'Not logged in!');
        return;
      }

      if (newPassword != null && newPassword.isNotEmpty) {
        final pwError = PasswordValidator.validate(newPassword);
        if (pwError != null) {
          state = state.copyWith(isLoading: false, error: pwError);
          return;
        }
        final repo = _ref.read(authRepositoryProvider);
        await repo.updatePassword(uid: currentUser.uid, newPassword: newPassword);
      }

      final sanitizedUsername = InputSanitizer.sanitizeUsername(newUsername.trim());
      final updatedUser = currentUser.copyWith(
        username: sanitizedUsername,
        bio: newBio.trim(),
        avatar: newAvatar,
      );

      await Supabase.instance.client
          .from(kTableUsers)
          .update({
            'username': updatedUser.username,
            'bio': updatedUser.bio,
            'avatar': updatedUser.avatar,
          })
          .eq('uid', currentUser.uid);

      _ref.read(authStateProvider.notifier).updateUser(updatedUser);

      state = state.copyWith(
        isLoading: false,
        successMessage: newPassword != null && newPassword.isNotEmpty
            ? 'Profile & password updated! 💅🔥'
            : 'Profile updated successfully! 💅🔥',
      );

      LoggerService.i('ProfileNotifier', 'Profile updated: ${updatedUser.fullDisplayName}');
    } catch (e) {
      LoggerService.e('ProfileNotifier', 'Update failed', e);
      state = state.copyWith(isLoading: false, error: 'Update failed: $e');
    }
  }
}

final profileProvider = StateNotifierProvider<ProfileNotifier, ProfileState>(
  (ref) => ProfileNotifier(ref),
);
