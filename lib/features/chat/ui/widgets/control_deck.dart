import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import 'waveform_visualizer.dart';

/// Bottom control deck — sticker toggle, text input, mic button.
/// Mirrors Android [ControlDeck] composable.
class ControlDeck extends StatelessWidget {
  const ControlDeck({
    super.key,
    required this.isRecording,
    required this.showStickerDrawer,
    required this.textController,
    required this.onSendText,
    required this.onToggleStickerDrawer,
    required this.onPickImage,
    required this.onRecordStart,
    required this.onRecordEnd,
    required this.liveAmplitudes,
    required this.durationSec,
    required this.onCancelRecord,
  });

  final bool isRecording;
  final bool showStickerDrawer;
  final TextEditingController textController;
  final VoidCallback onSendText;
  final VoidCallback onToggleStickerDrawer;
  final VoidCallback onPickImage;
  final VoidCallback onRecordStart;
  final VoidCallback onRecordEnd;
  final List<double> liveAmplitudes;
  final int durationSec;
  final VoidCallback onCancelRecord;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Container(
        color: AppColors.cosmicVoid,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: isRecording ? _buildRecordingUI() : _buildDefaultUI(),
      ),
    );
  }

  Widget _buildRecordingUI() {
    return Row(
      children: [
        // ── Cancel Button ───────────────────────────────────────────
        MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
          onTap: onCancelRecord,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.red.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(20),
            ),
            child: const Icon(Icons.delete_outline, color: Colors.redAccent, size: 24),
          ),
        ),
        ),
        const SizedBox(width: 10),

        // ── Recording Indicator & Timer ──────────────────────────────
        Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFF1E293B),
              borderRadius: BorderRadius.circular(22),
            ),
            child: Row(
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: const BoxDecoration(
                    color: AppColors.cyberPink,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '0:${durationSec.toString().padLeft(2, '0')}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: WaveformVisualizer(
                    amplitudes: liveAmplitudes.isEmpty ? [0.2, 0.3, 0.1] : liveAmplitudes,
                    progress: 1.0,
                    activeColor: AppColors.neonLime,
                    height: 24,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 10),

        // ── Send Button ──────────────────────────────────────────────
        MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
          onTap: onRecordEnd,
          child: Container(
            width: 52,
            height: 52,
            decoration: const BoxDecoration(
              color: AppColors.neonLime,
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.send, color: Colors.black, size: 24),
          ),
        ),
        ),
      ],
    );
  }

  Widget _buildDefaultUI() {
    return Row(
      children: [
        // ── Sticker Button ───────────────────────────────────────
        MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
          onTap: onToggleStickerDrawer,
          child: Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: showStickerDrawer ? AppColors.electricPurple : const Color(0xFF1E293B),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.add_reaction, color: Colors.white, size: 22),
          ),
        ),
        ),
        const SizedBox(width: 6),

        // ── Gallery Button ───────────────────────────────────────
        MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
          onTap: onPickImage,
          child: Container(
            width: 44,
            height: 44,
            decoration: const BoxDecoration(
              color: Color(0xFF1E293B),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.photo_library_outlined, color: Colors.white, size: 22),
          ),
        ),
        ),
        const SizedBox(width: 10),

        // ── Text Field ───────────────────────────────────────────
        Expanded(
          child: TextField(
            controller: textController,
            style: const TextStyle(color: Colors.white, fontSize: 14),
            onSubmitted: (_) => onSendText(),
            decoration: InputDecoration(
              hintText: 'Type a message...',
              hintStyle: const TextStyle(color: Colors.grey, fontSize: 13),
              filled: true,
              fillColor: const Color(0xFF1E293B),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(22),
                borderSide: BorderSide.none,
              ),
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              suffixIcon: ValueListenableBuilder<TextEditingValue>(
                valueListenable: textController,
                builder: (_, value, __) {
                  if (value.text.isEmpty) return const SizedBox.shrink();
                  return IconButton(
                    icon: const Icon(Icons.send, color: AppColors.neonLime, size: 18),
                    onPressed: onSendText,
                  );
                },
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),

        // ── Mic Button ───────────────────────────────────────────
        MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
          onTap: onRecordStart,
          child: Container(
            width: 52,
            height: 52,
            decoration: const BoxDecoration(
              color: AppColors.neonLime,
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.mic, color: Colors.black, size: 24),
          ),
        ),
        ),
      ],
    );
  }
}
