package com.chessgamekiller.app.show

import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.LinearOutSlowInEasing
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.slideInVertically
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectVerticalDragGestures
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shadow
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.chessgamekiller.app.Progress
import com.chessgamekiller.app.game.Rival
import com.chessgamekiller.app.ui.FilmView
import com.chessgamekiller.app.ui.Films
import com.chessgamekiller.app.ui.Fonts
import com.chessgamekiller.app.ui.rememberFilm
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlin.math.hypot

private val EndingPaleGold = Color(0xFFF3DDA8)

/**
 * A rival's welcome before every game from a Play button, as on the iPhone (RivalWelcome in
 * Rivals/RivalsView.swift): its film full screen, opening from a point of torchlight; then, at the
 * rival's moment, its rank, name, line and Face rise while the film plays on to its last frame.
 * A tap skips to the name; a swipe down or "Not today" goes back. Opened by Play, the film is
 * quiet with Rival themes off, and plays at half volume with them on.
 */
@Composable
fun RivalWelcome(rival: Rival, begin: () -> Unit, back: () -> Unit) {
    val context = LocalContext.current
    val still = remember { reducedMotion(context) }
    val player = if (UnderTest.on) null else rememberFilm("rival-${rival.slug}-film", muted = !Progress.themesOn, level = Films.FROM_PLAY_VOLUME)
    val iris = remember { Animatable(if (player == null) 1f else 0f) }
    var titled by remember { mutableStateOf(player == null) }
    val scope = rememberCoroutineScope()

    LaunchedEffect(player) {
        if (player == null) return@LaunchedEffect
        launch { iris.animateTo(1f, tween(if (still) 400 else 1800, easing = LinearOutSlowInEasing)) }
        delay(((rival.beat + 0.8) * 1000).toLong())
        titled = true
    }

    fun skip() {
        if (titled) return
        player?.let { p -> if (p.duration > 0) p.seekTo(p.duration) }
        scope.launch { iris.animateTo(1f, tween(300)) }
        titled = true
    }

    fun face() {
        val p = player
        if (p == null) { begin(); return }
        scope.launch {
            val from = p.volume
            for (step in 1..6) { delay(50); p.volume = from * (6 - step) / 6f }
            p.pause()
            begin()
        }
    }

    BackHandler { player?.pause(); back() }

    Box(
        Modifier
            .fillMaxSize()
            .background(Color.Black)
            .clickable(interactionSource = remember { MutableInteractionSource() }, indication = null) { skip() }
            .pointerInput(Unit) {
                var pulled = 0f
                detectVerticalDragGestures(onDragStart = { pulled = 0f }, onDragEnd = { if (pulled > 90.dp.toPx()) { player?.pause(); back() } }) { _, dy -> pulled += dy }
            }
            .testTag("rival-welcome"),
    ) {
        if (player != null) FilmView(player, Modifier.fillMaxSize())
        else Image(painterResource(rival.still), null, contentScale = ContentScale.Crop, modifier = Modifier.fillMaxSize())
        // The torchlight: the dark draws back from the middle.
        Canvas(Modifier.fillMaxSize()) {
            val reach = hypot(size.width, size.height)
            val inner = iris.value * reach * 0.42f
            val outer = inner + maxOf(1f, reach * 0.28f)
            drawRect(
                Brush.radialGradient(
                    0f to Color.Transparent, (inner / outer) to Color.Transparent, 1f to Color.Black,
                    center = Offset(size.width * 0.5f, size.height * 0.42f), radius = outer,
                ),
                alpha = 1f - iris.value * 0.15f,
            )
            if (titled) drawRect(
                Brush.verticalGradient(
                    0f to Color.Transparent, 0.48f to Color.Transparent, 0.64f to Color.Black.copy(alpha = 0.6f),
                    0.78f to Color.Black.copy(alpha = 0.88f), 1f to Color.Black.copy(alpha = 0.96f),
                ),
            )
        }
        AnimatedVisibility(
            titled,
            enter = fadeIn(tween(if (still) 300 else 900)) + slideInVertically(tween(if (still) 300 else 900)) { it / 12 },
            modifier = Modifier.align(Alignment.BottomCenter),
        ) {
            RivalFilmEnding(
                rival,
                face = ::face,
                notToday = { player?.pause(); back() },
                modifier = Modifier.navigationBarsPadding().padding(start = 24.dp, end = 24.dp, bottom = 44.dp),
            )
        }
    }
}

