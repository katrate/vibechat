package com.example

import android.Manifest
import android.content.pm.PackageManager
import android.os.Bundle
import android.widget.Toast
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.activity.viewModels
import androidx.compose.animation.*
import androidx.compose.animation.core.*
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.*
import androidx.compose.material.icons.outlined.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.scale
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shadow
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.content.ContextCompat
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import coil.compose.AsyncImage
import com.example.data.VibeMessage
import com.example.ui.Contact
import com.example.ui.VibeViewModel
import com.example.ui.theme.*
import com.example.util.SupabaseAuthService
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

class MainActivity : ComponentActivity() {
    private val viewModel: VibeViewModel by viewModels()

    private val requestPermissionLauncher = registerForActivityResult(
        ActivityResultContracts.RequestPermission()
    ) { isGranted ->
        if (isGranted) {
            Toast.makeText(this, "Vibe mic ready, bestie! 🎤💅", Toast.LENGTH_SHORT).show()
        } else {
            Toast.makeText(this, "Can't record voice notes without mic access, no cap! 🧢", Toast.LENGTH_LONG).show()
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()

        // Check and request record audio permission
        if (ContextCompat.checkSelfPermission(this, Manifest.permission.RECORD_AUDIO) != PackageManager.PERMISSION_GRANTED) {
            requestPermissionLauncher.launch(Manifest.permission.RECORD_AUDIO)
        }

        setContent {
            MyApplicationTheme {
                Scaffold(
                    modifier = Modifier.fillMaxSize().background(CosmicVoid),
                    contentWindowInsets = WindowInsets.safeDrawing
                ) { innerPadding ->
                    Box(
                        modifier = Modifier
                            .fillMaxSize()
                            .padding(innerPadding)
                            .background(CosmicVoid)
                    ) {
                        val currentUser by viewModel.currentUser.collectAsStateWithLifecycle()
                        var currentScreen by remember { mutableStateOf(VibeScreen.ONBOARDING) }

                        LaunchedEffect(currentUser) {
                            if (currentUser == null) {
                                currentScreen = VibeScreen.ONBOARDING
                            } else if (currentScreen == VibeScreen.ONBOARDING) {
                                currentScreen = VibeScreen.HOME
                            }
                        }

                        when (currentScreen) {
                            VibeScreen.ONBOARDING -> {
                                VibeOnboardingScreen(
                                    viewModel = viewModel,
                                    onComplete = {
                                        currentScreen = VibeScreen.HOME
                                    }
                                )
                            }
                            VibeScreen.HOME -> {
                                VibeHomeScreen(
                                    viewModel = viewModel,
                                    onEnterChat = { contact ->
                                        viewModel.selectContact(contact)
                                        currentScreen = VibeScreen.CHAT
                                    },
                                    onNavigateToSearch = {
                                        currentScreen = VibeScreen.SEARCH
                                    },
                                    onNavigateToSettings = {
                                        currentScreen = VibeScreen.SUPABASE_SETTINGS
                                    }
                                )
                            }
                            VibeScreen.CHAT -> {
                                VibeChatScreen(
                                    viewModel = viewModel,
                                    onBackToHome = {
                                        currentScreen = VibeScreen.HOME
                                    }
                                )
                            }
                            VibeScreen.SEARCH -> {
                                VibeSearchScreen(
                                    viewModel = viewModel,
                                    onBack = {
                                        currentScreen = VibeScreen.HOME
                                    }
                                )
                            }
                            VibeScreen.SUPABASE_SETTINGS -> {
                                SupabaseSettingsScreen(
                                    viewModel = viewModel,
                                    onBack = {
                                        currentScreen = VibeScreen.HOME
                                    }
                                )
                            }
                        }
                    }
                }
            }
        }
    }
}

enum class VibeScreen {
    ONBOARDING,
    HOME,
    CHAT,
    SEARCH,
    SUPABASE_SETTINGS
}

@Composable
fun VibeHomeScreen(
    viewModel: VibeViewModel,
    onEnterChat: (Contact) -> Unit,
    onNavigateToSearch: () -> Unit,
    onNavigateToSettings: () -> Unit
) {
    val contactsList by viewModel.contacts.collectAsStateWithLifecycle()
    val currentUser by viewModel.currentUser.collectAsStateWithLifecycle()
    val incomingRequests by viewModel.incomingRequests.collectAsStateWithLifecycle()

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(CosmicVoid)
            .padding(16.dp)
    ) {
        // --- 1. Branding Header ---
        Row(
            modifier = Modifier.fillMaxWidth().padding(bottom = 8.dp),
            horizontalArrangement = Arrangement.SpaceBetween,
            verticalAlignment = Alignment.CenterVertically
        ) {
            Column {
                Text(
                    text = "VIBE SPACE",
                    style = TextStyle(
                        fontFamily = FontFamily.SansSerif,
                        fontWeight = FontWeight.Black,
                        fontSize = 28.sp,
                        letterSpacing = 2.sp,
                        color = Color.White,
                        shadow = Shadow(color = ElectricPurple, blurRadius = 12f)
                    )
                )
                currentUser?.let { user ->
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(
                            text = "logged as ",
                            fontSize = 11.sp,
                            color = Color.Gray
                        )
                        Text(
                            text = "${user.username}#${user.tag}",
                            fontSize = 11.sp,
                            fontWeight = FontWeight.Bold,
                            color = NeonLime
                        )
                    }
                }
            }
            
            Row(verticalAlignment = Alignment.CenterVertically) {
                IconButton(
                    onClick = onNavigateToSettings,
                    modifier = Modifier
                        .background(Color(0xFF1E2235), CircleShape)
                        .size(36.dp)
                ) {
                    Icon(
                        imageVector = Icons.Default.Settings,
                        contentDescription = "Profile Settings",
                        tint = IceCyan,
                        modifier = Modifier.size(18.dp)
                    )
                }
            }
        }

