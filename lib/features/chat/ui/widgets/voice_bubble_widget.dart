import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../shared/models/message_model.dart';
import 'waveform_visualizer.dart';

/// Rich voice message bubble — play/pause button, waveform, duration & transcription.
/// Used by both 1:1 and group chat message lists.
class VoiceBubbleWidget extends StatelessWidget {
  const VoiceBubbleWidget({
    super.key,
    required this.message,
    required this.isMe,
    required this.isPlaying,
    required this.playbackProgress,
    required this.onPlay,
  });

  final VibeMessage message;
  final bool isMe;
  final bool isPlaying;
  final double playbackProgress;
  final VoidCallback onPlay;

  @override
  Widget build(BuildContext context) {
    final activeColor = isMe ? AppColors.neonLime : AppColors.cyberPink;
    final btnBg = isMe ? AppColors.neonLime : AppColors.electricPurple;
    final btnIconColor = isMe ? Colors.black : Colors.white;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Play/Pause button
        GestureDetector(
          onTap: onPlay,
          child: Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(color: btnBg, shape: BoxShape.circle),
            child: Icon(
              isPlaying ? Icons.pause : Icons.play_arrow,
              color: btnIconColor,
              size: 18,
            ),
          ),
        ),
        const SizedBox(width: 10),
        // Waveform + metadata
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              WaveformVisualizer(
                amplitudes: message.getWaveformFloats(),
                progress: playbackProgress,
                activeColor: activeColor,
                height: 30,
              ),
              const SizedBox(height: 4),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '${(message.audioDurationMs / 1000).round()}s voice',
                    style: const TextStyle(fontSize: 9, color: Colors.grey),
                  ),
                  if (message.textContent != null &&
                      message.textContent!.isNotEmpty &&
                      message.getCleanText() != 'vibe recording')
                    Flexible(
                      child: Text(
                        '"${message.getCleanText()}"',
                        style: const TextStyle(
                          fontSize: 9,
                          fontStyle: FontStyle.italic,
                          color: Colors.grey,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}
