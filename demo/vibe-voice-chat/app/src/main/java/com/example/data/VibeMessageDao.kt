package com.example.data

import androidx.room.Dao
import androidx.room.Delete
import androidx.room.Insert
import androidx.room.OnConflictStrategy
import androidx.room.Query
import androidx.room.Update
import kotlinx.coroutines.flow.Flow

@Dao
interface VibeMessageDao {
    @Query("SELECT * FROM vibe_messages ORDER BY timestamp ASC")
    fun getAllMessages(): Flow<List<VibeMessage>>

    @Query("SELECT * FROM vibe_messages")
    suspend fun getAllMessagesDirect(): List<VibeMessage>

    @Query("SELECT * FROM vibe_messages WHERE sender = :sender OR (sender = 'Me' AND (audioPath IS NOT NULL OR stickerName IS NOT NULL OR text IS NOT NULL)) ORDER BY timestamp ASC")
    fun getConversation(sender: String): Flow<List<VibeMessage>>

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun insertMessage(message: VibeMessage): Long

    @Update
    suspend fun updateMessage(message: VibeMessage)

    @Delete
    suspend fun deleteMessage(message: VibeMessage)

    @Query("UPDATE vibe_messages SET isExpired = 1 WHERE id = :messageId")
    suspend fun expireMessage(messageId: Int)

    @Query("DELETE FROM vibe_messages WHERE isExpired = 1")
    suspend fun clearExpired()
}
