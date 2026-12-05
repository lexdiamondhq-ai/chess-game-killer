package com.chessgamekiller.app.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontVariation
import androidx.compose.ui.text.ExperimentalTextApi
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.chessgamekiller.app.R

/**
 * The iPhone app's palette (HomeTone and Design.swift, the obsidian look of 2026-12-05): deep
 * obsidian and smoked glass by night with champagne gold highlights, warm alabaster by day, warm
 * ivory ink, and one gold for the thing to do. It follows the phone's light or dark setting, or
 * the one picked in You > Appearance.
 */
object Palette {
    /** Dark or light: set once per frame from the phone and the Appearance setting. */
    var dark by mutableStateOf(true)

    private fun pick(night: Long, day: Long) = Color(if (dark) night else day)

    /** The page. */
    val night get() = pick(0xFF0D0E11, 0xFFF5F2EC)
    val bgLow get() = pick(0xFF0B0C0F, 0xFFEAE4D9)
    /** A card's body: smoked glass a shade off the page. */
    val card get() = pick(0xFF18191E, 0xFFFFFFFF)
    val cardHigh get() = pick(0xFF1F2026, 0xFFFFFFFF)
    /** The page that slides up over Home's board. */
    val sheet get() = if (dark) Color(0xF70E0F13) else Color(0xFAF7F4EF)
    val ink get() = pick(0xFFF5F0E6, 0xFF1C1813)
    val inkSoft get() = ink.copy(alpha = if (dark) 0.74f else 0.72f)
    val inkFaint get() = ink.copy(alpha = if (dark) 0.5f else 0.52f)
    val line get() = if (dark) Color.White.copy(alpha = 0.12f) else Color(0x1F1C1813)
    val glassHi get() = if (dark) Color.White.copy(alpha = 0.1f) else Color.White
    val bar get() = if (dark) Color(0xE615161B) else Color(0xEBFFFFFF)
    /** The pane of smoked glass: a bar, a dock, a card over a picture. */
    val glass get() = if (dark) Color(0xD916171C) else Color(0xE6FFFFFF)
    /** Champagne gold: full by night, deeper by day so it reads on alabaster. */
    val gold get() = pick(0xFFE8C27A, 0xFFA87A2E)
    val rose get() = pick(0xFFFF6688, 0xFFD9335E)
    val violet get() = pick(0xFF9B7CFF, 0xFF603CEA)
    val teal get() = pick(0xFF2FE2C2, 0xFF089F84)
    val tabGold get() = pick(0xFFE8C27A, 0xFFB7832E)
    val goldTop = Color(0xFFF6DEA3)
    val goldFoot = Color(0xFFC99B4E)
    val goldRim = Color(0xFF9C6B2C)
    val onMetal = Color(0xFF2A1E0F)
    val good = Color(0xFF7FC37A)
    val bad = Color(0xFFE0605A)
    val info = Color(0xFF8FB4FF)

    // The board: the iPhone's default wood.
    val lightSquare = Color(0xFFCDBC9C)
    val darkSquare = Color(0xFF553420)
    val labelOnLight = Color(0xCC2A2722)
    val labelOnDark = Color(0xD9E8DFCC)
    val selected = Color(0x4D5E8FFF)
    val lastMove = Color(0x61D9A92B)
    val hintDot = Color(0x66221A10)
    val check = Color(0xFFD92D3F)
}

