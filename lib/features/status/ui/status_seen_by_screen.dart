import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_colors.dart';
import '../providers/status_provider.dart';

class StatusSeenByScreen extends ConsumerWidget {
  const StatusSeenByScreen({super.key, required this.statusId});

  final int statusId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final viewsAsync = ref.watch(statusViewsProvider(statusId));

    return Scaffold(
      backgroundColor: AppColors.cosmicVoid,
      appBar: AppBar(
        backgroundColor: AppColors.cosmicVoid,
        title: const Text('Seen by', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: viewsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('$e', style: const TextStyle(color: AppColors.cyberPink))),
        data: (views) {
          if (views.isEmpty) {
            return const Center(
              child: Text('No one has seen this yet', style: TextStyle(color: Colors.grey, fontSize: 14)),
            );
          }
          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: views.length,
            itemBuilder: (ctx, i) {
              final v = views[i];
              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFF131524),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 40, height: 40,
                      decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFF1E293B)),
                      child: Center(child: Text(v.viewerAvatar, style: const TextStyle(fontSize: 20))),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(v.viewerName, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                    ),
                    if (v.viewedAt != null)
                      Text(
                        _formatTime(v.viewedAt!),
                        style: const TextStyle(color: Colors.grey, fontSize: 11),
                      ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }

  String _formatTime(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }
}
