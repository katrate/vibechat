import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../services/audio_service.dart';

/// State for the audio recording/playback system.
class AudioState {
  const AudioState({
    this.isRecording = false,
    this.isPlaying = false,
    this.recordingDurationSec = 0,
    this.liveAmplitudes = const [],
    this.activePlayPath,
    this.playbackProgress = 0.0,
  });

  final bool isRecording;
  final bool isPlaying;
  final int recordingDurationSec;
  final List<double> liveAmplitudes;
  final String? activePlayPath;
  final double playbackProgress;

  AudioState copyWith({
    bool? isRecording,
    bool? isPlaying,
    int? recordingDurationSec,
    List<double>? liveAmplitudes,
    String? activePlayPath,
    double? playbackProgress,
    bool clearPlayPath = false,
  }) {
    return AudioState(
      isRecording: isRecording ?? this.isRecording,
      isPlaying: isPlaying ?? this.isPlaying,
      recordingDurationSec: recordingDurationSec ?? this.recordingDurationSec,
      liveAmplitudes: liveAmplitudes ?? this.liveAmplitudes,
      activePlayPath: clearPlayPath ? null : (activePlayPath ?? this.activePlayPath),
      playbackProgress: playbackProgress ?? this.playbackProgress,
    );
  }
}

/// Notifier managing the audio recording and playback state.
class AudioNotifier extends StateNotifier<AudioState> {
  AudioNotifier() : super(const AudioState()) {
    _audioService = AudioService();
  }

  late final AudioService _audioService;
  Timer? _recordTicker;
  StreamSubscription? _playbackSub;

  Future<void> startRecording() async {
    final started = await _audioService.startRecording();
    if (!started) return;

    state = state.copyWith(
      isRecording: true,
      recordingDurationSec: 0,
      liveAmplitudes: [],
    );

    // Tick every 100ms to sample amplitude and update duration
    _recordTicker = Timer.periodic(const Duration(milliseconds: 100), (_) async {
      await _audioService.sampleAmplitude();
      state = state.copyWith(
        recordingDurationSec: _audioService.recordingDurationSec,
        liveAmplitudes: _audioService.getLiveAmplitudes(),
      );
    });
  }

  Future<RecordResult?> stopRecording() async {
    _recordTicker?.cancel();
    _recordTicker = null;
    final result = await _audioService.stopRecording();
    state = state.copyWith(isRecording: false, liveAmplitudes: []);
    return result;
  }

  Future<void> startPlayback(String path, {VoidCallback? onComplete}) async {
    state = state.copyWith(
      isPlaying: true,
      activePlayPath: path,
      playbackProgress: 0.0,
    );

    await _audioService.startPlayback(path, onComplete: () {
      state = state.copyWith(
        isPlaying: false,
        clearPlayPath: true,
        playbackProgress: 0.0,
      );
      onComplete?.call();
    });

    // Track progress
    _playbackSub?.cancel();
    _playbackSub = _audioService.playbackProgressStream.listen((p) {
      state = state.copyWith(playbackProgress: p);
    });
  }

  Future<void> stopPlayback() async {
    _playbackSub?.cancel();
    await _audioService.stopPlayback();
    state = state.copyWith(isPlaying: false, clearPlayPath: true, playbackProgress: 0.0);
  }

  @override
  void dispose() {
    _recordTicker?.cancel();
    _playbackSub?.cancel();
    _audioService.dispose();
    super.dispose();
  }
}

final audioProvider = StateNotifierProvider<AudioNotifier, AudioState>(
  (ref) => AudioNotifier(),
);
