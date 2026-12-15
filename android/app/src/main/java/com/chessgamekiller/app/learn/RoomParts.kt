package com.chessgamekiller.app.learn

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.chessgamekiller.app.ui.Edge
import com.chessgamekiller.app.ui.Palette
import com.chessgamekiller.app.ui.Type
import com.chessgamekiller.app.ui.card
import com.chessgamekiller.app.ui.polishedEdge

/** How the coach says a line under a training board: plainly, pleased, correcting, or nudging. */
enum class RoomTone { COACH, SUCCESS, WRONG, HINT }

fun roomColor(tone: RoomTone): Color = when (tone) {
    RoomTone.SUCCESS -> Palette.good
    RoomTone.WRONG -> Color(0xFFE39A6A)
    RoomTone.HINT -> Palette.gold
    RoomTone.COACH -> Palette.inkSoft
}

/** A training room played full screen (the iPhone's RoomHeader): a round close button, a title and a line under it. */
@Composable
fun RoomHeader(title: String, subtitle: String?, closeTag: String, trailing: (@Composable () -> Unit)? = null, onClose: () -> Unit) {
    Row(
        Modifier.fillMaxWidth().statusBarsPadding().padding(horizontal = 16.dp, vertical = 10.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(
            Modifier.size(40.dp).clip(CircleShape).background(Palette.ink.copy(alpha = 0.08f))
                .border(0.75.dp, Palette.ink.copy(alpha = 0.22f), CircleShape).clickable(onClick = onClose).testTag(closeTag),
            contentAlignment = Alignment.Center,
        ) { Text("✕", style = Type.button.copy(fontSize = 14.sp, color = Palette.ink.copy(alpha = 0.9f))) }
        Spacer(Modifier.width(12.dp))
        Column(Modifier.weight(1f)) {
            Text(title, style = Type.heading.copy(fontSize = 17.sp), maxLines = 1, overflow = TextOverflow.Ellipsis)
            if (subtitle != null) Text(subtitle, style = Type.small.copy(fontSize = 12.sp), maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
        if (trailing != null) trailing()
    }
}

/** The coach's line under the board (the iPhone's RoomMessage): his gold coin and what he says. */
@Composable
fun RoomMessage(text: String, tone: RoomTone, modifier: Modifier = Modifier, tag: String = "room-message") {
    val tint = if (tone == RoomTone.COACH) null else roomColor(tone)
    Row(
        modifier.fillMaxWidth().card(padding = 12.dp, radius = 18.dp, glow = tint),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(
            Modifier.size(34.dp).clip(CircleShape).background(Brush.verticalGradient(listOf(Palette.goldTop, Palette.goldFoot))),
            contentAlignment = Alignment.Center,
        ) { Text("♞", fontSize = 18.sp, color = Palette.onMetal) }
        Spacer(Modifier.width(12.dp))
        Text(
            text, style = Type.body.copy(fontSize = 14.sp, lineHeight = 19.sp, color = tint ?: Palette.ink),
            modifier = Modifier.weight(1f).testTag(tag),
        )
    }
}

/** A training page that scrolls under a back bar: Learn's doors open onto these. */
@Composable
fun RoomPage(eyebrow: String, title: String, tag: String, onBack: () -> Unit, intro: String? = null, content: @Composable ColumnScope.() -> Unit) {
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).navigationBarsPadding().testTag(tag)) {
        LearnTopBar(eyebrow, title, onBack)
        if (intro != null) Text(
            intro, style = Type.small.copy(fontSize = 14.sp, lineHeight = 20.sp),
            modifier = Modifier.padding(horizontal = 20.dp, vertical = 6.dp),
        )
        content()
        Spacer(Modifier.height(24.dp))
    }
}

/** A small caps heading with a hairline, between the parts of a training page. */
@Composable
fun RoomSection(text: String) {
    Row(Modifier.fillMaxWidth().padding(start = 20.dp, end = 20.dp, top = 20.dp, bottom = 8.dp), verticalAlignment = Alignment.CenterVertically) {
        Text(text.uppercase(), style = Type.small.copy(fontSize = 10.5.sp, fontWeight = FontWeight.Bold, letterSpacing = 1.6.sp, color = Palette.gold))
        Spacer(Modifier.width(10.dp))
        Box(Modifier.weight(1f).height(0.75.dp).background(Palette.ink.copy(alpha = 0.14f)))
    }
}

/** One row on a training page (the iPhone's TrainRow): a glyph in a well, a title, a line of detail, and a value or a chevron. */
@Composable
fun RoomRow(glyph: String, title: String, detail: String, tag: String, value: String? = null, onClick: () -> Unit) {
    Row(
        Modifier.padding(horizontal = 16.dp, vertical = 5.dp).fillMaxWidth().card(padding = 14.dp, radius = 20.dp).clickable(onClick = onClick).testTag(tag),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        val well = RoundedCornerShape(12.dp)
        Box(
            Modifier.size(40.dp).clip(well).background(Palette.ink.copy(alpha = 0.06f)).polishedEdge(well, Edge.WELL),
            contentAlignment = Alignment.Center,
        ) { Text(glyph, fontSize = 19.sp, color = Palette.gold) }
        Spacer(Modifier.width(12.dp))
        Column(Modifier.weight(1f)) {
            Text(title, style = Type.heading.copy(fontSize = 16.5.sp), maxLines = 1)
            Text(detail, style = Type.small.copy(fontSize = 12.5.sp, lineHeight = 17.sp), maxLines = 3, overflow = TextOverflow.Ellipsis)
        }
        if (value != null) Text(
            value, style = Type.small.copy(fontSize = 12.sp, fontWeight = FontWeight.SemiBold, color = Palette.gold),
            modifier = Modifier.padding(start = 8.dp), maxLines = 1,
        )
        Text("›", style = Type.heading.copy(color = Palette.inkFaint), modifier = Modifier.padding(start = 8.dp))
    }
}

/** Two or three choices on one gold-rimmed bar (the iPhone's GildedSegments). Each choice is tagged "<tag>-<key>". */
@Composable
fun <T> Segments(options: List<Pair<T, String>>, selected: T, tag: String, modifier: Modifier = Modifier, key: (T) -> String = { it.toString() }, onPick: (T) -> Unit) {
    val shape = RoundedCornerShape(50)
    Row(
        modifier.fillMaxWidth().clip(shape).background(Palette.ink.copy(alpha = 0.07f)).polishedEdge(shape, Edge.WELL).padding(3.dp),
        horizontalArrangement = Arrangement.spacedBy(3.dp),
    ) {
        for ((value, label) in options) {
            val on = value == selected
            Box(
                Modifier.weight(1f).clip(shape)
                    .then(if (on) Modifier.background(Brush.verticalGradient(listOf(Palette.goldTop, Palette.goldFoot))) else Modifier)
                    .clickable { onPick(value) }.padding(vertical = 8.dp).testTag("$tag-${key(value)}"),
                contentAlignment = Alignment.Center,
            ) {
                Text(
                    label, maxLines = 1,
                    style = Type.small.copy(fontSize = 13.sp, fontWeight = FontWeight.SemiBold, color = if (on) Palette.onMetal else Palette.inkSoft),
                )
            }
        }
    }
}

/** Where the free part of a room stops (the iPhone's PremiumLimitCard): one line and the way to Premium. */
@Composable
fun LimitCard(line: String, tag: String, modifier: Modifier = Modifier, onOffer: () -> Unit) {
    Column(
        modifier.fillMaxWidth().card(padding = 16.dp, radius = 20.dp, glow = Palette.gold).clickable(onClick = onOffer).testTag(tag),
        verticalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        Text("PREMIUM", style = Type.small.copy(fontSize = 10.5.sp, fontWeight = FontWeight.Bold, letterSpacing = 1.6.sp, color = Palette.gold))
        Text(line, style = Type.body.copy(fontSize = 14.sp, lineHeight = 20.sp))
        Text("See Premium  ›", style = Type.small.copy(fontSize = 13.sp, fontWeight = FontWeight.SemiBold, color = Palette.gold))
    }
}