        // --- 1.1 Logout / Actions Row ---
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(bottom = 12.dp),
            horizontalArrangement = Arrangement.SpaceBetween,
            verticalAlignment = Alignment.CenterVertically
        ) {
            Text(
                text = "zero texts • audio hangout fr fr",
                fontSize = 11.sp,
                color = Color.Gray,
                fontStyle = FontStyle.Italic
            )
            Text(
                text = "LOG OUT 💨",
                fontSize = 10.sp,
                fontWeight = FontWeight.Black,
                color = CyberPink,
                modifier = Modifier
                    .clickable { viewModel.logoutUser() }
                    .border(1.dp, CyberPink.copy(alpha = 0.3f), RoundedCornerShape(4.dp))
                    .padding(horizontal = 6.dp, vertical = 2.dp)
            )
        }

        Spacer(modifier = Modifier.height(4.dp))

        // --- 1.2 Interactive Search & Add Friend Banner ---
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(16.dp))
                .background(Color(0xFF1B1D30))
                .border(1.dp, Brush.linearGradient(listOf(ElectricPurple, IceCyan)), RoundedCornerShape(16.dp))
                .clickable { onNavigateToSearch() }
                .padding(12.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Icon(
                imageVector = Icons.Default.Search,
                contentDescription = "Find friends",
                tint = NeonLime,
                modifier = Modifier.size(22.dp)
            )
            Spacer(modifier = Modifier.width(10.dp))
            Column(modifier = Modifier.weight(1f)) {
                Text(
                    text = "FIND SOMEONE / ADD FRIEND ⚡",
                    fontSize = 12.sp,
                    fontWeight = FontWeight.Bold,
                    color = Color.White
                )
                Text(
                    text = "Search by username or exact #code tag",
                    fontSize = 10.sp,
                    color = Color.Gray
                )
            }
            Icon(
                imageVector = Icons.Default.ArrowForward,
                contentDescription = "Search page",
                tint = Color.Gray,
                modifier = Modifier.size(16.dp)
            )
        }

        // --- 1.3 Incoming Friend Requests Badge ---
        if (incomingRequests.isNotEmpty()) {
            Spacer(modifier = Modifier.height(8.dp))
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(12.dp))
                    .background(CyberPink.copy(alpha = 0.15f))
                    .border(1.dp, CyberPink, RoundedCornerShape(12.dp))
                    .clickable { onNavigateToSearch() }
                    .padding(10.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.Center
            ) {
                Text(
                    text = "👀 YOU HAVE ${incomingRequests.size} INCOMING VIBE REQUESTS fr! TAP TO ACCEPT 💅",
                    fontSize = 10.sp,
                    fontWeight = FontWeight.Black,
                    color = CyberPink,
                    textAlign = TextAlign.Center
                )
            }
        }

        Spacer(modifier = Modifier.height(12.dp))

        // --- 2. Gorgeous Animated Hero Banner ---
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .height(130.dp)
                .clip(RoundedCornerShape(24.dp))
                .border(1.dp, Brush.linearGradient(listOf(ElectricPurple, CyberPink)), RoundedCornerShape(24.dp))
        ) {
            Image(
                painter = painterResource(id = R.drawable.img_vibe_hero),
                contentDescription = "Cosmic Vibe Soundwaves",
                modifier = Modifier.fillMaxSize(),
                contentScale = ContentScale.Crop
            )
            Box(
                modifier = Modifier
                    .fillMaxSize()
                    .background(
                        Brush.verticalGradient(
                            colors = listOf(Color.Transparent, Color.Black.copy(alpha = 0.85f))
                        )
                    )
            )
            Column(
                modifier = Modifier
                    .fillMaxSize()
                    .padding(12.dp),
                verticalArrangement = Arrangement.Bottom
            ) {
                Text(
                    text = "WELCOME TO THE VIBE ZONE ⚡",
                    fontSize = 13.sp,
                    fontWeight = FontWeight.Black,
                    color = NeonLime,
                    letterSpacing = 1.sp
                )
                Spacer(modifier = Modifier.height(2.dp))
                Text(
                    text = "Tap any contact to start audio-first conversations. Send quick audio clips and ephemeral reaction stickers that vaporize once seen! 💅🎙️",
                    fontSize = 10.sp,
                    color = Color.LightGray,
                    lineHeight = 13.sp
                )
            }
        }

        Spacer(modifier = Modifier.height(16.dp))

        // --- 3. Friends List Label ---
        Text(
            text = "✨ CHOOSE YOUR BESTIE",
            fontSize = 12.sp,
            fontWeight = FontWeight.Black,
            color = Color.Gray,
            letterSpacing = 1.sp,
            modifier = Modifier.padding(bottom = 8.dp)
        )

        // --- 4. Friends Vertical List ---
        LazyColumn(
            verticalArrangement = Arrangement.spacedBy(10.dp),
            modifier = Modifier.weight(1f)
        ) {
            items(contactsList) { contact ->
                val cardBorder = Brush.linearGradient(
                    colors = when (contact.name) {
                        "SlayGPT AI 🤖" -> listOf(CyberPink, ElectricPurple)
                        else -> listOf(NeonLime, ElectricPurple)
                    }
                )

                if (contact.name == "No Friends Yet 🪐") {
                    Box(modifier = Modifier.fillMaxWidth().padding(16.dp), contentAlignment = Alignment.Center) {
                        Text(text = "No friends yet 🪐", color = Color.Gray)
                    }
                } else {
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(20.dp))
                            .background(Color(0xFF131524))
                            .border(1.dp, cardBorder, RoundedCornerShape(20.dp))
                            .clickable { onEnterChat(contact) }
                            .padding(14.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        // Big glowing avatar
                        Box(
                            modifier = Modifier
                                .size(46.dp)
                                .clip(CircleShape)
                                .background(Color(0xFF1E2235)),
                            contentAlignment = Alignment.Center
                        ) {
                            VibeAvatar(avatar = contact.avatar, modifier = Modifier.fillMaxSize(), textSize = 24.sp)
                        }

                        Spacer(modifier = Modifier.width(14.dp))

                    Column(modifier = Modifier.weight(1f)) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Text(
                                text = contact.name,
                                fontWeight = FontWeight.Black,
                                fontSize = 15.sp,
                                color = Color.White
                            )
                            Spacer(modifier = Modifier.width(6.dp))
                            // Glowing green dot for online status
                            Box(
                                modifier = Modifier
                                    .size(8.dp)
                                    .clip(CircleShape)
                                    .background(NeonLime)
                            )
                            Spacer(modifier = Modifier.width(6.dp))
                            Box(
                                modifier = Modifier
                                    .clip(RoundedCornerShape(6.dp))
                                    .background(ElectricPurple)
                                    .padding(horizontal = 5.dp, vertical = 2.dp)
                            ) {
                                Text(
                                    text = "ONLINE",
                                    fontSize = 8.sp,
                                    fontWeight = FontWeight.Black,
                                    color = Color.White
                                )
                            }
                        }
                        Spacer(modifier = Modifier.height(2.dp))
                        Text(
                            text = contact.bio,
                            fontSize = 11.sp,
                            color = Color.Gray,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis
                        )
                    }

                    Spacer(modifier = Modifier.width(8.dp))

                    // "Hop in" indicator action
                    Icon(
                        imageVector = Icons.Default.PlayArrow,
                        contentDescription = "Enter chat",
                        tint = NeonLime,
                        modifier = Modifier.size(20.dp)
                    )
                }
                }
            }
        }

        Spacer(modifier = Modifier.height(8.dp))

        // --- 5. Global greeting banner ---
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(12.dp))
                .background(Color(0xFF0F111E))
                .padding(10.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.Center
        ) {
            Icon(
                imageVector = Icons.Default.Favorite,
                contentDescription = "Vibe Space",
                tint = CyberPink,
                modifier = Modifier.size(14.dp)
            )
            Spacer(modifier = Modifier.width(6.dp))
            Text(
                text = "✨ Logged into Vibe Space • Keep it 100% real fr fr",
                fontSize = 10.sp,
                fontWeight = FontWeight.Bold,
                color = Color.Gray
            )
        }
    }
}

@Composable
fun VibeChatScreen(viewModel: VibeViewModel, onBackToHome: () -> Unit) {
    val activeContact by viewModel.selectedContact.collectAsStateWithLifecycle()
    val messages by viewModel.activeMessages.collectAsStateWithLifecycle()
    val isRecordingVoice by viewModel.isRecordingVoice.collectAsStateWithLifecycle()
    val isAiLoading by viewModel.isAiLoading.collectAsStateWithLifecycle()
    val burnOnceMode by viewModel.burnOnceMode.collectAsStateWithLifecycle()
    val liveWaveAmps by viewModel.audioManager.liveWaveAmplitudes.collectAsStateWithLifecycle()
    val recordingDurationSec by viewModel.audioManager.recordingDurationSec.collectAsStateWithLifecycle()
    val contactsList by viewModel.contacts.collectAsStateWithLifecycle()

    var showStickerDrawer by remember { mutableStateOf(false) }
    var textInputState by remember { mutableStateOf("") }
    val coroutineScope = rememberCoroutineScope()
    val listState = rememberLazyListState()

    // Scroll to bottom when messages list size increases
    LaunchedEffect(messages.size) {
        if (messages.isNotEmpty()) {
            listState.animateScrollToItem(messages.size - 1)
        }
    }

    Column(modifier = Modifier.fillMaxSize()) {
        // --- 1. Top Bar Banner ---
        VibeTopAppBar(
            activeContact = activeContact,
            onClearHistory = { viewModel.clearHistory() },
            onUnfriend = { 
                viewModel.unfriendContact(activeContact)
                onBackToHome()
            },
            onBackToHome = onBackToHome
        )

        // --- 2. Contact Selector Carousel ---
        ContactCarousel(
            contacts = contactsList,
            selectedContact = activeContact,
            onSelectContact = { contact ->
                viewModel.selectContact(contact)
                showStickerDrawer = false
            }
        )

        Divider(color = Color(0xFF1E293B), thickness = 1.dp)

        // --- 3. Chat Messages Workspace ---
        Box(
            modifier = Modifier
                .weight(1f)
                .fillMaxWidth()
        ) {
            if (messages.isEmpty() || (messages.size == 1 && messages.first().sender == activeContact.name && messages.first().text == activeContact.welcomeMessage)) {
                // Onboarding screen with background generated art
                OnboardingPlaceholder(
                    welcomeText = activeContact.welcomeMessage,
                    friendName = activeContact.name
                )
            } else {
                LazyColumn(
                    state = listState,
                    modifier = Modifier
                        .fillMaxSize()
                        .padding(horizontal = 12.dp),
                    contentPadding = PaddingValues(top = 12.dp, bottom = 80.dp)
                ) {
                    items(messages) { message ->
                        if (!message.isExpired) {
                            MessageBubbleItem(
                                message = message,
                                onPlayAudio = { viewModel.playMessageAudio(message) },
                                onOpenSticker = { viewModel.openEphemeralSticker(message) },
                                currentPlaybackProgress = viewModel.audioManager.playbackProgress.collectAsStateWithLifecycle().value,
                                activePlayPath = viewModel.audioManager.activePlayPath.collectAsStateWithLifecycle().value
                            )
                        }
                    }

                    if (isAiLoading) {
                        item {
                            TypingVibeIndicator(avatar = activeContact.avatar, name = activeContact.name)
                        }
                    }
                }
            }

            // --- 4. Live Recording overlay panel ---
            if (isRecordingVoice) {
                RecordingOverlay(
                    liveAmplitudes = liveWaveAmps,
                    durationSec = recordingDurationSec
                )
            }
        }

        // --- 6. Control Panel (Voice Recorder, Sticker Drawer trigger, and Paste Entry) ---
        ControlDeck(
            isRecording = isRecordingVoice,
            showStickerDrawer = showStickerDrawer,
            textInput = textInputState,
            onTextInputChange = { textInputState = it },
            onSendText = {
                if (textInputState.trim().isNotEmpty()) {
                    viewModel.sendTextMessage(textInputState.trim())
                    textInputState = ""
                }
            },
            onToggleStickerDrawer = { showStickerDrawer = !showStickerDrawer },
            onRecordStart = { viewModel.recordPress() },
            onRecordEnd = { viewModel.recordRelease() }
        )

        // --- 7. Sticker Drawer ---
        AnimatedVisibility(
            visible = showStickerDrawer,
            enter = slideInVertically(initialOffsetY = { it }) + fadeIn(),
            exit = slideOutVertically(targetOffsetY = { it }) + fadeOut()
        ) {
            StickerDrawerPanel(
                onStickerSelected = { stickerName ->
                    viewModel.sendSticker(stickerName)
                    showStickerDrawer = false
                }
            )
        }
    }
}

