package com.example.ui

import android.app.Application
import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.speech.RecognitionListener
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import android.util.Log
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import com.example.data.VibeDatabase
import com.example.data.VibeMessage
import com.example.data.VibeRepository
import com.example.data.VibeUser
import com.example.util.GeminiVibeClient
import com.example.util.SupabaseAuthService
import com.example.util.SupabaseDbService
import com.example.util.VibeAudioManager
import com.example.util.VibeTTSManager
import kotlinx.coroutines.*
import kotlinx.coroutines.flow.*
import java.io.File
import java.util.Locale

data class Contact(
    val name: String,
    val avatar: String,
    val bio: String,
    val colorHex: Long,
    val welcomeMessage: String
)

fun VibeUser.toContact(): Contact {
    val colorHex = when (username) {
        "SlayQueen" -> 0xFFFF007F
        "FlexGamer" -> 0xFF39FF14
        "CozyLoFi" -> 0xFF8A2BE2
        "AstroGlow" -> 0xFF00F0FF
        else -> 0xFFF59E0B
    }
    return Contact(
        name = "$username#$tag",
        avatar = avatar,
        bio = bio,
        colorHex = colorHex,
        welcomeMessage = "Hey bestie! Let's vibe check right now. Send me some voice notes or high-vibe stickers! ⚡📻"
    )
}

class VibeViewModel(application: Application) : AndroidViewModel(application) {
    private val context = application.applicationContext
    private val vibeDb = VibeDatabase.getDatabase(context)
    private val repository = VibeRepository(vibeDb.vibeMessageDao())

    val audioManager = VibeAudioManager(context)
    private var ttsManager: VibeTTSManager? = null

    // Supabase Authentication state
    private val _currentUser = MutableStateFlow<VibeUser?>(null)
    val currentUser: StateFlow<VibeUser?> = _currentUser

    private val _authLoading = MutableStateFlow(false)
    val authLoading: StateFlow<Boolean> = _authLoading

    private val _authError = MutableStateFlow<String?>(null)
    val authError: StateFlow<String?> = _authError

    // Search & Friend requests state
    private val _searchQuery = MutableStateFlow("")
    val searchQuery: StateFlow<String> = _searchQuery

    private val _searchResults = MutableStateFlow<List<VibeUser>>(emptyList())
    val searchResults: StateFlow<List<VibeUser>> = _searchResults

