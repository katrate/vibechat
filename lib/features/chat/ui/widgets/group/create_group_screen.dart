import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'dart:convert';
import '../../../providers/group_provider.dart';
import '../../../../home/providers/home_provider.dart';
import '../../../../auth/providers/auth_provider.dart';
import '../../../../../core/theme/app_colors.dart';
import '../../../../../shared/models/contact_model.dart';
import '../../../../../shared/widgets/vibe_avatar.dart';

/// Multi-step screen for creating a new chat group.
/// Step 1: Select friends
/// Step 2: Name & description
/// Step 3: Choose profile photo (optional)
class CreateGroupScreen extends ConsumerStatefulWidget {
  const CreateGroupScreen({super.key});

  @override
  ConsumerState<CreateGroupScreen> createState() => _CreateGroupScreenState();
}

class _CreateGroupScreenState extends ConsumerState<CreateGroupScreen> {
  int _currentStep = 0;
  
  // Step 1: Selected friends
  final Set<Contact> _selectedFriends = {};
  
  // Step 2: Group info
  final _nameCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  
  // Step 3: Avatar
  String _avatar = '👥';
  String? _customAvatarBase64;
  
  bool _isCreating = false;

  final PageController _pageCtrl = PageController();

  @override
  void dispose() {
    _nameCtrl.dispose();
    _descCtrl.dispose();
    _pageCtrl.dispose();
    super.dispose();
  }

  void _goToStep(int step) {
    if (step < 0 || step > 2) return;
    setState(() => _currentStep = step);
    _pageCtrl.animateToPage(
      step,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeInOut,
    );
  }

  Future<void> _createGroup() async {
    if (_selectedFriends.isEmpty) return;
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) return;

    setState(() => _isCreating = true);

    final currentUser = ref.read(currentUserProvider);
    if (currentUser == null) return;

    final repo = ref.read(groupRepositoryProvider);
    final avatar = _customAvatarBase64 ?? _avatar;

    final group = await repo.createGroup(
      name: name,
      description: _descCtrl.text.trim(),
      avatar: avatar,
      createdBy: currentUser.uid,
      memberUids: _selectedFriends.map((c) => c.uid).toList(),
    );