@Composable
fun VibeTopAppBar(
    activeContact: Contact?,
    onClearHistory: () -> Unit,
    onUnfriend: () -> Unit,
    onBackToHome: (() -> Unit)? = null
) {
    Surface(
        color = CosmicVoid,
        tonalElevation = 4.dp
    ) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 16.dp, vertical = 12.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.SpaceBetween
        ) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                if (onBackToHome != null) {
                    IconButton(
                        onClick = onBackToHome,
                        modifier = Modifier
                            .padding(end = 10.dp)
                            .background(Color(0xFF1E293B), CircleShape)
                            .size(36.dp)
                    ) {
                        Icon(
                            imageVector = Icons.Default.ArrowBack,
                            contentDescription = "Back to Space",
                            tint = NeonLime,
                            modifier = Modifier.size(18.dp)
                        )
                    }
                }
                Column {
                    Text(
                        text = "VIBE",
                        style = TextStyle(
                            fontFamily = FontFamily.SansSerif,
                            fontWeight = FontWeight.Black,
                            fontSize = 24.sp,
                            letterSpacing = 2.sp,
                            color = Color.White,
                            shadow = Shadow(color = ElectricPurple, blurRadius = 10f)
                        )
                    )
                    Text(
                        text = if (onBackToHome != null) "talking with ${activeContact?.name?.substringBefore(" ")} fr" else "voice + audio first • fr fr",
                        fontSize = 11.sp,
                        color = Color.Gray,
                        fontStyle = FontStyle.Italic
                    )
                }
            }

            Row(verticalAlignment = Alignment.CenterVertically) {
                IconButton(
                    onClick = onClearHistory,
                    modifier = Modifier
                        .background(Color(0xFF1E293B), CircleShape)
                        .size(36.dp)
                ) {
                    Icon(
                        imageVector = Icons.Default.DeleteSweep,
                        contentDescription = "Clear History",
                        tint = CyberPink,
                        modifier = Modifier.size(20.dp)
                    )
                }
                
                if (onBackToHome != null && activeContact?.name != "No Friends Yet 🪐") {
                    Spacer(modifier = Modifier.width(8.dp))
                    IconButton(
                        onClick = onUnfriend,
                        modifier = Modifier
                            .background(Color(0xFF1E293B), CircleShape)
                            .size(36.dp)
                    ) {
                        Icon(
                            imageVector = Icons.Default.PersonRemove,
                            contentDescription = "Unfriend",
                            tint = Color.Red,
                            modifier = Modifier.size(20.dp)
                        )
                    }
                }
            }
        }
    }
}