    val pendingRequests: StateFlow<List<VibeUser>> = vibeDb.userDao().getPendingRequests()
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5000), emptyList())

    val incomingRequests: StateFlow<List<VibeUser>> = vibeDb.userDao().getPendingRequests()
        .map { list -> list.filter { it.friendStatus == "RECEIVED" } }
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5000), emptyList())

    val outgoingRequests: StateFlow<List<VibeUser>> = vibeDb.userDao().getPendingRequests()
        .map { list -> list.filter { it.friendStatus == "SENT" } }
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5000), emptyList())

    // Placeholder contact when there are no friends yet
    val placeholderContact = Contact(
        name = "No Friends Yet 🪐",
        avatar = "👾",
        bio = "Tap the search icon in the top-right to find people in the metaverse! 💫",
        colorHex = 0xFF8A2BE2,
        welcomeMessage = "Search for a username or tag to send a vibe request! 💅"
    )

    val contacts: StateFlow<List<Contact>> = vibeDb.userDao().getFriends()
        .map { list ->
            val mapped = list.map { it.toContact() }
            if (mapped.isEmpty()) listOf(placeholderContact) else mapped
        }
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5000), listOf(placeholderContact))

    private val _selectedContact = MutableStateFlow(placeholderContact)
    val selectedContact: StateFlow<Contact> = _selectedContact

    // Active conversation list
    val activeMessages: StateFlow<List<VibeMessage>> = _selectedContact
        .flatMapLatest { contact ->
            repository.getConversation(contact.name)
        }
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5000), emptyList())

    // UI States
    private val _isRecordingVoice = MutableStateFlow(false)
    val isRecordingVoice: StateFlow<Boolean> = _isRecordingVoice

    private val _isAiLoading = MutableStateFlow(false)
    val isAiLoading: StateFlow<Boolean> = _isAiLoading

    private val _burnOnceMode = MutableStateFlow(false) // Ephemeral mode always OFF now!
    val burnOnceMode: StateFlow<Boolean> = _burnOnceMode

    private val _userTranscription = MutableStateFlow("")
    val userTranscription: StateFlow<String> = _userTranscription

    private var speechRecognizer: SpeechRecognizer? = null
    private var isTtsReady = false

    init {
        // Initialize Speech Recognizer
        try {
            speechRecognizer = SpeechRecognizer.createSpeechRecognizer(context)
        } catch (e: Exception) {
            Log.e("VibeViewModel", "Speech recognizer creation failed: ${e.message}")
        }

        // Initialize TTS for SlayGPT
        ttsManager = VibeTTSManager(context) { ready ->
            isTtsReady = ready
            Log.d("VibeViewModel", "SlayGPT Vocalizer ready: $ready")
        }

        // Prepopulate welcome messages for each friend in DB if empty
        viewModelScope.launch {
            val allMsgs = repository.getAllMessages().first()
            if (allMsgs.isEmpty()) {
                repository.insertMessage(
                    VibeMessage(
                        sender = placeholderContact.name,
                        senderAvatar = placeholderContact.avatar,
                        type = "TEXT",
                        text = placeholderContact.welcomeMessage,
                        isEphemeral = false
                    )
                )
            }

            // Auto-select contact when friends are updated
            contacts.collect { list ->
                if (list.isNotEmpty() && (_selectedContact.value == placeholderContact || !list.contains(_selectedContact.value))) {
                    _selectedContact.value = list.first()
                }
            }
        }

        viewModelScope.launch(Dispatchers.IO) {
            // Prepopulate searchable other people in DB if empty
            val count = vibeDb.userDao().getUserCount()
            if (count == 0) {
                val searchables = listOf(
                    VibeUser("u1", "SlayQueen", "8080", "slayqueen@vibe.me", "👑", "Drama channel host. Always unprovoked. 💅"),
                    VibeUser("u2", "FlexGamer", "1111", "flexgamer@vibe.me", "🎮", "Rank 1 global. Speakers on max volume. sheesh!"),
                    VibeUser("u3", "CozyLoFi", "8888", "cozylofi@vibe.me", "🎧", "Curating ambient soundwaves. Let's study."),
                    VibeUser("u4", "AstroGlow", "7777", "astroglow@vibe.me", "🪐", "Galactic frequency enthusiast. Crystalline aura."),
                    VibeUser("u5", "TeaSpiller", "5555", "teaspiller@vibe.me", "👀", "Got receipts on everyone. Living rent-free.")
                )
                searchables.forEach { user ->
                    vibeDb.userDao().insertUser(user)
                }
            }

            // Clean up any self-accounts/duplicate logins that were incorrectly marked as ACCEPTED friends in old versions
            try {
                val allUsers = vibeDb.userDao().getAllUsers()
                allUsers.forEach { u ->
                    if (u.uid !in listOf("u1", "u2", "u3", "u4", "u5") && (u.friendStatus == "ACCEPTED" || u.isFriend)) {
                        vibeDb.userDao().updateUser(u.copy(friendStatus = "NONE", isFriend = false))
                    }
                }
            } catch (e: Exception) {
                Log.e("VibeViewModel", "Error cleaning up dirty users: ${e.message}")
            }
        }

        // Start countdown ticking job for ephemeral voice/sticker clips
        viewModelScope.launch {
            while (isActive) {
                delay(1000)
                tickEphemeralMessages()
            }
        }

        // Start background real-time synchronization loop for Supabase
        viewModelScope.launch {
            while (isActive) {
                try {
                    val myUid = _currentUser.value?.uid
                    if (SupabaseAuthService.isConfigured() && myUid != null) {
                        // 1. Sync friends list
                        SupabaseDbService.syncFriends(context, myUid)

                        // 2. Sync messages for the active conversation
                        val currentContact = _selectedContact.value
                        if (currentContact.name != "SlayGPT AI 🤖") {
                            val parts = currentContact.name.split("#")
                            if (parts.size == 2) {
                                val uName = parts[0]
                                val uTag = parts[1]
                                val friend = vibeDb.userDao().getAllUsers().find { it.username == uName && it.tag == uTag }
                                val friendUid = friend?.uid
                                if (friendUid != null) {
                                    SupabaseDbService.syncMessages(context, myUid, friendUid)
                                }
                            }
                        }
                    }
                } catch (e: Exception) {
                    Log.e("VibeViewModel", "Error in Supabase synchronization loop: ${e.message}")
                }
                delay(2000) // Poll every 2 seconds for real-time vibe check!
            }
        }
    }

    fun registerUser(email: String, username: String, pass: String) {
        viewModelScope.launch {
            _authLoading.value = true
            _authError.value = null
            try {
                val user = SupabaseAuthService.signUp(context, email, username, pass)
                if (user != null) {
                    _currentUser.value = user
                } else {
                    _authError.value = "OMG, sign up flop! Check your details."
                }
            } catch (e: Exception) {
                _authError.value = e.localizedMessage ?: "Network error fr fr."
            } finally {
                _authLoading.value = false
            }
        }
    }

    fun loginUser(email: String, pass: String) {
        viewModelScope.launch {
            _authLoading.value = true
            _authError.value = null
            try {
                val user = SupabaseAuthService.signIn(context, email, pass)
                if (user != null) {
                    _currentUser.value = user
                } else {
                    _authError.value = "OMG, sign in flop! Bad credentials."
                }
            } catch (e: Exception) {
                _authError.value = e.localizedMessage ?: "Network error fr fr."
            } finally {
                _authLoading.value = false
            }
        }
    }

    fun logoutUser() {
        _currentUser.value = null
        _searchQuery.value = ""
        _searchResults.value = emptyList()
        viewModelScope.launch(Dispatchers.IO) {
            try {
                vibeDb.clearAllTables()
                repository.insertMessage(
                    VibeMessage(
                        sender = placeholderContact.name,
                        senderAvatar = placeholderContact.avatar,
                        type = "TEXT",
                        text = placeholderContact.welcomeMessage,
                        isEphemeral = false
                    )
                )

                val searchables = listOf(
                    VibeUser("u1", "SlayQueen", "8080", "slayqueen@vibe.me", "👑", "Drama channel host. Always unprovoked. 💅"),
                    VibeUser("u2", "FlexGamer", "1111", "flexgamer@vibe.me", "🎮", "Rank 1 global. Speakers on max volume. sheesh!"),
                    VibeUser("u3", "CozyLoFi", "8888", "cozylofi@vibe.me", "🎧", "Curating ambient soundwaves. Let's study."),
                    VibeUser("u4", "AstroGlow", "7777", "astroglow@vibe.me", "🪐", "Galactic frequency enthusiast. Crystalline aura."),
                    VibeUser("u5", "TeaSpiller", "5555", "teaspiller@vibe.me", "👀", "Got receipts on everyone. Living rent-free.")
                )
                searchables.forEach { user ->
                    vibeDb.userDao().insertUser(user)
                }
            } catch (e: Exception) {
                Log.e("VibeViewModel", "Error clearing tables on logout: ${e.message}")
            }
        }
    }

    fun searchPeople(query: String) {
        _searchQuery.value = query
        if (query.trim().isEmpty()) {
            _searchResults.value = emptyList()
            return
        }
        viewModelScope.launch {
            if (SupabaseAuthService.isConfigured()) {
                val results = SupabaseDbService.searchUsers(query.trim())
                // Cache results in local DB so they can be referenced/displayed/selected
                results.forEach { user ->
                    val existing = vibeDb.userDao().getUserByUid(user.uid)
                    if (existing == null) {
                        vibeDb.userDao().insertUser(user)
                    }
                }
                _searchResults.value = results.filter { it.uid != _currentUser.value?.uid }
            } else {
                val dbQuery = "%${query.trim()}%"
                val results = vibeDb.userDao().searchUsers(dbQuery)
                val exactTag = if (query.trim().startsWith("#")) query.trim().removePrefix("#") else query.trim()
                val tagResult = vibeDb.userDao().getUserByTag(exactTag)
                
                val combined = (results + listOfNotNull(tagResult))
                    .distinctBy { it.uid }
                    .filter { it.uid != _currentUser.value?.uid }
                _searchResults.value = combined
            }
        }
    }

    fun sendFriendRequest(target: VibeUser) {
        viewModelScope.launch {
            val myUid = _currentUser.value?.uid
            if (SupabaseAuthService.isConfigured() && myUid != null) {
                val success = SupabaseDbService.sendFriendRequest(myUid, target.uid)
                if (success) {
                    val sentRequest = target.copy(friendStatus = "SENT")
                    vibeDb.userDao().updateUser(sentRequest)
                    searchPeople(_searchQuery.value)
                }
            } else {
                // Local only - just mark as SENT and wait for manual acceptance
                val sentRequest = target.copy(friendStatus = "SENT")
                vibeDb.userDao().updateUser(sentRequest)
                searchPeople(_searchQuery.value)
            }
        }
    }

    fun acceptFriendRequest(target: VibeUser) {
        viewModelScope.launch {
            val myUid = _currentUser.value?.uid
            if (SupabaseAuthService.isConfigured() && myUid != null) {
                val success = SupabaseDbService.acceptFriendRequest(target.uid, myUid) // Target is the sender
                if (success) {
                    val accepted = target.copy(friendStatus = "ACCEPTED", isFriend = true)
                    vibeDb.userDao().updateUser(accepted)
                    searchPeople(_searchQuery.value)
                }
            } else {
                val accepted = target.copy(friendStatus = "ACCEPTED", isFriend = true)
                vibeDb.userDao().updateUser(accepted)
                searchPeople(_searchQuery.value)
            }
        }
    }

    fun rejectFriendRequest(target: VibeUser) {
        viewModelScope.launch {
            // Simply mark as NONE
            val rejected = target.copy(friendStatus = "NONE", isFriend = false)
            vibeDb.userDao().updateUser(rejected)
            searchPeople(_searchQuery.value)
        }
    }

    fun selectContact(contact: Contact) {
        audioManager.stopPlayback()
        _selectedContact.value = contact
    }

    fun toggleBurnOnce() {
        _burnOnceMode.value = !_burnOnceMode.value
    }

    // Speech-to-text live recognizer hook
    private fun startSpeechToText() {
        if (SpeechRecognizer.isRecognitionAvailable(context)) {
            val intent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
                putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
                putExtra(RecognizerIntent.EXTRA_LANGUAGE, Locale.getDefault())
            }
            speechRecognizer?.setRecognitionListener(object : RecognitionListener {
                override fun onReadyForSpeech(params: Bundle?) {}
                override fun onBeginningOfSpeech() {}
                override fun onRmsChanged(rmsdB: Float) {}
                override fun onBufferReceived(buffer: ByteArray?) {}
                override fun onEndOfSpeech() {}
                override fun onError(error: Int) {
                    Log.e("VibeViewModel", "Speech recognizer error: $error")
                }
                override fun onResults(results: Bundle?) {
                    val matches = results?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)
                    if (!matches.isNullOrEmpty()) {
                        _userTranscription.value = matches[0]
                        Log.d("VibeViewModel", "Speech transcription success: ${matches[0]}")
                    }
                }
                override fun onPartialResults(partialResults: Bundle?) {}
                override fun onEvent(eventType: Int, params: Bundle?) {}
            })
            try {
                speechRecognizer?.startListening(intent)
            } catch (e: Exception) {
                Log.e("VibeViewModel", "Speech listening error: ${e.message}")
            }
        }
    }

    fun recordPress() {
        _userTranscription.value = ""
        audioManager.startRecording()
        _isRecordingVoice.value = true
        startSpeechToText()
    }

    fun recordRelease() {
        _isRecordingVoice.value = false
        try {
            speechRecognizer?.stopListening()
        } catch (e: Exception) {
            Log.e("VibeViewModel", "Speech recognizer stop listening error: ${e.message}")
        }

        viewModelScope.launch {
            // Wait brief moment for recording file synthesis to commit
            delay(200)
            val result = audioManager.stopRecording()
            if (result != null) {
                val spokenText = _userTranscription.value.ifEmpty { "vibe recording" }
                val currentFriend = _selectedContact.value.name

                // 1. Insert user's voice clip message
                val message = VibeMessage(
                    sender = "Me",
                    senderAvatar = "👤",
                    type = "VOICE",
                    audioPath = result.audioPath,
                    audioDurationMs = result.durationMs,
                    waveformData = result.waveformData,
                    text = spokenText,
                    isEphemeral = _burnOnceMode.value,
                    lifespanSeconds = 12 // 12 seconds countdown for GenZ once played
                )
                repository.insertMessage(message)

                // Sync to Supabase if configured
                if (SupabaseAuthService.isConfigured()) {
                    val myUid = _currentUser.value?.uid
                    if (myUid != null) {
                        val parts = currentFriend.split("#")
                        if (parts.size == 2) {
                            val uName = parts[0]
                            val uTag = parts[1]
                            val friend = vibeDb.userDao().getAllUsers().find { it.username == uName && it.tag == uTag }
                            val friendUid = friend?.uid
                            if (friendUid != null) {
                                SupabaseDbService.sendMessage(
                                    senderUid = myUid,
                                    receiverUid = friendUid,
                                    senderName = _currentUser.value?.username ?: "Me",
                                    senderAvatar = _currentUser.value?.avatar ?: "👤",
                                    msg = message
                                )
                            }
                        }
                    }
                }

                // 2. Trigger response
                if (!SupabaseAuthService.isConfigured() && currentFriend in listOf("Luna 🌟", "Kai ⚡", "Zoe ✨")) {
                    handleSimulatedFriendResponse(currentFriend, spokenText)
                }
            }
        }
    }

    // Send text message action
    fun sendTextMessage(text: String) {
        viewModelScope.launch {
            val message = VibeMessage(
                sender = "Me",
                senderAvatar = "👤",
                type = "TEXT",
                text = text,
                isEphemeral = _burnOnceMode.value,
                lifespanSeconds = 15 // text vanishes after 15s if ephemeral
            )
            repository.insertMessage(message)

            val currentFriend = _selectedContact.value.name
            
            // Sync to Supabase if configured
            if (SupabaseAuthService.isConfigured()) {
                val myUid = _currentUser.value?.uid
                if (myUid != null) {
                    val parts = currentFriend.split("#")
                    if (parts.size == 2) {
                        val uName = parts[0]
                        val uTag = parts[1]
                        val friend = vibeDb.userDao().getAllUsers().find { it.username == uName && it.tag == uTag }
                        val friendUid = friend?.uid
                        if (friendUid != null) {
                            SupabaseDbService.sendMessage(
                                senderUid = myUid,
                                receiverUid = friendUid,
                                senderName = _currentUser.value?.username ?: "Me",
                                senderAvatar = _currentUser.value?.avatar ?: "👤",
                                msg = message
                            )
                        }
                    }
                }
            }

            if (!SupabaseAuthService.isConfigured() && currentFriend in listOf("Luna 🌟", "Kai ⚡", "Zoe ✨")) {
                handleSimulatedFriendResponse(currentFriend, text)
            }
        }
    }

    // Send sticker action
    fun sendSticker(stickerName: String, isKeyboardPaste: Boolean = false) {
        viewModelScope.launch {
            val message = VibeMessage(
                sender = "Me",
                senderAvatar = "👤",
                type = if (isKeyboardPaste) "TEXT" else "STICKER",
                stickerName = if (isKeyboardPaste) null else stickerName,
                text = if (isKeyboardPaste) stickerName else "Sent Sticker",
                isEphemeral = _burnOnceMode.value,
                lifespanSeconds = 8
            )
            repository.insertMessage(message)

            val currentFriend = _selectedContact.value.name
            
            // Sync to Supabase if configured
            if (SupabaseAuthService.isConfigured()) {
                val myUid = _currentUser.value?.uid
                if (myUid != null) {
                    val parts = currentFriend.split("#")
                    if (parts.size == 2) {
                        val uName = parts[0]
                        val uTag = parts[1]
                        val friend = vibeDb.userDao().getAllUsers().find { it.username == uName && it.tag == uTag }
                        val friendUid = friend?.uid
                        if (friendUid != null) {
                            SupabaseDbService.sendMessage(
                                senderUid = myUid,
                                receiverUid = friendUid,
                                senderName = _currentUser.value?.username ?: "Me",
                                senderAvatar = _currentUser.value?.avatar ?: "👤",
                                msg = message
                            )
                        }
                    }
                }
            }

            if (!SupabaseAuthService.isConfigured() && currentFriend in listOf("Luna 🌟", "Kai ⚡", "Zoe ✨")) {
                handleSimulatedFriendResponse(currentFriend, "Sent sticker: $stickerName")
            }
        }
    }

    fun updateProfile(newUsername: String, newBio: String, newAvatar: String, newPasswordOnSupabase: String?) {
        viewModelScope.launch(Dispatchers.IO) {
            val user = _currentUser.value ?: return@launch
            val updatedUser = user.copy(
                username = newUsername,
                bio = newBio,
                avatar = newAvatar
            )
            // Save to local database
            vibeDb.userDao().insertUser(updatedUser)
            _currentUser.value = updatedUser

            // Sync to Supabase if configured
            if (SupabaseAuthService.isConfigured()) {
                try {
                    SupabaseDbService.upsertProfile(updatedUser)
                } catch (e: Exception) {
                    Log.e("VibeViewModel", "Error syncing profile update to Supabase: ${e.message}")
                }
                
                if (!newPasswordOnSupabase.isNullOrBlank()) {
                    try {
                        SupabaseAuthService.updatePassword(newPasswordOnSupabase)
                    } catch (e: Exception) {
                        Log.e("VibeViewModel", "Error updating password on Supabase: ${e.message}")
                    }
                }
            }
        }
    }

    // Active Playback tracking & Ephemeral Trigger
    fun playMessageAudio(message: VibeMessage) {
        if (message.audioPath != null) {
            audioManager.startPlayback(message.audioPath) {
                // On playback completion, if it's ephemeral, mark as listened
                if (message.isEphemeral && !message.isListened) {
                    viewModelScope.launch {
                        val updated = message.copy(
                            isListened = true,
                            countdownStartedAt = System.currentTimeMillis()
                        )
                        repository.updateMessage(updated)
                    }
                }
            }
            // Mark as listened immediately when we hit play so countdown starts!
            if (message.isEphemeral && !message.isListened) {
                viewModelScope.launch {
                    val updated = message.copy(
                        isListened = true,
                        countdownStartedAt = System.currentTimeMillis()
                    )
                    repository.updateMessage(updated)
                }
            }
        }
    }

    fun openEphemeralSticker(message: VibeMessage) {
        if (message.isEphemeral && !message.isListened) {
            viewModelScope.launch {
                val updated = message.copy(
                    isListened = true,
                    countdownStartedAt = System.currentTimeMillis()
                )
                repository.updateMessage(updated)
            }
        }
    }

    // SlayGPT Gemini AI logic + Voice vocalizer synthesis
    private fun handleSlayGPTResponse(userPrompt: String) {
        viewModelScope.launch {
            _isAiLoading.value = true
            
            // Get conversation history to supply context to SlayGPT
            val history = activeMessages.value.takeLast(5)
                .map { "${it.sender}: ${it.text ?: ""}" }

            // Call Gemini
            val responseText = GeminiVibeClient.getSlayGPTResponse(userPrompt, history)

            // Try to synthesize to real voice wave file!
            if (isTtsReady && ttsManager != null) {
                ttsManager?.synthesizeSpeechToFile(
                    text = responseText,
                    onFileReady = { file, durationMs ->
                        viewModelScope.launch {
                            // Generate mock waveform
                            val amplitudes = List(25) { (0.2f..1.0f).random() }
                            val waveStr = amplitudes.joinToString(",") { String.format("%.2f", it) }

                            val voiceReply = VibeMessage(
                                sender = "SlayGPT AI 🤖",
                                senderAvatar = "🤖",
                                type = "VOICE",
                                audioPath = file.absolutePath,
                                audioDurationMs = durationMs,
                                waveformData = waveStr,
                                text = responseText,
                                isEphemeral = _burnOnceMode.value,
                                lifespanSeconds = 15 // 15 seconds visual countdown once opened
                            )
                            repository.insertMessage(voiceReply)
                            _isAiLoading.value = false
                        }
                    },
                    onFailed = { error ->
                        Log.e("VibeViewModel", "TTS synthesis failed: ${error.message}. Fallback to text message.")
                        viewModelScope.launch {
                            insertTextReply("SlayGPT AI 🤖", "🤖", responseText)
                            _isAiLoading.value = false
                        }
                    }
                )
            } else {
                // Fallback to text
                insertTextReply("SlayGPT AI 🤖", "🤖", responseText)
                _isAiLoading.value = false
            }
        }
    }

    // Simulated offline replies for Luna, Kai, Zoe
    private fun handleSimulatedFriendResponse(friendName: String, userSpoken: String) {
        viewModelScope.launch {
            _isAiLoading.value = true
            delay(1500) // Simulated typing delay

            val (avatar, text, type, stickerName) = when (friendName) {
                "Luna 🌟" -> {
                    val responses = listOf(
                        Quad("🌟", "OMGG that is such cosmic energy! fr fr! 🌌✨", "VOICE", null),
                        Quad("🌟", "My tarot cards literally predicted this exact vibe check! 🃏🔮", "VOICE", null),
                        Quad("🌟", "slay", "STICKER", "💅 Slay")
                    ).random()
                    responses
                }
                "Kai ⚡" -> {
                    val responses = listOf(
                        Quad("⚡", "SHEESH! That was insane, let's gooo! 🛹🎮", "VOICE", null),
                        Quad("⚡", "No cap, that's clean! fr fr ⚡⚡", "VOICE", null),
                        Quad("⚡", "no_cap", "STICKER", "🧢 No Cap")
                    ).random()
                    responses
                }
                "Zoe ✨" -> {
                    val responses = listOf(
                        Quad("✨", "Oh my god, not the drama! Spill more right now! 🍿👀", "VOICE", null),
                        Quad("✨", "Literally living rent free in my mind! sheesh!", "VOICE", null),
                        Quad("✨", "dead", "STICKER", "💀 Dead")
                    ).random()
                    responses
                }
                else -> Quad("👤", "fr fr sheesh!", "TEXT", null)
            }

            if (type == "VOICE") {
                // Generate simulated vocal response
                val fakePath = "mock://friend_vibe_note_${System.currentTimeMillis()}"
                val fakeAmplitudes = List(20) { (0.15f..0.95f).random() }
                val fakeWaveStr = fakeAmplitudes.joinToString(",") { String.format("%.2f", it) }

                val fakeVoice = VibeMessage(
                    sender = friendName,
                    senderAvatar = avatar,
                    type = "VOICE",
                    audioPath = fakePath,
                    audioDurationMs = (2000L..5000L).random(),
                    waveformData = fakeWaveStr,
                    text = text,
                    isEphemeral = _burnOnceMode.value,
                    lifespanSeconds = 12
                )
                repository.insertMessage(fakeVoice)
            } else if (type == "STICKER") {
                val stickerReply = VibeMessage(
                    sender = friendName,
                    senderAvatar = avatar,
                    type = "STICKER",
                    stickerName = stickerName,
                    text = "Replied with sticker",
                    isEphemeral = _burnOnceMode.value,
                    lifespanSeconds = 8
                )
                repository.insertMessage(stickerReply)
            } else {
                insertTextReply(friendName, avatar, text)
            }

            _isAiLoading.value = false
        }
    }

    private suspend fun insertTextReply(sender: String, avatar: String, text: String) {
        val reply = VibeMessage(
            sender = sender,
            senderAvatar = avatar,
            type = "TEXT",
            text = text,
            isEphemeral = _burnOnceMode.value,
            lifespanSeconds = 10
        )
        repository.insertMessage(reply)
    }

    private fun ClosedRange<Float>.random() = 
        start + (endInclusive - start) * java.util.Random().nextFloat()

    // Periodically decrement timers on played ephemeral items, and expire them
    private suspend fun tickEphemeralMessages() {
        val messages = activeMessages.value
        messages.forEach { msg ->
            if (msg.isEphemeral && msg.isListened && !msg.isExpired) {
                val elapsedSec = if (msg.countdownStartedAt != null) {
                    ((System.currentTimeMillis() - msg.countdownStartedAt) / 1000L).toInt()
                } else 0

                val remaining = (msg.lifespanSeconds - elapsedSec).coerceAtLeast(0)
                if (remaining <= 0) {
                    // Mark as expired to fade it out forever!
                    repository.updateMessage(msg.copy(isExpired = true))
                    Log.d("VibeViewModel", "Message expired: ${msg.id}")
                }
            }
        }
    }

    fun clearHistory() {
        viewModelScope.launch {
            repository.clearExpired()
            // Clear all messages except welcome
            val currentMsgs = activeMessages.value
            currentMsgs.forEach { msg ->
                if (msg.sender == "Me" || (msg.text != _selectedContact.value.welcomeMessage)) {
                    repository.deleteMessage(msg)
                }
            }
        }
    }

    fun unfriendContact(contact: Contact) {
        viewModelScope.launch {
            val contactName = contact.name
            
            // 1. Delete all messages locally where sender is contact.name or sender is "Me"
            val allMessages = repository.getAllMessages().first()
            allMessages.forEach { msg ->
                if (msg.sender == contactName || msg.sender == "Me") {
                    repository.deleteMessage(msg)
                }
            }

            // 2. Set friend status to NONE locally
            val parts = contactName.split("#")
            if (parts.size == 2) {
                val uName = parts[0]
                val uTag = parts[1]
                val friendUser = vibeDb.userDao().getAllUsers().find { it.username == uName && it.tag == uTag }
                if (friendUser != null) {
                    val updated = friendUser.copy(friendStatus = "NONE", isFriend = false)
                    vibeDb.userDao().updateUser(updated)
                    
                    // Sync unfriend to Supabase if configured
                    if (SupabaseAuthService.isConfigured()) {
                        val myUid = _currentUser.value?.uid
                        if (myUid != null) {
                            SupabaseDbService.unfriendUser(myUid, friendUser.uid)
                            SupabaseDbService.deleteMessagesBetween(myUid, friendUser.uid)
                        }
                    }
                }
            } else {
                // Default/simulated contact with no tag, like "Luna 🌟", we find by username/name
                val friendUser = vibeDb.userDao().getAllUsers().find { it.username == contactName || it.fullDisplayName == contactName || (it.username + " " + it.avatar) == contactName }
                if (friendUser != null) {
                    val updated = friendUser.copy(friendStatus = "NONE", isFriend = false)
                    vibeDb.userDao().updateUser(updated)
                }
            }

            // 3. Reset selected contact to placeholder if selected contact was the unfriended one
            if (_selectedContact.value == contact) {
                _selectedContact.value = placeholderContact
            }
        }
    }

    override fun onCleared() {
        super.onCleared()
        audioManager.release()
        ttsManager?.shutdown()
        try {
            speechRecognizer?.destroy()
        } catch (e: Exception) {
            Log.e("VibeViewModel", "Speech recognizer destroy error: ${e.message}")
        }
    }
}

// Simple quad holder
data class Quad<A, B, C, D>(val first: A, val second: B, val third: C, val fourth: D)