object Fonts {
    /** Cinzel: the carved capitals for labels. */
    val carved = FontFamily(Font(R.font.cinzel_bold, FontWeight.Bold))
    /** Geist: buttons, labels, numbers and running text. */
    val geist = FontFamily(
        Font(R.font.geist_regular, FontWeight.Normal),
        Font(R.font.geist_medium, FontWeight.Medium),
        Font(R.font.geist_semibold, FontWeight.SemiBold),
        Font(R.font.geist_bold, FontWeight.Bold),
    )
    /**
     * The display serif for names and headings: the iPhone draws them in its own serif (New York);
     * Source Serif 4 and its italic (SIL OFL) are its nearest open match, in the same weights.
     */
    @OptIn(ExperimentalTextApi::class)
    val display = FontFamily(
        listOf(400 to FontWeight.Normal, 500 to FontWeight.Medium, 600 to FontWeight.SemiBold, 700 to FontWeight.Bold).flatMap { (w, weight) ->
            listOf(FontStyle.Normal, FontStyle.Italic).map { style ->
                Font(
                    if (style == FontStyle.Italic) R.font.source_serif_italic else R.font.source_serif,
                    weight, style, variationSettings = FontVariation.Settings(FontVariation.weight(w)),
                )
            }
        },
    )
    /** Royal script: Cormorant Garamond (SIL OFL), "of" in its italic, for the app's name. */
    val royal = FontFamily(
        Font(R.font.cormorant_semibold, FontWeight.SemiBold),
        Font(R.font.cormorant_medium_italic, FontWeight.Medium, FontStyle.Italic),
    )
    /** Cinzel Decorative (SIL OFL): the name carved into Home's marble. */
    val decorative = FontFamily(Font(R.font.cinzel_decorative_bold, FontWeight.Bold))
    /** New Rocker (SIL OFL): the rivals' own hand, for their taunts. */
    val rocker = FontFamily(Font(R.font.new_rocker, FontWeight.Normal))
    /** Creepster (SIL OFL): the Ashen King's dripping blood-red words. */
    val creepster = FontFamily(Font(R.font.creepster, FontWeight.Normal))
}

object Type {
    val title get() = TextStyle(fontFamily = Fonts.display, fontWeight = FontWeight.Medium, fontSize = 30.sp, color = Palette.ink)
    val heading get() = TextStyle(fontFamily = Fonts.display, fontWeight = FontWeight.Medium, fontSize = 21.sp, color = Palette.ink)
    val body get() = TextStyle(fontFamily = Fonts.geist, fontWeight = FontWeight.Normal, fontSize = 15.sp, lineHeight = 21.sp, color = Palette.ink)
    val small get() = TextStyle(fontFamily = Fonts.geist, fontWeight = FontWeight.Medium, fontSize = 13.sp, color = Palette.inkSoft)
    val button get() = TextStyle(fontFamily = Fonts.geist, fontWeight = FontWeight.SemiBold, fontSize = 16.sp)
    val label get() = TextStyle(fontFamily = Fonts.carved, fontWeight = FontWeight.Bold, fontSize = 12.sp, letterSpacing = 2.sp, color = Palette.gold)
}

@Composable
fun BeautyTheme(content: @Composable () -> Unit) {
    val scheme = if (Palette.dark) darkColorScheme(
        primary = Palette.gold, onPrimary = Palette.onMetal, background = Palette.night,
        surface = Palette.card, onSurface = Palette.ink, onBackground = Palette.ink,
    ) else lightColorScheme(
        primary = Palette.gold, onPrimary = Palette.onMetal, background = Palette.night,
        surface = Palette.card, onSurface = Palette.ink, onBackground = Palette.ink,
    )
    MaterialTheme(colorScheme = scheme, content = content)
}

/** A carved gold label over a group: "YOUR RIVALS". */
@Composable
fun CarvedLabel(text: String, modifier: Modifier = Modifier) {
    Text(text.uppercase(), style = Type.label, modifier = modifier)
}

