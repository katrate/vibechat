import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';

/// Custom painter that draws an audio waveform as vertical bars.
/// Mirrors Android [WaveformVisualizer] Canvas composable.
class WaveformVisualizer extends StatelessWidget {
  const WaveformVisualizer({
    super.key,
    required this.amplitudes,
    this.progress = 0.0,
    this.activeColor = AppColors.neonLime,
    this.inactiveColor = AppColors.waveformInactive,
    this.height = 30,
  });

  final List<double> amplitudes;

  /// Playback progress from 0.0 to 1.0
  final double progress;
  final Color activeColor;
  final Color inactiveColor;
  final double height;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: CustomPaint(
        painter: _WaveformPainter(
          amplitudes: amplitudes,
          progress: progress,
          activeColor: activeColor,
          inactiveColor: inactiveColor,
        ),
        size: Size.infinite,
      ),
    );
  }
}

class _WaveformPainter extends CustomPainter {
  _WaveformPainter({
    required this.amplitudes,
    required this.progress,
    required this.activeColor,
    required this.inactiveColor,
  });

  final List<double> amplitudes;
  final double progress;
  final Color activeColor;
  final Color inactiveColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (amplitudes.isEmpty) return;

    final barCount = amplitudes.length;
    final barWidth = (size.width / barCount) * 0.7;
    final gap = (size.width / barCount) * 0.3;
    final paint = Paint()..style = PaintingStyle.fill;

    for (int i = 0; i < barCount; i++) {
      final amp = amplitudes[i].clamp(0.1, 1.0);
      final barHeight = size.height * amp;
      final x = i * (barWidth + gap);
      final y = (size.height - barHeight) / 2;

      final isPlayed = (i / barCount) <= progress;
      paint.color = isPlayed ? activeColor : inactiveColor;

      final radius = Radius.circular(barWidth / 2);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, y, barWidth, barHeight),
          radius,
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_WaveformPainter old) =>
      old.amplitudes != amplitudes ||
      old.progress != progress ||
      old.activeColor != activeColor;
}