/**
 * How a rival's film ends (RivalFilmEnding): its rank between gold rules, its gold name, a line on
 * how it plays, Face in a dark glass capsule with its coin, and "Not today".
 */
@Composable
fun RivalFilmEnding(rival: Rival, face: () -> Unit, notToday: () -> Unit, modifier: Modifier = Modifier) {
    val goldName = Brush.verticalGradient(listOf(EndingPaleGold, Gold))
    Column(modifier.fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
            Box(Modifier.size(26.dp, 1.dp).background(Gold.copy(alpha = 0.55f)))
            Text("RANK ${rival.numeral}", style = TextStyle(fontFamily = Fonts.carved, fontWeight = FontWeight.Bold, fontSize = 15.sp, letterSpacing = 3.sp, color = Gold))
            Box(Modifier.size(26.dp, 1.dp).background(Gold.copy(alpha = 0.55f)))
        }
        // The whole name always shows: it shrinks to fit a narrow phone (to 60%, as on the iPhone)
        // instead of being cut to "THE", and wraps if even that is too wide.
        com.chessgamekiller.app.ui.FitText(
            rival.title.uppercase(),
            style = TextStyle(
                fontFamily = Fonts.carved, fontWeight = FontWeight.Bold, fontSize = 34.sp, letterSpacing = 2.5.sp, brush = goldName,
                shadow = Shadow(Color.Black.copy(alpha = 0.7f), Offset.Zero, 20f), textAlign = TextAlign.Center,
            ),
            least = 0.6f,
            modifier = Modifier.padding(top = 8.dp).testTag("rival-welcome-name"),
        )
        Text(
            rival.lore,
            style = TextStyle(fontFamily = Fonts.display, fontStyle = FontStyle.Italic, fontSize = 18.sp, lineHeight = 24.sp,
                color = Color.White.copy(alpha = 0.72f), textAlign = TextAlign.Center),
            modifier = Modifier.padding(top = 12.dp),
        )
        Spacer(Modifier.height(22.dp))
        val capsule = RoundedCornerShape(50)
        Row(
            Modifier
                .fillMaxWidth()
                .defaultMinSize(minHeight = 60.dp)
                .shadow(14.dp, capsule, ambientColor = Gold.copy(alpha = 0.18f), spotColor = Gold.copy(alpha = 0.18f))
                .clip(capsule)
                .background(Color(0xEB14110D))
                .border(1.dp, Brush.verticalGradient(listOf(Gold.copy(alpha = 0.7f), Gold.copy(alpha = 0.3f))), capsule)
                .clickable(onClick = face)
                .padding(horizontal = 24.dp)
                .testTag("rival-face"),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.Center,
        ) {
            Image(painterResource(rival.portrait), null, modifier = Modifier.size(32.dp).clip(CircleShape))
            Spacer(Modifier.width(14.dp))
            com.chessgamekiller.app.ui.FitText(
                "FACE ${rival.title.uppercase()}",
                style = TextStyle(fontFamily = Fonts.carved, fontWeight = FontWeight.Bold, fontSize = 16.sp, letterSpacing = 2.sp, brush = goldName, textAlign = TextAlign.Center),
                least = 0.6f,
                modifier = Modifier.weight(1f, fill = false),
            )
        }
        Text(
            "Not today",
            style = TextStyle(fontFamily = Fonts.geist, fontWeight = FontWeight.SemiBold, fontSize = 15.sp, color = Color.White.copy(alpha = 0.42f)),
            modifier = Modifier
                .padding(top = 4.dp)
                .clickable(onClick = notToday)
                .defaultMinSize(minWidth = 88.dp, minHeight = 44.dp)
                .padding(top = 12.dp)
                .testTag("rival-not-today"),
            textAlign = TextAlign.Center,
        )
    }
}