    if (group != null && mounted) {
      ref.invalidate(myGroupsProvider);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Group created! 🎉'),
          backgroundColor: AppColors.neonLime,
        ),
      );
      context.pop();
    } else if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Failed to create group'),
          backgroundColor: Colors.redAccent,
        ),
      );
    }

    if (mounted) setState(() => _isCreating = false);
  }

  Future<void> _pickImage() async {
    final picker = ImagePicker();
    final xFile = await picker.pickImage(source: ImageSource.gallery);
    if (xFile == null) return;
    final bytes = await xFile.readAsBytes();
    setState(() {
      _customAvatarBase64 = base64Encode(bytes);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.cosmicVoid,
      appBar: AppBar(
        backgroundColor: AppColors.cosmicVoid,
        leading: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            onTap: () {
              if (_currentStep > 0) {
                _goToStep(_currentStep - 1);
              } else {
                context.pop();
              }
            },
            child: const Icon(Icons.arrow_back, color: AppColors.neonLime),
          ),
        ),
        title: Text(
          _stepTitle(),
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
            fontSize: 18,
          ),
        ),
        centerTitle: true,
      ),
      body: Column(
        children: [
          // Step indicators
          _buildStepIndicator(),
          Expanded(
            child: PageView(
              controller: _pageCtrl,
              physics: const NeverScrollableScrollPhysics(),
              children: [
                _buildSelectFriendsStep(),
                _buildNameDescStep(),
                _buildAvatarStep(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _stepTitle() {
    switch (_currentStep) {
      case 0: return 'Add Members';
      case 1: return 'Group Info';
      case 2: return 'Group Photo';
      default: return 'Create Group';
    }
  }

  Widget _buildStepIndicator() {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 24),
      child: Row(
        children: List.generate(3, (i) {
          final isActive = i <= _currentStep;
          final isCurrent = i == _currentStep;
          return Expanded(
            child: Row(
              children: [
                if (i > 0)
                  Expanded(
                    child: Container(
                      height: 2,
                      color: isActive ? AppColors.neonLime : Colors.white24,
                    ),
                  ),
                Container(
                  width: isCurrent ? 32 : 24,
                  height: isCurrent ? 32 : 24,
                  decoration: BoxDecoration(
                    color: isActive ? AppColors.neonLime : Colors.white12,
                    shape: BoxShape.circle,
                  ),
                  child: Center(
                    child: Text(
                      '${i + 1}',
                      style: TextStyle(
                        color: isActive ? Colors.black : Colors.white54,
                        fontWeight: FontWeight.bold,
                        fontSize: isCurrent ? 14 : 12,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        }),
      ),
    );
  }

  // ── Step 1: Select Friends ─────────────────────────────────────────────

  Widget _buildSelectFriendsStep() {
    final contactsAsync = ref.watch(contactsProvider);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
          child: Text(
            'Select friends to add to this group',
            style: TextStyle(color: Colors.grey[400], fontSize: 13),
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: contactsAsync.when(
            loading: () => const Center(child: CircularProgressIndicator(strokeWidth: 2)),
            error: (e, _) => Center(
              child: Text('Error: $e', style: const TextStyle(color: AppColors.cyberPink)),
            ),
            data: (contacts) {
              final realContacts = contacts.where((c) => !c.isPlaceholder).toList();
              if (realContacts.isEmpty) {
                return Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text('No friends yet 🪐', style: TextStyle(color: Colors.grey, fontSize: 16)),
                      const SizedBox(height: 8),
                      Text(
                        'Add some friends first before creating a group!',
                        style: TextStyle(color: Colors.grey[600], fontSize: 12),
                      ),
                    ],
                  ),
                );
              }
              return ListView.builder(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: realContacts.length,
                itemBuilder: (context, i) {
                  final contact = realContacts[i];
                  final isSelected = _selectedFriends.contains(contact);
                  return MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      onTap: () {
                        setState(() {
                          if (isSelected) {
                            _selectedFriends.remove(contact);
                          } else {
                            _selectedFriends.add(contact);
                          }
                        });
                      },
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? AppColors.electricPurple.withOpacity(0.2)
                              : const Color(0xFF131524),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: isSelected ? AppColors.neonLime : const Color(0xFF1E293B),
                            width: isSelected ? 2 : 1,
                          ),
                        ),
                        padding: const EdgeInsets.all(12),
                        child: Row(
                          children: [
                            VibeAvatar(avatar: contact.avatar, size: 40, fontSize: 20),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    contact.name,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 14,
                                      color: Colors.white,
                                    ),
                                  ),
                                  Text(
                                    contact.bio,
                                    style: const TextStyle(fontSize: 11, color: Colors.grey),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                            if (isSelected)
                              const Icon(Icons.check_circle, color: AppColors.neonLime, size: 24)
                            else
                              Container(
                                width: 24,
                                height: 24,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(color: Colors.white24),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
        // Bottom bar with count + next button
        Container(
          padding: const EdgeInsets.all(16),
          decoration: const BoxDecoration(
            border: Border(top: BorderSide(color: Color(0xFF1E293B))),
          ),
          child: Row(
            children: [
              Text(
                '${_selectedFriends.length} selected',
                style: TextStyle(
                  color: _selectedFriends.isEmpty ? Colors.grey : Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const Spacer(),
              _ActionButton(
                label: _selectedFriends.isEmpty ? 'Select friends first' : 'Next →',
                enabled: _selectedFriends.isNotEmpty,
                onTap: () => _goToStep(1),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ── Step 2: Name & Description ─────────────────────────────────────────

  Widget _buildNameDescStep() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Name your group',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _nameCtrl,
            onChanged: (_) => setState(() {}),
            style: const TextStyle(color: Colors.white, fontSize: 14),
            decoration: InputDecoration(
              hintText: 'e.g. The Vibe Squad',
              hintStyle: const TextStyle(color: Colors.grey),
              filled: true,
              fillColor: const Color(0xFF1E293B),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: 24),
          const Text(
            'Description (optional)',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _descCtrl,
            maxLines: 3,
            style: const TextStyle(color: Colors.white, fontSize: 14),
            decoration: InputDecoration(
              hintText: 'What is this group about?',
              hintStyle: const TextStyle(color: Colors.grey),
              filled: true,
              fillColor: const Color(0xFF1E293B),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: 32),
          // Selected members preview
          if (_selectedFriends.isNotEmpty) ...[
            const Text(
              'Members:',
              style: TextStyle(color: Colors.grey, fontSize: 12, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _selectedFriends.map((c) => Chip(
                avatar: VibeAvatar(avatar: c.avatar, size: 20, fontSize: 12),
                label: Text(
                  c.name.split('#').first,
                  style: const TextStyle(color: Colors.white, fontSize: 12),
                ),
                backgroundColor: const Color(0xFF1E293B),
                deleteIcon: const Icon(Icons.close, size: 14, color: Colors.white54),
                onDeleted: () {
                  setState(() => _selectedFriends.remove(c));
                },
              )).toList(),
            ),
          ],
          const SizedBox(height: 24),
          Row(
            children: [
              Expanded(
                child: _ActionButton(
                  label: '← Back',
                  enabled: true,
                  onTap: () => _goToStep(0),
                  isSecondary: true,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _ActionButton(
                  label: _nameCtrl.text.trim().isEmpty ? 'Enter a name' : 'Next →',
                  enabled: _nameCtrl.text.trim().isNotEmpty,
                  onTap: () => _goToStep(2),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ── Step 3: Avatar ─────────────────────────────────────────────────────

  Widget _buildAvatarStep() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          const Text(
            'Choose a group photo',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
          ),
          const SizedBox(height: 8),
          Text(
            '(Optional)',
            style: TextStyle(color: Colors.grey[500], fontSize: 13),
          ),
          const SizedBox(height: 32),

          // Avatar preview
          GestureDetector(
            onTap: _pickImage,
            child: Container(
              width: 120,
              height: 120,
              decoration: BoxDecoration(
                color: const Color(0xFF1E293B),
                shape: BoxShape.circle,
                border: Border.all(color: AppColors.electricPurple, width: 2),
              ),
              child: ClipOval(
                child: _customAvatarBase64 != null
                    ? Image.memory(
                        base64Decode(_customAvatarBase64!),
                        fit: BoxFit.cover,
                        width: 120,
                        height: 120,
                      )
                    : Center(
                        child: Text(
                          _avatar,
                          style: const TextStyle(fontSize: 48),
                        ),
                      ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: _pickImage,
            child: const Text(
              'Upload from gallery',
              style: TextStyle(color: AppColors.iceCyan),
            ),
          ),

          const SizedBox(height: 24),

          // Emoji avatar options
          const Text(
            'Or pick an emoji:',
            style: TextStyle(color: Colors.grey, fontSize: 12),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              '👥', '🎮', '🌟', '🔥', '💬', '🎯', '🚀', 
              '🌈', '🎸', '👑', '💎', '🎪', '🍕', '⚡',
              '🦄', '🎨', '🌺', '👾', '🪐', '🎭',
            ].map((emoji) {
              final isSelected = _avatar == emoji && _customAvatarBase64 == null;
              return GestureDetector(
                onTap: () {
                  setState(() {
                    _avatar = emoji;
                    _customAvatarBase64 = null;
                  });
                },
                child: Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: isSelected ? AppColors.electricPurple.withOpacity(0.3) : const Color(0xFF1E293B),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: isSelected ? AppColors.neonLime : Colors.transparent,
                      width: 2,
                    ),
                  ),
                  child: Center(
                    child: Text(emoji, style: const TextStyle(fontSize: 22)),
                  ),
                ),
              );
            }).toList(),
          ),

          const SizedBox(height: 32),

          Row(
            children: [
              Expanded(
                child: _ActionButton(
                  label: '← Back',
                  enabled: true,
                  onTap: () => _goToStep(1),
                  isSecondary: true,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _ActionButton(
                  label: _isCreating ? 'Creating...' : 'Create Group ✨',
                  enabled: !_isCreating,
                  onTap: _createGroup,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ── Action Button ─────────────────────────────────────────────────────────

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.label,
    required this.enabled,
    required this.onTap,
    this.isSecondary = false,
  });

  final String label;
  final bool enabled;
  final VoidCallback onTap;
  final bool isSecondary;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      child: GestureDetector(
        onTap: enabled ? onTap : null,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          decoration: BoxDecoration(
            color: isSecondary
                ? Colors.transparent
                : (enabled ? AppColors.neonLime : Colors.white12),
            borderRadius: BorderRadius.circular(12),
            border: isSecondary
                ? Border.all(color: Colors.white24)
                : null,
          ),
          child: Text(
            label,
            style: TextStyle(
              color: isSecondary
                  ? Colors.white
                  : (enabled ? Colors.black : Colors.white38),
              fontWeight: FontWeight.bold,
              fontSize: 13,
            ),
          ),
        ),
      ),
    );
  }
}
