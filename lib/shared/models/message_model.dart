/// Represents a single chat message in Vibe Space.
///
/// Maps to the Android [VibeMessage] Room entity.
class VibeMessage {
  const VibeMessage({
    this.id = 0,
    required this.sender,
    required this.senderAvatar,
    required this.type,
    this.audioPath,
    this.audioDurationMs = 0,
    this.waveformData,
    this.stickerName,
    this.textContent,
    required this.timestamp,
    this.status = 'sent',
    this.groupId,
  });

  /// Auto-incremented local ID.
  final int id;

  /// "Me" for outgoing, or contact's display name for incoming.
  final String sender;

  /// Emoji or file path.
  final String senderAvatar;

  /// "VOICE" | "STICKER" | "TEXT" | "IMAGE" | "VIDEO" | "AUDIO"
  final String type;

  /// File path (real) or "mock://..." for simulated clips.
  final String? audioPath;

  /// Duration of the voice clip in milliseconds.
  final int audioDurationMs;

  /// Comma-separated float string (e.g. "0.2,0.5,0.8").
  final String? waveformData;

  /// Sticker name / emoji string.
  final String? stickerName;

  /// Message text or speech transcription.
  final String? textContent;

  /// Unix timestamp in milliseconds.
  final int timestamp;

  /// Message status: 'sending', 'sent', 'delivered', 'read'
  final String status;

  /// Group ID if this is a group message (null for 1-on-1)
  final int? groupId;

  bool get isMe => sender == 'Me';
  
  bool get isGroupMessage => groupId != null;

  /// Returns waveform floats for drawing — provides defaults if empty.
  List<double> getWaveformFloats() {
    if (waveformData == null || waveformData!.isEmpty) {
      return [0.2, 0.4, 0.3, 0.6, 0.8, 0.5, 0.4, 0.7, 0.9, 0.6, 0.3, 0.5, 0.4, 0.2];
    }
    try {
      return waveformData!
          .split(',')
          .map((s) => double.tryParse(s.trim()) ?? 0.2)
          .toList();
    } catch (_) {
      return [0.2, 0.5, 0.3, 0.7, 0.4];
    }
  }

  static final _replyRegex = RegExp(r'^__REPLY:(\d+):([^:\n]{1,100}):(.{0,500}?)__\n(.*)$', dotAll: true);

  bool hasReply() => _replyRegex.hasMatch(textContent ?? '');

  int? getReplyId() {
    final match = _replyRegex.firstMatch(textContent ?? '');
    return match != null ? int.tryParse(match.group(1)!) : null;
  }

  String? getReplySender() {
    final match = _replyRegex.firstMatch(textContent ?? '');
    return match?.group(2);
  }

  String? getReplySnippet() {
    final match = _replyRegex.firstMatch(textContent ?? '');
    return match?.group(3);
  }

  String? getCleanText() {
    final match = _replyRegex.firstMatch(textContent ?? '');
    return match != null ? match.group(4) : textContent;
  }

  VibeMessage copyWith({
    int? id,
    String? sender,
    String? senderAvatar,
    String? type,
    String? audioPath,
    int? audioDurationMs,
    String? waveformData,
    String? stickerName,
    String? textContent,
    int? timestamp,
    String? status,
    int? groupId,
  }) {
    return VibeMessage(
      id: id ?? this.id,
      sender: sender ?? this.sender,
      senderAvatar: senderAvatar ?? this.senderAvatar,
      type: type ?? this.type,
      audioPath: audioPath ?? this.audioPath,
      audioDurationMs: audioDurationMs ?? this.audioDurationMs,
      waveformData: waveformData ?? this.waveformData,
      stickerName: stickerName ?? this.stickerName,
      textContent: textContent ?? this.textContent,
      timestamp: timestamp ?? this.timestamp,
      status: status ?? this.status,
      groupId: groupId ?? this.groupId,
    );
  }

  /// Converts to Supabase message DTO for sending.
  Map<String, dynamic> toSupabaseDto({
    required String senderUid,
    required String receiverUid,
    required String senderName,
  }) => {
        'sender_uid': senderUid,
        'receiver_uid': receiverUid,
        'sender_name': senderName,
        'sender_avatar': '👤',
        'type': type,
        'text': textContent,
        'audio_path': audioPath,
        'audio_duration_ms': audioDurationMs,
        'waveform_data': waveformData,
        'sticker_name': stickerName,
        'status': status,
        'group_id': groupId,
      };

  /// Serializes to a local cache map (JSON-safe).
  Map<String, dynamic> toCacheDto() => {
        'id': id,
        'sender': sender,
        'senderAvatar': senderAvatar,
        'type': type,
        'audioPath': audioPath,
        'audioDurationMs': audioDurationMs,
        'waveformData': waveformData,
        'stickerName': stickerName,
        'textContent': textContent,
        'timestamp': timestamp,
        'status': status,
        'groupId': groupId,
      };

  /// Deserializes from a local cache map.
  factory VibeMessage.fromCacheDto(Map<String, dynamic> map) {
    return VibeMessage(
      id: (map['id'] as num?)?.toInt() ?? 0,
      sender: map['sender'] as String? ?? '',
      senderAvatar: map['senderAvatar'] as String? ?? '👤',
      type: map['type'] as String? ?? 'TEXT',
      audioPath: map['audioPath'] as String?,
      audioDurationMs: (map['audioDurationMs'] as num?)?.toInt() ?? 0,
      waveformData: map['waveformData'] as String?,
      stickerName: map['stickerName'] as String?,
      textContent: map['textContent'] as String?,
      timestamp: (map['timestamp'] as num?)?.toInt() ?? 0,
      status: map['status'] as String? ?? 'sent',
      groupId: (map['groupId'] as num?)?.toInt(),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is VibeMessage &&
          runtimeType == other.runtimeType &&
          id == other.id;

  @override
  int get hashCode => id.hashCode;
}
