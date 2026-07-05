import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../providers/home_provider.dart';
import '../providers/unread_provider.dart';
import '../../auth/providers/auth_provider.dart';
import '../../chat/providers/chat_provider.dart';
import '../../chat/providers/group_provider.dart';
import '../../home/providers/group_unread_provider.dart';
import '../../status/providers/status_provider.dart';
import '../../status/data/status_repository.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/router/app_router.dart';
import '../../../core/services/realtime_sync_service.dart';
import '../../../core/services/presence_provider.dart';
import '../../../shared/models/contact_model.dart';
import '../../../shared/models/group_model.dart';
import '../../../shared/models/status_model.dart';
import '../../../shared/widgets/vibe_avatar.dart';
import '../../../shared/widgets/loading_indicator.dart';

enum _FriendFilter { all, unread, online }

/// Home screen — shows friends list and navigation to chat/search/settings.
/// Mirrors Android [VibeHomeScreen].
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  final _searchCtrl = TextEditingController();
  final _groupSearchCtrl = TextEditingController();
  _FriendFilter _filter = _FriendFilter.all;

  @override
  void dispose() {
    _searchCtrl.dispose();
    _groupSearchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(realtimeSyncProvider);
    final currentUser = ref.watch(currentUserProvider);
    final contactsAsync = ref.watch(contactsProvider);
    final incomingAsync = ref.watch(incomingRequestsProvider);
    final groupsAsync = ref.watch(myGroupsProvider);
    final friendStatusesAsync = ref.watch(friendStatusesProvider);
    final statusTotal = <String, int>{};
    final statusViewed = <String, int>{};
    for (final s in friendStatusesAsync.valueOrNull ?? []) {
      statusTotal[s.userId] = (statusTotal[s.userId] ?? 0) + 1;
      if (s.viewed) statusViewed[s.userId] = (statusViewed[s.userId] ?? 0) + 1;
    }

    return Scaffold(
      backgroundColor: AppColors.cosmicVoid,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── Header ──────────────────────────────────────────────
              Row(
                children: [
                  if (currentUser != null)
                    GestureDetector(
                      onTap: () => context.push(AppRoutes.myStatus),
                      child: _StatusRing(
                        hasStatus: ref.watch(hasActiveStatusProvider),
                        size: 40,
                        child: Container(
                          width: 40, height: 40,
                          decoration: BoxDecoration(
                            color: const Color(0xFF1E2235),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: ref.watch(hasActiveStatusProvider)
                                  ? AppColors.neonLime
                                  : Colors.white24,
                              width: 2,
                            ),
                          ),
                          child: ClipOval(
                            child: VibeAvatar(avatar: currentUser.avatar, size: 40, fontSize: 20),
                          ),
                        ),
                      ),
                    ),
                  if (currentUser != null) const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'VIBE SPACE',
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 28,
                            letterSpacing: 2,
                            color: Colors.white,
                            shadows: [Shadow(color: AppColors.electricPurple, blurRadius: 12)],
                          ),
                        ),
                        if (currentUser != null)
                          Row(
                            children: [
                              const Text('logged as ', style: TextStyle(fontSize: 11, color: Colors.grey)),
                              Flexible(
                                child: Text(
                                  currentUser.fullDisplayName,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: AppColors.neonLime,
                                  ),
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                  Row(
                    children: [
                      // Friend Requests button with badge
                      incomingAsync.whenData((requests) {
                        final count = requests.length;
                        return MouseRegion(
                          cursor: SystemMouseCursors.click,
                          child: GestureDetector(
                          onTap: () => context.push(AppRoutes.friendRequests),
                          child: Container(
                            width: 36,
                            height: 36,
                            decoration: const BoxDecoration(
                              color: Color(0xFF1E2235),
                              shape: BoxShape.circle,
                            ),
                            child: count > 0
                                ? Badge(
                                    label: Text(
                                      count.toString(),
                                      style: const TextStyle(fontSize: 9, fontWeight: FontWeight.bold),
                                    ),
                                    smallSize: 16,
                                    child: const Icon(Icons.person_add, color: AppColors.cyberPink, size: 18),
                                  )
                                : const Icon(Icons.person_add, color: Colors.grey, size: 18),
                          ),
                          ),
                        );
                      }).value ?? const _CircleIconButton(
                        icon: Icons.person_add,
                        iconColor: Colors.grey,
                        onTap: null,
                      ),
                      const SizedBox(width: 8),
                      _CircleIconButton(
                        icon: Icons.settings,
                        iconColor: AppColors.iceCyan,
                        onTap: () => context.push(AppRoutes.profileSettings),
                      ),
                      const SizedBox(width: 8),
                      // Create Group Button
                      MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: GestureDetector(
                          onTap: () => context.push(AppRoutes.createGroup),
                          child: Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: const Color(0xFF1B1D30),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: AppColors.neonLime.withValues(alpha: 0.6),
                              ),
                            ),
                            child: const Icon(Icons.group_add, color: AppColors.neonLime, size: 20),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 6),

              // ── Subtitle + Logout ────────────────────────────────────
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                    onTap: () => ref.read(authStateProvider.notifier).logout(),
                    child: Container(
                      decoration: BoxDecoration(
                        border: Border.all(color: AppColors.cyberPink.withValues(alpha: 0.5)),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      child: const Text(
                        'LOG OUT 💨',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w900,
                          color: AppColors.cyberPink,
                        ),
                      ),
                    ),
                  ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // ── Groups Section ────────────────────────────────────────
              groupsAsync.whenData((groups) {
                if (groups.isEmpty) return const SizedBox.shrink();

                final groupQuery = _groupSearchCtrl.text.trim().toLowerCase();
                final filteredGroups = groupQuery.isEmpty
                    ? groups
                    : groups.where((g) =>
                        g.name.toLowerCase().contains(groupQuery) ||
                        g.description.toLowerCase().contains(groupQuery)).toList();

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          '👥 GROUPS',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w900,
                            color: Colors.grey,
                            letterSpacing: 1,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _groupSearchCtrl,
                      style: const TextStyle(color: Colors.white, fontSize: 13),
                      decoration: InputDecoration(
                        hintText: 'Search groups...',
                        hintStyle: const TextStyle(color: Colors.white38, fontSize: 13),
                        prefixIcon: const Icon(Icons.search, color: Colors.white38, size: 16),
                        prefixIconConstraints: const BoxConstraints(minWidth: 30, minHeight: 16),
                        suffixIcon: _groupSearchCtrl.text.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.close, color: Colors.white38, size: 14),
                                onPressed: () {
                                  _groupSearchCtrl.clear();
                                  setState(() {});
                                },
                              )
                            : null,
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        filled: true,
                        fillColor: const Color(0xFF1B1D30),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide.none,
                        ),
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                    const SizedBox(height: 8),
                    filteredGroups.isEmpty
                        ? Padding(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            child: Center(
                              child: Text(
                                'No groups match "$groupQuery"',
                                style: const TextStyle(color: Colors.grey, fontSize: 12),
                              ),
                            ),
                          )
                        : SizedBox(
                            height: 80,
                            child: ListView.separated(
                              scrollDirection: Axis.horizontal,
                              itemCount: filteredGroups.length,
                              separatorBuilder: (_, __) => const SizedBox(width: 10),
                              itemBuilder: (context, i) {
                                final group = filteredGroups[i];
                                final unread = ref.watch(groupUnreadCountsProvider)[group.id] ?? 0;
                                return _GroupCard(
                                  group: group,
                                  unreadCount: unread,
                                  onTap: () {
                                    ref.read(groupChatProvider.notifier).selectGroup(group);
                                    context.push(AppRoutes.groupChat);
                                  },
                                );
                              },
                            ),
                          ),
                    const SizedBox(height: 14),
                  ],
                );
              }).value ?? const SizedBox.shrink(),

              // ── Friends Label ────────────────────────────────────────
              const Text(
                '✨ CHOOSE A FRIEND',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w900,
                  color: Colors.grey,
                  letterSpacing: 1,
                ),
              ),
              const SizedBox(height: 8),

              // ── Search Bar ───────────────────────────────────────────
              TextField(
                controller: _searchCtrl,
                style: const TextStyle(color: Colors.white, fontSize: 13),
                decoration: InputDecoration(
                  hintText: 'Search friends by name or tag...',
                  hintStyle: const TextStyle(color: Colors.white38, fontSize: 13),
                  prefixIcon: const Icon(Icons.search, color: Colors.white38, size: 18),
                  prefixIconConstraints: const BoxConstraints(minWidth: 36, minHeight: 16),
                  suffixIcon: _searchCtrl.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.close, color: Colors.white38, size: 16),
                          onPressed: () {
                            _searchCtrl.clear();
                            setState(() {});
                          },
                        )
                      : null,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  filled: true,
                  fillColor: const Color(0xFF1B1D30),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                ),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 8),

              // ── Filter Chips ─────────────────────────────────────────
              Row(
                children: [
                  _FilterChip(
                    label: 'All',
                    selected: _filter == _FriendFilter.all,
                    onTap: () => setState(() => _filter = _FriendFilter.all),
                  ),
                  const SizedBox(width: 6),
                  _FilterChip(
                    label: 'Unread',
                    selected: _filter == _FriendFilter.unread,
                    onTap: () => setState(() => _filter = _FriendFilter.unread),
                  ),
                  const SizedBox(width: 6),
                  _FilterChip(
                    label: 'Online',
                    selected: _filter == _FriendFilter.online,
                    onTap: () => setState(() => _filter = _FriendFilter.online),
                  ),
                ],
              ),
              const SizedBox(height: 8),

              // ── Friends List ─────────────────────────────────────────
              Expanded(
                child: contactsAsync.when(
                  loading: () => const VibeLoadingIndicator(),
                  error: (e, _) => Center(
                    child: Text('Error: $e', style: const TextStyle(color: AppColors.cyberPink)),
                  ),
                  data: (contacts) {
                    final onlineUids = ref.watch(presenceProvider);
                    final query = _searchCtrl.text.trim().toLowerCase();

                    final filtered = contacts.where((c) {
                      if (c.isPlaceholder) return true;
                      if (query.isNotEmpty &&
                          !c.name.toLowerCase().contains(query) &&
                          !c.uid.toLowerCase().contains(query)) return false;
                      if (_filter == _FriendFilter.unread) {
                        final count = ref.read(unreadCountsProvider)[c.name] ?? 0;
                        if (count == 0) return false;
                      }
                      if (_filter == _FriendFilter.online && !onlineUids.contains(c.uid)) return false;
                      return true;
                    }).toList();

                    if (filtered.isEmpty && query.isNotEmpty) {
                      return Center(
                        child: Text(
                          'No friends match "$query"',
                          style: const TextStyle(color: Colors.grey, fontSize: 13),
                        ),
                      );
                    }

                    final statusesByUser = <String, List<StatusModel>>{};
                    for (final s in friendStatusesAsync.valueOrNull ?? []) {
                      statusesByUser.putIfAbsent(s.userId, () => []).add(s);
                    }

                    return ListView.separated(
                      itemCount: filtered.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (context, i) {
                        final contact = filtered[i];
                        final unread = ref.watch(unreadCountsProvider)[contact.name] ?? 0;
                        final isOnline = onlineUids.contains(contact.uid);
                        final totalStatuses = statusTotal[contact.uid] ?? 0;
                        final viewedStatuses = statusViewed[contact.uid] ?? 0;
                        final friendStatuses = statusesByUser[contact.uid] ?? [];
                        return _ContactCard(
                          contact: contact,
                          unreadCount: unread,
                          isOnline: isOnline,
                          totalStatuses: totalStatuses,
                          viewedStatuses: viewedStatuses,
                          onTap: () {
                            ref.read(chatProvider.notifier).selectContact(contact);
                            context.push(AppRoutes.chat);
                          },
                          onStatusTap: totalStatuses > 0
                              ? () {
                                  // Immediately mark friend's statuses as viewed
                                  // locally so the ring turns grey on return.
                                  StatusRepository.markStatusesViewedLocally(
                                    friendStatuses.map((s) => s.id).toSet(),
                                  );
                                  context.push(AppRoutes.statusViewer, extra: {
                                    'statuses': friendStatuses,
                                    'initialIndex': 0,
                                  }).then((_) => ref.refresh(friendStatusesProvider));
                                }
                              : null,
                        );
                      },
                    );
                  },
                ),
              ),

            ],
          ),
        ),
      ),
    );
  }
}

