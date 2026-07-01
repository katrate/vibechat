package com.example.ui.theme

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color

private val DarkColorScheme = darkColorScheme(
    primary = NeonLime,
    secondary = ElectricPurple,
    tertiary = CyberPink,
    background = CosmicVoid,
    surface = SlateSurface,
    onPrimary = Color.Black,
    onSecondary = Color.White,
    onTertiary = Color.White,
    onBackground = Color(0xFFF3F4F6), // Warm light gray for body
    onSurface = Color(0xFFF3F4F6),
    surfaceVariant = CardDark,
    onSurfaceVariant = Color(0xFFD1D5DB)
)

// GenZ apps are full-time Dark Mode for maximum aesthetic vibe, but we provide a light scheme fallback just in case.
private val LightColorScheme = lightColorScheme(
    primary = ElectricPurple,
    secondary = CyberPink,
    tertiary = NeonLime,
    background = Color(0xFFF9FAFB),
    surface = Color.White,
    onPrimary = Color.White,
    onSecondary = Color.White,
    onTertiary = Color.Black,
    onBackground = Color(0xFF111827),
    onSurface = Color(0xFF111827)
)

@Composable
fun MyApplicationTheme(
    darkTheme: Boolean = true, // Force dark theme by default for maximum cyber aesthetic!
    dynamicColor: Boolean = false, // Set false to ensure our custom neon colors shine
    content: @Composable () -> Unit,
) {
    val colorScheme = if (darkTheme) DarkColorScheme else LightColorScheme

    MaterialTheme(
        colorScheme = colorScheme,
        typography = Typography,
        content = content
    )
}
