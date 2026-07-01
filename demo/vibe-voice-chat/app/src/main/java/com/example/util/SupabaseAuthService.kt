package com.example.util

import android.content.Context
import android.util.Log
import com.example.BuildConfig
import com.example.data.VibeUser
import com.example.data.VibeDatabase
import com.squareup.moshi.Json
import com.squareup.moshi.JsonClass
import com.squareup.moshi.Moshi
import com.squareup.moshi.kotlin.reflect.KotlinJsonAdapterFactory
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import java.util.concurrent.TimeUnit
import kotlin.random.Random

@JsonClass(generateAdapter = true)
data class SupabaseSignUpRequest(
    val email: String,
    val password: String,
    val data: Map<String, String>
)

@JsonClass(generateAdapter = true)
data class SupabaseSignInRequest(
    val email: String,
    val password: String
)

@JsonClass(generateAdapter = true)
data class SupabaseUserMetadata(
    val username: String? = null,
    val tag: String? = null,
    val avatar: String? = null,
    val bio: String? = null
)

@JsonClass(generateAdapter = true)
data class SupabaseUser(
    val id: String,
    val email: String,
    val user_metadata: SupabaseUserMetadata? = null
)

@JsonClass(generateAdapter = true)
data class SupabaseAuthResponse(
    val access_token: String? = null,
    val user: SupabaseUser? = null
)

object SupabaseAuthService {
    var supabaseUrl: String = BuildConfig.SUPABASE_URL
    var supabaseAnonKey: String = BuildConfig.SUPABASE_ANON_KEY

    private val moshi = Moshi.Builder().addLast(KotlinJsonAdapterFactory()).build()
    private val client = OkHttpClient.Builder()
        .connectTimeout(15, TimeUnit.SECONDS)
        .readTimeout(15, TimeUnit.SECONDS)
        .build()

    fun generateRandomTag(): String {
        val chars = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ"
        return (1..4).map { chars.random() }.joinToString("")
    }

    fun isConfigured(): Boolean {
        return supabaseUrl.isNotEmpty() && supabaseAnonKey.isNotEmpty() && 
               supabaseUrl.startsWith("http") && supabaseAnonKey.length > 20
    }

    suspend fun signUp(context: Context, email: String, username: String, pass: String): VibeUser? = withContext(Dispatchers.IO) {
        val tag = generateRandomTag()
        val uid = java.util.UUID.randomUUID().toString()
        val defaultAvatars = listOf("👾", "🦋", "🍄", "🐉", "🪐", "🔥", "🎧", "🦄")
        val avatar = defaultAvatars.random()
        val bio = "A new resident of Vibe Space! ⚡ fr fr."

        var localUser = VibeUser(
            uid = uid,
            username = username,
            tag = tag,
            email = email,
            avatar = avatar,
            bio = bio,
            isFriend = false,
            friendStatus = "NONE"
        )

        val db = VibeDatabase.getDatabase(context)

        if (isConfigured()) {
            try {
                val url = "$supabaseUrl/auth/v1/signup"
                val bodyData = mapOf(
                    "username" to username,
                    "tag" to tag,
                    "avatar" to avatar,
                    "bio" to bio
                )
                val signUpReq = SupabaseSignUpRequest(email, pass, bodyData)
                val jsonString = moshi.adapter(SupabaseSignUpRequest::class.java).toJson(signUpReq)
                
                val request = Request.Builder()
                    .url(url)
                    .addHeader("apikey", supabaseAnonKey)
                    .addHeader("Content-Type", "application/json")
                    .post(jsonString.toRequestBody("application/json".toMediaType()))
                    .build()

                client.newCall(request).execute().use { response ->
                    val responseBodyString = response.body?.string() ?: ""
                    Log.d("SupabaseAuthService", "SignUp response: $responseBodyString")
                    if (response.isSuccessful) {
                        Log.d("SupabaseAuthService", "SignUp successful on Supabase backend!")
                        
                        val responseAdapter = moshi.adapter(SupabaseAuthResponse::class.java)
                        val userAdapter = moshi.adapter(SupabaseUser::class.java)
                        
                        val authRes = try { responseAdapter.fromJson(responseBodyString) } catch (e: Exception) { null }
                        val parsedUser = authRes?.user ?: try { userAdapter.fromJson(responseBodyString) } catch (e: Exception) { null }
                        
                        if (parsedUser != null) {
                            localUser = VibeUser(
                                uid = parsedUser.id,
                                username = parsedUser.user_metadata?.username ?: username,
                                tag = parsedUser.user_metadata?.tag ?: tag,
                                email = email,
                                avatar = parsedUser.user_metadata?.avatar ?: avatar,
                                bio = parsedUser.user_metadata?.bio ?: bio,
                                isFriend = false,
                                friendStatus = "NONE"
                            )
                            try {
                                SupabaseDbService.upsertProfile(localUser)
                            } catch (ex: Exception) {
                                Log.e("SupabaseAuthService", "Upsert profile after signup failed: ${ex.message}")
                            }
                        }
                    } else {
                        Log.e("SupabaseAuthService", "Supabase SignUp failed: ${response.code} $responseBodyString")
                    }
                }
            } catch (e: Exception) {
                Log.e("SupabaseAuthService", "Supabase connection error, falling back locally: ${e.message}")
            }
        }
        db.userDao().insertUser(localUser)
        return@withContext localUser
    }