// ── Group Card (horizontal scrollable) ─────────────────────────────────────

class _GroupCard extends StatelessWidget {
  const _GroupCard({required this.group, required this.onTap, this.unreadCount = 0});
  final VibeGroup group;
  final VoidCallback onTap;
  final int unreadCount;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 100,
          decoration: BoxDecoration(
            color: const Color(0xFF131524),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.neonLime.withOpacity(0.3)),
          ),
          padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(group.avatar, style: const TextStyle(fontSize: 26)),
                  const SizedBox(height: 2),
                  Text(
                    group.name,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    '${group.memberCount} members',
                    style: const TextStyle(color: Colors.grey, fontSize: 9),
                  ),
                ],
              ),
              if (unreadCount > 0)
                Positioned(
                  top: -4,
                  right: -4,
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: const BoxDecoration(
                      color: AppColors.cyberPink,
                      shape: BoxShape.circle,
                    ),
                    constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
                    child: Text(
                      unreadCount > 9 ? '9+' : '$unreadCount',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 9,
                        fontWeight: FontWeight.w900,
                      ),
                      textAlign: TextAlign.center,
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

// ── Contact Card ───────────────────────────────────────────────────────────

class _ContactCard extends StatelessWidget {
  const _ContactCard({required this.contact, required this.onTap, this.unreadCount = 0, this.isOnline = false, this.totalStatuses = 0, this.viewedStatuses = 0, this.onStatusTap});
  final Contact contact;
  final VoidCallback onTap;
  final int unreadCount;
  final bool isOnline;
  final int totalStatuses;
  final int viewedStatuses;
  final VoidCallback? onStatusTap;

  @override
  Widget build(BuildContext context) {
    if (contact.isPlaceholder) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            'No friends yet 🪐\nTap the search banner to find people!',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.grey[600], fontSize: 13, height: 1.5),
          ),
        ),
      );
    }

    final gradientColors = [AppColors.neonLime, AppColors.electricPurple];

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: const Color(0xFF131524),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: gradientColors.first.withValues(alpha: 0.5),
          ),
        ),
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            // Avatar with status ring
            GestureDetector(
              onTap: onStatusTap,
              child: _StatusRing(
                totalStatuses: totalStatuses,
                viewedStatuses: viewedStatuses,
                size: 50,
                child: Stack(
                  children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        color: AppColors.avatarBg,
                        shape: BoxShape.circle,
                        border: Border.all(color: gradientColors.first.withValues(alpha: 0.4), width: 1.5),
                      ),
                      child: ClipOval(
                        child: VibeAvatar(avatar: contact.avatar, size: 46, fontSize: 24),
                      ),
                    ),
                    if (unreadCount > 0)
                      Positioned(
                        right: -2,
                        top: -2,
                        child: Container(
                          padding: const EdgeInsets.all(4),
                          decoration: const BoxDecoration(
                            color: AppColors.cyberPink,
                            shape: BoxShape.circle,
                          ),
                          constraints: const BoxConstraints(minWidth: 20, minHeight: 20),
                          child: Text(
                            unreadCount > 9 ? '9+' : '$unreadCount',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.w900,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 14),
            // Info
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          contact.name,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 15,
                            color: Colors.white,
                          ),
                        ),
                      ),
                      if (isOnline) ...[
                        const SizedBox(width: 6),
                        Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(
                            color: AppColors.neonLime,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          decoration: BoxDecoration(
                            color: AppColors.electricPurple,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                          child: const Text(
                            'ONLINE',
                            style: TextStyle(fontSize: 8, fontWeight: FontWeight.w900, color: Colors.white),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    contact.bio,
                    style: const TextStyle(fontSize: 11, color: Colors.grey),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            const Icon(Icons.play_arrow, color: AppColors.neonLime, size: 20),
          ],
        ),
      ),
      ),
    );
  }
}