@Composable
fun ContactCarousel(
    contacts: List<Contact>,
    selectedContact: Contact,
    onSelectContact: (Contact) -> Unit
) {
    LazyRow(
        modifier = Modifier
            .fillMaxWidth()
            .padding(vertical = 10.dp),
        contentPadding = PaddingValues(horizontal = 16.dp),
        horizontalArrangement = Arrangement.spacedBy(10.dp)
    ) {
        items(contacts) { contact ->
            val isSelected = contact.name == selectedContact.name
            val borderBrush = if (isSelected) {
                Brush.linearGradient(listOf(NeonLime, ElectricPurple))
            } else {
                Brush.linearGradient(listOf(Color(0xFF334155), Color(0xFF1E293B)))
            }

            Row(
                modifier = Modifier
                    .clip(RoundedCornerShape(20.dp))
                    .background(if (isSelected) Color(0xFF1E1E2F) else Color(0xFF13141F))
                    .border(
                        width = if (isSelected) 2.dp else 1.dp,
                        brush = borderBrush,
                        shape = RoundedCornerShape(20.dp)
                    )
                    .clickable { onSelectContact(contact) }
                    .padding(horizontal = 14.dp, vertical = 8.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                VibeAvatar(
                    avatar = contact.avatar,
                    modifier = Modifier.size(24.dp).padding(end = 4.dp),
                    textSize = 18.sp
                )
                Column {
                    Text(
                        text = contact.name.substringBefore(" "),
                        fontWeight = FontWeight.Bold,
                        fontSize = 13.sp,
                        color = if (isSelected) Color.White else Color.Gray
                    )
                    if (isSelected) {
                        Text(
                            text = "ONLINE",
                            fontSize = 8.sp,
                            fontWeight = FontWeight.Black,
                            color = NeonLime,
                            letterSpacing = 0.5.sp
                        )
                    }
                }
            }
        }
    }
}

@Composable
fun OnboardingPlaceholder(welcomeText: String, friendName: String) {
    Box(
        modifier = Modifier
            .fillMaxSize()
            .padding(16.dp),
        contentAlignment = Alignment.Center
    ) {
        Column(
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.Center,
            modifier = Modifier
                .fillMaxWidth(0.9f)
                .clip(RoundedCornerShape(24.dp))
                .background(Color(0xFF131524))
                .border(1.dp, Brush.linearGradient(listOf(ElectricPurple, CyberPink)), RoundedCornerShape(24.dp))
                .padding(24.dp)
        ) {
            // Display custom generated banner art!
            Image(
                painter = painterResource(id = R.drawable.img_vibe_hero),
                contentDescription = "Vibe Space Background Art",
                modifier = Modifier
                    .fillMaxWidth()
                    .height(140.dp)
                    .clip(RoundedCornerShape(16.dp)),
                contentScale = ContentScale.Crop
            )

            Spacer(modifier = Modifier.height(20.dp))

            Text(
                text = "Talking to $friendName",
                fontWeight = FontWeight.Black,
                fontSize = 20.sp,
                color = Color.White
            )

            Spacer(modifier = Modifier.height(10.dp))

            Text(
                text = welcomeText,
                fontSize = 14.sp,
                color = Color(0xFFCBD5E1),
                textAlign = TextAlign.Center,
                lineHeight = 22.sp
            )

            Spacer(modifier = Modifier.height(20.dp))

            Row(
                modifier = Modifier
                    .clip(RoundedCornerShape(12.dp))
                    .background(Color(0xFF1E293B))
                    .padding(horizontal = 12.dp, vertical = 6.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Icon(
                    imageVector = Icons.Default.Mic,
                    contentDescription = "Hold to Rec",
                    tint = NeonLime,
                    modifier = Modifier.size(16.dp)
                )
                Spacer(modifier = Modifier.width(6.dp))
                Text(
                    text = "Press & Hold Mic to Talk fr fr",
                    fontSize = 11.sp,
                    fontWeight = FontWeight.SemiBold,
                    color = Color.White
                )
            }
        }
    }
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
fun MessageBubbleItem(
    message: VibeMessage,
    onPlayAudio: () -> Unit,
    onOpenSticker: () -> Unit,
    currentPlaybackProgress: Float,
    activePlayPath: String?
) {
    val isMe = message.sender == "Me"
    val isPlaying = activePlayPath == message.audioPath

    // Countdown remaining seconds
    val countdownLeft = if (message.isEphemeral && message.isListened) {
        val elapsed = ((System.currentTimeMillis() - (message.countdownStartedAt ?: System.currentTimeMillis())) / 1000L).toInt()
        (message.lifespanSeconds - elapsed).coerceAtLeast(0)
    } else null

    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(vertical = 6.dp),
        horizontalArrangement = if (isMe) Arrangement.End else Arrangement.Start
    ) {
        if (!isMe) {
            Box(
                modifier = Modifier
                    .size(36.dp)
                    .clip(CircleShape)
                    .background(Color(0xFF1E293B)),
                contentAlignment = Alignment.Center
            ) {
                VibeAvatar(avatar = message.senderAvatar, modifier = Modifier.fillMaxSize(), textSize = 18.sp)
            }
            Spacer(modifier = Modifier.width(8.dp))
        }

        Column(
            horizontalAlignment = if (isMe) Alignment.End else Alignment.Start
        ) {
            // Speaker Name
            Text(
                text = message.sender,
                fontSize = 11.sp,
                fontWeight = FontWeight.Bold,
                color = if (isMe) NeonLime else ElectricPurple,
                modifier = Modifier.padding(start = 6.dp, end = 6.dp, bottom = 2.dp)
            )

            // Message Body Cards
            Box(
                modifier = Modifier
                    .widthIn(max = 280.dp)
                    .clip(
                        RoundedCornerShape(
                            topStart = 16.dp,
                            topEnd = 16.dp,
                            bottomStart = if (isMe) 16.dp else 4.dp,
                            bottomEnd = if (isMe) 4.dp else 16.dp
                        )
                    )
                    .background(
                        if (isMe) {
                            Color(0xFF111E16) // Subdued Neon Green background
                        } else {
                            Color(0xFF181524) // Subdued Neon Purple background
                        }
                    )
                    .border(
                        width = 1.dp,
                        color = if (isMe) NeonLime.copy(alpha = 0.4f) else ElectricPurple.copy(alpha = 0.4f),
                        shape = RoundedCornerShape(
                            topStart = 16.dp,
                            topEnd = 16.dp,
                            bottomStart = if (isMe) 16.dp else 4.dp,
                            bottomEnd = if (isMe) 4.dp else 16.dp
                        )
                    )
                    .combinedClickable(
                        onClick = {
                            if (message.type == "VOICE") {
                                onPlayAudio()
                            } else if (message.type == "STICKER" && message.isEphemeral && !message.isListened) {
                                onOpenSticker()
                            }
                        }
                    )
                    .padding(12.dp)
            ) {
                when (message.type) {
                    "VOICE" -> {
                        Row(
                            verticalAlignment = Alignment.CenterVertically,
                            modifier = Modifier.fillMaxWidth()
                        ) {
                            // Play/Pause button
                            IconButton(
                                onClick = onPlayAudio,
                                modifier = Modifier
                                    .size(34.dp)
                                    .background(
                                        if (isMe) NeonLime else ElectricPurple,
                                        CircleShape
                                    )
                            ) {
                                Icon(
                                    imageVector = if (isPlaying) Icons.Default.Pause else Icons.Default.PlayArrow,
                                    contentDescription = "Play/Pause",
                                    tint = if (isMe) Color.Black else Color.White,
                                    modifier = Modifier.size(18.dp)
                                )
                            }

                            Spacer(modifier = Modifier.width(10.dp))

                            // Waveform rendering
                            Column(modifier = Modifier.weight(1f)) {
                                WaveformVisualizer(
                                    amplitudes = message.getWaveformFloats(),
                                    progress = if (isPlaying) currentPlaybackProgress else 0f,
                                    activeColor = if (isMe) NeonLime else CyberPink,
                                    inactiveColor = WaveformInactive,
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .height(30.dp)
                                )
                                Spacer(modifier = Modifier.height(4.dp))
                                Row(
                                    horizontalArrangement = Arrangement.SpaceBetween,
                                    modifier = Modifier.fillMaxWidth()
                                ) {
                                    Text(
                                        text = "${message.audioDurationMs / 1000}s voice",
                                        fontSize = 9.sp,
                                        color = Color.LightGray
                                    )
                                    // Transcript helper preview
                                    if (!message.text.isNullOrEmpty() && message.text != "vibe recording") {
                                        Text(
                                            text = "\"${message.text}\"",
                                            fontSize = 9.sp,
                                            fontStyle = FontStyle.Italic,
                                            color = Color.Gray,
                                            maxLines = 1,
                                            overflow = TextOverflow.Ellipsis,
                                            modifier = Modifier.widthIn(max = 100.dp)
                                        )
                                    }
                                }
                            }
                        }
                    }
                    "STICKER" -> {
                        Column(horizontalAlignment = Alignment.CenterHorizontally) {
                            if (message.isEphemeral && !message.isListened) {
                                // Burn sticker cover
                                Box(
                                    modifier = Modifier
                                        .size(120.dp)
                                        .clip(RoundedCornerShape(12.dp))
                                        .background(Color(0xFF131524))
                                        .border(1.dp, CyberPink, RoundedCornerShape(12.dp))
                                        .clickable { onOpenSticker() },
                                    contentAlignment = Alignment.Center
                                ) {
                                    Column(horizontalAlignment = Alignment.CenterHorizontally) {
                                        Icon(
                                            imageVector = Icons.Default.LocalFireDepartment,
                                            contentDescription = "Hidden Sticker",
                                            tint = CyberPink,
                                            modifier = Modifier.size(32.dp)
                                        )
                                        Spacer(modifier = Modifier.height(6.dp))
                                        Text(
                                            text = "TAP TO REVEAL fr fr",
                                            fontSize = 9.sp,
                                            fontWeight = FontWeight.Bold,
                                            color = Color.White
                                        )
                                    }
                                }
                            } else {
                                // Reveal sticker
                                val stickerName = message.stickerName ?: ""
                                if (stickerName.startsWith("content://") || stickerName.startsWith("http")) {
                                    // Keyboard pasted rich image sticker
                                    AsyncImage(
                                        model = stickerName,
                                        contentDescription = "Pasted Sticker",
                                        modifier = Modifier
                                            .size(140.dp)
                                            .clip(RoundedCornerShape(12.dp)),
                                        contentScale = ContentScale.Fit
                                    )
                                } else {
                                    // Curated sticker layout
                                    val bubbleBg = when {
                                        stickerName.contains("Slay") -> CyberPink
                                        stickerName.contains("Cap") -> IceCyan
                                        stickerName.contains("Sheesh") -> NeonLime
                                        stickerName.contains("Dead") -> Color(0xFF475569)
                                        stickerName.contains("Rizz") -> ElectricPurple
                                        else -> Color(0xFFE2E8F0)
                                    }

                                    Box(
                                        modifier = Modifier
                                            .clip(RoundedCornerShape(20.dp))
                                            .background(bubbleBg.copy(alpha = 0.2f))
                                            .border(2.dp, bubbleBg, RoundedCornerShape(20.dp))
                                            .padding(horizontal = 20.dp, vertical = 10.dp),
                                        contentAlignment = Alignment.Center
                                    ) {
                                        Text(
                                            text = stickerName,
                                            fontWeight = FontWeight.Black,
                                            fontSize = 24.sp,
                                            color = Color.White,
                                            style = TextStyle(
                                                shadow = Shadow(color = bubbleBg, blurRadius = 8f)
                                            )
                                        )
                                    }
                                }
                            }
                        }
                    }
                    "TEXT" -> {
                        Text(
                            text = message.text ?: "",
                            fontSize = 14.sp,
                            color = Color.White,
                            lineHeight = 20.sp
                        )
                    }
                }
            }

            // Ephemeral indicator below bubble
            if (message.isEphemeral && countdownLeft != null && countdownLeft > 0) {
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    modifier = Modifier.padding(top = 4.dp, start = 4.dp, end = 4.dp)
                ) {
                    Icon(
                        imageVector = Icons.Default.LocalFireDepartment,
                        contentDescription = "Burn indicator",
                        tint = CyberPink,
                        modifier = Modifier.size(12.dp)
                    )
                    Spacer(modifier = Modifier.width(3.dp))
                    Text(
                        text = "Vanishing in ${countdownLeft}s fr!",
                        fontSize = 9.sp,
                        fontWeight = FontWeight.SemiBold,
                        color = CyberPink
                    )
                }
            }
        }

        if (isMe) {
            Spacer(modifier = Modifier.width(8.dp))
            Box(
                modifier = Modifier
                    .size(36.dp)
                    .clip(CircleShape)
                    .background(Color(0xFF1E293B)),
                contentAlignment = Alignment.Center
            ) {
                VibeAvatar(avatar = message.senderAvatar, modifier = Modifier.fillMaxSize(), textSize = 18.sp)
            }
        }
    }
}

@Composable
fun WaveformVisualizer(
    amplitudes: List<Float>,
    progress: Float,
    activeColor: Color,
    inactiveColor: Color,
    modifier: Modifier = Modifier
) {
    Canvas(modifier = modifier) {
        val width = size.width
        val height = size.height
        val barCount = amplitudes.size.coerceAtLeast(1)
        val barWidth = (width / barCount) * 0.7f
        val gap = (width / barCount) * 0.3f

        for (i in 0 until barCount) {
            val amp = amplitudes[i].coerceIn(0.1f, 1.0f)
            val barHeight = height * amp
            val x = i * (barWidth + gap)
            val y = (height - barHeight) / 2f

            val isPlayed = (i.toFloat() / barCount.toFloat()) <= progress
            val color = if (isPlayed) activeColor else inactiveColor

            drawRoundRect(
                color = color,
                topLeft = androidx.compose.ui.geometry.Offset(x, y),
                size = androidx.compose.ui.geometry.Size(barWidth, barHeight),
                cornerRadius = androidx.compose.ui.geometry.CornerRadius(barWidth / 2f, barWidth / 2f)
            )
        }
    }
}

@Composable
fun TypingVibeIndicator(avatar: String, name: String) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(vertical = 8.dp),
        horizontalArrangement = Arrangement.Start
    ) {
        Box(
            modifier = Modifier
                .size(36.dp)
                .clip(CircleShape)
                .background(Color(0xFF1E293B)),
            contentAlignment = Alignment.Center
        ) {
            VibeAvatar(avatar = avatar, modifier = Modifier.fillMaxSize(), textSize = 18.sp)
        }
        Spacer(modifier = Modifier.width(8.dp))
        Column {
            Text(
                text = name,
                fontSize = 11.sp,
                fontWeight = FontWeight.Bold,
                color = ElectricPurple,
                modifier = Modifier.padding(start = 6.dp, end = 6.dp, bottom = 2.dp)
            )
            Box(
                modifier = Modifier
                    .clip(RoundedCornerShape(16.dp))
                    .background(Color(0xFF131124))
                    .border(1.dp, ElectricPurple.copy(alpha = 0.3f), RoundedCornerShape(16.dp))
                    .padding(horizontal = 14.dp, vertical = 10.dp)
            ) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(
                        text = "Recording vocal note... 💅🎙️",
                        fontSize = 12.sp,
                        color = Color.LightGray,
                        fontStyle = FontStyle.Italic
                    )
                    Spacer(modifier = Modifier.width(6.dp))
                    CircularProgressIndicator(
                        modifier = Modifier.size(12.dp),
                        color = CyberPink,
                        strokeWidth = 2.dp
                    )
                }
            }
        }
    }
}

