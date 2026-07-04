import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:just_audio/just_audio.dart';
import 'package:video_player/video_player.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../shared/models/message_model.dart';
import '../../../../shared/widgets/vibe_avatar.dart';
import '../../../../shared/widgets/media_preview.dart';
import '../../../auth/providers/auth_provider.dart';
import 'waveform_visualizer.dart';

/// Renders a single chat message bubble.
/// Mirrors Android [MessageBubbleItem] composable.
class MessageBubble extends ConsumerWidget {
  const MessageBubble({
    super.key,
    required this.message,
    required this.onPlayAudio,
    required this.playbackProgress,
    required this.activePlayPath,
    this.contactAvatar,
    this.selectionMode = false,
    this.isSelected = false,
    this.onTap,
    this.onDoubleTap,
    this.onLongPress,
    this.onReplyTap,
    this.onSwipeToReply,
  });

  final VibeMessage message;
  final VoidCallback onPlayAudio;
  final double playbackProgress;
  final String? activePlayPath;
  final String? contactAvatar;
  final bool selectionMode;
  final bool isSelected;
  final VoidCallback? onTap;
  final VoidCallback? onDoubleTap;
  final VoidCallback? onLongPress;
  final void Function(int)? onReplyTap;
  final VoidCallback? onSwipeToReply;

  bool get _isPlaying => activePlayPath == message.audioPath;

  String _formatTime(int timestamp) {
    final date = DateTime.fromMillisecondsSinceEpoch(timestamp).toLocal();
    final hour = date.hour > 12 ? date.hour - 12 : (date.hour == 0 ? 12 : date.hour);
    final ampm = date.hour >= 12 ? 'PM' : 'AM';
    final minute = date.minute.toString().padLeft(2, '0');
    return '$hour:$minute $ampm';
  }

  Widget _buildStatusTick() {
    IconData icon;
    Color color;

    switch (message.status) {
      case 'read':
        icon = Icons.done_all;
        color = Colors.lightBlueAccent;
        break;
      case 'delivered':
        icon = Icons.done_all;
        color = Colors.white.withOpacity(0.6);
        break;
      case 'sent':
        icon = Icons.check;
        color = Colors.white.withOpacity(0.6);
        break;
      case 'pending':
      default:
        icon = Icons.access_time;
        color = Colors.white.withOpacity(0.6);
        break;
    }

    return Icon(
      icon,
      size: 14,
      color: color,
    );
  }

  static final _urlRegex = RegExp(
    r'(https?:\/\/)?(www\.)?[-a-zA-Z0-9@:%._\+~#=]{1,256}\.[a-zA-Z0-9()]{1,6}\b([-a-zA-Z0-9()@:%_\+.~#?&//=]*)',
    caseSensitive: false,
  );

