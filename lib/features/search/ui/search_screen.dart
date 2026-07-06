import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../providers/search_provider.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/models/user_model.dart';
import '../../../shared/widgets/vibe_avatar.dart';
import '../../../shared/widgets/loading_indicator.dart';

/// Search screen — find users and manage friend requests.
/// Mirrors Android [VibeSearchScreen] composable.
class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final _queryCtrl = TextEditingController();

  @override
  void dispose() {
    _queryCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(searchProvider);
    final notifier = ref.read(searchProvider.notifier);

    return Scaffold(
      backgroundColor: AppColors.cosmicVoid,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── Header ───────────────────────────────────────────
              Row(
                children: [
                  _CircleBtn(
                    icon: Icons.arrow_back,
                    iconColor: AppColors.neonLime,
                    onTap: () {
                      if (context.canPop()) {
                        context.pop();
                      } else {
                        context.go('/home');
                      }
                    },
                  ),
                  const SizedBox(width: 12),
                  Flexible(
                    child: const Text(
                      'FIND FRIENDS',
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 22,
                        color: Colors.white,
                        shadows: [Shadow(color: AppColors.electricPurple, blurRadius: 8)],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // ── Search Field ─────────────────────────────────────
              TextField(
                controller: _queryCtrl,
                onChanged: notifier.searchPeople,
                style: const TextStyle(color: Colors.white, fontSize: 14),
                decoration: InputDecoration(
                  hintText: 'Search by username or #tag...',
                  hintStyle: const TextStyle(color: Colors.grey),
                  prefixIcon: const Icon(Icons.search, color: AppColors.neonLime),
                  filled: true,
                  fillColor: const Color(0xFF1E293B),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              const SizedBox(height: 16),

              Expanded(
                child: ListView(
                  children: [
                    // ── Search Results ─────────────────────────────
                    const _SectionLabel('⚡ FOUND IN VIBE METAVERSE'),
                    const SizedBox(height: 8),

                    if (state.isLoading)
                      const Padding(
                        padding: EdgeInsets.all(24),
                        child: VibeLoadingIndicator(),
                      )
                    else if (state.query.trim().isEmpty)
                      const _EmptyHint(
                        'Type in search box to find people by username or exact #tag fr fr! 📻💅',
                      )
                    else if (state.results.isEmpty)
                      const _EmptyHint('Aww flop, no one has this vibe yet! 🥀')
                    else
                      ...state.results.map((user) => _SearchResultCard(
                            user: user,
                            onSendRequest: () => notifier.sendFriendRequest(user),
                            onAccept: () => notifier.acceptFriendRequest(user),
                            onDecline: () => notifier.rejectFriendRequest(user),
                            onCancelRequest: () => notifier.cancelFriendRequest(user),
                          )),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Reusable sub-widgets ───────────────────────────────────────────────────

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.label, {this.color = Colors.grey});
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      style: TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w900,
        color: color,
        letterSpacing: 0.8,
      ),
    );
  }
}

class _EmptyHint extends StatelessWidget {
  const _EmptyHint(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
      child: Center(
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: const TextStyle(color: Colors.grey, fontSize: 12),
        ),
      ),
    );
  }
}

class _SearchResultCard extends StatelessWidget {
  const _SearchResultCard({
    required this.user,
    required this.onSendRequest,
    this.onAccept,
    this.onDecline,
    this.onCancelRequest,
  });
  final VibeUser user;
  final VoidCallback onSendRequest;
  final VoidCallback? onAccept;
  final VoidCallback? onDecline;
  final VoidCallback? onCancelRequest;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        decoration: BoxDecoration(
          color: const Color(0xFF131524),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFF1E293B)),
        ),
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            _AvatarCircle(avatar: user.avatar, size: 42, bgColor: const Color(0xFF1E2235)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(user.fullDisplayName,
                      style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15, color: Colors.white)),
                  Text(user.bio,
                      style: const TextStyle(fontSize: 11, color: Colors.grey),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis),
                ],
              ),
            ),
            _StatusBadge(
              status: user.friendStatus,
              onSend: onSendRequest,
              onAccept: onAccept,
              onDecline: onDecline,
              onCancel: onCancelRequest,
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({
    required this.status,
    required this.onSend,
    this.onAccept,
    this.onDecline,
    this.onCancel,
  });
  final String status;
  final VoidCallback onSend;
  final VoidCallback? onAccept;
  final VoidCallback? onDecline;
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) {
    switch (status) {
      case 'ACCEPTED':
        return Container(
          decoration: BoxDecoration(color: AppColors.neonLime, borderRadius: BorderRadius.circular(12)),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: const Text('FRIEND 💚',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Colors.black)),
        );
      case 'RECEIVED':
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _ActionChip(label: 'Accept 💅', color: AppColors.neonLime, onTap: onAccept ?? () {}),
            const SizedBox(width: 4),
            _ActionChip(label: 'Decline 💨', color: Colors.grey, onTap: onDecline ?? () {}),
          ],
        );
      case 'SENT':
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              decoration: BoxDecoration(
                color: const Color(0xFF1E2235),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.grey),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: const Text('SENT ⏳',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Colors.grey)),
            ),
            const SizedBox(width: 4),
            _ActionChip(label: 'Cancel ✕', color: Colors.redAccent, onTap: onCancel ?? () {}),
          ],
        );
      default:
        return MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
          onTap: onSend,
          child: Container(
            decoration: BoxDecoration(color: AppColors.electricPurple, borderRadius: BorderRadius.circular(12)),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: const Text('VIBE ⚡',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Colors.white)),
          ),
        ),
        );
    }
  }
}

class _CircleBtn extends StatelessWidget {
  const _CircleBtn({required this.icon, required this.onTap, this.iconColor = Colors.white});
  final IconData icon;
  final VoidCallback onTap;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
      onTap: onTap,
      child: Container(
        width: 36,
        height: 36,
        decoration: const BoxDecoration(color: Color(0xFF1E293B), shape: BoxShape.circle),
        child: Icon(icon, color: iconColor, size: 18),
      ),
      ),
    );
  }
}

class _AvatarCircle extends StatelessWidget {
  const _AvatarCircle({required this.avatar, required this.size, this.bgColor = const Color(0xFF1E2235)});
  final String avatar;
  final double size;
  final Color bgColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: bgColor, shape: BoxShape.circle),
      child: ClipOval(child: VibeAvatar(avatar: avatar, size: size, fontSize: size * 0.5)),
    );
  }
}

class _ActionChip extends StatelessWidget {
  const _ActionChip({required this.label, required this.color, required this.onTap});
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          border: Border.all(color: color),
          borderRadius: BorderRadius.circular(4),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: color)),
      ),
      ),
    );
  }
}
