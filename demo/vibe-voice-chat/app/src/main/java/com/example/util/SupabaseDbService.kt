package com.example.util

import android.content.Context
import android.util.Log
import com.example.BuildConfig
import com.example.data.VibeDatabase
import com.example.data.VibeMessage
import com.example.data.VibeUser
import com.squareup.moshi.JsonClass
import com.squareup.moshi.Moshi
import com.squareup.moshi.Types
import com.squareup.moshi.kotlin.reflect.KotlinJsonAdapterFactory
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import java.util.concurrent.TimeUnit

@JsonClass(generateAdapter = true)
data class SupabaseUserDto(
    val uid: String,
    val username: String,
    val tag: String,
    val email: String,
    val avatar: String,
    val bio: String
)

@JsonClass(generateAdapter = true)
data class SupabaseFriendDto(
    val sender_uid: String,
    val receiver_uid: String,
    val status: String
)

@JsonClass(generateAdapter = true)
data class SupabaseMessageDto(
    val id: Int? = null,
    val sender_uid: String,
    val receiver_uid: String,
    val sender_name: String,
    val sender_avatar: String,
    val type: String,
    val text: String?,
    val audio_path: String?,
    val audio_duration_ms: Long,
    val waveform_data: String?,
    val sticker_name: String?,
    val is_ephemeral: Boolean,
    val lifespan_seconds: Int,
    val created_at: String? = null
)

object SupabaseDbService {
    private val moshi = Moshi.Builder().addLast(KotlinJsonAdapterFactory()).build()
    private val client = OkHttpClient.Builder()
        .connectTimeout(15, TimeUnit.SECONDS)
        .readTimeout(15, TimeUnit.SECONDS)
        .build()

    private val mediaTypeJson = "application/json; charset=utf-8".toMediaType()

    private fun getHeaders(builder: Request.Builder): Request.Builder {
        val key = SupabaseAuthService.supabaseAnonKey
        return builder
            .header("apikey", key)
            .header("Authorization", "Bearer $key")
    }

    // Upsert user profile to Supabase vibe_users table
    suspend fun upsertProfile(user: VibeUser): Boolean = withContext(Dispatchers.IO) {
        if (!SupabaseAuthService.isConfigured()) return@withContext false
        try {
            val url = "${SupabaseAuthService.supabaseUrl}/rest/v1/vibe_users"
            val dto = SupabaseUserDto(
                uid = user.uid,
                username = user.username,
                tag = user.tag,
                email = user.email,
                avatar = user.avatar,
                bio = user.bio
            )
            val json = moshi.adapter(SupabaseUserDto::class.java).toJson(dto)
            
            val request = Request.Builder()
                .url(url)
                .post(json.toRequestBody(mediaTypeJson))
                .header("Prefer", "resolution=merge-duplicates")
            
            getHeaders(request)

            client.newCall(request.build()).execute().use { response ->
                if (response.isSuccessful) {
                    Log.d("SupabaseDbService", "Profile upserted successfully on Supabase!")
                    return@withContext true
                } else {
                    val body = response.body?.string() ?: ""
                    Log.e("SupabaseDbService", "Failed to upsert profile: ${response.code} $body")
                }
            }
        } catch (e: Exception) {
            Log.e("SupabaseDbService", "Error upserting profile: ${e.message}")
        }
        return@withContext false
    }

    // Search users on Supabase vibe_users
    suspend fun searchUsers(query: String): List<VibeUser> = withContext(Dispatchers.IO) {
        if (!SupabaseAuthService.isConfigured()) return@withContext emptyList()
        try {
            val cleanQuery = query.trim()
            val filter = if (cleanQuery.startsWith("#")) {
                "tag.eq.${cleanQuery.removePrefix("#")}"
            } else {
                "or=(username.ilike.*$cleanQuery*,tag.eq.$cleanQuery)"
            }
            
            val url = "${SupabaseAuthService.supabaseUrl}/rest/v1/vibe_users?$filter&limit=20"
            val request = Request.Builder().url(url).get()
            getHeaders(request)

            client.newCall(request.build()).execute().use { response ->
                val responseBody = response.body?.string() ?: ""
                if (response.isSuccessful) {
                    val type = Types.newParameterizedType(List::class.java, SupabaseUserDto::class.java)
                    val list = moshi.adapter<List<SupabaseUserDto>>(type).fromJson(responseBody) ?: emptyList()
                    return@withContext list.map {
                        VibeUser(
                            uid = it.uid,
                            username = it.username,
                            tag = it.tag,
                            email = it.email,
                            avatar = it.avatar,
                            bio = it.bio,
                            isFriend = false,
                            friendStatus = "NONE"
                        )
                    }
                } else {
                    Log.e("SupabaseDbService", "Search failed: ${response.code} $responseBody")
                }
            }
        } catch (e: Exception) {
            Log.e("SupabaseDbService", "Error searching users: ${e.message}")
        }
        return@withContext emptyList()
    }

