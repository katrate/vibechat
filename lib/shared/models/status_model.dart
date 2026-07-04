class StatusModel {
  const StatusModel({
    required this.id,
    required this.userId,
    required this.mediaUrl,
    required this.mediaType,
    this.textOverlay = '',
    this.textStyleJson = '{}',
    this.mentions = const [],
    this.createdAt,
    this.expiresAt,
    this.viewCount = 0,
    this.viewed = false,
    this.username = '',
    this.userAvatar = '',
  });

  final int id;
  final String userId;
  final String mediaUrl;
  final String mediaType;
  final String textOverlay;
  final String textStyleJson;
  final List<String> mentions;
  final DateTime? createdAt;
  final DateTime? expiresAt;
  final int viewCount;
  final bool viewed;
  final String username;
  final String userAvatar;

  bool get isExpired => expiresAt != null && expiresAt!.isBefore(DateTime.now());
  bool get isActive => !isExpired && createdAt != null;

  StatusModel copyWith({
    int? id,
    String? userId,
    String? mediaUrl,
    String? mediaType,
    String? textOverlay,
    String? textStyleJson,
    List<String>? mentions,
    DateTime? createdAt,
    DateTime? expiresAt,
    int? viewCount,
    bool? viewed,
    String? username,
    String? userAvatar,
  }) {
    return StatusModel(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      mediaUrl: mediaUrl ?? this.mediaUrl,
      mediaType: mediaType ?? this.mediaType,
      textOverlay: textOverlay ?? this.textOverlay,
      textStyleJson: textStyleJson ?? this.textStyleJson,
      mentions: mentions ?? this.mentions,
      createdAt: createdAt ?? this.createdAt,
      expiresAt: expiresAt ?? this.expiresAt,
      viewCount: viewCount ?? this.viewCount,
      viewed: viewed ?? this.viewed,
      username: username ?? this.username,
      userAvatar: userAvatar ?? this.userAvatar,
    );
  }

  factory StatusModel.fromSupabaseDto(Map<String, dynamic> map, {String? myUid}) {
    return StatusModel(
      id: (map['id'] as num?)?.toInt() ?? 0,
      userId: map['user_id'] as String? ?? '',
      mediaUrl: map['media_url'] as String? ?? '',
      mediaType: map['media_type'] as String? ?? 'image',
      textOverlay: map['text_overlay'] as String? ?? '',
      textStyleJson: map['text_style_json'] as String? ?? '{}',
      mentions: (map['mentions'] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? [],
      createdAt: map['created_at'] != null ? DateTime.parse(map['created_at'] as String) : null,
      expiresAt: map['expires_at'] != null ? DateTime.parse(map['expires_at'] as String) : null,
      viewCount: (map['view_count'] as num?)?.toInt() ?? 0,
      viewed: map['viewed_by_me'] as bool? ?? false,
      username: map['username'] as String? ?? '',
      userAvatar: map['avatar'] as String? ?? '',
    );
  }

  Map<String, dynamic> toSupabaseDto() => {
    'user_id': userId,
    'media_url': mediaUrl,
    'media_type': mediaType,
    'text_overlay': textOverlay,
    'text_style_json': textStyleJson,
    'mentions': mentions,
  };
}

class StatusView {
  const StatusView({
    required this.id,
    required this.statusId,
    required this.viewerId,
    required this.viewedAt,
    this.viewerName = '',
    this.viewerAvatar = '',
  });

  final int id;
  final int statusId;
  final String viewerId;
  final DateTime? viewedAt;
  final String viewerName;
  final String viewerAvatar;

  factory StatusView.fromSupabaseDto(Map<String, dynamic> map) {
    return StatusView(
      id: (map['id'] as num?)?.toInt() ?? 0,
      statusId: (map['status_id'] as num?)?.toInt() ?? 0,
      viewerId: map['viewer_id'] as String? ?? '',
      viewedAt: map['viewed_at'] != null ? DateTime.parse(map['viewed_at'] as String) : null,
      viewerName: map['username'] as String? ?? '',
      viewerAvatar: map['avatar'] as String? ?? '',
    );
  }
}