  List<InlineSpan> _parseLinks(String text, BuildContext context) {
    if (text.isEmpty) return [TextSpan(text: text)];
    final matches = _urlRegex.allMatches(text).toList();
    if (matches.isEmpty) return [TextSpan(text: text)];

    final spans = <InlineSpan>[];
    int lastEnd = 0;

    for (final match in matches) {
      if (match.start > lastEnd) {
        spans.add(TextSpan(text: text.substring(lastEnd, match.start)));
      }
      final url = match.group(0)!;
      final fullUrl = url.startsWith('http://') || url.startsWith('https://')
          ? url
          : 'https://$url';
      spans.add(
        WidgetSpan(
          child: GestureDetector(
            onTap: () async {
              final uri = Uri.tryParse(fullUrl);
              if (uri != null) {
                try {
                  await launchUrl(uri, mode: LaunchMode.externalApplication);
                } catch (_) {}
              }
            },
            child: Text(
              url,
              style: const TextStyle(
                color: AppColors.iceCyan,
                decoration: TextDecoration.underline,
                fontSize: 14,
              ),
            ),
          ),
        ),
      );
      lastEnd = match.end;
    }

    if (lastEnd < text.length) {
      spans.add(TextSpan(text: text.substring(lastEnd)));
    }

    return spans;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isMe = message.isMe;
    final bubbleBg = isMe ? AppColors.bubbleMe : AppColors.bubbleThem;
    final borderColor = isMe
        ? AppColors.neonLime.withOpacity(0.4)
        : AppColors.electricPurple.withOpacity(0.4);
    final nameColor = isMe ? AppColors.neonLime : AppColors.electricPurple;

    final content = Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: isMe ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (!isMe) ...[
            Container(
              width: 36,
              height: 36,
              decoration: const BoxDecoration(
                color: Color(0xFF1E293B),
                shape: BoxShape.circle,
              ),
              child: ClipOval(child: VibeAvatar(avatar: contactAvatar ?? message.senderAvatar, size: 36, fontSize: 18)),
            ),
            const SizedBox(width: 8),
          ],

          Flexible(
            child: Column(
            crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
            children: [
              // Speaker name
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                child: Text(
                  message.sender,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: nameColor,
                  ),
                ),
              ),

              // Bubble
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 280),
                child: GestureDetector(
                  onTap: onTap ?? (message.type == 'VOICE' ? onPlayAudio : null),
                  onDoubleTap: onDoubleTap,
                  onLongPress: onLongPress,
                  onSecondaryTapDown: (_) => onLongPress?.call(),
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Container(
                        decoration: BoxDecoration(
                          color: bubbleBg,
                          borderRadius: BorderRadius.only(
                            topLeft: const Radius.circular(16),
                            topRight: const Radius.circular(16),
                            bottomLeft: Radius.circular(isMe ? 16 : 4),
                            bottomRight: Radius.circular(isMe ? 4 : 16),
                          ),
                          border: Border.all(color: isSelected ? AppColors.neonLime : borderColor),
                        ),
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            _buildContent(isMe, context),
                            const SizedBox(height: 4),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                Text(
                                  _formatTime(message.timestamp),
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: Colors.white.withOpacity(0.6),
                                  ),
                                ),
                                if (isMe) ...[
                                  const SizedBox(width: 4),
                                  _buildStatusTick(),
                                ],
                              ],
                            ),
                          ],
                        ),
                      ),
                      if (isSelected)
                        Positioned(
                          top: -6,
                          right: -6,
                          child: Container(
                            width: 22,
                            height: 22,
                            decoration: const BoxDecoration(
                              color: AppColors.neonLime,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.check, size: 14, color: Colors.black),
                          ),
                        ),
                    ],
                  ),
                ),
              ),


            ],
          )),

          if (isMe) ...[
            const SizedBox(width: 8),
            Container(
              width: 36,
              height: 36,
              decoration: const BoxDecoration(
                color: Color(0xFF1E293B),
                shape: BoxShape.circle,
              ),
              child: ClipOval(child: VibeAvatar(avatar: ref.read(currentUserProvider)?.avatar ?? message.senderAvatar, size: 36, fontSize: 18)),
            ),
          ],
        ],
      ),
    );

    return _SwipeToReply(
      onSwipe: () {
        if (onSwipeToReply != null) {
          onSwipeToReply!();
        }
      },
      child: content,
    );
  }

  Widget _buildReplyPreview() {
    if (!message.hasReply()) return const SizedBox.shrink();
    final snippet = message.getReplySnippet() ?? '';
    final isImageSnippet = snippet.startsWith('data:image/') || 
        RegExp(r'https?://[^\s]+\.(jpg|jpeg|png|gif|webp|bmp|svg|heic|heif)(\?[^\s]*)?$', caseSensitive: false).hasMatch(snippet);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
      onTap: () {
        final rId = message.getReplyId();
        if (rId != null && onReplyTap != null) onReplyTap!(rId);
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.black.withOpacity(0.2),
          borderRadius: BorderRadius.circular(8),
          border: const Border(left: BorderSide(color: AppColors.electricPurple, width: 4)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              message.getReplySender() ?? 'Someone',
              style: const TextStyle(color: AppColors.electricPurple, fontWeight: FontWeight.bold, fontSize: 12),
            ),
            const SizedBox(height: 4),
            if (isImageSnippet)
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: _buildReplyImage(snippet),
              )
            else
              Text(
                snippet,
                style: const TextStyle(color: Colors.white70, fontSize: 13),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
          ],
        ),
      ),
      ),
    );
  }

  Widget _buildReplyImage(String url) {
    if (url.startsWith('data:image/')) {
      try {
        final data = url.split(',').last;
        final bytes = base64Decode(data);
        return Image.memory(bytes, width: 60, height: 60, fit: BoxFit.cover);
      } catch (_) {
        return const SizedBox(width: 60, height: 60, child: Icon(Icons.image, color: Colors.white38, size: 28));
      }
    }
    return Image.network(
      url,
      width: 60,
      height: 60,
      fit: BoxFit.cover,
      errorBuilder: (_, __, ___) => const SizedBox(width: 60, height: 60, child: Icon(Icons.image, color: Colors.white38, size: 28)),
    );
  }

  Widget _buildContent(bool isMe, BuildContext context) {
    switch (message.type) {
      case 'VOICE':
        return Column(
          crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          children: [
            _buildReplyPreview(),
            _VoiceBubble(
              message: message,
              isMe: isMe,
              isPlaying: _isPlaying,
              playbackProgress: _isPlaying ? playbackProgress : 0.0,
              onPlay: onPlayAudio,
            ),
          ],
        );
      case 'STICKER':
        return Column(
          crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          children: [
            _buildReplyPreview(),
            _StickerBubble(message: message),
          ],
        );
      case 'IMAGE':
      case 'VIDEO':
      case 'AUDIO':
        return Column(
          crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          children: [
            _buildReplyPreview(),
            _MediaBubble(url: message.textContent ?? ''),
          ],
        );
      case 'TEXT':
      default:
        return Column(
          crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          children: [
            _buildReplyPreview(),
            RichText(
              text: TextSpan(
                style: const TextStyle(fontSize: 14, color: Colors.white, height: 1.4),
                children: _parseLinks(message.getCleanText() ?? '', context),
              ),
            ),
          ],
        );
    }
  }
}