/** The gold main button: the one thing to do on a screen. */
@Composable
fun GoldButton(text: String, modifier: Modifier = Modifier, enabled: Boolean = true, onClick: () -> Unit) {
    val shape = RoundedCornerShape(50)
    Box(
        modifier
            .shadow(if (enabled) 10.dp else 0.dp, shape, ambientColor = Palette.goldFoot, spotColor = Palette.goldFoot)
            .clip(shape)
            .background(Brush.verticalGradient(listOf(Palette.goldTop, Palette.goldFoot)), shape)
            .border(1.dp, Brush.verticalGradient(listOf(Color.White.copy(alpha = 0.6f), Palette.goldRim)), shape),
    ) {
        TextButton(
            onClick = onClick,
            enabled = enabled,
            contentPadding = PaddingValues(horizontal = 26.dp, vertical = 12.dp),
            colors = ButtonDefaults.textButtonColors(contentColor = Palette.onMetal, disabledContentColor = Palette.onMetal.copy(alpha = 0.5f)),
            modifier = Modifier.defaultMinSize(minHeight = 48.dp).align(Alignment.Center),
        ) { Text(text, style = Type.button) }
    }
}

/** A quiet outlined button for everything that isn't the main thing. */
@Composable
fun QuietButton(text: String, modifier: Modifier = Modifier, enabled: Boolean = true, onClick: () -> Unit) {
    val shape = RoundedCornerShape(50)
    TextButton(
        onClick = onClick,
        enabled = enabled,
        modifier = modifier.border(0.9.dp, if (enabled) Polish.outline() else Brush.linearGradient(listOf(Palette.ink.copy(alpha = 0.12f), Palette.ink.copy(alpha = 0.12f))), shape).defaultMinSize(minHeight = 44.dp),
        shape = shape,
        contentPadding = PaddingValues(horizontal = 16.dp, vertical = 8.dp),
        colors = ButtonDefaults.textButtonColors(contentColor = Palette.ink, disabledContentColor = Palette.inkFaint),
    ) { Text(text, style = Type.button.copy(fontSize = 14.sp)) }
}

/** What an edge is for (Views/Polish.swift). */
enum class Edge {
    /** A card or a row at rest. */
    CARD,
    /** A pane of the app's glass: a bar, the dock. */
    GLASS,
    /** The one thing to look at: your move, a selected choice. It is gold and it glows. */
    LIT,
    /** A small pill or chip. */
    PILL,
    /** A well or a choice set into a card. */
    WELL,
}

/**
 * The app's finish, as on the iPhone since the obsidian look: resting cards and glass wear a
 * whisper-thin optical rim (white by night, a warm line by day), so gold stays precious for the
 * lit edge, the main buttons and what is in progress. Light falls from the top left, so the line
 * is brightest there, thins through the middle, and catches again at the far corner.
 */
object Polish {
    fun catchLight(dark: Boolean = Palette.dark) = Color(if (dark) 0xFFFBE6B0 else 0xFFD9A94E)
    fun base(dark: Boolean = Palette.dark) = Color(if (dark) 0xFFE8C27A else 0xFFB7832E)
    fun deep(dark: Boolean = Palette.dark) = Color(if (dark) 0xFFA8793A else 0xFF8A5F1E)

    /** How strong the line is where the light catches it, through the middle, and at the far corner. */
    private fun strength(edge: Edge, dark: Boolean): Triple<Float, Float, Float> = when (edge) {
        Edge.LIT -> (if (dark) 1f else 1.05f).let { room -> Triple(minOf(1f, 0.92f * room), minOf(1f, 0.42f * room), minOf(1f, 0.62f * room)) }
        Edge.CARD, Edge.GLASS -> if (dark) Triple(0.24f, 0.06f, 0.13f) else Triple(0.85f, 0.08f, 0.12f)
        Edge.PILL -> if (dark) Triple(0.20f, 0.05f, 0.11f) else Triple(0.78f, 0.07f, 0.10f)
        Edge.WELL -> if (dark) Triple(0.14f, 0.04f, 0.08f) else Triple(0.55f, 0.05f, 0.08f)
    }

