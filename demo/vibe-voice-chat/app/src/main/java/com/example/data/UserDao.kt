package com.example.data

import androidx.room.*
import kotlinx.coroutines.flow.Flow

@Dao
interface UserDao {
    @Query("SELECT * FROM vibe_users WHERE uid = :uid LIMIT 1")
    suspend fun getUserByUid(uid: String): VibeUser?

    @Query("SELECT * FROM vibe_users WHERE tag = :tag LIMIT 1")
    suspend fun getUserByTag(tag: String): VibeUser?

    @Query("SELECT * FROM vibe_users WHERE username LIKE :query OR tag = :query")
    suspend fun searchUsers(query: String): List<VibeUser>

    @Query("SELECT * FROM vibe_users WHERE friendStatus = 'ACCEPTED'")
    fun getFriends(): Flow<List<VibeUser>>

    @Query("SELECT * FROM vibe_users WHERE friendStatus = 'RECEIVED' OR friendStatus = 'SENT'")
    fun getPendingRequests(): Flow<List<VibeUser>>

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun insertUser(user: VibeUser)

    @Update
    suspend fun updateUser(user: VibeUser)

    @Delete
    suspend fun deleteUser(user: VibeUser)

    @Query("SELECT * FROM vibe_users WHERE email = :email LIMIT 1")
    suspend fun getUserByEmail(email: String): VibeUser?

    @Query("SELECT * FROM vibe_users")
    suspend fun getAllUsers(): List<VibeUser>

    @Query("SELECT COUNT(*) FROM vibe_users")
    suspend fun getUserCount(): Int
}
