import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/search_provider.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/models/user_model.dart';
import '../../../shared/widgets/vibe_avatar.dart';

/// Dedicated screen for all pending friend requests (received & sent).
class FriendRequestsScreen extends ConsumerStatefulWidget {
  const FriendRequestsScreen({super.key});

  @override
  ConsumerState<FriendRequestsScreen> createState() => _FriendRequestsScreenState();
}

class _FriendRequestsScreenState extends ConsumerState<FriendRequestsScreen> {
  @override
  void initState() {
    super.initState();
    // Fresh load on every open
    Future.microtask(() {
      ref.read(searchProvider.notifier).loadRequests();
    });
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
                    onTap: () => Navigator.of(context).pop(),
                  ),
                  const SizedBox(width: 12),
                  Flexible(
                    child: const Text(
                      'FRIEND REQUESTS',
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
              const SizedBox(height: 20),

              Expanded(
                child: ListView(
                  children: [
                    // ── Incoming Requests ──────────────────────────
                    if (state.incomingRequests.isNotEmpty) ...[
                      const _SectionLabel('RECEIVED'),
                      const SizedBox(height: 8),
                      ...state.incomingRequests.map((user) => _RequestCard(
                            user: user,
                            type: _RequestType.incoming,
                            onAccept: () => notifier.acceptFriendRequest(user),
                            onDecline: () => notifier.rejectFriendRequest(user),
                          )),
                      const SizedBox(height: 24),
                    ] else ...[
                      const _SectionLabel('RECEIVED'),
                      const SizedBox(height: 8),
                      const _EmptyHint('No incoming requests'),
                      const SizedBox(height: 24),
                    ],

                    // ── Outgoing Requests ──────────────────────────
                    if (state.outgoingRequests.isNotEmpty) ...[
                      const _SectionLabel('SENT'),
                      const SizedBox(height: 8),
                      ...state.outgoingRequests.map((user) => _RequestCard(
                            user: user,
                            type: _RequestType.outgoing,
                            onCancel: () => notifier.rejectFriendRequest(user),
                          )),
                      const SizedBox(height: 24),
                    ] else ...[
                      const _SectionLabel('SENT'),
                      const SizedBox(height: 8),
                      const _EmptyHint('No outgoing requests'),
                    ],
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

enum _RequestType { incoming, outgoing }

// ── Request Card ────────────────────────────────────────────────────────────

class _RequestCard extends StatelessWidget {
  const _RequestCard({
    required this.user,
    required this.type,
    this.onAccept,
    this.onDecline,
    this.onCancel,
  });

  final VibeUser user;
  final _RequestType type;
  final VoidCallback? onAccept;
  final VoidCallback? onDecline;
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        decoration: BoxDecoration(
          color: type == _RequestType.incoming
              ? const Color(0xFF1B1D30)
              : const Color(0xFF1E2235),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: type == _RequestType.incoming
                ? AppColors.cyberPink
                : Colors.grey.shade700,
          ),
        ),
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            _AvatarCircle(avatar: user.avatar, size: 42),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(user.fullDisplayName,
                      style: const TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 15,
                          color: Colors.white)),
                  if (user.bio.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(user.bio,
                        style: const TextStyle(fontSize: 11, color: Colors.grey),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            if (type == _RequestType.incoming) ...[
              _ActionChip(label: 'Accept', color: AppColors.neonLime, onTap: onAccept ?? () {}),
              const SizedBox(width: 6),
              _ActionChip(label: 'Decline', color: Colors.grey, onTap: onDecline ?? () {}),
            ] else ...[
              _ActionChip(label: 'Cancel', color: Colors.grey, onTap: onCancel ?? () {}),
            ],
          ],
        ),
      ),
    );
  }
}

// ── Shared Widgets ──────────────────────────────────────────────────────────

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
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 12),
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
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        child: Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: color)),
      ),
      ),
    );
  }
}