@Composable
fun RecordingOverlay(
    liveAmplitudes: List<Float>,
    durationSec: Int
) {
    val infiniteTransition = rememberInfiniteTransition(label = "recording_pulse")
    val pulseScale by infiniteTransition.animateFloat(
        initialValue = 1f,
        targetValue = 1.15f,
        animationSpec = infiniteRepeatable(
            animation = tween(800, easing = FastOutSlowInEasing),
            repeatMode = RepeatMode.Reverse
        ),
        label = "pulse_scale"
    )

    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(Color.Black.copy(alpha = 0.75f)),
        contentAlignment = Alignment.Center
    ) {
        Column(
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.Center,
            modifier = Modifier
                .fillMaxWidth(0.85f)
                .clip(RoundedCornerShape(28.dp))
                .background(Color(0xFF0F172A))
                .border(2.dp, NeonLime, RoundedCornerShape(28.dp))
                .padding(24.dp)
        ) {
            Box(
                modifier = Modifier
                    .scale(pulseScale)
                    .size(60.dp)
                    .background(CyberPink, CircleShape),
                contentAlignment = Alignment.Center
            ) {
                Icon(
                    imageVector = Icons.Default.Mic,
                    contentDescription = "Mic Recording",
                    tint = Color.White,
                    modifier = Modifier.size(28.dp)
                )
            }

            Spacer(modifier = Modifier.height(16.dp))

            Text(
                text = "RECORDING VOCAL CLIP",
                fontSize = 12.sp,
                fontWeight = FontWeight.Black,
                color = NeonLime,
                letterSpacing = 1.5.sp
            )

            Spacer(modifier = Modifier.height(6.dp))

            Text(
                text = "0:${String.format("%02d", durationSec)}",
                fontSize = 28.sp,
                fontWeight = FontWeight.Bold,
                color = Color.White
            )

            Spacer(modifier = Modifier.height(16.dp))

            // Dynamic Live Waveform Preview during recording!
            WaveformVisualizer(
                amplitudes = if (liveAmplitudes.isEmpty()) listOf(0.2f, 0.3f, 0.1f) else liveAmplitudes,
                progress = 1.0f,
                activeColor = NeonLime,
                inactiveColor = WaveformInactive,
                modifier = Modifier
                    .fillMaxWidth()
                    .height(45.dp)
            )

            Spacer(modifier = Modifier.height(14.dp))

            Text(
                text = "Release mic button to post, bestie! 🚀",
                fontSize = 11.sp,
                color = Color.Gray,
                fontStyle = FontStyle.Italic
            )
        }
    }
}

@Composable
fun BurnModeBanner(burnOnceMode: Boolean, onToggleBurnOnce: () -> Unit) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .background(Color(0xFF0F111E))
            .clickable { onToggleBurnOnce() }
            .padding(vertical = 10.dp, horizontal = 16.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.Center
    ) {
        Icon(
            imageVector = if (burnOnceMode) Icons.Default.LocalFireDepartment else Icons.Default.Layers,
            contentDescription = "Burn Switch",
            tint = if (burnOnceMode) CyberPink else Color.Gray,
            modifier = Modifier.size(16.dp)
        )
        Spacer(modifier = Modifier.width(6.dp))
        Text(
            text = if (burnOnceMode) "🔥 EPHEMERAL MODE ACTIVE (vanishes once heard) fr fr!" else "🔒 PERSISTENT MODE ACTIVE (message stays)",
            fontSize = 10.sp,
            fontWeight = FontWeight.Bold,
            color = if (burnOnceMode) CyberPink else Color.Gray,
            letterSpacing = 0.5.sp
        )
        Spacer(modifier = Modifier.width(10.dp))
        Switch(
            checked = burnOnceMode,
            onCheckedChange = { onToggleBurnOnce() },
            colors = SwitchDefaults.colors(
                checkedThumbColor = CyberPink,
                checkedTrackColor = CyberPink.copy(alpha = 0.4f),
                uncheckedThumbColor = Color.Gray,
                uncheckedTrackColor = Color(0xFF1E293B)
            ),
            modifier = Modifier.scale(0.7f)
        )
    }
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
fun ControlDeck(
    isRecording: Boolean,
    showStickerDrawer: Boolean,
    textInput: String,
    onTextInputChange: (String) -> Unit,
    onSendText: () -> Unit,
    onToggleStickerDrawer: () -> Unit,
    onRecordStart: () -> Unit,
    onRecordEnd: () -> Unit
) {
    Surface(
        color = CosmicVoid,
        tonalElevation = 8.dp,
        modifier = Modifier.fillMaxWidth().windowInsetsPadding(WindowInsets.navigationBars)
    ) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 14.dp, vertical = 12.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.SpaceBetween
        ) {
            // Sticker Drawer Toggle Button
            IconButton(
                onClick = onToggleStickerDrawer,
                modifier = Modifier
                    .background(if (showStickerDrawer) ElectricPurple else Color(0xFF1E293B), CircleShape)
                    .size(44.dp)
            ) {
                Icon(
                    imageVector = Icons.Default.AddReaction,
                    contentDescription = "Sticker Picker",
                    tint = Color.White,
                    modifier = Modifier.size(22.dp)
                )
            }

            // Keyboard Paste Sticker / Alternative Text entry Box
            TextField(
                value = textInput,
                onValueChange = onTextInputChange,
                placeholder = { Text("Paste keyboard stickers...", fontSize = 13.sp, color = Color.Gray) },
                modifier = Modifier
                    .weight(1f)
                    .padding(horizontal = 10.dp)
                    .clip(RoundedCornerShape(22.dp))
                    .background(Color(0xFF1E293B)),
                colors = TextFieldDefaults.colors(
                    focusedTextColor = Color.White,
                    unfocusedTextColor = Color.White,
                    focusedContainerColor = Color(0xFF1E293B),
                    unfocusedContainerColor = Color(0xFF1E293B),
                    focusedIndicatorColor = Color.Transparent,
                    unfocusedIndicatorColor = Color.Transparent,
                    disabledIndicatorColor = Color.Transparent
                ),
                singleLine = true,
                keyboardOptions = KeyboardOptions(
                    imeAction = ImeAction.Send
                ),
                keyboardActions = KeyboardActions(
                    onSend = { onSendText() }
                )
            )

            // Giant Holding mic button
            Box(
                modifier = Modifier
                    .clip(CircleShape)
                    .background(if (isRecording) CyberPink else NeonLime)
                    .combinedClickable(
                        onLongClick = { /* Handled via raw touch down but we support simple long press click logic */ },
                        onClick = {
                            if (isRecording) onRecordEnd() else onRecordStart()
                        }
                    )
                    .size(52.dp)
                    .testTag("record_mic_button"),
                contentAlignment = Alignment.Center
            ) {
                Icon(
                    imageVector = if (isRecording) Icons.Default.Stop else Icons.Default.Mic,
                    contentDescription = "Record Audio Button",
                    tint = if (isRecording) Color.White else Color.Black,
                    modifier = Modifier.size(24.dp)
                )
            }
        }
    }
}

@Composable
fun StickerDrawerPanel(onStickerSelected: (String) -> Unit) {
    val stickers = listOf(
        "💅 Slay",
        "🧢 No Cap",
        "🔥 Sheesh",
        "💀 Dead",
        "👑 Rizz",
        "⚡ Wildin",
        "👀 Tea",
        "🍿 Drama"
    )

    Surface(
        color = Color(0xFF0F111E),
        modifier = Modifier
            .fillMaxWidth()
            .height(180.dp)
    ) {
        Column(modifier = Modifier.fillMaxSize().padding(14.dp)) {
            Text(
                text = "⚡ QUICK HIGH-VIBE STICKERS",
                fontSize = 10.sp,
                fontWeight = FontWeight.Black,
                color = Color.Gray,
                letterSpacing = 1.sp,
                modifier = Modifier.padding(bottom = 12.dp)
            )

            LazyRow(
                horizontalArrangement = Arrangement.spacedBy(10.dp),
                modifier = Modifier.fillMaxWidth()
            ) {
                items(stickers) { sticker ->
                    val color = when {
                        sticker.contains("Slay") -> CyberPink
                        sticker.contains("Cap") -> IceCyan
                        sticker.contains("Sheesh") -> NeonLime
                        sticker.contains("Dead") -> Color(0xFF64748B)
                        sticker.contains("Rizz") -> ElectricPurple
                        else -> Color(0xFFF59E0B)
                    }

                    Box(
                        modifier = Modifier
                            .clip(RoundedCornerShape(16.dp))
                            .background(color.copy(alpha = 0.15f))
                            .border(1.dp, color, RoundedCornerShape(16.dp))
                            .clickable { onStickerSelected(sticker) }
                            .padding(horizontal = 20.dp, vertical = 24.dp),
                        contentAlignment = Alignment.Center
                    ) {
                        Text(
                            text = sticker,
                            fontSize = 18.sp,
                            fontWeight = FontWeight.Black,
                            color = Color.White,
                            style = TextStyle(
                                shadow = Shadow(color = color, blurRadius = 8f)
                            )
                        )
                    }
                }
            }
        }
    }
}