    fun edge(edge: Edge, dark: Boolean = Palette.dark): Brush {
        val (c, m, f) = strength(edge, dark)
        val start = androidx.compose.ui.geometry.Offset.Zero
        val end = androidx.compose.ui.geometry.Offset.Infinite
        if (edge == Edge.LIT) return Brush.linearGradient(
            0f to catchLight(dark).copy(alpha = c), 0.38f to base(dark).copy(alpha = m),
            0.66f to deep(dark).copy(alpha = m), 1f to base(dark).copy(alpha = f), start = start, end = end,
        )
        if (dark) return Brush.linearGradient(
            0f to Color.White.copy(alpha = c), 0.42f to Color.White.copy(alpha = m),
            0.72f to Color.White.copy(alpha = m * 0.6f), 1f to Color.White.copy(alpha = f), start = start, end = end,
        )
        val warm = Color(0xFF3A2A12)
        return Brush.linearGradient(
            0f to Color.White.copy(alpha = c), 0.45f to warm.copy(alpha = m), 1f to warm.copy(alpha = f), start = start, end = end,
        )
    }

    fun width(edge: Edge) = when (edge) {
        Edge.LIT -> 1.15.dp
        Edge.CARD, Edge.GLASS -> 0.75.dp
        Edge.PILL, Edge.WELL -> 0.6.dp
    }

    /** The outline of a quiet button or pill: a line firm enough to read as something to press. */
    fun outline(dark: Boolean = Palette.dark): Brush =
        if (dark) Brush.linearGradient(listOf(Color.White.copy(alpha = 0.34f), Color.White.copy(alpha = 0.16f)))
        else Brush.linearGradient(listOf(Color(0xFF3A2A12).copy(alpha = 0.3f), Color(0xFF3A2A12).copy(alpha = 0.2f)))

    /** The body of a card: smoked glass, a touch lighter where the light falls on it. */
    fun body(dark: Boolean = Palette.dark): Brush =
        if (dark) Brush.linearGradient(listOf(Color(0xFF1F2026), Color(0xFF17181D), Color(0xFF15161A)))
        else Brush.linearGradient(listOf(Color.White, Color(0xFFFDFCFA)))

    /** A hero card (ObsidianHeroSurface): an obsidian monolith under a champagne spotlight from above. */
    fun hero(dark: Boolean = Palette.dark): Brush =
        if (dark) Brush.linearGradient(listOf(Color(0xFF1F1C18), Color(0xFF131316), Color(0xFF0E0F12)))
        else Brush.linearGradient(listOf(Color.White, Color(0xFFFBF7F0)))
}

/** Lays the edge on, in [shape]; a lit edge also glows. */
fun Modifier.polishedEdge(shape: androidx.compose.ui.graphics.Shape, edge: Edge = Edge.CARD): Modifier =
    (if (edge == Edge.LIT) this.shadow(10.dp, shape, ambientColor = Polish.base(), spotColor = Polish.base()) else this)
        .border(Polish.width(edge), Polish.edge(edge), shape)

/**
 * A card: smoked glass with a whisper-thin rim by night, white on alabaster by day, lifted off the
 * page by a soft shadow. [glow] tints its top left corner; [hero] makes it the page's one obsidian
 * monolith under a gold spotlight.
 */
fun Modifier.card(padding: androidx.compose.ui.unit.Dp = 16.dp, radius: androidx.compose.ui.unit.Dp = 24.dp, glow: Color? = null, hero: Boolean = false): Modifier {
    val shape = RoundedCornerShape(radius)
    val dark = Palette.dark
    return this
        .shadow(if (dark) 10.dp else 6.dp, shape, ambientColor = Color.Black.copy(alpha = if (dark) 0.5f else 0.13f), spotColor = Color.Black.copy(alpha = if (dark) 0.5f else 0.13f))
        .clip(shape)
        .background(if (hero) Polish.hero() else Polish.body())
        .then(
            if (hero) Modifier.background(Brush.radialGradient(listOf(Color(0xFFE8C27A).copy(alpha = if (dark) 0.2f else 0.12f), Color.Transparent), center = androidx.compose.ui.geometry.Offset(420f, -40f), radius = 640f))
            else if (glow != null) Modifier.background(Brush.radialGradient(listOf(glow.copy(alpha = if (dark) 0.1f else 0.08f), Color.Transparent), center = androidx.compose.ui.geometry.Offset.Zero, radius = 700f))
            else Modifier,
        )
        .border(Polish.width(Edge.CARD), Polish.edge(Edge.CARD), shape)
        .padding(padding)
}