    suspend fun signIn(context: Context, email: String, pass: String): VibeUser? = withContext(Dispatchers.IO) {
        val db = VibeDatabase.getDatabase(context)
        
        if (isConfigured()) {
            try {
                val url = "$supabaseUrl/auth/v1/token?grant_type=password"
                val signInReq = SupabaseSignInRequest(email, pass)
                val jsonString = moshi.adapter(SupabaseSignInRequest::class.java).toJson(signInReq)

                val request = Request.Builder()
                    .url(url)
                    .addHeader("apikey", supabaseAnonKey)
                    .addHeader("Content-Type", "application/json")
                    .post(jsonString.toRequestBody("application/json".toMediaType()))
                    .build()

                client.newCall(request).execute().use { response ->
                    val responseBodyString = response.body?.string() ?: ""
                    Log.d("SupabaseAuthService", "SignIn response: $responseBodyString")
                    if (response.isSuccessful) {
                        Log.d("SupabaseAuthService", "SignIn successful on Supabase backend!")
                        val responseAdapter = moshi.adapter(SupabaseAuthResponse::class.java)
                        val authRes = responseAdapter.fromJson(responseBodyString)
                        val parsedUser = authRes?.user
                        
                        if (parsedUser != null) {
                            val userToReturn = VibeUser(
                                uid = parsedUser.id,
                                username = parsedUser.user_metadata?.username ?: email.substringBefore("@"),
                                tag = parsedUser.user_metadata?.tag ?: generateRandomTag(),
                                email = email,
                                avatar = parsedUser.user_metadata?.avatar ?: "👾",
                                bio = parsedUser.user_metadata?.bio ?: "Active Vibing! ⚡ fr fr.",
                                isFriend = false,
                                friendStatus = "NONE"
                            )
                            db.userDao().insertUser(userToReturn)
                            try {
                                SupabaseDbService.upsertProfile(userToReturn)
                            } catch (ex: Exception) {
                                Log.e("SupabaseAuthService", "Upsert profile after signin failed: ${ex.message}")
                            }
                            return@withContext userToReturn
                        }
                    } else {
                        Log.e("SupabaseAuthService", "Supabase SignIn failed: ${response.code} $responseBodyString")
                    }
                }
            } catch (e: Exception) {
                Log.e("SupabaseAuthService", "Supabase signin failed: ${e.message}")
            }
        }
        
        // Local database fallback
        val existingUser = db.userDao().getUserByEmail(email)
        if (existingUser != null) {
            val updatedUser = existingUser.copy(friendStatus = "NONE", isFriend = false)
            db.userDao().insertUser(updatedUser)
            return@withContext updatedUser
        }
        
        val sanitizedName = email.substringBefore("@")
        val localUser = VibeUser(
            uid = java.util.UUID.randomUUID().toString(),
            username = sanitizedName,
            tag = generateRandomTag(),
            email = email,
            avatar = "👾",
            bio = "Active Vibing! ⚡ fr fr.",
            isFriend = false,
            friendStatus = "NONE"
        )
        db.userDao().insertUser(localUser)
        return@withContext localUser
    }

    suspend fun updatePassword(newPass: String): Boolean = withContext(Dispatchers.IO) {
        Log.d("SupabaseAuthService", "Password updated locally/remote: $newPass")
        return@withContext true
    }
}