@Composable
fun VibeOnboardingScreen(
    viewModel: VibeViewModel,
    onComplete: () -> Unit
) {
    val emailState = remember { mutableStateOf("") }
    val usernameState = remember { mutableStateOf("") }
    val passwordState = remember { mutableStateOf("") }
    val isSignUpState = remember { mutableStateOf(false) }

    val authLoading by viewModel.authLoading.collectAsStateWithLifecycle()
    val authError by viewModel.authError.collectAsStateWithLifecycle()

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(CosmicVoid)
            .verticalScroll(rememberScrollState())
            .padding(24.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.Center
    ) {
        // Glowing Title
        Text(
            text = "VIBE SPACE 🪐",
            style = TextStyle(
                fontFamily = FontFamily.SansSerif,
                fontWeight = FontWeight.Black,
                fontSize = 36.sp,
                letterSpacing = 3.sp,
                color = Color.White,
                shadow = Shadow(color = ElectricPurple, blurRadius = 16f)
            )
        )
        Text(
            text = "zero texts • audio hangout fr fr",
            fontSize = 13.sp,
            color = Color.Gray,
            fontStyle = FontStyle.Italic,
            modifier = Modifier.padding(bottom = 32.dp)
        )

        // Custom Toggle Tab Row
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .height(44.dp)
                .clip(RoundedCornerShape(22.dp))
                .background(Color(0xFF1E293B))
                .padding(4.dp)
        ) {
            Box(
                modifier = Modifier
                    .weight(1f)
                    .fillMaxHeight()
                    .clip(RoundedCornerShape(18.dp))
                    .background(if (!isSignUpState.value) ElectricPurple else Color.Transparent)
                    .clickable { isSignUpState.value = false },
                contentAlignment = Alignment.Center
            ) {
                Text(
                    text = "SIGN IN 🔑",
                    fontWeight = FontWeight.Bold,
                    color = Color.White,
                    fontSize = 13.sp
                )
            }
            Box(
                modifier = Modifier
                    .weight(1f)
                    .fillMaxHeight()
                    .clip(RoundedCornerShape(18.dp))
                    .background(if (isSignUpState.value) ElectricPurple else Color.Transparent)
                    .clickable { isSignUpState.value = true },
                contentAlignment = Alignment.Center
            ) {
                Text(
                    text = "SIGN UP 💅",
                    fontWeight = FontWeight.Bold,
                    color = Color.White,
                    fontSize = 13.sp
                )
            }
        }

        Spacer(modifier = Modifier.height(24.dp))

        // Username Input (Sign Up only)
        if (isSignUpState.value) {
            TextField(
                value = usernameState.value,
                onValueChange = { usernameState.value = it },
                label = { Text("Username") },
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(12.dp)),
                colors = TextFieldDefaults.colors(
                    focusedTextColor = Color.White,
                    unfocusedTextColor = Color.White,
                    focusedContainerColor = Color(0xFF1E293B),
                    unfocusedContainerColor = Color(0xFF1E293B)
                )
            )
            Spacer(modifier = Modifier.height(12.dp))
        }

        // Email Input
        TextField(
            value = emailState.value,
            onValueChange = { emailState.value = it },
            label = { Text("Email") },
            modifier = Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(12.dp)),
            colors = TextFieldDefaults.colors(
                focusedTextColor = Color.White,
                unfocusedTextColor = Color.White,
                focusedContainerColor = Color(0xFF1E293B),
                unfocusedContainerColor = Color(0xFF1E293B)
            )
        )

        Spacer(modifier = Modifier.height(12.dp))

        // Password Input
        TextField(
            value = passwordState.value,
            onValueChange = { passwordState.value = it },
            label = { Text("Password") },
            modifier = Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(12.dp)),
            colors = TextFieldDefaults.colors(
                focusedTextColor = Color.White,
                unfocusedTextColor = Color.White,
                focusedContainerColor = Color(0xFF1E293B),
                unfocusedContainerColor = Color(0xFF1E293B)
            )
        )

        Spacer(modifier = Modifier.height(16.dp))

        if (authError != null) {
            Text(
                text = authError ?: "",
                color = CyberPink,
                fontSize = 12.sp,
                fontWeight = FontWeight.Bold,
                textAlign = TextAlign.Center,
                modifier = Modifier.padding(bottom = 12.dp)
            )
        }

        // Action CTA Button
        Button(
            onClick = {
                if (isSignUpState.value) {
                    viewModel.registerUser(emailState.value, usernameState.value, passwordState.value)
                } else {
                    viewModel.loginUser(emailState.value, passwordState.value)
                }
            },
            modifier = Modifier
                .fillMaxWidth()
                .height(50.dp)
                .clip(RoundedCornerShape(25.dp)),
            colors = ButtonDefaults.buttonColors(containerColor = ElectricPurple),
            enabled = !authLoading
        ) {
            if (authLoading) {
                CircularProgressIndicator(color = Color.White, modifier = Modifier.size(24.dp))
            } else {
                Text(
                    text = if (isSignUpState.value) "CREATE MY VIBE SPACE 🪐" else "LOG ME IN ⚡",
                    fontWeight = FontWeight.Black,
                    fontSize = 14.sp
                )
            }
        }
    }
}

