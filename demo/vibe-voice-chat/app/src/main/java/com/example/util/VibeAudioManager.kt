package com.example.util

import android.content.Context
import android.media.MediaPlayer
import android.media.MediaRecorder
import android.os.Build
import android.util.Log
import java.io.File
import java.io.IOException
import kotlin.math.sin
import kotlinx.coroutines.*
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow

class VibeAudioManager(private val context: Context) {
    private var mediaRecorder: MediaRecorder? = null
    private var mediaPlayer: MediaPlayer? = null
    private var currentRecordFile: File? = null
    
    private val _isRecording = MutableStateFlow(false)
    val isRecording: StateFlow<Boolean> = _isRecording

    private val _isPlaying = MutableStateFlow(false)
    val isPlaying: StateFlow<Boolean> = _isPlaying

    private val _recordingDurationSec = MutableStateFlow(0)
    val recordingDurationSec: StateFlow<Int> = _recordingDurationSec

    private val _activePlayPath = MutableStateFlow<String?>(null)
    val activePlayPath: StateFlow<String?> = _activePlayPath

    private val _playbackProgress = MutableStateFlow(0f) // 0.0 to 1.0
    val playbackProgress: StateFlow<Float> = _playbackProgress

    private var recordJob: Job? = null
    private var playJob: Job? = null
    private val scope = CoroutineScope(Dispatchers.Main + SupervisorJob())

    // Live wave amplitude levels during recording
    private val _liveWaveAmplitudes = MutableStateFlow<List<Float>>(emptyList())
    val liveWaveAmplitudes: StateFlow<List<Float>> = _liveWaveAmplitudes

    private var recordAmplitudes = mutableListOf<Float>()
    private var isMockRecording = false

    fun startRecording() {
        if (_isRecording.value) return
        
        recordAmplitudes.clear()
        _liveWaveAmplitudes.value = emptyList()
        _recordingDurationSec.value = 0
        isMockRecording = false

        val timeStamp = System.currentTimeMillis()
        val file = File(context.cacheDir, "vibe_clip_$timeStamp.m4a")
        currentRecordFile = file

        try {
            // Check Android version to initialize MediaRecorder safely
            val recorder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                MediaRecorder(context)
            } else {
                @Suppress("DEPRECATION")
                MediaRecorder()
            }

            recorder.apply {
                setAudioSource(MediaRecorder.AudioSource.MIC)
                setOutputFormat(MediaRecorder.OutputFormat.MPEG_4)
                setAudioEncoder(MediaRecorder.AudioEncoder.AAC)
                setOutputFile(file.absolutePath)
                prepare()
                start()
            }
            mediaRecorder = recorder
            _isRecording.value = true
            Log.d("VibeAudioManager", "Real recording started: ${file.absolutePath}")
        } catch (e: Exception) {
            Log.e("VibeAudioManager", "Failed to start hardware recorder, switching to simulated mode: ${e.message}")
            isMockRecording = true
            _isRecording.value = true
        }