/** A section's heading, as on the iPhone: "Next game" in the serif, a short gold rule under it, a note at the right. */
@Composable
fun SectionTitle(text: String, modifier: Modifier = Modifier, note: String? = null) {
    androidx.compose.foundation.layout.Column(modifier.padding(start = 20.dp, end = 20.dp, top = 26.dp, bottom = 14.dp)) {
        androidx.compose.foundation.layout.Row(verticalAlignment = Alignment.Bottom) {
            Text(text, style = Type.title.copy(fontSize = 25.sp, fontWeight = FontWeight.Normal), modifier = Modifier.weight(1f))
            if (note != null) Text(note, style = Type.small.copy(fontSize = 13.sp))
        }
        Box(
            Modifier.padding(top = 6.dp).size(androidx.compose.ui.unit.DpSize(44.dp, 1.2.dp))
                .background(Brush.horizontalGradient(listOf(Palette.gold, Palette.gold.copy(alpha = 0f)))),
        )
    }
}

/**
 * The room's light at the top of a page (AuroraWash): a warm champagne pool from overhead and a
 * breath of slate at the right, so smoked glass cards sit in a room and not on a flat page.
 */
@Composable
fun RoomLight(modifier: Modifier = Modifier) {
    val dark = Palette.dark
    androidx.compose.foundation.Canvas(modifier) {
        val w = size.width
        drawCircle(
            Brush.radialGradient(listOf(Color(0xFFE6C078).copy(alpha = if (dark) 0.15f else 0.14f), Color.Transparent), center = androidx.compose.ui.geometry.Offset(w * 0.5f, -12f), radius = w * 0.62f),
            radius = w * 0.62f, center = androidx.compose.ui.geometry.Offset(w * 0.5f, -12f),
        )
        drawCircle(
            Brush.radialGradient(listOf(Color(0xFF7E92B4).copy(alpha = if (dark) 0.075f else 0.06f), Color.Transparent), center = androidx.compose.ui.geometry.Offset(w * 0.92f, w * 0.3f), radius = w * 0.45f),
            radius = w * 0.45f, center = androidx.compose.ui.geometry.Offset(w * 0.92f, w * 0.3f),
        )
    }
}

/** A small capsule on a card: solid gold for the card's one action, a gold outline for the rest. */
@Composable
fun Pill(text: String, modifier: Modifier = Modifier, main: Boolean = false, icon: String? = null, onClick: () -> Unit) {
    val shape = RoundedCornerShape(50)
    val base = modifier
        .defaultMinSize(minHeight = 34.dp)
        .clip(shape)
        .then(
            if (main) Modifier.background(Brush.verticalGradient(listOf(Palette.goldTop, Palette.goldFoot)), shape)
                .border(0.75.dp, Color.White.copy(alpha = 0.35f), shape)
            else Modifier.border(0.9.dp, Polish.outline(), shape),
        )
        .clickable(onClick = onClick)
        .padding(horizontal = if (main) 16.dp else 14.dp, vertical = 7.dp)
    androidx.compose.foundation.layout.Row(base, verticalAlignment = Alignment.CenterVertically) {
        if (icon != null) Text(icon + " ", style = Type.button.copy(fontSize = 12.sp, color = if (main) Palette.onMetal else Palette.ink))
        Text(text, style = Type.button.copy(fontSize = 14.sp, fontWeight = FontWeight.Bold, color = if (main) Palette.onMetal else Palette.ink))
    }
}