    // Send a friend request
    suspend fun sendFriendRequest(senderUid: String, receiverUid: String): Boolean = withContext(Dispatchers.IO) {
        if (!SupabaseAuthService.isConfigured()) return@withContext false
        try {
            val url = "${SupabaseAuthService.supabaseUrl}/rest/v1/vibe_friends"
            val dto = SupabaseFriendDto(senderUid, receiverUid, "PENDING")
            val json = moshi.adapter(SupabaseFriendDto::class.java).toJson(dto)

            val request = Request.Builder()
                .url(url)
                .post(json.toRequestBody(mediaTypeJson))
                .header("Prefer", "resolution=merge-duplicates")
            getHeaders(request)

            client.newCall(request.build()).execute().use { response ->
                if (response.isSuccessful) {
                    Log.d("SupabaseDbService", "Friend request sent on Supabase!")
                    return@withContext true
                } else {
                    val body = response.body?.string() ?: ""
                    Log.e("SupabaseDbService", "Friend request failed: ${response.code} $body")
                }
            }
        } catch (e: Exception) {
            Log.e("SupabaseDbService", "Error sending friend request: ${e.message}")
        }
        return@withContext false
    }

    // Accept friend request
    suspend fun acceptFriendRequest(senderUid: String, receiverUid: String): Boolean = withContext(Dispatchers.IO) {
        if (!SupabaseAuthService.isConfigured()) return@withContext false
        try {
            val url = "${SupabaseAuthService.supabaseUrl}/rest/v1/vibe_friends?sender_uid=eq.$senderUid&receiver_uid=eq.$receiverUid"
            val updateJson = "{\"status\": \"ACCEPTED\"}"

            val request = Request.Builder()
                .url(url)
                .patch(updateJson.toRequestBody(mediaTypeJson))
            getHeaders(request)

            client.newCall(request.build()).execute().use { response ->
                if (response.isSuccessful) {
                    Log.d("SupabaseDbService", "Friend request accepted on Supabase!")
                    return@withContext true
                } else {
                    val body = response.body?.string() ?: ""
                    Log.e("SupabaseDbService", "Accept request failed: ${response.code} $body")
                }
            }
        } catch (e: Exception) {
            Log.e("SupabaseDbService", "Error accepting friend request: ${e.message}")
        }
        return@withContext false
    }

    // Sync all friends & pending requests from Supabase
    suspend fun syncFriends(context: Context, myUid: String) = withContext(Dispatchers.IO) {
        if (!SupabaseAuthService.isConfigured()) return@withContext
        val db = VibeDatabase.getDatabase(context)
        try {
            // Fetch all entries involving me
            val url = "${SupabaseAuthService.supabaseUrl}/rest/v1/vibe_friends?or=(sender_uid.eq.$myUid,receiver_uid.eq.$myUid)"
            val request = Request.Builder().url(url).get()
            getHeaders(request)

            client.newCall(request.build()).execute().use { response ->
                val body = response.body?.string() ?: ""
                if (response.isSuccessful) {
                    val type = Types.newParameterizedType(List::class.java, SupabaseFriendDto::class.java)
                    val list = moshi.adapter<List<SupabaseFriendDto>>(type).fromJson(body) ?: emptyList()

                    list.forEach { relation ->
                        val isSenderMe = relation.sender_uid == myUid
                        val targetUid = if (isSenderMe) relation.receiver_uid else relation.sender_uid
                        
                        // Fetch target profile
                        val profile = fetchProfileByUid(targetUid)
                        if (profile != null) {
                            val status = if (relation.status == "ACCEPTED") {
                                "ACCEPTED"
                            } else {
                                if (isSenderMe) "SENT" else "RECEIVED"
                            }
                            val isFriend = status == "ACCEPTED"

                            val updatedUser = profile.copy(
                                friendStatus = status,
                                isFriend = isFriend
                            )
                            db.userDao().insertUser(updatedUser)
                        }
                    }
                } else {
                    Log.e("SupabaseDbService", "Sync friends failed: ${response.code} $body")
                }
            }
        } catch (e: Exception) {
            Log.e("SupabaseDbService", "Error syncing friends: ${e.message}")
        }
    }

