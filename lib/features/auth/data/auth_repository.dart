import 'dart:math';
import 'package:uuid/uuid.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/services/logger_service.dart';
import '../../../core/constants/app_constants.dart';
import '../../../shared/models/user_model.dart';

/// Repository for all authentication operations.
class AuthRepository {
  AuthRepository();

  final _supabase = Supabase.instance.client;
  final _uuid = const Uuid();

  static String _generateTag() {
    const chars = '0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ';
    final rng = Random();
    return List.generate(4, (_) => chars[rng.nextInt(chars.length)]).join();
  }

  static String _pickDefaultAvatar() {
    const options = ['👾', '🦋', '🍄', '🐉', '🪐', '🔥', '🎧', '🦄'];
    return options[Random().nextInt(options.length)];
  }

  /// Signs up
  Future<VibeUser> signUp({
    required String email,
    required String username,
    required String password,
  }) async {
    final tag = _generateTag();
    final uid = _uuid.v4();
    final avatar = _pickDefaultAvatar();

    var localUser = VibeUser(
      uid: uid,
      username: username,
      tag: tag,
      email: email,
      avatar: avatar,
      bio: kDefaultBio,
    );

    final response = await _supabase.auth.signUp(
      email: email,
      password: password,
      data: {
        'username': username,
        'tag': tag,
        'avatar': avatar,
        'bio': kDefaultBio,
      },
    );

    if (response.user != null) {
      final userMap = response.user!;
      final meta = userMap.userMetadata;
      localUser = VibeUser(
        uid: userMap.id,
        username: meta?['username'] as String? ?? username,
        tag: meta?['tag'] as String? ?? tag,
        email: email,
        avatar: meta?['avatar'] as String? ?? avatar,
        bio: meta?['bio'] as String? ?? kDefaultBio,
      );

      // Upsert profile to vibe_users table
      await _supabase.from(kTableUsers).upsert(localUser.toSupabaseDto());
    }
    
    const storage = FlutterSecureStorage(aOptions: AndroidOptions(encryptedSharedPreferences: true));
    await storage.write(key: 'last_logged_in_email', value: email);
    
    LoggerService.i('AuthRepository', 'User signed up in Supabase: ${localUser.fullDisplayName}');
    return localUser;
  }

  /// Signs in
  Future<VibeUser?> signIn({
    required String email,
    required String password,
  }) async {
    final response = await _supabase.auth.signInWithPassword(email: email, password: password);
    if (response.user != null) {
      final userMap = response.user!;
      final meta = userMap.userMetadata;
      final user = VibeUser(
        uid: userMap.id,
        username: meta?['username'] as String? ?? email.split('@').first,
        tag: meta?['tag'] as String? ?? _generateTag(),
        email: email,
        avatar: meta?['avatar'] as String? ?? kDefaultAvatar,
        bio: meta?['bio'] as String? ?? 'Active Vibing! ⚡ fr fr.',
      );
      
      // Sync profile to Supabase
      await _supabase.from(kTableUsers).upsert(user.toSupabaseDto());
      
      const storage = FlutterSecureStorage(aOptions: AndroidOptions(encryptedSharedPreferences: true));
      await storage.write(key: 'last_logged_in_email', value: email);
      
      LoggerService.i('AuthRepository', 'Supabase sign-in success');
      return user;
    }
    
    throw Exception('Failed to parse Supabase sign-in response.');
  }

  /// Seeds Supabase with discoverable users if empty.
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
