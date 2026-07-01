package com.example.util

import android.content.Context
import android.os.Bundle
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import android.util.Log
import java.io.File
import java.util.Locale

class VibeTTSManager(private val context: Context, private val onInitComplete: (Boolean) -> Unit) {
    private var tts: TextToSpeech? = null
    private var isInitialized = false

    init {
        tts = TextToSpeech(context) { status ->
            if (status == TextToSpeech.SUCCESS) {
                // Try setting US english or default
                val result = tts?.setLanguage(Locale.US)
                if (result == TextToSpeech.LANG_MISSING_DATA || result == TextToSpeech.LANG_NOT_SUPPORTED) {
                    Log.e("VibeTTSManager", "Language US is not supported, falling back to default locale")
                    tts?.language = Locale.getDefault()
                }
                
                // Add pitch/speed for more animated GenZ style
                tts?.setPitch(1.2f) // slightly higher pitch, more enthusiastic!
                tts?.setSpeechRate(1.1f) // slightly faster speech rate, fits GenZ tempo!

                isInitialized = true
                onInitComplete(true)
                Log.d("VibeTTSManager", "TTS successfully initialized")
            } else {
                Log.e("VibeTTSManager", "TTS initialization failed")
                onInitComplete(false)
            }
        }
    }

    fun synthesizeSpeechToFile(
        text: String,
        onFileReady: (File, Long) -> Unit,
        onFailed: (Exception) -> Unit
    ) {
        if (!isInitialized || tts == null) {
            onFailed(Exception("TTS not initialized"))
            return
        }

        val timestamp = System.currentTimeMillis()
        val file = File(context.cacheDir, "slay_tts_$timestamp.wav")

        tts?.setOnUtteranceProgressListener(object : UtteranceProgressListener() {
            override fun onStart(utteranceId: String?) {
                Log.d("VibeTTSManager", "Synthesis started: $utteranceId")
            }

            override fun onDone(utteranceId: String?) {
                Log.d("VibeTTSManager", "Synthesis complete: ${file.absolutePath}, exists: ${file.exists()}, length: ${file.length()}")
                // Calculate rough duration based on 150 words per minute average (or length of file)
                val words = text.split(" ").size
                val estimatedDurationMs = ((words.toFloat() / 150f) * 60000L).toLong().coerceAtLeast(1500L)
                onFileReady(file, estimatedDurationMs)
            }

            @Deprecated("Deprecated in Java")
            override fun onError(utteranceId: String?) {
                Log.e("VibeTTSManager", "Synthesis error: $utteranceId")
                onFailed(Exception("Speech synthesis error"))
            }

            override fun onError(utteranceId: String?, errorCode: Int) {
                Log.e("VibeTTSManager", "Synthesis error $errorCode for: $utteranceId")
                onFailed(Exception("Speech synthesis error code $errorCode"))
            }
        })

        val params = Bundle().apply {
            putString(TextToSpeech.Engine.KEY_PARAM_UTTERANCE_ID, "slay_utterance_$timestamp")
        }

        try {
            val result = tts?.synthesizeToFile(text, params, file, "slay_utterance_$timestamp")
            if (result == TextToSpeech.ERROR) {
                onFailed(Exception("TTS synthesizeToFile returned ERROR"))
            }
        } catch (e: Exception) {
            onFailed(e)
        }
    }

    fun shutdown() {
        try {
            tts?.stop()
            tts?.shutdown()
        } catch (e: Exception) {
            Log.e("VibeTTSManager", "Error shutting down TTS: ${e.message}")
        }
        tts = null
    }
}