    private suspend fun fetchProfileByUid(uid: String): VibeUser? = withContext(Dispatchers.IO) {
        try {
            val url = "${SupabaseAuthService.supabaseUrl}/rest/v1/vibe_users?uid=eq.$uid&limit=1"
            val request = Request.Builder().url(url).get()
            getHeaders(request)

            client.newCall(request.build()).execute().use { response ->
                val body = response.body?.string() ?: ""
                if (response.isSuccessful) {
                    val type = Types.newParameterizedType(List::class.java, SupabaseUserDto::class.java)
                    val list = moshi.adapter<List<SupabaseUserDto>>(type).fromJson(body) ?: emptyList()
                    if (list.isNotEmpty()) {
                        val it = list.first()
                        return@withContext VibeUser(
                            uid = it.uid,
                            username = it.username,
                            tag = it.tag,
                            email = it.email,
                            avatar = it.avatar,
                            bio = it.bio,
                            isFriend = false,
                            friendStatus = "NONE"
                        )
                    }
                }
            }
        } catch (e: Exception) {
            Log.e("SupabaseDbService", "Error fetching profile: ${e.message}")
        }
        return@withContext null
    }

    // Send chat message
    suspend fun sendMessage(
        senderUid: String,
        receiverUid: String,
        senderName: String,
        senderAvatar: String,
        msg: VibeMessage
    ): Boolean = withContext(Dispatchers.IO) {
        if (!SupabaseAuthService.isConfigured()) return@withContext false
        try {
            val url = "${SupabaseAuthService.supabaseUrl}/rest/v1/vibe_messages"
            val dto = SupabaseMessageDto(
                sender_uid = senderUid,
                receiver_uid = receiverUid,
                sender_name = senderName,
                sender_avatar = senderAvatar,
                type = msg.type,
                text = msg.text,
                audio_path = msg.audioPath,
                audio_duration_ms = msg.audioDurationMs,
                waveform_data = msg.waveformData,
                sticker_name = msg.stickerName,
                is_ephemeral = msg.isEphemeral,
                lifespan_seconds = msg.lifespanSeconds
            )
            val json = moshi.adapter(SupabaseMessageDto::class.java).toJson(dto)

            val request = Request.Builder()
                .url(url)
                .post(json.toRequestBody(mediaTypeJson))
            getHeaders(request)

            client.newCall(request.build()).execute().use { response ->
                if (response.isSuccessful) {
                    Log.d("SupabaseDbService", "Message sent successfully on Supabase!")
                    return@withContext true
                } else {
                    val body = response.body?.string() ?: ""
                    Log.e("SupabaseDbService", "Message send failed: ${response.code} $body")
                }
            }
        } catch (e: Exception) {
            Log.e("SupabaseDbService", "Error sending message: ${e.message}")
        }
        return@withContext false
    }