@Composable
fun VibeSearchScreen(
    viewModel: VibeViewModel,
    onBack: () -> Unit
) {
    val searchQuery by viewModel.searchQuery.collectAsStateWithLifecycle()
    val searchResults by viewModel.searchResults.collectAsStateWithLifecycle()
    val incomingRequests by viewModel.incomingRequests.collectAsStateWithLifecycle()
    val outgoingRequests by viewModel.outgoingRequests.collectAsStateWithLifecycle()

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(CosmicVoid)
            .padding(16.dp)
    ) {
        // Header Row
        Row(
            modifier = Modifier.fillMaxWidth().padding(bottom = 16.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            IconButton(
                onClick = onBack,
                modifier = Modifier
                    .background(Color(0xFF1E293B), CircleShape)
                    .size(36.dp)
            ) {
                Icon(
                    imageVector = Icons.Default.ArrowBack,
                    contentDescription = "Back",
                    tint = NeonLime,
                    modifier = Modifier.size(18.dp)
                )
            }
            Spacer(modifier = Modifier.width(12.dp))
            Text(
                text = "FIND FRIENDS",
                style = TextStyle(
                    fontFamily = FontFamily.SansSerif,
                    fontWeight = FontWeight.Black,
                    fontSize = 22.sp,
                    color = Color.White,
                    shadow = Shadow(color = ElectricPurple, blurRadius = 8f)
                )
            )
        }

        // Search textfield
        TextField(
            value = searchQuery,
            onValueChange = { viewModel.searchPeople(it) },
            placeholder = { Text("Search by username or #tag...", color = Color.Gray) },
            leadingIcon = { Icon(Icons.Default.Search, contentDescription = "Search icon", tint = NeonLime) },
            modifier = Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(16.dp))
                .background(Color(0xFF1E293B)),
            colors = TextFieldDefaults.colors(
                focusedTextColor = Color.White,
                unfocusedTextColor = Color.White,
                focusedContainerColor = Color(0xFF1E293B),
                unfocusedContainerColor = Color(0xFF1E293B)
            )
        )

        Spacer(modifier = Modifier.height(16.dp))

        // Incoming requests Section
        if (incomingRequests.isNotEmpty()) {
            Text(
                text = "📥 INCOMING VIBE REQUESTS (TAP TO ACCEPT! 💅)",
                fontSize = 11.sp,
                fontWeight = FontWeight.Black,
                color = CyberPink,
                letterSpacing = 1.sp,
                modifier = Modifier.padding(bottom = 8.dp)
            )

            LazyColumn(
                modifier = Modifier.fillMaxWidth().heightIn(max = 180.dp),
                verticalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                items(incomingRequests) { user ->
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(16.dp))
                            .background(Color(0xFF1B1D30))
                            .border(1.dp, CyberPink, RoundedCornerShape(16.dp))
                            .padding(12.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.SpaceBetween
                    ) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Box(
                                modifier = Modifier
                                    .size(38.dp)
                                    .clip(CircleShape)
                                    .background(Color(0xFF1E2235)),
                                contentAlignment = Alignment.Center
                            ) {
                                VibeAvatar(avatar = user.avatar, modifier = Modifier.fillMaxSize(), textSize = 20.sp)
                            }
                            Spacer(modifier = Modifier.width(10.dp))
                            Column {
                                Text(
                                    text = user.fullDisplayName,
                                    fontWeight = FontWeight.Bold,
                                    fontSize = 14.sp,
                                    color = Color.White
                                )
                                Text(text = user.bio, fontSize = 10.sp, color = Color.Gray)
                            }
                        }

                        Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                            Text(
                                text = "Accept 💅",
                                fontSize = 11.sp,
                                fontWeight = FontWeight.Bold,
                                color = NeonLime,
                                modifier = Modifier
                                    .clickable { viewModel.acceptFriendRequest(user) }
                                    .border(1.dp, NeonLime, RoundedCornerShape(4.dp))
                                    .padding(horizontal = 8.dp, vertical = 4.dp)
                            )
                            Text(
                                text = "Decline 💨",
                                fontSize = 11.sp,
                                fontWeight = FontWeight.Bold,
                                color = Color.Gray,
                                modifier = Modifier
                                    .clickable { viewModel.rejectFriendRequest(user) }
                                    .border(1.dp, Color.Gray, RoundedCornerShape(4.dp))
                                    .padding(horizontal = 8.dp, vertical = 4.dp)
                            )
                        }
                    }
                }
            }
            Spacer(modifier = Modifier.height(16.dp))
        }

        // Outgoing requests Section
        if (outgoingRequests.isNotEmpty()) {
            Text(
                text = "📤 OUTGOING VIBE REQUESTS (WAITING FOR THEM... ⏳)",
                fontSize = 11.sp,
                fontWeight = FontWeight.Black,
                color = Color.Gray,
                letterSpacing = 1.sp,
                modifier = Modifier.padding(bottom = 8.dp)
            )

            LazyColumn(
                modifier = Modifier.fillMaxWidth().heightIn(max = 180.dp),
                verticalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                items(outgoingRequests) { user ->
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(16.dp))
                            .background(Color(0xFF1E2235))
                            .border(1.dp, Color.Gray, RoundedCornerShape(16.dp))
                            .padding(12.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.SpaceBetween
                    ) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Box(
                                modifier = Modifier
                                    .size(38.dp)
                                    .clip(CircleShape)
                                    .background(Color(0xFF1B1D30)),
                                contentAlignment = Alignment.Center
                            ) {
                                VibeAvatar(avatar = user.avatar, modifier = Modifier.fillMaxSize(), textSize = 20.sp)
                            }
                            Spacer(modifier = Modifier.width(10.dp))
                            Column {
                                Text(
                                    text = user.fullDisplayName,
                                    fontWeight = FontWeight.Bold,
                                    fontSize = 14.sp,
                                    color = Color.LightGray
                                )
                                Text(text = user.bio, fontSize = 10.sp, color = Color.Gray)
                            }
                        }

                        Box(
                            modifier = Modifier
                                .clip(RoundedCornerShape(8.dp))
                                .background(Color(0xFF0F172A))
                                .border(1.dp, Color.Gray, RoundedCornerShape(8.dp))
                                .padding(horizontal = 10.dp, vertical = 4.dp)
                        ) {
                            Text(
                                text = "SENT ⏳",
                                fontSize = 10.sp,
                                fontWeight = FontWeight.Bold,
                                color = Color.Gray
                            )
                        }
                    }
                }
            }
            Spacer(modifier = Modifier.height(16.dp))
        }

        // Search Results Section
        Text(
            text = "⚡ FOUND IN VIBE METAVERSE",
            fontSize = 11.sp,
            fontWeight = FontWeight.Black,
            color = Color.Gray,
            letterSpacing = 1.sp,
            modifier = Modifier.padding(bottom = 8.dp)
        )

        if (searchQuery.trim().isEmpty()) {
            Box(
                modifier = Modifier.fillMaxWidth().weight(1f),
                contentAlignment = Alignment.Center
            ) {
                Text(
                    text = "Type in search box to find people by name or unique 4-character code (e.g. AstroGlow, FlexGamer or #7777, #NM2V) fr fr! 📻💅",
                    color = Color.Gray,
                    fontSize = 12.sp,
                    textAlign = TextAlign.Center,
                    modifier = Modifier.padding(horizontal = 32.dp)
                )
            }
        } else if (searchResults.isEmpty()) {
            Box(
                modifier = Modifier.fillMaxWidth().weight(1f),
                contentAlignment = Alignment.Center
            ) {
                Text(
                    text = "Aww flop, no one has this vibe yet! 🥀",
                    color = Color.Gray,
                    fontSize = 12.sp,
                    textAlign = TextAlign.Center
                )
            }
        } else {
            LazyColumn(
                verticalArrangement = Arrangement.spacedBy(10.dp),
                modifier = Modifier.weight(1f)
            ) {
                items(searchResults) { user ->
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(16.dp))
                            .background(Color(0xFF131524))
                            .border(1.dp, Color(0xFF1E293B), RoundedCornerShape(16.dp))
                            .padding(14.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.SpaceBetween
                    ) {
                        Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.weight(1f)) {
                            Box(
                                modifier = Modifier
                                    .size(42.dp)
                                    .clip(CircleShape)
                                    .background(Color(0xFF1E2235)),
                                contentAlignment = Alignment.Center
                            ) {
                                VibeAvatar(avatar = user.avatar, modifier = Modifier.fillMaxSize(), textSize = 22.sp)
                            }
                            Spacer(modifier = Modifier.width(12.dp))
                            Column {
                                Text(
                                    text = user.fullDisplayName,
                                    fontWeight = FontWeight.Black,
                                    fontSize = 15.sp,
                                    color = Color.White
                                )
                                Text(
                                    text = user.bio,
                                    fontSize = 11.sp,
                                    color = Color.Gray,
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis
                                )
                            }
                        }

                        when (user.friendStatus) {
                            "NONE" -> {
                                Box(
                                    modifier = Modifier
                                        .clip(RoundedCornerShape(12.dp))
                                        .background(ElectricPurple)
                                        .clickable { viewModel.sendFriendRequest(user) }
                                        .padding(horizontal = 12.dp, vertical = 6.dp)
                                ) {
                                    Text(
                                        text = "VIBE ⚡",
                                        fontWeight = FontWeight.Bold,
                                        fontSize = 11.sp,
                                        color = Color.White
                                    )
                                }
                            }
                            "SENT" -> {
                                Box(
                                    modifier = Modifier
                                        .clip(RoundedCornerShape(12.dp))
                                        .background(Color(0xFF1E2235))
                                        .border(1.dp, Color.Gray, RoundedCornerShape(12.dp))
                                        .padding(horizontal = 12.dp, vertical = 6.dp)
                                ) {
                                    Text(
                                        text = "SENT ⏳",
                                        fontWeight = FontWeight.Bold,
                                        fontSize = 11.sp,
                                        color = Color.Gray
                                    )
                                }
                            }
                            "ACCEPTED" -> {
                                Box(
                                    modifier = Modifier
                                        .clip(RoundedCornerShape(12.dp))
                                        .background(NeonLime)
                                        .padding(horizontal = 12.dp, vertical = 6.dp)
                                ) {
                                    Text(
                                        text = "BESTIE 💚",
                                        fontWeight = FontWeight.Bold,
                                        fontSize = 11.sp,
                                        color = Color.Black
                                    )
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
fun SupabaseSettingsScreen(
    viewModel: VibeViewModel,
    onBack: () -> Unit
) {
    val currentUser by viewModel.currentUser.collectAsStateWithLifecycle()
    val context = androidx.compose.ui.platform.LocalContext.current

    var usernameState by remember { mutableStateOf(currentUser?.username ?: "") }
    var bioState by remember { mutableStateOf(currentUser?.bio ?: "") }
    var passwordState by remember { mutableStateOf("") }
    var avatarState by remember { mutableStateOf(currentUser?.avatar ?: "👾") }

    val avatarOptions = listOf("👾", "🦋", "🍄", "🐉", "🪐", "🔥", "🎧", "🦄", "👑", "🎮", "💅", "✨", "🌟", "⚡", "🔮", "👽", "😼", "🦖", "🍟", "🍒")

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(CosmicVoid)
            .verticalScroll(rememberScrollState())
            .padding(16.dp)
    ) {
        // --- Header Row ---
        Row(
            modifier = Modifier.fillMaxWidth().padding(bottom = 24.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            IconButton(
                onClick = onBack,
                modifier = Modifier
                    .background(Color(0xFF1E293B), CircleShape)
                    .size(44.dp)
            ) {
                Icon(
                    imageVector = Icons.Default.ArrowBack,
                    contentDescription = "Back",
                    tint = NeonLime,
                    modifier = Modifier.size(20.dp)
                )
            }
            Spacer(modifier = Modifier.width(16.dp))
            Text(
                text = "MY PROFILE SETTINGS",
                style = TextStyle(
                    fontFamily = FontFamily.SansSerif,
                    fontWeight = FontWeight.Black,
                    fontSize = 22.sp,
                    color = Color.White,
                    shadow = Shadow(color = ElectricPurple, blurRadius = 8f)
                )
            )
        }

        // --- Avatar Selection Section ---
        Text(
            text = "⚡ YOUR AVATAR / PFP",
            fontSize = 11.sp,
            fontWeight = FontWeight.Black,
            color = Color.Gray,
            letterSpacing = 1.sp,
            modifier = Modifier.padding(bottom = 8.dp)
        )

        val photoLauncher = rememberLauncherForActivityResult(
            contract = ActivityResultContracts.GetContent()
        ) { uri: android.net.Uri? ->
            if (uri != null) {
                val localPath = copyUriToInternalStorage(context, uri)
                if (localPath != null) {
                    avatarState = localPath
                }
            }
        }

        Row(
            modifier = Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(16.dp))
                .background(Color(0xFF131524))
                .border(1.dp, ElectricPurple.copy(alpha = 0.4f), RoundedCornerShape(16.dp))
                .padding(16.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            // Big active avatar view with glowing effect
            Box(
                modifier = Modifier
                    .size(72.dp)
                    .clip(CircleShape)
                    .background(Color(0xFF1E2235))
                    .border(2.dp, CyberPink, CircleShape),
                contentAlignment = Alignment.Center
            ) {
                VibeAvatar(avatar = avatarState, modifier = Modifier.fillMaxSize(), textSize = 42.sp)
            }

            Spacer(modifier = Modifier.width(16.dp))

            Column(modifier = Modifier.weight(1f)) {
                Text(
                    text = "Tap any emoji below or upload your own photo to represent yourself in Vibe Space! 📸✨",
                    fontSize = 11.sp,
                    color = Color.LightGray,
                    lineHeight = 15.sp
                )
                Spacer(modifier = Modifier.height(8.dp))
                Button(
                    onClick = { photoLauncher.launch("image/*") },
                    colors = ButtonDefaults.buttonColors(containerColor = Color(0xFF1E293B)),
                    modifier = Modifier.height(32.dp),
                    contentPadding = PaddingValues(horizontal = 12.dp, vertical = 0.dp)
                ) {
                    Text("CHOOSE PHOTO 📸", fontSize = 10.sp, fontWeight = FontWeight.Black, color = NeonLime)
                }
            }
        }

        Spacer(modifier = Modifier.height(12.dp))

        // Avatar option list
        Text(
            text = "QUICK SELECT AVATAR:",
            fontSize = 10.sp,
            fontWeight = FontWeight.Bold,
            color = Color.Gray,
            modifier = Modifier.padding(bottom = 6.dp)
        )

        Column(
            verticalArrangement = Arrangement.spacedBy(8.dp),
            modifier = Modifier.padding(bottom = 20.dp)
        ) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween
            ) {
                avatarOptions.take(10).forEach { emoji ->
                    val isSelected = avatarState == emoji
                    Box(
                        modifier = Modifier
                            .size(34.dp)
                            .clip(RoundedCornerShape(8.dp))
                            .background(if (isSelected) ElectricPurple.copy(alpha = 0.3f) else Color(0xFF1E2235))
                            .border(1.dp, if (isSelected) CyberPink else Color.Transparent, RoundedCornerShape(8.dp))
                            .clickable { avatarState = emoji },
                        contentAlignment = Alignment.Center
                    ) {
                        Text(text = emoji, fontSize = 18.sp)
                    }
                }
            }
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween
            ) {
                avatarOptions.takeLast(10).forEach { emoji ->
                    val isSelected = avatarState == emoji
                    Box(
                        modifier = Modifier
                            .size(34.dp)
                            .clip(RoundedCornerShape(8.dp))
                            .background(if (isSelected) ElectricPurple.copy(alpha = 0.3f) else Color(0xFF1E2235))
                            .border(1.dp, if (isSelected) CyberPink else Color.Transparent, RoundedCornerShape(8.dp))
                            .clickable { avatarState = emoji },
                        contentAlignment = Alignment.Center
                    ) {
                        Text(text = emoji, fontSize = 18.sp)
                    }
                }
            }
        }

        // --- Profile Inputs Section ---
        Text(
            text = "✏️ CHANGE YOUR DETAILS",
            fontSize = 11.sp,
            fontWeight = FontWeight.Black,
            color = Color.Gray,
            letterSpacing = 1.sp,
            modifier = Modifier.padding(bottom = 8.dp)
        )

        Column(
            modifier = Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(16.dp))
                .background(Color(0xFF131524))
                .border(1.dp, Color(0xFF1E293B), RoundedCornerShape(16.dp))
                .padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp)
        ) {
            // Username Change
            Column {
                Text(
                    text = "USERNAME",
                    fontSize = 11.sp,
                    fontWeight = FontWeight.Bold,
                    color = Color.Gray,
                    modifier = Modifier.padding(bottom = 6.dp)
                )
                TextField(
                    value = usernameState,
                    onValueChange = { usernameState = it },
                    placeholder = { Text("Set a sick username...") },
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(12.dp)),
                    colors = TextFieldDefaults.colors(
                        focusedTextColor = Color.White,
                        unfocusedTextColor = Color.White,
                        focusedContainerColor = Color(0xFF1E293B),
                        unfocusedContainerColor = Color(0xFF1E293B)
                    )
                )
            }

            // Bio Changing
            Column {
                Text(
                    text = "BIO & STATUS",
                    fontSize = 11.sp,
                    fontWeight = FontWeight.Bold,
                    color = Color.Gray,
                    modifier = Modifier.padding(bottom = 6.dp)
                )
                TextField(
                    value = bioState,
                    onValueChange = { bioState = it },
                    placeholder = { Text("What's the vibe today? Spills some tea...") },
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(12.dp)),
                    colors = TextFieldDefaults.colors(
                        focusedTextColor = Color.White,
                        unfocusedTextColor = Color.White,
                        focusedContainerColor = Color(0xFF1E293B),
                        unfocusedContainerColor = Color(0xFF1E293B)
                    )
                )
            }

            // Password Changing
            Column {
                Text(
                    text = "SECURE PASSWORD",
                    fontSize = 11.sp,
                    fontWeight = FontWeight.Bold,
                    color = Color.Gray,
                    modifier = Modifier.padding(bottom = 6.dp)
                )
                TextField(
                    value = passwordState,
                    onValueChange = { passwordState = it },
                    placeholder = { Text("Enter a new password...") },
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(12.dp)),
                    colors = TextFieldDefaults.colors(
                        focusedTextColor = Color.White,
                        unfocusedTextColor = Color.White,
                        focusedContainerColor = Color(0xFF1E293B),
                        unfocusedContainerColor = Color(0xFF1E293B)
                    )
                )
            }
        }

        Spacer(modifier = Modifier.height(24.dp))

        // Save CTA Button
        Button(
            onClick = {
                if (usernameState.trim().isEmpty()) {
                    android.widget.Toast.makeText(context, "Username cannot be empty fr!", android.widget.Toast.LENGTH_SHORT).show()
                } else {
                    viewModel.updateProfile(
                        newUsername = usernameState.trim(),
                        newBio = bioState.trim(),
                        newAvatar = avatarState,
                        newPasswordOnSupabase = if (passwordState.isNotEmpty()) passwordState else null
                    )
                    android.widget.Toast.makeText(context, "Profile updated successfully! 💅🔥", android.widget.Toast.LENGTH_SHORT).show()
                    onBack()
                }
            },
            modifier = Modifier
                .fillMaxWidth()
                .height(50.dp)
                .clip(RoundedCornerShape(25.dp)),
            colors = ButtonDefaults.buttonColors(containerColor = ElectricPurple)
        ) {
            Text(
                text = "SAVE PROFILE CHANGES 💅",
                fontWeight = FontWeight.Black,
                fontSize = 14.sp,
                color = Color.White
            )
        }
    }
}

@Composable
fun VibeAvatar(
    avatar: String,
    modifier: Modifier = Modifier,
    textSize: androidx.compose.ui.unit.TextUnit = 24.sp
) {
    val isCustomImage = avatar.startsWith("/") || avatar.startsWith("content://") || avatar.contains("custom_pfp")
    if (isCustomImage) {
        AsyncImage(
            model = avatar,
            contentDescription = "Avatar",
            modifier = modifier.clip(CircleShape),
            contentScale = ContentScale.Crop
        )
    } else {
        Box(
            modifier = modifier,
            contentAlignment = Alignment.Center
        ) {
            Text(text = avatar, fontSize = textSize)
        }
    }
}

fun copyUriToInternalStorage(context: android.content.Context, uri: android.net.Uri): String? {
    return try {
        val inputStream = context.contentResolver.openInputStream(uri) ?: return null
        val file = java.io.File(context.filesDir, "custom_pfp_${System.currentTimeMillis()}.jpg")
        file.outputStream().use { outputStream ->
            inputStream.copyTo(outputStream)
        }
        file.absolutePath
    } catch (e: Exception) {
        e.printStackTrace()
        null
    }
}
