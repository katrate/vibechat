package com.example.data

import androidx.room.Entity
import androidx.room.PrimaryKey

@Entity(tableName = "vibe_messages")
data class VibeMessage(
    @PrimaryKey(autoGenerate = true) val id: Int = 0,
    val sender: String,                 // "Me" or "Luna 🌟" or "SlayGPT AI 🤖"
    val senderAvatar: String,           // Emoji avatar
    val type: String,                   // "VOICE" | "STICKER" | "TEXT"
    val audioPath: String? = null,      // Path of recorded raw audio or simulated response
    val audioDurationMs: Long = 0,      // Duration of voice clip
    val waveformData: String? = null,   // Comma-separated floats representing amplitudes (e.g. "0.2,0.5,0.8")
    val stickerName: String? = null,     // Name of standard sticker or URI of keyboard pasted image/sticker
    val text: String? = null,           // Text or transcription
    val timestamp: Long = System.currentTimeMillis(),
    val isEphemeral: Boolean = false,   // Does it vanish after viewing?
    val lifespanSeconds: Int = 10,       // Lifespan once started counting down
    val isListened: Boolean = false,     // Flag set to true once played/listened
    val isExpired: Boolean = false,      // Flag set to true when timer expires, hides message from view
    val countdownStartedAt: Long? = null // Timestamp when countdown started
) {
    // Helper to get floats list for custom drawing
    fun getWaveformFloats(): List<Float> {
        if (waveformData.isNullOrEmpty()) {
            // Return some default randomish waves if empty
            return listOf(0.2f, 0.4f, 0.3f, 0.6f, 0.8f, 0.5f, 0.4f, 0.7f, 0.9f, 0.6f, 0.3f, 0.5f, 0.4f, 0.2f)
        }
        return try {
            waveformData.split(",").map { it.toFloatOrNull() ?: 0.2f }
        } catch (e: Exception) {
            listOf(0.2f, 0.5f, 0.3f, 0.7f, 0.4f)
        }
    }
}
