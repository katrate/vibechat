import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../providers/profile_provider.dart';
import '../../auth/providers/auth_provider.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/constants/app_constants.dart';
import '../../../shared/models/user_model.dart';
import '../../../shared/widgets/vibe_avatar.dart';
import '../../../shared/widgets/loading_indicator.dart';

/// Profile settings screen — change avatar, username, bio, password.
/// Mirrors Android [SupabaseSettingsScreen] composable.
class ProfileSettingsScreen extends ConsumerStatefulWidget {
  const ProfileSettingsScreen({super.key});

  @override
  ConsumerState<ProfileSettingsScreen> createState() => _ProfileSettingsScreenState();
}

class _ProfileSettingsScreenState extends ConsumerState<ProfileSettingsScreen> {
  final _usernameCtrl = TextEditingController();
  final _bioCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  String _selectedAvatar = kDefaultAvatar;
  bool _initialized = false;

  @override
  void dispose() {
    _usernameCtrl.dispose();
    _bioCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  void _init(VibeUser? user) {
    if (_initialized || user == null) return;
    _initialized = true;
    _usernameCtrl.text = user.username;
    _bioCtrl.text = user.bio;
    _selectedAvatar = user.avatar;
  }

  Future<void> _pickPhoto() async {
    final picker = ImagePicker();
    final xFile = await picker.pickImage(source: ImageSource.gallery);
    if (xFile == null) return;
    final currentUser = ref.read(currentUserProvider);
    if (currentUser == null) return;

    final bytes = await xFile.readAsBytes();

    // Try uploading to Supabase Storage first
    try {
      final storagePath = '${currentUser.uid}/avatar.jpg';
      await Supabase.instance.client.storage.from('avatars').uploadBinary(
        storagePath,
        bytes,
        fileOptions: const FileOptions(upsert: true, contentType: 'image/jpeg'),
      );
      final url = Supabase.instance.client.storage.from('avatars').getPublicUrl(storagePath);
      if (mounted) setState(() => _selectedAvatar = url);
      return;
    } catch (_) {
      // Fall back to data URI (works on all platforms, no bucket needed)
      final b64 = base64Encode(bytes);
      if (mounted) setState(() => _selectedAvatar = 'data:image/jpeg;base64,$b64');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Photo saved inline. Create avatars bucket in Supabase dashboard for uploaded avatars.'),
            backgroundColor: Colors.orangeAccent,
          ),
        );
      }
    }
  }

  void _save() {
    ref.read(profileProvider.notifier).updateProfile(
          newUsername: _usernameCtrl.text.trim(),
          newBio: _bioCtrl.text.trim(),
          newAvatar: _selectedAvatar,
          newPassword: _passwordCtrl.text.trim().isEmpty ? null : _passwordCtrl.text.trim(),
        );
  }

  @override
  Widget build(BuildContext context) {
    final currentUser = ref.watch(currentUserProvider);
    final profileState = ref.watch(profileProvider);
    _init(currentUser);

    // Navigate back on success
    ref.listen<ProfileState>(profileProvider, (_, next) {
      if (next.successMessage != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(next.successMessage!),
            backgroundColor: AppColors.electricPurple,
          ),
        );
        // Use the navigator reference captured before the async gap
        final nav = Navigator.of(context);
        Future.delayed(const Duration(milliseconds: 600), () {
          if (mounted) nav.pop();
        });
      }
    });

    return Scaffold(
      backgroundColor: AppColors.cosmicVoid,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── Header ──────────────────────────────────────────
              Row(
                children: [
                  _CircleBtn(
                    icon: Icons.arrow_back,
                    color: AppColors.neonLime,
                    onTap: () => Navigator.of(context).pop(),
                  ),
                  const SizedBox(width: 16),
                  Flexible(
                    child: const Text(
                      'MY PROFILE SETTINGS',
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 20,
                        color: Colors.white,
                        shadows: [Shadow(color: AppColors.electricPurple, blurRadius: 8)],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),

              // ── Avatar Section ─────────────────────────────────
              const _SectionLabel('⚡ YOUR AVATAR / PFP'),
              const SizedBox(height: 8),
              Container(
                decoration: BoxDecoration(
                  color: AppColors.surface1,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.electricPurple.withValues(alpha: 0.4)),
                ),
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    // Preview
                    Container(
                      width: 72,
                      height: 72,
                      decoration: BoxDecoration(
                        color: AppColors.avatarBg,
                        shape: BoxShape.circle,
                        border: Border.all(color: AppColors.cyberPink, width: 2),
                      ),
                      child: ClipOval(child: VibeAvatar(avatar: _selectedAvatar, size: 72, fontSize: 42)),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Tap any emoji below or upload your own photo! 📸✨',
                            style: TextStyle(fontSize: 11, color: Colors.grey, height: 1.4),
                          ),
                          const SizedBox(height: 8),
                          ElevatedButton(
                            onPressed: _pickPhoto,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.surface3,
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            child: const Text(
                              'CHOOSE PHOTO 📸',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w900,
                                color: AppColors.neonLime,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // ── Emoji Grid ─────────────────────────────────────
              const Text(
                'QUICK SELECT AVATAR:',
                style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.grey),
              ),
              const SizedBox(height: 6),
              _EmojiGrid(
                options: kAvatarOptions,
                selected: _selectedAvatar,
                onSelect: (e) => setState(() => _selectedAvatar = e),
              ),
              const SizedBox(height: 20),

              // ── Profile Inputs ─────────────────────────────────
              const _SectionLabel('✏️ CHANGE YOUR DETAILS'),
              const SizedBox(height: 8),
              Container(
                decoration: BoxDecoration(
                  color: AppColors.surface1,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFF1E293B)),
                ),
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _FieldGroup(label: 'USERNAME', child: _darkField(_usernameCtrl, 'Set a sick username...')),
                    const SizedBox(height: 16),
                    _FieldGroup(label: 'BIO & STATUS', child: _darkField(_bioCtrl, 'What\'s the vibe today?')),
                    const SizedBox(height: 16),
                    _FieldGroup(
                      label: 'SECURE PASSWORD',
                      child: _darkField(_passwordCtrl, 'Enter a new password...', obscure: true),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),

              // ── Error Banner ───────────────────────────────────
              if (profileState.error != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    profileState.error!,
                    style: const TextStyle(color: AppColors.cyberPink, fontSize: 12, fontWeight: FontWeight.bold),
                  ),
                ),

              // ── Save Button ────────────────────────────────────
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  onPressed: profileState.isLoading ? null : _save,
                  child: profileState.isLoading
                      ? const VibeLoadingIndicator(size: 22)
                      : const Text(
                          'SAVE PROFILE CHANGES 💅',
                          style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _darkField(TextEditingController ctrl, String hint, {bool obscure = false}) {
    return TextField(
      controller: ctrl,
      obscureText: obscure,
      style: const TextStyle(color: Colors.white, fontSize: 14),
      decoration: InputDecoration(
        hintText: hint,
        filled: true,
        fillColor: AppColors.surface3,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
        hintStyle: const TextStyle(color: Colors.grey, fontSize: 13),
      ),
    );
  }
}

// ── Private Widgets ────────────────────────────────────────────────────────

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.label);
  final String label;

  @override
  Widget build(BuildContext context) {
    return Text(label,
        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: Colors.grey, letterSpacing: 1));
  }
}

