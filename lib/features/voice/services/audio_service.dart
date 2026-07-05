import 'dart:async';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:record/record.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';
import '../../../core/services/logger_service.dart';

/// Result of a completed recording session.
class RecordResult {
  const RecordResult({
    required this.audioPath,
    required this.durationMs,
    required this.waveformData,
  });

  final String audioPath;
  final int durationMs;
  final String waveformData;
}

/// Manages audio recording and playback for Vibe Space.
///
/// Mirrors Android [VibeAudioManager] — supports real hardware recording
/// with graceful fallback to simulated/mock mode.
class AudioService {
  AudioService() {
    _recorder = AudioRecorder();
    _player = AudioPlayer();
  }

  late final AudioRecorder _recorder;
  late final AudioPlayer _player;

  bool _isRecording = false;
  bool _isMockRecording = false;
  int _recordStartMs = 0;
  final List<double> _recordAmplitudes = [];

  // ── Recording ─────────────────────────────────────────────────────────────

  /// Starts recording. Falls back to mock mode if permission denied.
  Future<bool> startRecording() async {
    if (_isRecording) return false;
    _recordAmplitudes.clear();
    _isMockRecording = false;

    try {
      final hasPermission = await _recorder.hasPermission();
      if (!hasPermission) {
        LoggerService.w(
            'AudioService', 'No mic permission — switching to mock mode');
        _isMockRecording = true;
        _isRecording = true;
        _recordStartMs = DateTime.now().millisecondsSinceEpoch;
        return true;
      }

      String path = '';
      if (!kIsWeb) {
        final dir = await getTemporaryDirectory();
        path = '${dir.path}/vibe_clip_${DateTime.now().millisecondsSinceEpoch}.m4a';
      }

      await _recorder.start(
        const RecordConfig(
          encoder: AudioEncoder.aacLc,
          bitRate: 128000,
          sampleRate: 44100,
        ),
        path: path,
      );

      _isRecording = true;
      _recordStartMs = DateTime.now().millisecondsSinceEpoch;
      LoggerService.d('AudioService', 'Recording started: $path');
      return true;
    } catch (e) {
      LoggerService.e(
          'AudioService', 'Failed to start recording, using mock', e);
      _isMockRecording = true;
      _isRecording = true;
      _recordStartMs = DateTime.now().millisecondsSinceEpoch;
      return true;
    }
  }

  /// Samples the current amplitude (0.0–1.0).
  Future<double> sampleAmplitude() async {
    if (!_isRecording) return 0.0;

    double amp;
    if (_isMockRecording) {
      final elapsed = DateTime.now().millisecondsSinceEpoch - _recordStartMs;
      final base = 0.4 + 0.3 * sin(elapsed * 0.015);
      final noise = Random().nextDouble() * 0.3;
      amp = (base + noise).clamp(0.1, 1.0);
    } else {
      try {
        final raw = await _recorder.getAmplitude();
        // Convert dBFS (-160..0) to 0..1 range
        final db = raw.current;
        amp = ((db + 80) / 80).clamp(0.1, 1.0);
      } catch (_) {
        amp = Random().nextDouble() * 0.5 + 0.1;
      }
    }
    _recordAmplitudes.add(amp);
    return amp;
  }

  /// Returns the last N amplitude samples for waveform display.
  List<double> getLiveAmplitudes({int count = 15}) {
    return _recordAmplitudes.length <= count
        ? List.from(_recordAmplitudes)
        : _recordAmplitudes.sublist(_recordAmplitudes.length - count);
  }

  int get recordingDurationSec =>
      ((DateTime.now().millisecondsSinceEpoch - _recordStartMs) / 1000).round();

