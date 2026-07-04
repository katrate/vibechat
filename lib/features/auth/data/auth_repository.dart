import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../../../core/services/logger_service.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/security/nonce_service.dart';
import '../../../core/security/password_validator.dart';
import '../../../core/security/input_sanitizer.dart';
import '../../../shared/models/user_model.dart';

class AuthRepository {
  AuthRepository();

  final _supabase = Supabase.instance.client;
  final _storage = const FlutterSecureStorage(aOptions: AndroidOptions(encryptedSharedPreferences: true));

  Future<VibeUser> signUp({
    required String email,
    required String username,
    required String password,
  }) async {
    final emailError = InputSanitizer.validateEmail(email);
    if (emailError != null) throw Exception(emailError);

    final usernameError = InputSanitizer.validateUsername(username);
    if (usernameError != null) throw Exception(usernameError);

    final passwordError = PasswordValidator.validate(password);
    if (passwordError != null) throw Exception(passwordError);

    final nonce = NonceService.generateNonce();
    final timestamp = NonceService.timestamp();

    try {
      final response = await _supabase.functions.invoke(
        'auth-signup',
        method: HttpMethod.post,
        body: {
          'email': email.trim().toLowerCase(),
          'password': password,
          'username': InputSanitizer.sanitizeUsername(username.trim()),
          'nonce': nonce,
          'timestamp': timestamp,
        },
      );

      final data = response.data as Map<String, dynamic>;
      final userData = data['user'] as Map<String, dynamic>;
      final sessionData = data['session'] as Map<String, dynamic>?;

      final user = VibeUser(
        uid: userData['uid'] as String,
        username: userData['username'] as String? ?? username,
        tag: userData['tag'] as String? ?? '0000',
        email: email,
        avatar: userData['avatar'] as String? ?? '👾',
        bio: userData['bio'] as String? ?? kDefaultBio,
      );

      await _storage.write(key: 'last_logged_in_email', value: email.trim().toLowerCase());

      if (sessionData != null) {
        await _supabase.auth.setSession(
          sessionData['refresh_token'] as String,
          accessToken: sessionData['access_token'] as String,
        );
      }

      LoggerService.i('AuthRepository', 'User signed up via Edge Function: ${user.fullDisplayName}');
      return user;
    } on FunctionException catch (e) {
      throw Exception(e.details?.toString() ?? e.reasonPhrase ?? 'Sign up failed');
    }
  }

  Future<VibeUser?> signIn({
    required String email,
    required String password,
  }) async {
    final emailError = InputSanitizer.validateEmail(email);
    if (emailError != null) throw Exception(emailError);

    if (password.isEmpty) throw Exception('Password cannot be empty');
    if (password.length > 1024) throw Exception('Password too long');

    final nonce = NonceService.generateNonce();
    final timestamp = NonceService.timestamp();

    try {
      final response = await _supabase.functions.invoke(
        'auth-signin',
        method: HttpMethod.post,
        body: {
          'email': email.trim().toLowerCase(),
          'password': password,
          'nonce': nonce,
          'timestamp': timestamp,
        },
      );

      final data = response.data as Map<String, dynamic>;
      final userData = data['user'] as Map<String, dynamic>;
      final sessionData = data['session'] as Map<String, dynamic>?;

      if (sessionData != null) {
        await _supabase.auth.setSession(
          sessionData['refresh_token'] as String,
          accessToken: sessionData['access_token'] as String,
        );
      }

      await _storage.write(key: 'last_logged_in_email', value: email.trim().toLowerCase());

      final user = VibeUser(
        uid: userData['uid'] as String,
        username: userData['username'] as String? ?? email.split('@').first,
        tag: userData['tag'] as String? ?? '0000',
        email: email.trim().toLowerCase(),
        avatar: userData['avatar'] as String? ?? kDefaultAvatar,
        bio: userData['bio'] as String? ?? 'Active Vibing! ⚡ fr fr.',
      );

      LoggerService.i('AuthRepository', 'Sign-in via Edge Function success');
      return user;
    } on FunctionException catch (e) {
      throw Exception(e.details?.toString() ?? e.reasonPhrase ?? 'Sign in failed');
    }
  }

  Future<void> updatePassword({
    required String uid,
    required String newPassword,
  }) async {
    final passwordError = PasswordValidator.validate(newPassword);
    if (passwordError != null) throw Exception(passwordError);

    final nonce = NonceService.generateNonce();
    final timestamp = NonceService.timestamp();

    final session = _supabase.auth.currentSession;
    if (session == null) throw Exception('Not authenticated');

    try {
      await _supabase.functions.invoke(
        'auth-update-password',
        method: HttpMethod.post,
        body: {
          'uid': uid,
          'newPassword': newPassword,
          'nonce': nonce,
          'timestamp': timestamp,
        },
        headers: {'Authorization': 'Bearer ${session.accessToken}'},
      );

      LoggerService.i('AuthRepository', 'Password updated via Edge Function');
    } on FunctionException catch (e) {
      throw Exception(e.details?.toString() ?? e.reasonPhrase ?? 'Password update failed');
    }
  }

  Future<void> seedSearchableUsers() async {
    try {
      final existing = await _supabase.from(kTableUsers).select().limit(1);
      if (existing.isNotEmpty) return;

      final seedUsers = [
        const VibeUser(uid: 'u1', username: 'SlayQueen', tag: '8080', email: 'slayqueen@vibe.me', avatar: '👑', bio: 'Drama channel host. Always unprovoked. 💅'),
        const VibeUser(uid: 'u2', username: 'FlexGamer', tag: '1111', email: 'flexgamer@vibe.me', avatar: '🎮', bio: 'Rank 1 global. Speakers on max volume. sheesh!'),
        const VibeUser(uid: 'u3', username: 'CozyLoFi', tag: '8888', email: 'cozylofi@vibe.me', avatar: '🎧', bio: 'Curating ambient soundwaves. Let\'s study.'),
        const VibeUser(uid: 'u4', username: 'AstroGlow', tag: '7777', email: 'astroglow@vibe.me', avatar: '🪐', bio: 'Galactic frequency enthusiast. Crystalline aura.'),
        const VibeUser(uid: 'u5', username: 'TeaSpiller', tag: '5555', email: 'teaspiller@vibe.me', avatar: '👀', bio: 'Got receipts on everyone. Living rent-free.'),
      ];

      for (final user in seedUsers) {
        await _supabase.from(kTableUsers).upsert(user.toSupabaseDto());
      }
      LoggerService.i('AuthRepository', 'Seeded ${seedUsers.length} discoverable users');
    } catch (_) {}
  }
}
