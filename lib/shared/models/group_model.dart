/// Represents a chat group in Vibe Space.
class VibeGroup {
  const VibeGroup({
    this.id = 0,
    required this.name,
    this.description = '',
    this.avatar = '👥',
    required this.createdBy,
    this.createdAt,
    this.memberCount = 0,
    this.lastMessage = '',
    this.lastMessageTs,
    this.members = const [],
  });

  final int id;
  final String name;
  final String description;
  final String avatar;
  final String createdBy;
  final DateTime? createdAt;
  final int memberCount;
  final String lastMessage;
  final int? lastMessageTs;
  final List<VibeGroupMember> members;

  VibeGroup copyWith({
    int? id,
    String? name,
    String? description,
    String? avatar,
    String? createdBy,
    DateTime? createdAt,
    int? memberCount,
    String? lastMessage,
    int? lastMessageTs,
    List<VibeGroupMember>? members,
  }) {
    return VibeGroup(
      id: id ?? this.id,
      name: name ?? this.name,
      description: description ?? this.description,
      avatar: avatar ?? this.avatar,
      createdBy: createdBy ?? this.createdBy,
      createdAt: createdAt ?? this.createdAt,
      memberCount: memberCount ?? this.memberCount,
      lastMessage: lastMessage ?? this.lastMessage,
      lastMessageTs: lastMessageTs ?? this.lastMessageTs,
      members: members ?? this.members,
    );
  }

  factory VibeGroup.fromSupabaseDto(Map<String, dynamic> map) {
    return VibeGroup(
      id: (map['id'] as num?)?.toInt() ?? 0,
      name: map['name'] as String? ?? '',
      description: map['description'] as String? ?? '',
      avatar: map['avatar'] as String? ?? '👥',
      createdBy: map['created_by'] as String? ?? '',
      createdAt: map['created_at'] != null
          ? DateTime.parse(map['created_at'] as String)
          : null,
      memberCount: (map['member_count'] as num?)?.toInt() ?? 0,
      lastMessage: map['last_message'] as String? ?? '',
      lastMessageTs: map['last_message_ts'] != null
          ? DateTime.parse(map['last_message_ts'] as String)
              .millisecondsSinceEpoch
          : null,
    );
  }

  Map<String, dynamic> toSupabaseDto() => {
        'name': name,
        'description': description,
        'avatar': avatar,
        'created_by': createdBy,
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is VibeGroup && runtimeType == other.runtimeType && id == other.id;

  @override
  int get hashCode => id.hashCode;
}

/// A member of a group chat.
class VibeGroupMember {
  const VibeGroupMember({
    required this.uid,
    required this.username,
    required this.tag,
    this.avatar = '👤',
    this.joinedAt,
  });

  final String uid;
  final String username;
  final String tag;
  final String avatar;
  final DateTime? joinedAt;

  String get displayName => '$username#$tag';

  factory VibeGroupMember.fromSupabaseDto(Map<String, dynamic> map) {
    return VibeGroupMember(
      uid: map['user_id'] as String? ?? map['uid'] as String? ?? '',
      username: map['username'] as String? ?? 'Unknown',
      tag: map['tag'] as String? ?? '0000',
      avatar: map['avatar'] as String? ?? '👤',
      joinedAt: map['joined_at'] != null
          ? DateTime.parse(map['joined_at'] as String)
          : null,
    );
  }
}
