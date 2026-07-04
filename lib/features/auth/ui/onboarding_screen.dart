import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../providers/auth_provider.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/router/app_router.dart';
import '../../../core/security/password_validator.dart';
import '../../../core/security/input_sanitizer.dart';
import '../../../shared/widgets/loading_indicator.dart';

/// Auth screen — sign-in / sign-up toggle.
/// Mirrors Android [VibeOnboardingScreen].
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  bool _isSignUp = false;
  final _emailCtrl = TextEditingController();
  final _usernameCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();

  @override
  void dispose() {
    _emailCtrl.dispose();
    _usernameCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final email = _emailCtrl.text.trim();
    final pass = _passwordCtrl.text;
    if (email.isEmpty || pass.isEmpty) return;

    if (_isSignUp) {
      final username = _usernameCtrl.text.trim();
      if (username.isEmpty) return;

      final emailError = InputSanitizer.validateEmail(email);
      if (emailError != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(emailError), backgroundColor: AppColors.cyberPink),
        );
        return;
      }

      final pwError = PasswordValidator.validate(pass);
      if (pwError != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(pwError), backgroundColor: AppColors.cyberPink),
        );
        return;
      }

      ref.read(authStateProvider.notifier).signUp(
            email: email,
            username: username,
            password: pass,
          );
    } else {
      ref.read(authStateProvider.notifier).signIn(email: email, password: pass);
    }
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authStateProvider);

    // Navigate on success
    ref.listen<AsyncValue<dynamic>>(authStateProvider, (_, next) {
      if (next.value != null) {
        context.go(AppRoutes.home);
      }
    });

    final isLoading = authState.isLoading;
    final error = authState.error?.toString();

    return Scaffold(
      backgroundColor: AppColors.cosmicVoid,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              const SizedBox(height: 20),

              // ── Glowing Title ──────────────────────────────────────────
              const Text(
                'VIBE SPACE 🪐',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: 36,
                  letterSpacing: 3,
                  color: AppColors.textPrimary,
                  shadows: [Shadow(color: AppColors.electricPurple, blurRadius: 16)],
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'zero texts • audio hangout fr fr',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  fontStyle: FontStyle.italic,
                  color: AppColors.textMuted,
                ),
              ),
              const SizedBox(height: 40),

              // ── Tab Toggle ────────────────────────────────────────────
              Container(
                height: 44,
                decoration: BoxDecoration(
                  color: AppColors.surface3,
                  borderRadius: BorderRadius.circular(22),
                ),
                padding: const EdgeInsets.all(4),
                child: Row(
                  children: [
                    _TabButton(
                      label: 'SIGN IN 🔑',
                      isActive: !_isSignUp,
                      onTap: () => setState(() => _isSignUp = false),
                    ),
                    _TabButton(
                      label: 'SIGN UP 💅',
                      isActive: _isSignUp,
                      onTap: () => setState(() => _isSignUp = true),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 28),

              // ── Username (sign-up only) ────────────────────────────────
              AnimatedSize(
                duration: const Duration(milliseconds: 300),
                curve: Curves.easeInOut,
                child: _isSignUp
                    ? Column(
                        children: [
                          _DarkTextField(
                            controller: _usernameCtrl,
                            label: 'Username',
                            hint: 'Set a sick username...',
                          ),
                          const SizedBox(height: 14),
                        ],
                      )
                    : const SizedBox.shrink(),
              ),

              // ── Email ─────────────────────────────────────────────────
              _DarkTextField(
                controller: _emailCtrl,
                label: 'Email',
                keyboardType: TextInputType.emailAddress,
              ),
              const SizedBox(height: 14),

              // ── Password ──────────────────────────────────────────────
              _DarkTextField(
                controller: _passwordCtrl,
                label: 'Password',
                obscureText: true,
              ),
              const SizedBox(height: 20),

              // ── Error ─────────────────────────────────────────────────
              if (error != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    decoration: BoxDecoration(
                      color: AppColors.cyberPink.withValues(alpha: 0.15),
                      border: Border.all(color: AppColors.cyberPink.withValues(alpha: 0.5), width: 1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.error_outline_rounded, color: AppColors.cyberPink, size: 20),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            error.replaceAll('Exception: ', ''),
                            style: const TextStyle(
                              color: AppColors.cyberPink,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

              // ── CTA Button ────────────────────────────────────────────
              MouseRegion(
                cursor: SystemMouseCursors.click,
                child: SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  onPressed: isLoading ? null : _submit,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.electricPurple,
                    disabledBackgroundColor: AppColors.electricPurple.withValues(alpha: 0.5),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(26),
                    ),
                  ),
                  child: isLoading
                      ? const VibeLoadingIndicator(size: 22)
                      : Text(
                          _isSignUp
                              ? 'CREATE MY VIBE SPACE 🪐'
                              : 'LOG ME IN ⚡',
                          style: const TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 14,
                            color: Colors.white,
                          ),
                        ),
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

// ── Private Helpers ────────────────────────────────────────────────────────

class _TabButton extends StatelessWidget {
  const _TabButton({
    required this.label,
    required this.isActive,
    required this.onTap,
  });

  final String label;
  final bool isActive;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          decoration: BoxDecoration(
            color: isActive ? AppColors.electricPurple : Colors.transparent,
            borderRadius: BorderRadius.circular(18),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: const TextStyle(
              fontWeight: FontWeight.bold,
              color: Colors.white,
              fontSize: 13,
            ),
          ),
        ),
        ),
      ),
    );
  }
}

class _DarkTextField extends StatelessWidget {
  const _DarkTextField({
    required this.controller,
    this.label,
    this.hint,
    this.obscureText = false,
    this.keyboardType,
  });

  final TextEditingController controller;
  final String? label;
  final String? hint;
  final bool obscureText;
  final TextInputType? keyboardType;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      obscureText: obscureText,
      keyboardType: keyboardType,
      style: const TextStyle(color: Colors.white, fontSize: 14),
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        filled: true,
        fillColor: AppColors.surface3,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.electricPurple, width: 1.5),
        ),
        labelStyle: const TextStyle(color: Colors.grey),
        hintStyle: const TextStyle(color: Colors.grey, fontSize: 13),
      ),
    );
  }
}