        // Start live waveform and duration counter job
        recordJob = scope.launch {
            var elapsedMs = 0
            while (_isRecording.value) {
                delay(100)
                elapsedMs += 100
                _recordingDurationSec.value = elapsedMs / 1000

                // Generate or measure amplitude
                val amp = if (isMockRecording) {
                    // Generate cool looking synthetic human speech sound wave
                    val base = 0.4f + 0.3f * sin(elapsedMs * 0.015f)
                    val noise = (0.1f..0.3f).randomFloat()
                    (base + noise).coerceIn(0.1f, 1.0f)
                } else {
                    // Sample raw amplitude
                    try {
                        val maxAmp = mediaRecorder?.maxAmplitude ?: 0
                        // Normalize 0..32767 to 0.1..1.0
                        (maxAmp.toFloat() / 32768f).coerceIn(0.1f, 1.0f)
                    } catch (e: Exception) {
                        (0.1f..0.5f).randomFloat()
                    }
                }
                recordAmplitudes.add(amp)
                // Keep the last 15 amplitudes for live visualization
                _liveWaveAmplitudes.value = recordAmplitudes.takeLast(15)
            }
        }
    }

    private fun ClosedRange<Float>.randomFloat() = 
        start + (endInclusive - start) * java.util.Random().nextFloat()

    fun stopRecording(): RecordResult? {
        if (!_isRecording.value) return null
        
        _isRecording.value = false
        recordJob?.cancel()
        recordJob = null

        val finalFile = currentRecordFile
        val finalAmplitudes = recordAmplitudes.toList()
        val durationMs = (_recordingDurationSec.value * 1000L).coerceAtLeast(1000L)

        // Waveform float representation to store in DB
        val waveString = finalAmplitudes.joinToString(",") { String.format("%.2f", it) }

        if (isMockRecording) {
            Log.d("VibeAudioManager", "Simulated recording finished.")
            return RecordResult(
                audioPath = "mock://synthetic_clip_${System.currentTimeMillis()}",
                durationMs = durationMs,
                waveformData = waveString
            )
        } else {
            try {
                mediaRecorder?.apply {
                    stop()
                    release()
                }
            } catch (e: Exception) {
                Log.e("VibeAudioManager", "Error stopping hardware recorder: ${e.message}")
            }
            mediaRecorder = null
            Log.d("VibeAudioManager", "Real recording stopped. File exists: ${finalFile?.exists()}")
            return RecordResult(
                audioPath = finalFile?.absolutePath ?: "mock://fallback",
                durationMs = durationMs,
                waveformData = waveString
            )
        }
    }

    fun startPlayback(audioPath: String, onComplete: () -> Unit = {}) {
        stopPlayback()

        _activePlayPath.value = audioPath
        _isPlaying.value = true
        _playbackProgress.value = 0f

        if (audioPath.startsWith("mock://")) {
            // Simulated playback ticker for mock audio files
            playJob = scope.launch {
                var progress = 0f
                while (progress < 1.0f && _isPlaying.value) {
                    delay(100)
                    progress += 0.05f // simulates a 2-second clip playing back
                    _playbackProgress.value = progress.coerceAtMost(1f)
                }
                stopPlayback()
                onComplete()
            }
        } else {
            // Real audio playback
            try {
                val player = MediaPlayer().apply {
                    setDataSource(audioPath)
                    prepare()
                    start()
                }
                mediaPlayer = player

                playJob = scope.launch {
                    try {
                        while (player.isPlaying) {
                            val duration = player.duration.coerceAtLeast(1)
                            _playbackProgress.value = player.currentPosition.toFloat() / duration.toFloat()
                            delay(50)
                        }
                    } catch (e: Exception) {
                        Log.e("VibeAudioManager", "Error during playback ticking: ${e.message}")
                    }
                    stopPlayback()
                    onComplete()
                }

                player.setOnCompletionListener {
                    stopPlayback()
                    onComplete()
                }
            } catch (e: Exception) {
                Log.e("VibeAudioManager", "Failed to play real audio file, falling back to mock playback: ${e.message}")
                // Fallback to simulated playback so the UI doesn't freeze
                playJob = scope.launch {
                    var progress = 0f
                    while (progress < 1.0f && _isPlaying.value) {
                        delay(100)
                        progress += 0.05f
                        _playbackProgress.value = progress.coerceAtMost(1f)
                    }
                    stopPlayback()
                    onComplete()
                }
            }
        }
    }

    fun stopPlayback() {
        _isPlaying.value = false
        _activePlayPath.value = null
        _playbackProgress.value = 0f
        playJob?.cancel()
        playJob = null

        try {
            mediaPlayer?.apply {
                if (isPlaying) {
                    stop()
                }
                release()
            }
        } catch (e: Exception) {
            Log.e("VibeAudioManager", "Error stopping player: ${e.message}")
        }
        mediaPlayer = null
    }

    fun release() {
        stopRecording()
        stopPlayback()
        scope.cancel()
    }
}

data class RecordResult(
    val audioPath: String,
    val durationMs: Long,
    val waveformData: String
)
