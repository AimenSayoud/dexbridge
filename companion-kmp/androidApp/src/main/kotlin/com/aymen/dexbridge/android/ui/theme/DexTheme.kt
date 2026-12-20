package com.aymen.dexbridge.android.ui.theme

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.darkColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

object DexColors {
    val Canvas = Color(0xFF070B14)
    val Surface = Color(0xFF0E1729)
    val SurfaceElevated = Color(0xFF142038)
    val Cyan = Color(0xFF38BDF8)
    val Sapphire = Color(0xFF2563EB)
    val Emerald = Color(0xFF10B981)
    val Amber = Color(0xFFF59E0B)
    val Coral = Color(0xFFEF4444)
    val Border = Color(0x3838BDF8)
    val BorderSubtle = Color(0x14FFFFFF)
    val TextMuted = Color(0xFFA6B4CC)
}

val DexDarkColorScheme = darkColorScheme(
    primary = DexColors.Cyan,
    onPrimary = Color(0xFF04101E),
    secondary = DexColors.Sapphire,
    onSecondary = Color.White,
    background = DexColors.Canvas,
    onBackground = Color.White,
    surface = DexColors.Surface,
    onSurface = Color.White,
    surfaceVariant = DexColors.SurfaceElevated,
    onSurfaceVariant = DexColors.TextMuted,
    error = DexColors.Coral
)

@Composable
fun DexCard(
    modifier: Modifier = Modifier,
    highlighted: Boolean = false,
    content: @Composable ColumnScope.() -> Unit
) {
    Card(
        modifier = modifier.fillMaxWidth(),
        shape = RoundedCornerShape(16.dp),
        colors = CardDefaults.cardColors(containerColor = DexColors.Surface),
        border = BorderStroke(
            width = if (highlighted) 1.5.dp else 1.dp,
            color = if (highlighted) DexColors.Cyan else DexColors.Border
        )
    ) {
        Column(
            modifier = Modifier.padding(16.dp),
            content = content
        )
    }
}

@Composable
fun DexSectionHeader(title: String) {
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier.padding(bottom = 8.dp)
    ) {
        Surface(
            color = DexColors.Cyan,
            shape = RoundedCornerShape(2.dp),
            modifier = Modifier
                .width(3.dp)
                .height(12.dp)
        ) {}
        Spacer(Modifier.width(8.dp))
        Text(
            text = title.uppercase(),
            fontSize = 11.sp,
            fontWeight = FontWeight.Bold,
            fontFamily = FontFamily.Monospace,
            color = DexColors.TextMuted,
            letterSpacing = 1.sp
        )
    }
}
