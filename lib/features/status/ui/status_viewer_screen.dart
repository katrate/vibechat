import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../shared/models/status_model.dart';
import '../../auth/providers/auth_provider.dart';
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

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex;
    _pageCtrl = PageController(initialPage: _currentIndex);
    _markViewed();
  }

  @override
  void dispose() {
    _pageCtrl.dispose();
    super.dispose();
  }

  void _markViewed() async {
    final status = widget.statuses[_currentIndex];
    final currentUser = ref.read(currentUserProvider);
    if (currentUser == null || status.userId == currentUser.uid) return;
    final repo = ref.read(statusRepositoryProvider);
    await repo.markAsViewed(status.id, currentUser.uid);
    ref.invalidate(friendStatusesProvider);
  }

  void _goBack() {
    if (_currentIndex > 0) {
      _pageCtrl.previousPage(duration: const Duration(milliseconds: 300), curve: Curves.easeInOut);
    }
  }

  void _goNext() {
    if (_currentIndex < widget.statuses.length - 1) {
      _pageCtrl.nextPage(duration: const Duration(milliseconds: 300), curve: Curves.easeInOut);
    } else {
      Navigator.of(context).pop();
    }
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
          } else {
            _goNext();
          }
        },
        child: Stack(
          children: [
            PageView.builder(
              controller: _pageCtrl,
              itemCount: widget.statuses.length,
              onPageChanged: (i) {
                setState(() => _currentIndex = i);
                _markViewed();
              },
              itemBuilder: (ctx, i) {
                final status = widget.statuses[i];
                return _buildStatusView(status);
              },
            ),
            Positioned(
              top: 48,
              left: 0, right: 0,
              child: _buildProgressBar(),
            ),
            Positioned(
              top: 60,
              left: 16,
              child: _buildUserInfo(widget.statuses[_currentIndex]),
            ),
            Positioned(
              top: 60,
              right: 16,
              child: GestureDetector(
                onTap: () => Navigator.of(context).pop(),
                child: const Icon(Icons.close, color: Colors.white, size: 28),
              ),
            ),
            if (widget.statuses[_currentIndex].userId == ref.read(currentUserProvider)?.uid)
              Positioned(
                bottom: 40,
                left: 0, right: 0,
                child: Center(
                  child: GestureDetector(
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
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildProgressBar() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        children: List.generate(widget.statuses.length, (i) {
          return Expanded(
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 2),
              height: 3,
              decoration: BoxDecoration(
                color: i <= _currentIndex ? Colors.white : Colors.white24,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          );
        }),
      ),
    );
  }

  Widget _buildUserInfo(StatusModel status) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 36, height: 36,
          decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFF1E293B)),
          child: Center(child: Text(status.userAvatar, style: const TextStyle(fontSize: 18))),
        ),
        const SizedBox(width: 8),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(status.username, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
            if (status.createdAt != null)
              Text(_formatTime(status.createdAt!), style: const TextStyle(color: Colors.white60, fontSize: 10)),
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

  Widget _buildStatusView(StatusModel status) {
    final imageBytes = status.mediaUrl.startsWith('data:')
        ? base64Decode(status.mediaUrl.split(',').last)
        : null;

    return Stack(
      fit: StackFit.expand,
      children: [
        if (imageBytes != null)
          Image.memory(imageBytes, fit: BoxFit.contain)
        else
          const Center(child: Text('Failed to load', style: TextStyle(color: Colors.white))),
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