    // Sync messages in real-time for active chat
    suspend fun syncMessages(context: Context, myUid: String, friendUid: String) = withContext(Dispatchers.IO) {
        if (!SupabaseAuthService.isConfigured()) return@withContext
        val db = VibeDatabase.getDatabase(context)
        try {
            val url = "${SupabaseAuthService.supabaseUrl}/rest/v1/vibe_messages?or=(and(sender_uid.eq.$myUid,receiver_uid.eq.$friendUid),and(sender_uid.eq.$friendUid,receiver_uid.eq.$myUid))&order=created_at.asc"
            val request = Request.Builder().url(url).get()
            getHeaders(request)

            client.newCall(request.build()).execute().use { response ->
                val body = response.body?.string() ?: ""
                if (response.isSuccessful) {
                    val type = Types.newParameterizedType(List::class.java, SupabaseMessageDto::class.java)
                    val list = moshi.adapter<List<SupabaseMessageDto>>(type).fromJson(body) ?: emptyList()

                    list.forEach { dto ->
                        // Build unique string for ID or check existence
                        val textContent = dto.text ?: ""
                        val isMe = dto.sender_uid == myUid
                        
                        // We search for a match in local Room database
                        // Since ID is auto-incremented on Supabase, we can use id + text + sender as criteria or simply store it
                        val exists = db.vibeMessageDao().getAllMessagesDirect().any { localMsg ->
                            (localMsg.text == dto.text && localMsg.type == dto.type && localMsg.stickerName == dto.sticker_name &&
                             (localMsg.sender == "Me" && isMe || localMsg.sender != "Me" && !isMe))
                        }

                        if (!exists) {
                            val newMsg = VibeMessage(
                                sender = if (isMe) "Me" else dto.sender_name,
                                senderAvatar = if (isMe) "👤" else dto.sender_avatar,
                                type = dto.type,
                                text = dto.text,
                                audioPath = dto.audio_path,
                                audioDurationMs = dto.audio_duration_ms,
                                waveformData = dto.waveform_data,
                                stickerName = dto.sticker_name,
                                isEphemeral = dto.is_ephemeral,
                                lifespanSeconds = dto.lifespan_seconds,
                                isListened = false,
                                isExpired = false
                            )
                            db.vibeMessageDao().insertMessage(newMsg)
                        }
                    }
                } else {
                    Log.e("SupabaseDbService", "Sync messages failed: ${response.code} $body")
                }
            }
        } catch (e: Exception) {
            Log.e("SupabaseDbService", "Error syncing messages: ${e.message}")
        }
    }

    // Unfriend / delete friendship record on Supabase
    suspend fun unfriendUser(myUid: String, friendUid: String): Boolean = withContext(Dispatchers.IO) {
        if (!SupabaseAuthService.isConfigured()) return@withContext false
        try {
            val url = "${SupabaseAuthService.supabaseUrl}/rest/v1/vibe_friends?or=(and(sender_uid.eq.$myUid,receiver_uid.eq.$friendUid),and(sender_uid.eq.$friendUid,receiver_uid.eq.$myUid))"
            val request = Request.Builder()
                .url(url)
                .delete()
            getHeaders(request)

            client.newCall(request.build()).execute().use { response ->
                if (response.isSuccessful) {
                    Log.d("SupabaseDbService", "Unfriended relationship on Supabase!")
                    return@withContext true
                } else {
                    val body = response.body?.string() ?: ""
                    Log.e("SupabaseDbService", "Unfriend request failed: ${response.code} $body")
                }
            }
        } catch (e: Exception) {
            Log.e("SupabaseDbService", "Error unfriending on Supabase: ${e.message}")
        }
        return@withContext false
    }

    // Delete chat history between two users on Supabase
    suspend fun deleteMessagesBetween(myUid: String, friendUid: String): Boolean = withContext(Dispatchers.IO) {
        if (!SupabaseAuthService.isConfigured()) return@withContext false
        try {
            val url = "${SupabaseAuthService.supabaseUrl}/rest/v1/vibe_messages?or=(and(sender_uid.eq.$myUid,receiver_uid.eq.$friendUid),and(sender_uid.eq.$friendUid,receiver_uid.eq.$myUid))"
            val request = Request.Builder()
                .url(url)
                .delete()
            getHeaders(request)

            client.newCall(request.build()).execute().use { response ->
                if (response.isSuccessful) {
                    Log.d("SupabaseDbService", "Deleted chat history on Supabase!")
                    return@withContext true
                } else {
                    val body = response.body?.string() ?: ""
                    Log.e("SupabaseDbService", "Delete messages failed: ${response.code} $body")
                }
            }
        } catch (e: Exception) {
            Log.e("SupabaseDbService", "Error deleting messages on Supabase: ${e.message}")
        }
        return@withContext false
    }
}