  /// Stops recording and returns the result.
  Future<RecordResult?> stopRecording() async {
    if (!_isRecording) return null;
    _isRecording = false;

    final durationMs = max(
      DateTime.now().millisecondsSinceEpoch - _recordStartMs,
      1000,
    );
    final waveStr =
        _recordAmplitudes.map((a) => a.toStringAsFixed(2)).join(',');

    if (_isMockRecording) {
      return RecordResult(
        audioPath:
            'mock://synthetic_clip_${DateTime.now().millisecondsSinceEpoch}',
        durationMs: durationMs,
        waveformData: waveStr.isEmpty ? '0.3,0.5,0.7,0.4,0.6' : waveStr,
      );
    }

    try {
      final path = await _recorder.stop();
      LoggerService.d('AudioService', 'Recording stopped: $path');
      return RecordResult(
        audioPath:
            path ?? 'mock://fallback_${DateTime.now().millisecondsSinceEpoch}',
        durationMs: durationMs,
        waveformData: waveStr.isEmpty ? '0.3,0.5,0.7,0.4,0.6' : waveStr,
      );
    } catch (e) {
      LoggerService.e('AudioService', 'Error stopping recording', e);
      return RecordResult(
        audioPath: 'mock://error_${DateTime.now().millisecondsSinceEpoch}',
        durationMs: durationMs,
        waveformData: waveStr,
      );
    }
  }

  // ── Playback ──────────────────────────────────────────────────────────────

  StreamSubscription? _playerStateSub;
  StreamController<double>? _mockProgressController;
  Timer? _mockTimer;

  /// Starts playback of a voice clip.
  Future<void> startPlayback(String audioPath,
      {VoidCallback? onComplete}) async {
    await stopPlayback();

    if (audioPath.startsWith('mock://')) {
      LoggerService.d('AudioService', 'Mock playback: $audioPath');

      _mockProgressController = StreamController<double>.broadcast();
      final durationMs = 2000;
      final start = DateTime.now().millisecondsSinceEpoch;

      _mockTimer = Timer.periodic(const Duration(milliseconds: 50), (timer) {
        final elapsed = DateTime.now().millisecondsSinceEpoch - start;
        var progress = elapsed / durationMs;
        if (progress >= 1.0) {
          progress = 1.0;
          timer.cancel();
          _mockProgressController?.add(progress);
          onComplete?.call();
        } else {
          _mockProgressController?.add(progress);
        }
      });
      return;
    }

    try {
      if (kIsWeb ||
          audioPath.startsWith('blob:') ||
          audioPath.startsWith('http://') ||
          audioPath.startsWith('https://')) {
        await _player.setUrl(audioPath);
      } else {
        await _player.setFilePath(audioPath);
      }
      _player.play();

      _playerStateSub = _player.playerStateStream.listen((state) {
        if (state.processingState == ProcessingState.completed) {
          onComplete?.call();
        }
      });
      LoggerService.d('AudioService', 'Playback started: $audioPath');
    } catch (e) {
      LoggerService.e('AudioService', 'Playback failed', e);
      onComplete?.call();
    }
  }

  Stream<double> get playbackProgressStream {
    if (_mockProgressController != null) {
      return _mockProgressController!.stream;
    }
    return _player.positionStream.asyncMap(
      (pos) async {
        final duration = _player.duration?.inMilliseconds ?? 1;
        return duration > 0 ? pos.inMilliseconds / duration : 0.0;
      },
    );
  }

  Future<void> stopPlayback() async {
    _mockTimer?.cancel();
    _mockTimer = null;
    if (_mockProgressController != null) {
      await _mockProgressController!.close();
      _mockProgressController = null;
    }

    _playerStateSub?.cancel();
    _playerStateSub = null;

    try {
      await _player.stop();
    } catch (_) {}
  }

  bool get isPlaying => _player.playing || _mockTimer != null;
  bool get isRecording => _isRecording;

  Future<void> dispose() async {
    _mockTimer?.cancel();
    _mockProgressController?.close();
    _playerStateSub?.cancel();
    await _recorder.dispose();
    await _player.dispose();
  }
}
