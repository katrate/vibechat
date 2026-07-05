import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:video_player/video_player.dart';
import 'package:go_router/go_router.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/models/contact_model.dart';
import '../../../shared/models/status_model.dart';
import '../../auth/providers/auth_provider.dart';
import '../../chat/providers/chat_provider.dart';
import '../../home/providers/home_provider.dart';
import '../../../shared/widgets/vibe_avatar.dart';
import '../providers/status_provider.dart';
import 'status_seen_by_screen.dart';

class StatusViewerScreen extends ConsumerStatefulWidget {
  const StatusViewerScreen({super.key, required this.statuses, required this.initialIndex});

  final List<StatusModel> statuses;
  final int initialIndex;

  @override
  ConsumerState<StatusViewerScreen> createState() => _StatusViewerScreenState();
}

class _StatusViewerScreenState extends ConsumerState<StatusViewerScreen> {
  late PageController _pageCtrl;
  int _currentIndex = 0;
  VideoPlayerController? _videoController;
  bool _isVideoInitialized = false;
  bool _isVideoLoading = false;
  String? _currentVideoPath;

  // ── Swipe-to-dismiss state ──────────────────────────────────────────────
  double _dragOffset = 0.0;
  static const double _dismissThreshold = 120.0;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex;
    _pageCtrl = PageController(initialPage: _currentIndex);
    _markViewed();
    WidgetsBinding.instance.addPostFrameCallback((_) => _initCurrentVideo());
  }

  @override
  void dispose() {
    _pageCtrl.dispose();
    _videoController?.dispose();
    _cleanupTempVideoFile();
    super.dispose();
  }

  void _cleanupTempVideoFile() {
    if (_currentVideoPath != null) {
      try {
        File(_currentVideoPath!).deleteSync();
      } catch (_) {}
      _currentVideoPath = null;
    }
  }

  void _markViewed() async {
    final status = widget.statuses[_currentIndex];
    final currentUser = ref.read(currentUserProvider);
    if (currentUser == null || status.userId == currentUser.uid) return;
    final repo = ref.read(statusRepositoryProvider);
    await repo.markAsViewed(status.id, currentUser.uid);
    ref.invalidate(friendStatusesProvider);
  }

  bool _isOwnStatus() {
    final currentUser = ref.read(currentUserProvider);
    if (currentUser == null) return false;
    return widget.statuses[_currentIndex].userId == currentUser.uid;
  }

  Future<void> _initCurrentVideo() async {
    final status = widget.statuses[_currentIndex];

    // Dispose previous video controller and cleanup old temp file
    await _videoController?.dispose();
    _videoController = null;
    _isVideoInitialized = false;
    _isVideoLoading = false;
    _cleanupTempVideoFile();

    if (status.mediaType != 'video' || !status.mediaUrl.startsWith('data:')) {
      if (mounted) setState(() {});
      return;
    }

    if (mounted) setState(() => _isVideoLoading = true);

    try {
      final bytes = base64Decode(status.mediaUrl.split(',').last);
      final dir = await getTemporaryDirectory();
      final tempFile = File('${dir.path}/status_video_${status.id}_${DateTime.now().millisecondsSinceEpoch}.mp4');
      await tempFile.writeAsBytes(bytes);
      _currentVideoPath = tempFile.path;

      _videoController = VideoPlayerController.file(tempFile);
      await _videoController!.initialize();
      _videoController!.setLooping(true); // Loop until user navigates away

      if (mounted) {
        setState(() {
          _isVideoInitialized = true;
          _isVideoLoading = false;
        });
      }
      _videoController!.play();
    } catch (e) {
      if (mounted) setState(() => _isVideoLoading = false);
    }
  }

  void _goBack() {
    if (_currentIndex > 0) {
      _videoController?.pause();
      _pageCtrl.previousPage(duration: const Duration(milliseconds: 300), curve: Curves.easeInOut);
    }
  }

  void _goNext() {
    if (_currentIndex < widget.statuses.length - 1) {
      _videoController?.pause();
      _pageCtrl.nextPage(duration: const Duration(milliseconds: 300), curve: Curves.easeInOut);
    } else {
      Navigator.of(context).pop();
    }
  }

  void _replyToStatus() async {
    // Stop any video before navigating
    _videoController?.pause();

    final status = widget.statuses[_currentIndex];
    final contacts = await ref.read(contactsProvider.future);

    // Find the contact matching this status owner's userId
    final contact = contacts.cast<Contact?>().firstWhere(
      (c) => c?.uid == status.userId,
      orElse: () => null,
    );

    if (contact == null || contact.isPlaceholder) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not find this user in your contacts'),
            backgroundColor: Colors.orangeAccent,
          ),
        );
      }
      return;
    }

    if (mounted) {
      // Select contact in chat
      ref.read(chatProvider.notifier).selectContact(contact);
      // Send a lightweight text message — avoids embedding the full-resolution
      // base64 image (several MB) which caused chat flickering and lag.
      final indicator = status.mediaType == 'image' ? '📸' : '🎬';
      ref.read(chatProvider.notifier).sendTextMessage('Replied to your status $indicator');
      context.push(AppRoutes.chat);
    }
  }

  void _deleteCurrentStatus() {
    final status = widget.statuses[_currentIndex];
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF131524),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text(
          'Delete Status?',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18),
        ),
        content: const Text(
          'This status will be permanently removed.',
          style: TextStyle(color: Colors.white70, fontSize: 14),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel', style: TextStyle(color: Colors.grey)),
          ),
          TextButton(
            onPressed: () {
              ref.read(statusProvider.notifier).deleteStatus(status.id);
              Navigator.pop(ctx);
              Navigator.of(context).pop();
            },
            child: const Text('Delete', style: TextStyle(color: AppColors.cyberPink, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: GestureDetector(
        onTapUp: (details) {
          final w = MediaQuery.of(context).size.width;
          if (details.localPosition.dx < w * 0.4) {
            _goBack();
          } else if (details.localPosition.dx > w * 0.6) {
            _goNext();
          }
        },
        onVerticalDragUpdate: (details) {
          if (details.delta.dy > 0 || _dragOffset > 0) {
            setState(() => _dragOffset = (_dragOffset + details.delta.dy).clamp(0.0, 300.0));
          }
        },
        onVerticalDragEnd: (details) {
          if (_dragOffset > _dismissThreshold || (details.primaryVelocity ?? 0) > 500) {
            _videoController?.pause();
            Navigator.of(context).pop();
          } else {
            setState(() => _dragOffset = 0);
          }
        },
        child: Transform.translate(
          offset: Offset(0, _dragOffset),
          child: Opacity(
            opacity: (1.0 - (_dragOffset / 300.0)).clamp(0.0, 1.0),
            child: Stack(
              children: [
                // Page view with statuses
                PageView.builder(
                  controller: _pageCtrl,
                  itemCount: widget.statuses.length,
                  onPageChanged: (i) {
                    setState(() => _currentIndex = i);
                    _markViewed();
                    _initCurrentVideo();
                  },
                  itemBuilder: (ctx, i) {
                    final status = widget.statuses[i];
                    return _buildStatusView(status);
                  },
                ),

                // Top section with static progress bars + user info
                Positioned(
                  top: 48,
                  left: 0,
                  right: 0,
                  child: Column(
                    children: [
                      _buildProgressSegments(),
                      const SizedBox(height: 10),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Row(
                          children: [
                            Expanded(child: _buildUserInfo(widget.statuses[_currentIndex])),
                            GestureDetector(
                              onTap: () => Navigator.of(context).pop(),
                              child: Container(
                                width: 32, height: 32,
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.15),
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(Icons.close, color: Colors.white, size: 18),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                // ── Bottom controls ────────────────────────────────────
                Positioned(
                  bottom: 40,
                  left: 0,
                  right: 0,
                  child: _isOwnStatus()
                      ? Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            GestureDetector(
                              onTap: () {
                                Navigator.of(context).push(
                                  MaterialPageRoute(builder: (_) => StatusSeenByScreen(
                                    statusId: widget.statuses[_currentIndex].id,
                                  )),
                                );
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  '👁 ${widget.statuses[_currentIndex].viewCount} views',
                                  style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold),
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            GestureDetector(
                              onTap: _deleteCurrentStatus,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                                decoration: BoxDecoration(
                                  color: AppColors.cyberPink.withValues(alpha: 0.25),
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(color: AppColors.cyberPink.withValues(alpha: 0.5)),
                                ),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.delete_outline, color: Colors.white, size: 16),
                                    SizedBox(width: 6),
                                    Text(
                                      'Delete',
                                      style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        )
                      : Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            GestureDetector(
                              onTap: _replyToStatus,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                                decoration: BoxDecoration(
                                  gradient: const LinearGradient(
                                    colors: [AppColors.electricPurple, AppColors.cyberPink],
                                  ),
                                  borderRadius: BorderRadius.circular(24),
                                  boxShadow: [
                                    BoxShadow(
                                      color: AppColors.electricPurple.withValues(alpha: 0.4),
                                      blurRadius: 12,
                                      offset: const Offset(0, 4),
                                    ),
                                  ],
                                ),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.reply, color: Colors.white, size: 18),
                                    SizedBox(width: 8),
                                    Text(
                                      'Reply',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 14,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ── Static Progress Bar Segments ─────────────────────────────────────────
  // Past segments = grey (viewed), current = white solid, future = dark
  Widget _buildProgressSegments() {
    final total = widget.statuses.length;
    if (total == 0) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        children: List.generate(total, (i) {
          final isCurrent = i == _currentIndex;
          final isPast = i < _currentIndex;

          return Expanded(
            child: Container(
              height: 3,
              margin: const EdgeInsets.symmetric(horizontal: 2),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(4),
                color: isPast
                    ? Colors.grey.withValues(alpha: 0.5)
                    : isCurrent
                        ? Colors.white
                        : Colors.white12,
              ),
            ),
          );
        }),
      ),
    );
  }

  // ── User Info ──────────────────────────────────────────────────────────
  Widget _buildUserInfo(StatusModel status) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        VibeAvatar(
          avatar: status.userAvatar.isNotEmpty ? status.userAvatar : '👤',
          size: 36,
          fontSize: 16,
        ),
        const SizedBox(width: 8),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              status.username,
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
            ),
            if (status.createdAt != null)
              Text(
                _formatTime(status.createdAt!),
                style: const TextStyle(color: Colors.white60, fontSize: 10),
              ),
          ],
        ),
      ],
    );
  }

  String _formatTime(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }

  // ── Status View (Image / Video) ────────────────────────────────────────
  Widget _buildStatusView(StatusModel status) {
    final imageBytes = status.mediaUrl.startsWith('data:')
        ? base64Decode(status.mediaUrl.split(',').last)
        : null;
    final showVideo = status.mediaType == 'video' && _videoController != null && _isVideoInitialized;

    return Stack(
      fit: StackFit.expand,
      children: [
        if (showVideo)
          VideoPlayer(_videoController!)
        else if (_isVideoLoading)
          const Center(
            child: CircularProgressIndicator(color: Colors.white),
          )
        else if (imageBytes != null)
          Image.memory(
            imageBytes,
            fit: BoxFit.contain,
            errorBuilder: (_, __, ___) => const Center(
              child: Icon(Icons.broken_image, color: Colors.white24, size: 48),
            ),
          )
        else
          const Center(child: Icon(Icons.broken_image, color: Colors.white24, size: 48)),

        // Text overlay
        if (status.textOverlay.isNotEmpty)
          Center(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Text(
                status.textOverlay,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 28,
                  fontWeight: FontWeight.w900,
                  shadows: const [Shadow(color: Colors.black87, blurRadius: 8)],
                ),
              ),
            ),
          ),
      ],
    );
  }
}
