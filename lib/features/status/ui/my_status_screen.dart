import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/models/status_model.dart';
import '../../../shared/widgets/vibe_avatar.dart';
import '../../auth/providers/auth_provider.dart';
import '../providers/status_provider.dart';

class MyStatusScreen extends ConsumerStatefulWidget {
  const MyStatusScreen({super.key});

  @override
  ConsumerState<MyStatusScreen> createState() => _MyStatusScreenState();
}

class _MyStatusScreenState extends ConsumerState<MyStatusScreen> {
  @override
  void initState() {
    super.initState();
    // Defer invalidation to after the first frame to avoid calling
    // dependOnInheritedWidgetOfExactType before initState completes.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.invalidate(myStatusesProvider);
    });
  }

  void _deleteStatus(StatusModel status) {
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
            },
            child: const Text('Delete', style: TextStyle(color: AppColors.cyberPink, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final myStatusesAsync = ref.watch(myStatusesProvider);
    final currentUser = ref.watch(currentUserProvider);

    return Scaffold(
      backgroundColor: AppColors.cosmicVoid,
      appBar: AppBar(
        backgroundColor: AppColors.cosmicVoid,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => context.pop(),
        ),
        title: Row(
          children: [
            VibeAvatar(avatar: currentUser?.avatar ?? '👾', size: 32, fontSize: 18),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'My Status',
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
                ),
                Text(
                  'Tap to view or delete',
                  style: TextStyle(color: Colors.white.withValues(alpha: 0.5), fontSize: 11),
                ),
              ],
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.add_circle_outline, color: AppColors.neonLime, size: 26),
            onPressed: () async {
              await context.push(AppRoutes.statusCreate);
              ref.invalidate(myStatusesProvider);
            },
          ),
        ],
      ),
      body: myStatusesAsync.when(
        loading: () => const Center(child: CircularProgressIndicator(color: AppColors.neonLime)),
        error: (e, _) => Center(
          child: Text('Error: $e', style: const TextStyle(color: AppColors.cyberPink)),
        ),
        data: (statuses) {
          if (statuses.isEmpty) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 80, height: 80,
                    decoration: BoxDecoration(
                      color: const Color(0xFF1B1D30),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: const Icon(Icons.music_note, color: AppColors.neonLime, size: 36),
                  ),
                  const SizedBox(height: 20),
                  const Text(
                    'No statuses yet',
                    style: TextStyle(color: Colors.white70, fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Share a photo or video to your status',
                    style: TextStyle(color: Colors.grey, fontSize: 13),
                  ),
                  const SizedBox(height: 24),
                  GestureDetector(
                    onTap: () async {
                      await context.push(AppRoutes.statusCreate);
                      ref.invalidate(myStatusesProvider);
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 14),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(colors: [AppColors.electricPurple, AppColors.cyberPink]),
                        borderRadius: BorderRadius.circular(24),
                      ),
                      child: const Text(
                        'Add Your First Status',
                        style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
                      ),
                    ),
                  ),
                ],
              ),
            );
          }

          // Sort: most recent first
          final sorted = List<StatusModel>.from(statuses)
            ..sort((a, b) => (b.createdAt ?? DateTime(0)).compareTo(a.createdAt ?? DateTime(0)));

          return Column(
            children: [
              // ── Expired / Active info ───────────────────────────────────
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Row(
                  children: [
                    Container(
                      width: 8, height: 8,
                      decoration: const BoxDecoration(
                        color: AppColors.neonLime,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${sorted.length} active ${sorted.length == 1 ? 'status' : 'statuses'}',
                      style: const TextStyle(color: Colors.white70, fontSize: 13, fontWeight: FontWeight.w600),
                    ),
                    const Spacer(),
                    Text(
                      'Expires in 24h',
                      style: TextStyle(color: Colors.white.withValues(alpha: 0.35), fontSize: 11),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),

              // ── Status Grid ─────────────────────────────────────────────
              Expanded(
                child: GridView.builder(
                  padding: const EdgeInsets.all(12),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 3,
                    crossAxisSpacing: 10,
                    mainAxisSpacing: 10,
                    childAspectRatio: 0.75,
                  ),
                  itemCount: sorted.length,
                  itemBuilder: (ctx, i) {
                    final status = sorted[i];
                    return _StatusGridItem(
                      status: status,
                      onTap: () {
                        context.push(AppRoutes.statusViewer, extra: {
                          'statuses': sorted,
                          'initialIndex': i,
                        }).then((_) => ref.invalidate(myStatusesProvider));
                      },
                      onDelete: () => _deleteStatus(status),
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _StatusGridItem extends StatelessWidget {
  const _StatusGridItem({
    required this.status,
    required this.onTap,
    required this.onDelete,
  });

  final StatusModel status;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: const Color(0xFF131524),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: status.viewed ? Colors.white12 : AppColors.neonLime.withValues(alpha: 0.4),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Media preview
            if (status.mediaUrl.startsWith('data:'))
              Image.memory(
                base64Decode(status.mediaUrl.split(',').last),
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => const Center(
                  child: Icon(Icons.broken_image, color: Colors.white24, size: 32),
                ),
              )
            else
              const Center(child: Icon(Icons.image, color: Colors.white24, size: 32)),

            // Media type badge
            if (status.mediaType == 'video')
              Positioned(
                top: 6,
                right: 6,
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: const BoxDecoration(
                    color: Colors.black54,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.videocam, color: Colors.white, size: 14),
                ),
              ),

            // View count badge
            if (status.viewCount > 0)
              Positioned(
                bottom: 6,
                left: 6,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.black54,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '👁 ${status.viewCount}',
                    style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                  ),
                ),
              ),

            // Delete button (top-left)
            Positioned(
              top: 4,
              left: 4,
              child: GestureDetector(
                onTap: onDelete,
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: Colors.black54,
                    shape: BoxShape.circle,
                    border: Border.all(color: AppColors.cyberPink.withValues(alpha: 0.6), width: 1),
                  ),
                  child: const Icon(Icons.delete_outline, color: AppColors.cyberPink, size: 16),
                ),
              ),
            ),

            // Text overlay indicator
            if (status.textOverlay.isNotEmpty)
              Positioned(
                bottom: 6,
                right: 6,
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: const BoxDecoration(
                    color: Colors.black54,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.text_fields, color: Colors.white, size: 14),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