// ── Status Ring (segmented Instagram-style ring) ─────────────────────────

class _StatusRing extends StatelessWidget {
  const _StatusRing({
    required this.size,
    required this.child,
    this.hasStatus = false,
    this.totalStatuses = 0,
    this.viewedStatuses = 0,
  });

  final double size;
  final Widget child;
  final bool hasStatus;
  final int totalStatuses;
  final int viewedStatuses;

  @override
  Widget build(BuildContext context) {
    if (totalStatuses > 0) {
      return SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: _SegmentedRingPainter(
            total: totalStatuses,
            viewed: viewedStatuses,
          ),
          child: Padding(
            padding: const EdgeInsets.all(2),
            child: child,
          ),
        ),
      );
    }
    if (!hasStatus) return child;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: AppColors.neonLime, width: 2.5),
      ),
      padding: const EdgeInsets.all(2),
      child: child,
    );
  }
}

class _SegmentedRingPainter extends CustomPainter {
  _SegmentedRingPainter({required this.total, required this.viewed});
  final int total;
  final int viewed;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    const strokeWidth = 3.0;
    final radius = (size.width - strokeWidth) / 2;
    const gap = 0.04;
    final sweep = (2 * pi - gap * total) / total;
    const startOffset = -pi / 2;

    for (int i = 0; i < total; i++) {
      final start = startOffset + i * (sweep + gap);
      final color = i < viewed
          ? Colors.grey.withValues(alpha: 0.5)
          : AppColors.neonLime;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        start,
        sweep,
        false,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = strokeWidth
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(_SegmentedRingPainter old) =>
    old.total != total || old.viewed != viewed;
}

// ── Filter Chip ────────────────────────────────────────────────────────────

class _FilterChip extends StatelessWidget {
  const _FilterChip({required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(
          color: selected ? AppColors.electricPurple : const Color(0xFF1B1D30),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? AppColors.electricPurple : Colors.white24,
            width: 1,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w900,
            color: selected ? Colors.white : Colors.grey,
          ),
        ),
      ),
    );
  }
}

// ── Circle Icon Button ─────────────────────────────────────────────────────

class _CircleIconButton extends StatelessWidget {
  const _CircleIconButton({required this.icon, required this.onTap, this.iconColor = Colors.white});
  final IconData icon;
  final VoidCallback? onTap;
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
        decoration: const BoxDecoration(color: Color(0xFF1E2235), shape: BoxShape.circle),
        child: Icon(icon, color: iconColor, size: 18),
      ),
      ),
    );
  }
}