class _FieldGroup extends StatelessWidget {
  const _FieldGroup({required this.label, required this.child});
  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text(label,
              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.grey)),
        ),
        child,
      ],
    );
  }
}

class _EmojiGrid extends StatelessWidget {
  const _EmojiGrid({required this.options, required this.selected, required this.onSelect});
  final List<String> options;
  final String selected;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: options.map((emoji) {
        final isSelected = selected == emoji;
        return MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
          onTap: () => onSelect(emoji),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: isSelected ? AppColors.electricPurple.withValues(alpha: 0.3) : AppColors.avatarBg,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: isSelected ? AppColors.cyberPink : Colors.transparent,
              ),
            ),
            child: Center(child: Text(emoji, style: const TextStyle(fontSize: 18))),
          ),
        ),
        );
      }).toList(),
    );
  }
}

class _CircleBtn extends StatelessWidget {
  const _CircleBtn({required this.icon, required this.onTap, this.color = Colors.white});
  final IconData icon;
  final VoidCallback onTap;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
      onTap: onTap,
      child: Container(
        width: 44,
        height: 44,
        decoration: const BoxDecoration(color: Color(0xFF1E293B), shape: BoxShape.circle),
        child: Icon(icon, color: color, size: 20),
      ),
      ),
    );
  }
}
