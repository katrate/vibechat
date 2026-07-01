import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../shared/models/message_model.dart';
import '../../../../shared/widgets/vibe_avatar.dart';
import 'waveform_visualizer.dart';

/// Renders a single chat message bubble.
/// Mirrors Android [MessageBubbleItem] composable.
class MessageBubble extends StatelessWidget {
  const MessageBubble({
    super.key,
    required this.message,
    required this.onPlayAudio,
    required this.playbackProgress,
    required this.activePlayPath,
    this.onLongPress,
    this.onReplyTap,
    this.onSwipeToReply,
  });

  final VibeMessage message;
  final VoidCallback onPlayAudio;
  final double playbackProgress;
  final String? activePlayPath;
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

  @override
  Widget build(BuildContext context) {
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
              child: ClipOval(child: VibeAvatar(avatar: message.senderAvatar, size: 36, fontSize: 18)),
            ),
            const SizedBox(width: 8),
          ],

          Column(
            crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
            children: [
              // Speaker name
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                child: Text(
                  message.sender,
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
                  onTap: () {
                    if (message.type == 'VOICE') {
                      onPlayAudio();
                    }
                  },
                  onLongPress: onLongPress,
                  onSecondaryTapDown: (_) => onLongPress?.call(),
                  child: Container(
                    decoration: BoxDecoration(
                      color: bubbleBg,
                      borderRadius: BorderRadius.only(
                        topLeft: const Radius.circular(16),
                        topRight: const Radius.circular(16),
                        bottomLeft: Radius.circular(isMe ? 16 : 4),
                        bottomRight: Radius.circular(isMe ? 4 : 16),
                      ),
                      border: Border.all(color: borderColor),
                    ),
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        _buildContent(isMe),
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
                ),
              ),


            ],
          ),

          if (isMe) ...[
            const SizedBox(width: 8),
            Container(
              width: 36,
              height: 36,
              decoration: const BoxDecoration(
                color: Color(0xFF1E293B),
                shape: BoxShape.circle,
              ),
              child: ClipOval(child: VibeAvatar(avatar: message.senderAvatar, size: 36, fontSize: 18)),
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
    return GestureDetector(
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
            Text(
              message.getReplySnippet() ?? '',
              style: const TextStyle(color: Colors.white70, fontSize: 13),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildContent(bool isMe) {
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
      case 'TEXT':
      default:
        return Column(
          crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          children: [
            _buildReplyPreview(),
            Text(
              message.getCleanText() ?? '',
              style: const TextStyle(fontSize: 14, color: Colors.white, height: 1.4),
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