// ── Voice Bubble ───────────────────────────────────────────────────────────

class _VoiceBubble extends StatelessWidget {
  const _VoiceBubble({
    required this.message,
    required this.isMe,
    required this.isPlaying,
    required this.playbackProgress,
    required this.onPlay,
  });

  final VibeMessage message;
  final bool isMe;
  final bool isPlaying;
  final double playbackProgress;
  final VoidCallback onPlay;

  @override
  Widget build(BuildContext context) {
    final activeColor = isMe ? AppColors.neonLime : AppColors.cyberPink;
    final btnBg = isMe ? AppColors.neonLime : AppColors.electricPurple;
    final btnIconColor = isMe ? Colors.black : Colors.white;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Play/Pause button
        GestureDetector(
          onTap: onPlay,
          child: Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(color: btnBg, shape: BoxShape.circle),
            child: Icon(
              isPlaying ? Icons.pause : Icons.play_arrow,
              color: btnIconColor,
              size: 18,
            ),
          ),
        ),
        const SizedBox(width: 10),
        // Waveform + metadata
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              WaveformVisualizer(
                amplitudes: message.getWaveformFloats(),
                progress: playbackProgress,
                activeColor: activeColor,
                height: 30,
              ),
              const SizedBox(height: 4),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '${(message.audioDurationMs / 1000).round()}s voice',
                    style: const TextStyle(fontSize: 9, color: Colors.grey),
                  ),
                  if (message.textContent != null &&
                      message.textContent!.isNotEmpty &&
                      message.getCleanText() != 'vibe recording')
                    Flexible(
                      child: Text(
                        '"${message.getCleanText()}"',
                        style: const TextStyle(
                          fontSize: 9,
                          fontStyle: FontStyle.italic,
                          color: Colors.grey,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// ── Sticker Bubble ─────────────────────────────────────────────────────────

class _StickerBubble extends StatelessWidget {
  const _StickerBubble({required this.message});
  final VibeMessage message;

  Color _stickerColor(String name) {
    final colors = [
      AppColors.cyberPink,
      AppColors.iceCyan,
      AppColors.neonLime,
      AppColors.electricPurple,
      Colors.orangeAccent,
      Colors.greenAccent,
      Colors.lightBlueAccent,
      Colors.pinkAccent,
      Colors.redAccent,
      const Color(0xFFF59E0B), // Amber
    ];
    int hash = 0;
    for (var i = 0; i < name.length; i++) {
      hash = hash * 31 + name.codeUnitAt(i);
    }
    return colors[hash.abs() % colors.length];
  }

  @override
  Widget build(BuildContext context) {
    final name = message.stickerName ?? '';
    final color = _stickerColor(name);

    return Container(
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color, width: 2),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      child: Text(
        name,
        style: TextStyle(
          fontWeight: FontWeight.w900,
          fontSize: 24,
          color: Colors.white,
          shadows: [Shadow(color: color, blurRadius: 8)],
        ),
      ),
    );
  }
}

// ── Media Bubble ─────────────────────────────────────────────────────────────

class _MediaBubble extends StatelessWidget {
  const _MediaBubble({required this.url});
  final String url;

  bool get _isVideo {
    final lower = url.toLowerCase();
    return !lower.startsWith('data:image/') && RegExp(r'\.(mp4|mov|avi|mkv|webm|3gp|m4v|flv|wmv)$', caseSensitive: false).hasMatch(lower);
  }

  bool get _isAudio {
    final lower = url.toLowerCase();
    return !lower.startsWith('data:image/') && RegExp(r'\.(mp3|wav|ogg|aac|flac|wma|m4a|opus)$', caseSensitive: false).hasMatch(lower);
  }

  @override
  Widget build(BuildContext context) {
    if (_isVideo) return _VideoBubble(url: url);
    if (_isAudio) return _AudioBubble(url: url);
    return _ImageBubble(url: url);
  }
}

// ── Video Bubble (inline playback) ──────────────────────────────────────────

class _VideoBubble extends StatefulWidget {
  const _VideoBubble({required this.url});
  final String url;

  @override
  State<_VideoBubble> createState() => _VideoBubbleState();
}

class _VideoBubbleState extends State<_VideoBubble> {
  VideoPlayerController? _controller;
  bool _isPlaying = false;
  bool _initialized = false;
  bool _showControls = false;

  @override
  void initState() {
    super.initState();
    if (widget.url.startsWith('http://') || widget.url.startsWith('https://')) {
      _controller = VideoPlayerController.networkUrl(Uri.parse(widget.url));
      _controller!.initialize().then((_) {
        if (mounted) setState(() => _initialized = true);
      }).catchError((_) {
        if (mounted) setState(() => _initialized = true);
      });
    } else {
      _initialized = true;
    }
  }

  @override
  void dispose() {
    _controller?.pause();
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final showPlayer = _controller != null && _initialized;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _showControls = true),
      onExit: (_) => setState(() => _showControls = false),
      child: GestureDetector(
        onTap: () => MediaPreviewScreen.show(context, widget.url),
        child: Container(
          width: 240,
          height: 160,
          decoration: BoxDecoration(
            color: Colors.black87,
            borderRadius: BorderRadius.circular(12),
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            alignment: Alignment.center,
            children: [
              if (showPlayer)
                AspectRatio(
                  aspectRatio: _controller!.value.aspectRatio,
                  child: VideoPlayer(_controller!),
                )
              else
                const Center(
                  child: Icon(Icons.movie_creation_outlined, color: Colors.white38, size: 48),
                ),
              if (_showControls || !_isPlaying)
                GestureDetector(
                  onTap: () {
                    if (_controller != null && _initialized) {
                      setState(() {
                        if (_isPlaying) {
                          _controller!.pause();
                        } else {
                          _controller!.play();
                        }
                        _isPlaying = !_isPlaying;
                      });
                    }
                  },
                  child: Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: Colors.black54,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      _isPlaying ? Icons.pause : Icons.play_arrow,
                      color: Colors.white,
                      size: 28,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Audio Bubble (inline playback) ──────────────────────────────────────────

class _AudioBubble extends StatefulWidget {
  const _AudioBubble({required this.url});
  final String url;

  @override
  State<_AudioBubble> createState() => _AudioBubbleState();
}

class _AudioBubbleState extends State<_AudioBubble> {
  AudioPlayer? _player;
  bool _isPlaying = false;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    if (widget.url.startsWith('http://') || widget.url.startsWith('https://')) {
      _player = AudioPlayer();
      _player!.setUrl(widget.url).then((_) {
        if (mounted) setState(() => _ready = true);
      }).catchError((_) {
        if (mounted) setState(() => _ready = true);
      });
      _player!.playerStateStream.listen((state) {
        if (mounted && state.playing != _isPlaying) {
          setState(() => _isPlaying = state.playing);
        }
      });
    } else {
      _ready = true;
    }
  }

  @override
  void dispose() {
    _player?.stop();
    _player?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: () => MediaPreviewScreen.show(context, widget.url),
        child: Container(
          width: 240,
          height: 72,
          decoration: BoxDecoration(
            color: const Color(0xFF1A1A2E),
            borderRadius: BorderRadius.circular(12),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              GestureDetector(
                onTap: () {
                  if (_ready && _player != null) {
                    if (_isPlaying) {
                      _player!.pause();
                    } else {
                      _player!.play();
                    }
                  }
                },
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: AppColors.electricPurple,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    _isPlaying ? Icons.pause : Icons.play_arrow,
                    color: Colors.white,
                    size: 22,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _isPlaying ? 'Playing...' : 'Audio file',
                      style: const TextStyle(color: Colors.white70, fontSize: 12),
                    ),
                    const SizedBox(height: 4),
                    Container(
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.white12,
                        borderRadius: BorderRadius.circular(2),
                      ),
                      child: _isPlaying
                          ? FractionallySizedBox(
                              widthFactor: 0.6,
                              child: Container(
                                decoration: BoxDecoration(
                                  color: AppColors.neonLime,
                                  borderRadius: BorderRadius.circular(2),
                                ),
                              ),
                            )
                          : null,
                    ),
                  ],
                ),
              ),
              const Icon(Icons.audiotrack, color: Colors.white24, size: 20),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Image Bubble (static) ──────────────────────────────────────────────────

class _ImageBubble extends StatelessWidget {
  const _ImageBubble({required this.url});
  final String url;

  @override
  Widget build(BuildContext context) {
    final isNetwork = url.startsWith('http://') || url.startsWith('https://');
    final isDataUri = url.startsWith('data:image/');

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: isNetwork
            ? Image.network(
                url,
                width: 240,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => const SizedBox(
                  width: 240,
                  height: 160,
                  child: Center(child: Icon(Icons.broken_image, color: Colors.white24, size: 48)),
                ),
                loadingBuilder: (_, child, progress) =>
                    progress == null ? child : const SizedBox(
                      width: 240,
                      height: 160,
                      child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
                    ),
              )
            : isDataUri
                ? Image.memory(
                    base64Decode(url.split(',').last),
                    width: 240,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => const SizedBox(
                      width: 240,
                      height: 160,
                      child: Center(child: Icon(Icons.broken_image, color: Colors.white24, size: 48)),
                    ),
                  )
                : const SizedBox(
                    width: 240,
                    height: 160,
                    child: Center(child: Icon(Icons.broken_image, color: Colors.white24, size: 48)),
                  ),
      ),
    );
  }
}

// ── Swipe to Reply Wrapper ──────────────────────────────────────────────────

class _SwipeToReply extends StatefulWidget {
  const _SwipeToReply({
    required this.child,
    required this.onSwipe,
  });

  final Widget child;
  final VoidCallback onSwipe;

  @override
  State<_SwipeToReply> createState() => _SwipeToReplyState();
}

class _SwipeToReplyState extends State<_SwipeToReply> {
  double _dragOffset = 0.0;
  final double _maxDrag = 60.0; // The physical max drag distance
  bool _isDragging = false;
  bool _triggered = false;

  void _onHorizontalDragStart(DragStartDetails details) {
    setState(() {
      _isDragging = true;
      _triggered = false;
    });
  }

  void _onHorizontalDragUpdate(DragUpdateDetails details) {
    setState(() {
      _dragOffset += details.delta.dx;
      if (_dragOffset < 0) _dragOffset = 0; // Only right drag
      if (_dragOffset >= _maxDrag) {
        _dragOffset = _maxDrag;
        if (!_triggered) {
          _triggered = true;
          widget.onSwipe();
        }
      }
    });
  }

  void _onHorizontalDragEnd(DragEndDetails details) {
    if (_dragOffset > _maxDrag * 0.5 && !_triggered) {
      widget.onSwipe();
    }
    setState(() {
      _isDragging = false;
      _dragOffset = 0.0;
    });
  }

  void _onHorizontalDragCancel() {
    setState(() {
      _isDragging = false;
      _dragOffset = 0.0;
    });
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragStart: _onHorizontalDragStart,
      onHorizontalDragUpdate: _onHorizontalDragUpdate,
      onHorizontalDragEnd: _onHorizontalDragEnd,
      onHorizontalDragCancel: _onHorizontalDragCancel,
      child: Stack(
        children: [
          Positioned(
            left: 20,
            top: 0,
            bottom: 0,
            child: Opacity(
              opacity: (_dragOffset / _maxDrag).clamp(0.0, 1.0),
              child: const Icon(Icons.reply, color: Colors.white54, size: 24),
            ),
          ),
          AnimatedContainer(
            duration: _isDragging ? Duration.zero : const Duration(milliseconds: 250),
            curve: Curves.easeOutCubic,
            transform: Matrix4.translationValues(_dragOffset, 0, 0),
            child: widget.child,
          ),
        ],
      ),
    );
  }
}

