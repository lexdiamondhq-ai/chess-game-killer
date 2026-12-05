package com.chessgamekiller.app.show

import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInVertically
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.media3.exoplayer.ExoPlayer
import com.chessgamekiller.app.ui.FilmView
import com.chessgamekiller.app.ui.Fonts
import kotlinx.coroutines.delay

/**
 * A full-screen film with Skip small in the corner and Begin rising at [beginAt] seconds over its
 * held last frame: the intro film "Road to the Throne" (Onboarding/IntroFilm.swift) and the Learn
 * and Chess DNA films, as on the iPhone.
 */
@Composable
fun FilmWithBegin(player: ExoPlayer, beginAt: Double, onDone: () -> Unit, label: String = "BEGIN", endsAtEnd: Boolean = false) {
    var showsBegin by remember { mutableStateOf(false) }
    var finished by remember { mutableStateOf(false) }
    fun finish() { if (finished) return; finished = true; player.pause(); onDone() }
    DisposableEffect(Unit) { Show.covering = true; onDispose { Show.covering = false } }
    LaunchedEffect(player) {
        while (!showsBegin && !endsAtEnd) {
            if (player.currentPosition >= (beginAt * 1000).toLong()) showsBegin = true
            delay(200)
        }
    }
    BackHandler { finish() }
    Box(Modifier.fillMaxSize().background(Color.Black).testTag("film")) {
        FilmView(player, Modifier.fillMaxSize(), onEnded = { if (endsAtEnd) finish() else showsBegin = true })
        AnimatedVisibility(!showsBegin, exit = fadeOut(), modifier = Modifier.align(Alignment.TopEnd)) {
            val pill = RoundedCornerShape(50)
            Text(
                "Skip",
                style = TextStyle(fontFamily = Fonts.geist, fontWeight = FontWeight.SemiBold, fontSize = 15.sp, color = Color.White.copy(alpha = 0.85f)),
                modifier = Modifier
                    .statusBarsPadding()
                    .padding(top = 8.dp, end = 20.dp)
                    .clip(pill)
                    .background(Color.Black.copy(alpha = 0.35f))
                    .border(0.5.dp, Color.White.copy(alpha = 0.2f), pill)
                    .clickable { finish() }
                    .padding(horizontal = 16.dp, vertical = 8.dp)
                    .testTag("film-skip"),
            )
        }
        AnimatedVisibility(
            showsBegin,
            enter = fadeIn(tween(800)) + slideInVertically(tween(800)) { it / 4 },
            modifier = Modifier.align(Alignment.BottomCenter),
        ) {
            val capsule = RoundedCornerShape(50)
            Box(
                Modifier
                    .navigationBarsPadding()
                    .padding(start = 48.dp, end = 48.dp, bottom = 56.dp)
                    .fillMaxWidth()
                    .defaultMinSize(minHeight = 60.dp)
                    .shadow(14.dp, capsule, ambientColor = Gold.copy(alpha = 0.18f), spotColor = Gold.copy(alpha = 0.18f))
                    .clip(capsule)
                    .background(Color(0xEB14110D))
                    .border(1.dp, Brush.verticalGradient(listOf(Gold.copy(alpha = 0.7f), Gold.copy(alpha = 0.3f))), capsule)
                    .clickable { finish() }
                    .testTag("film-begin"),
                contentAlignment = Alignment.Center,
            ) {
                Text(
                    label,
                    style = TextStyle(fontFamily = Fonts.carved, fontWeight = FontWeight.Bold, fontSize = 18.sp, letterSpacing = 4.sp,
                        brush = Brush.verticalGradient(listOf(Color(0xFFF6E3B4), Gold)), textAlign = TextAlign.Center),
                )
            }
        }
    }
}
