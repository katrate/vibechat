/// A single emoji reaction on a message.
class MessageReaction {
  const MessageReaction({
    required this.messageId,
    required this.userId,
    required this.username,
    required this.emoji,
    this.createdAt,
  });

  final int messageId;
  final String userId;
  final String username;
  final String emoji;
  final DateTime? createdAt;

  factory MessageReaction.fromSupabaseDto(Map<String, dynamic> map) {
    return MessageReaction(
      messageId: (map['message_id'] as num?)?.toInt() ?? 0,
      userId: map['user_id'] as String? ?? '',
      username: map['username'] as String? ?? 'Unknown',
      emoji: map['emoji'] as String? ?? '',
      createdAt: map['created_at'] != null
          ? DateTime.parse(map['created_at'] as String)
          : null,
    );
  }

  Map<String, dynamic> toSupabaseDto() => {
        'message_id': messageId,
        'user_id': userId,
        'emoji': emoji,
      };
}
