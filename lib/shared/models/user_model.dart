import '../../core/constants/app_constants.dart';

/// Represents a user in Vibe Space.
///
/// Maps 1:1 to the Android [VibeUser] Room entity + [VibeUser] Supabase DTO.
class VibeUser {
  const VibeUser({
    required this.uid,
    required this.username,
    required this.tag,
    required this.email,
    required this.avatar,
    required this.bio,
    this.isFriend = false,
    this.friendStatus = 'NONE',
  });

  final String uid;
  final String username;

  /// 4-character unique tag code (e.g. "4921")
  final String tag;
  final String email;
  final String avatar;
  final String bio;
  final bool isFriend;

  /// "NONE" | "SENT" | "RECEIVED" | "ACCEPTED"
  final String friendStatus;

  /// Full display name shown in chat (e.g. "AstroGlow#7777")
  String get fullDisplayName => '$username#$tag';

  VibeUser copyWith({
    String? uid,
    String? username,
    String? tag,
    String? email,
    String? avatar,
    String? bio,
    bool? isFriend,
    String? friendStatus,
  }) {
    return VibeUser(
      uid: uid ?? this.uid,
      username: username ?? this.username,
      tag: tag ?? this.tag,
      email: email ?? this.email,
      avatar: avatar ?? this.avatar,
      bio: bio ?? this.bio,
      isFriend: isFriend ?? this.isFriend,
      friendStatus: friendStatus ?? this.friendStatus,
    );
  }

  /// Creates from Supabase user DTO map.
  factory VibeUser.fromSupabaseDto(Map<String, dynamic> map) {
    return VibeUser(
      uid: map['uid'] as String? ?? '',
      username: map['username'] as String? ?? '',
      tag: map['tag'] as String? ?? '',
      email: map['email'] as String? ?? '',
      avatar: map['avatar'] as String? ?? kDefaultAvatar,
      bio: map['bio'] as String? ?? kDefaultBio,
    );
  }

  /// Converts to Supabase upsert DTO.
  Map<String, dynamic> toSupabaseDto() => {
        'uid': uid,
        'username': username,
        'tag': tag,
        'email': email,
        'avatar': avatar,
        'bio': bio,
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is VibeUser && runtimeType == other.runtimeType && uid == other.uid;

  @override
  int get hashCode => uid.hashCode;
}
