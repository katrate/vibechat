package com.example.data

import androidx.room.Entity
import androidx.room.PrimaryKey

@Entity(tableName = "vibe_users")
data class VibeUser(
    @PrimaryKey val uid: String,
    val username: String,
    val tag: String, // 4-digit unique tag code (e.g. "4921")
    val email: String,
    val avatar: String,
    val bio: String,
    val isFriend: Boolean = false,
    val friendStatus: String = "NONE" // "NONE", "SENT", "RECEIVED", "ACCEPTED"
) {
    val fullDisplayName: String get() = "$username#$tag"
}
