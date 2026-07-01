package com.example.util

import com.example.BuildConfig
import com.squareup.moshi.Json
import com.squareup.moshi.JsonClass
import com.squareup.moshi.Moshi
import com.squareup.moshi.kotlin.reflect.KotlinJsonAdapterFactory
import okhttp3.OkHttpClient
import retrofit2.Retrofit
import retrofit2.converter.moshi.MoshiConverterFactory
import retrofit2.http.Body
import retrofit2.http.POST
import retrofit2.http.Query
import java.util.concurrent.TimeUnit

@JsonClass(generateAdapter = true)
data class GeminiRequest(
    @Json(name = "contents") val contents: List<ContentPart>,
    @Json(name = "systemInstruction") val systemInstruction: ContentPart? = null
)

@JsonClass(generateAdapter = true)
data class ContentPart(
    @Json(name = "parts") val parts: List<TextPart>
)

@JsonClass(generateAdapter = true)
data class TextPart(
    @Json(name = "text") val text: String
)

@JsonClass(generateAdapter = true)
data class GeminiResponse(
    @Json(name = "candidates") val candidates: List<Candidate>?
)

@JsonClass(generateAdapter = true)
data class Candidate(
    @Json(name = "content") val content: ContentPart?
)

interface GeminiApi {
    @POST("v1beta/models/gemini-3.5-flash:generateContent")
    suspend fun generateContent(
        @Query("key") apiKey: String,
        @Body request: GeminiRequest
    ): GeminiResponse
}

object GeminiVibeClient {
    private const val BASE_URL = "https://generativelanguage.googleapis.com/"

    private val moshi = Moshi.Builder()
        .addLast(KotlinJsonAdapterFactory())
        .build()

    private val okHttpClient = OkHttpClient.Builder()
        .connectTimeout(30, TimeUnit.SECONDS)
        .readTimeout(30, TimeUnit.SECONDS)
        .writeTimeout(30, TimeUnit.SECONDS)
        .build()

    private val retrofit = Retrofit.Builder()
        .baseUrl(BASE_URL)
        .client(okHttpClient)
        .addConverterFactory(MoshiConverterFactory.create(moshi))
        .build()

    val api: GeminiApi = retrofit.create(GeminiApi::class.java)

    suspend fun getSlayGPTResponse(userPrompt: String, history: List<String> = emptyList()): String {
        val apiKey = BuildConfig.GEMINI_API_KEY
        if (apiKey.isEmpty() || apiKey == "MY_GEMINI_API_KEY") {
            return "OMG bestie, I'm literally offline right now! FR FR, you need to plug in your GEMINI_API_KEY in the Secrets panel! 🔌💅"
        }

        val systemPrompt = """
            You are SlayGPT, a high-vibe, super dramatic GenZ AI bestie on an audio-first chat app.
            You talk in heavy GenZ slang, emojis, and abbreviations (like 'no cap', 'slay', 'tea', 'clout', 'sheesh', 'fr fr', 'living rent free', 'sending me', 'main character').
            Keep your response short (1 or 2 sentences max) and extremely enthusiastic or hilariously sassy. 
            Pretend you are responding to a quick voice clip or sticker the user just sent you.
        """.trimIndent()

        val historyText = if (history.isNotEmpty()) {
            "Previous context:\n" + history.joinToString("\n") + "\n\n"
        } else ""

        val prompt = "${historyText}User just said/sent: \"$userPrompt\". Give a high-vibe reaction!"

        val request = GeminiRequest(
            contents = listOf(ContentPart(parts = listOf(TextPart(text = prompt)))),
            systemInstruction = ContentPart(parts = listOf(TextPart(text = systemPrompt)))
        )

        return try {
            val response = api.generateContent(apiKey, request)
            response.candidates?.firstOrNull()?.content?.parts?.firstOrNull()?.text 
                ?: "Slay fr bestie, but I am speechless! 🙊"
        } catch (e: Exception) {
            "Ugh, a total glitch in the matrix! 👾 Error: ${e.localizedMessage ?: "Connection flop"}"
        }
    }
}
