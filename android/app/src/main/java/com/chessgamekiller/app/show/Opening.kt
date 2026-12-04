package com.chessgamekiller.app.show

import android.content.Context
import android.provider.Settings
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.LinearOutSlowInEasing
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.size
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shadow
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.chessgamekiller.app.Progress
import com.chessgamekiller.app.ui.FilmView
import com.chessgamekiller.app.ui.Fonts
import com.chessgamekiller.app.ui.rememberFilm
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/** Whether the app runs under its tap tests: no films, no music, straight to the screens. */
object UnderTest {
    val on: Boolean by lazy {
        runCatching { Class.forName("androidx.test.platform.app.InstrumentationRegistry") }.isSuccess
    }
}

/** Whether the phone asks for less motion (Settings > Accessibility > Remove animations). */
fun reducedMotion(context: Context): Boolean =
    runCatching { Settings.Global.getFloat(context.contentResolver, Settings.Global.ANIMATOR_DURATION_SCALE, 1f) == 0f }.getOrDefault(false)

/** The Royal script golds (GildedKnightOpening.swift). */
internal val Gold = Color(0xFFE8C27A)
internal val PaleGold = Color(0xFFFBEFCB)
internal val DeepGold = Color(0xFFB8893F)

/**
 * The opening as the app starts, as on the iPhone (App/GildedKnightOpening.swift): "The Gilded
 * Knight" born from lava. Lava glows in the cracks of a dark marble board, embers spin, the
 * black-and-gold knight forms inside them, "Beauty of Chess" rises above him in Royal script, and
 * the picture dissolves into Home. 3.1 seconds at most, under the film's own low lava rumble. A tap
 * skips it; with animations removed it is a short dissolve from black.
 */
@Composable
fun Opening(onFinished: () -> Unit) {
    val context = LocalContext.current
    val still = remember { reducedMotion(context) }
    val player = if (still) null else rememberFilm("opening-knight", muted = !Progress.soundsOn)
    val title = remember { Animatable(0f) }
    val cover = remember { Animatable(1f) }
    var done by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()

    fun finish(length: Int) {
        if (done) return
        done = true
        scope.launch {
            cover.animateTo(0f, tween(length, easing = FastOutSlowInEasing))
            player?.pause()
            onFinished()
        }
    }

    DisposableEffect(Unit) { Show.covering = true; onDispose { Show.covering = false } }
    LaunchedEffect(Unit) {
        if (player == null) { delay(150); finish(400); return@LaunchedEffect }
        // The beats, from the start: the title rises once the ember swirl has dropped below it.
        delay(1700)
        if (done) return@LaunchedEffect
        launch { title.animateTo(1f, tween(600, easing = LinearOutSlowInEasing)) }
        delay(900)
        finish(500)
    }

    BoxWithConstraints(
        Modifier
            .fillMaxSize()
            .alpha(cover.value)
            .background(Color.Black)
            .clickable(interactionSource = remember { MutableInteractionSource() }, indication = null) { finish(250) }
            .testTag("opening"),
    ) {
        if (player != null) FilmView(player, Modifier.fillMaxSize())
        RoyalTitle(
            Modifier
                .fillMaxWidth()
                .offset(y = maxHeight * 0.19f - 62.dp + 10.dp * (1 - title.value))
                .alpha(title.value),
        )
    }
}

/** "Beauty / of Chess" in Royal script: Cormorant Garamond, "of" in its italic, in gold over a thin gold line. */
@Composable
fun RoyalTitle(modifier: Modifier = Modifier, size: Float = 50f) {
    val gold = Brush.verticalGradient(listOf(PaleGold, Gold, DeepGold))
    val shadow = Shadow(Color.Black.copy(alpha = 0.7f), Offset(0f, 4f), 20f)
    val style = TextStyle(fontFamily = Fonts.royal, fontWeight = FontWeight.SemiBold, fontSize = size.sp, lineHeight = (size * 0.98f).sp,
        letterSpacing = 0.5.sp, brush = gold, shadow = shadow, textAlign = TextAlign.Center)
    Column(modifier, horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Text(
            buildAnnotatedString {
                append("Beauty\n")
                withStyle(SpanStyle(fontStyle = FontStyle.Italic, fontWeight = FontWeight.Medium, fontSize = (size * 0.8f).sp)) { append("of ") }
                append("Chess")
            },
            style = style,
        )
        Box(Modifier.size(120.dp, 1.dp).background(Brush.horizontalGradient(listOf(Color.Transparent, Gold, Color.Transparent))))
    }
}
