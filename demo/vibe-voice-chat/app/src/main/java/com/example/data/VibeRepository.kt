package com.example.data

import kotlinx.coroutines.flow.Flow

class VibeRepository(private val vibeMessageDao: VibeMessageDao) {

    fun getConversation(sender: String): Flow<List<VibeMessage>> {
        return vibeMessageDao.getConversation(sender)
    }

    fun getAllMessages(): Flow<List<VibeMessage>> {
        return vibeMessageDao.getAllMessages()
    }

    suspend fun insertMessage(message: VibeMessage): Long {
        return vibeMessageDao.insertMessage(message)
    }

    suspend fun updateMessage(message: VibeMessage) {
        vibeMessageDao.updateMessage(message)
    }

    suspend fun deleteMessage(message: VibeMessage) {
        vibeMessageDao.deleteMessage(message)
    }

    suspend fun expireMessage(messageId: Int) {
        vibeMessageDao.expireMessage(messageId)
    }

    suspend fun clearExpired() {
        vibeMessageDao.clearExpired()
    }
}
