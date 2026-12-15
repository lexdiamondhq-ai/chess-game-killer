package com.chessgamekiller.app.home

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.animation.core.animateFloat
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.offset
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
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.chessgamekiller.app.Progress
import com.chessgamekiller.app.army.Army
import com.chessgamekiller.app.online.Online
import com.chessgamekiller.app.ui.Edge
import com.chessgamekiller.app.ui.Fonts
import com.chessgamekiller.app.ui.KnightGlyph
import com.chessgamekiller.app.ui.Palette
import com.chessgamekiller.app.ui.PieceArt
import com.chessgamekiller.app.ui.Pill
import com.chessgamekiller.app.ui.ScanGlyph
import com.chessgamekiller.app.ui.TabIcon
import com.chessgamekiller.app.ui.TabKind
import com.chessgamekiller.app.ui.Type
import com.chessgamekiller.app.ui.card
import com.chessgamekiller.app.ui.polishedEdge

private val eyebrow get() = Type.small.copy(fontSize = 9.5.sp, fontWeight = FontWeight.Bold, letterSpacing = 1.2.sp, color = Palette.gold)

/** A round glass button with a cross: closes a sheet. */
@Composable
internal fun SheetClose(tag: String, onClick: () -> Unit) {
    Box(
        Modifier.size(36.dp).clip(CircleShape).background(Palette.ink.copy(alpha = 0.08f))
            .border(0.75.dp, Palette.ink.copy(alpha = 0.2f), CircleShape).clickable(onClick = onClick).testTag(tag),
        contentAlignment = Alignment.Center,
    ) { Text("✕", style = Type.button.copy(fontSize = 13.sp, color = Palette.ink.copy(alpha = 0.9f))) }
}

/**
 * Rooms, as on the iPhone: a sheet that rises over Home with the four rooms as picture doors
 * (New game, Trophy Hall, Famous Games, the Dungeon) and Your army under them.
 */
@Composable
internal fun RoomsSheet(actions: HomeActions, onClose: () -> Unit) {
    BackHandler(onBack = onClose)
    val quiet = remember { MutableInteractionSource() }
    Box(Modifier.fillMaxSize()) {
        Box(Modifier.fillMaxSize().background(Color.Black.copy(alpha = 0.5f)).clickable(quiet, null, onClick = onClose))
        val shape = RoundedCornerShape(topStart = 30.dp, topEnd = 30.dp)
        Box(Modifier.fillMaxSize().statusBarsPadding().padding(top = 28.dp), contentAlignment = Alignment.BottomCenter) {
            Column(
                Modifier.fillMaxWidth()
                    .clip(shape)
                    .background(Palette.sheet.copy(alpha = 1f))
                    .polishedEdge(shape, Edge.GLASS)
                    // Taps on the sheet stop here; they don't reach the scrim behind it.
                    .pointerInput(Unit) { detectTapGestures { } }
                    .verticalScroll(rememberScrollState())
                    .navigationBarsPadding()
                    .padding(bottom = 16.dp)
                    .testTag("page-rooms"),
            ) {
                Box(Modifier.align(Alignment.CenterHorizontally).padding(top = 8.dp).size(38.dp, 4.dp).clip(CircleShape).background(Palette.inkFaint))
                Row(Modifier.padding(start = 20.dp, end = 16.dp, top = 10.dp, bottom = 12.dp), verticalAlignment = Alignment.CenterVertically) {
                    Text("Rooms", style = Type.title.copy(fontSize = 28.sp), modifier = Modifier.weight(1f))
                    SheetClose("rooms-close", onClose)
                }
                RoomDoors(actions, Modifier.padding(horizontal = 16.dp), leave = onClose)
                ArmyRow(actions, onClose, Modifier.padding(start = 16.dp, end = 16.dp, top = 14.dp))
            }
        }
    }
}

/** Your army at the foot of Rooms: its champion, how far it is from its next rank, and the next fight. */
@Composable
private fun ArmyRow(actions: HomeActions, leave: () -> Unit, modifier: Modifier = Modifier) {
    val games = Army.gamesPlayed
    val champion = Army.champion
    Column(modifier.fillMaxWidth().card(padding = 14.dp, hero = true).clickable { leave(); actions.army() }.testTag("rooms-army")) {
        Text(
            "YOUR ARMY" + if (games > 0) " · $games ${if (games == 1) "game" else "games"} together" else "",
            style = eyebrow, maxLines = 1,
        )
        Row(Modifier.padding(top = 8.dp), verticalAlignment = Alignment.CenterVertically) {
            PieceArt(champion?.piece(true) ?: 'N', Modifier.size(46.dp))
            Spacer(Modifier.width(10.dp))
            Column(Modifier.weight(1f)) {
                Text(
                    champion?.let { Army.displayName(it) } ?: "Sixteen pieces",
                    style = Type.title.copy(fontSize = 19.sp, fontWeight = FontWeight.Normal), maxLines = 1, overflow = TextOverflow.Ellipsis,
                )
                val record = champion?.let { Army.record(it) }
                val next = record?.rank?.next
                Text(
                    when {
                        record == null -> "They earn names as you win with them."
                        next == null -> "LEGEND · ${record.xp} XP"
                        else -> "${record.rank.title.uppercase()} · ${next.threshold - record.xp} XP TO ${next.title.uppercase()}"
                    },
                    style = Type.small.copy(fontSize = 11.sp, fontWeight = if (record == null) FontWeight.Medium else FontWeight.Bold, letterSpacing = if (record == null) 0.sp else 0.8.sp),
                    maxLines = 1, overflow = TextOverflow.Ellipsis,
                )
            }
            Text("›", style = Type.heading.copy(color = Palette.inkFaint))
        }
        // The next fight, on its own line so the champion's name and rank are never cut short.
        val next = Progress.upNext
        Pill("${next.playLabel} →", main = true, modifier = Modifier.padding(top = 10.dp).testTag("rooms-army-play")) { leave(); actions.play(next) }
    }
}

/**
 * You, as on the iPhone: a small glass panel over the bar with who you are, Your army, Your games,
 * Settings and Premium. Everything that used to fill the You page is behind Settings.
 */
@Composable
internal fun YouPanel(actions: HomeActions, onSettings: () -> Unit, onClose: () -> Unit, onPortrait: () -> Unit = {}) {
    BackHandler(onBack = onClose)
    val context = LocalContext.current
    val quiet = remember { MutableInteractionSource() }
    val premium = com.chessgamekiller.app.premium.Premium
    Box(Modifier.fillMaxSize()) {
        Box(Modifier.fillMaxSize().background(Color.Black.copy(alpha = 0.4f)).clickable(quiet, null, onClick = onClose))
        val shape = RoundedCornerShape(26.dp)
        Column(
            Modifier.align(Alignment.BottomEnd)
                .navigationBarsPadding()
                .padding(end = 12.dp, bottom = 86.dp)
                .width(292.dp)
                .shadow(24.dp, shape, ambientColor = Color.Black, spotColor = Color.Black)
                .clip(shape)
                .background(Palette.sheet.copy(alpha = 1f))
                .polishedEdge(shape, Edge.GLASS)
                .pointerInput(Unit) { detectTapGestures { } }
                .padding(vertical = 6.dp)
                .testTag("you-panel"),
        ) {
            // Who you are: your seal, your name, and your numbers.
            val name = Online.shownName
            // The row opens the portrait picker, as on the iPhone: your photo or a picture from the Vault.
            Row(Modifier.fillMaxWidth().clickable(onClick = onPortrait).padding(horizontal = 14.dp, vertical = 12.dp).testTag("you-portrait"), verticalAlignment = Alignment.CenterVertically) {
                com.chessgamekiller.app.you.MyPortraitCoin(46.dp) {
                    Box(
                        Modifier.size(46.dp).clip(CircleShape)
                            .background(Brush.radialGradient(0f to Color(0xFFFFF1CC), 0.45f to Color(0xFFE8C27A), 1f to Color(0xFFA66F25), center = Offset(40f, 34f), radius = 150f))
                            .border(1.dp, Color.White.copy(alpha = 0.35f), CircleShape),
                        contentAlignment = Alignment.Center,
                    ) {
                        Text(
                            name.take(1).uppercase(),
                            style = TextStyle(fontFamily = Fonts.carved, fontWeight = FontWeight.Bold, fontSize = 20.sp, color = Color(0xFF2A1C08)),
                        )
                    }
                }
                Spacer(Modifier.width(12.dp))
                Column(Modifier.weight(1f)) {
                    Text("PORTRAIT", style = eyebrow)
                    Text(name, style = Type.title.copy(fontSize = 19.sp, fontWeight = FontWeight.Normal), maxLines = 1, overflow = TextOverflow.Ellipsis)
                    Text(
                        "Rating ${Progress.rating ?: "new"} · ${Progress.wins} ${if (Progress.wins == 1) "win" else "wins"} · Streak ${Progress.streak}",
                        style = Type.small.copy(fontSize = 11.5.sp), maxLines = 1, overflow = TextOverflow.Ellipsis,
                    )
                }
            }
            PanelLine()
            PanelRow("♞", "Your army", if (Army.gamesPlayed > 0) "${Army.gamesPlayed} ${if (Army.gamesPlayed == 1) "game" else "games"} together" else "Sixteen pieces", "you-army", onClick = { onClose(); actions.army() }) {
                Box(
                    Modifier.size(28.dp).clip(CircleShape).border(1.dp, Palette.gold.copy(alpha = 0.8f), CircleShape)
                        .clickable { com.chessgamekiller.app.show.Show.again(context, "army-film"); Army.markFilmSeen() }.testTag("you-army-film"),
                    contentAlignment = Alignment.Center,
                ) { Text("?", style = Type.button.copy(fontSize = 13.sp, color = Palette.gold)) }
            }
            PanelLine()
            // Every finished game, to rewind, as on the iPhone. Games still going are on Home's shelf.
            val kept = com.chessgamekiller.app.games.Vault.games.size
            PanelRow("⚔", "Your games", if (kept > 0) "$kept to rewind" else "Finished games land here", "you-games", onClick = { onClose(); actions.games() })
            PanelLine()
            PanelRow("⚙", "Settings", "Look, board, pieces and sound", "you-settings", onClick = onSettings)
            PanelLine()
            PanelRow("♛", if (premium.isPremium) "Premium is on" else "Premium", if (premium.isPremium) "Everything is open" else "Every rival and lesson, and Leo every day", "you-premium", onClick = { onClose(); premium.offer() })
        }
    }
}

@Composable
private fun PanelLine() {
    Box(Modifier.padding(horizontal = 14.dp).fillMaxWidth().height(0.7.dp).background(Palette.line))
}

@Composable
private fun PanelRow(mark: String, title: String, detail: String, tag: String, onClick: () -> Unit, trailing: (@Composable () -> Unit)? = null) {
    Row(
        Modifier.fillMaxWidth().clickable(onClick = onClick).padding(horizontal = 14.dp, vertical = 11.dp).testTag(tag),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(Modifier.width(30.dp), contentAlignment = Alignment.Center) { Text(mark, style = Type.title.copy(fontSize = 19.sp, color = Palette.gold)) }
        Spacer(Modifier.width(10.dp))
        Column(Modifier.weight(1f)) {
            Text(title, style = Type.body.copy(fontWeight = FontWeight.SemiBold), maxLines = 1)
            Text(detail, style = Type.small.copy(fontSize = 11.5.sp), maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
        if (trailing != null) trailing() else Text("›", style = Type.body.copy(color = Palette.gold, fontSize = 18.sp))
    }
}

/** One of the knight's four doors: where it sits from the knight on a 402-point-wide screen. */
private class KnightDoor(
    val title: String, val tag: String, val dx: Float, val dy: Float, val open: () -> Unit,
    /** Something behind this door is waiting for you today: a small gold dot glows on its coin. */
    val waiting: Boolean = false,
    val face: @Composable () -> Unit,
)

/**
 * The glowing dot on a door with something waiting (the iPhone's HomeKnightDoorDot): Today's Move
 * until it has been played. Home has no For today card any more, so this is what calls you to it.
 */
@Composable
private fun KnightDoorDot(modifier: Modifier = Modifier) {
    val context = LocalContext.current
    val still = remember { com.chessgamekiller.app.show.reducedMotion(context) || com.chessgamekiller.app.show.UnderTest.on }
    val lit = if (still) 1f else {
        val pulse = androidx.compose.animation.core.rememberInfiniteTransition(label = "door-dot")
        pulse.animateFloat(
            0f, 1f,
            androidx.compose.animation.core.infiniteRepeatable(
                androidx.compose.animation.core.tween(1600, easing = androidx.compose.animation.core.FastOutSlowInEasing),
                androidx.compose.animation.core.RepeatMode.Reverse,
            ),
            label = "door-dot-glow",
        ).value
    }
    Box(
        modifier
            .size(13.dp)
            .graphicsLayer { val s = 0.94f + 0.12f * lit; scaleX = s; scaleY = s }
            .shadow((4f + 3f * lit).dp, CircleShape, ambientColor = Color(0xFFF0CF80), spotColor = Color(0xFFF0CF80))
            .clip(CircleShape)
            .background(Brush.radialGradient(listOf(Color(0xFFFFF8DC), Color(0xFFF0CF80))))
            .border(2.dp, Color(0xFF140D06), CircleShape)
            .testTag("knight-dot"),
    )
}

/**
 * What the gold Play knight offers, as on the iPhone (HomeKnightBranchMenu): four round gold
 * doors that grow out from the knight on gold vines, fanned from low on the left up to just over
 * it: Training, Today's Move, Puzzles and A friend. A tap anywhere else puts them away.
 */
@Composable
internal fun KnightMenu(actions: HomeActions, onClose: () -> Unit) {
    BackHandler(onBack = onClose)
    val quiet = remember { MutableInteractionSource() }
    val ink = Color(0xFF2A1C08)
    val doors = listOf(
        KnightDoor("Training", "knight-training", -254f, -82f, { actions.learn("today") }) { TabIcon(TabKind.LEARN, ink, Modifier.size(26.dp)) },
        KnightDoor("Today's Move", "knight-daily", -208f, -199f, { actions.learn("daily") }, waiting = !com.chessgamekiller.app.learn.Training.playedDailyToday) { Text("♟", style = Type.title.copy(fontSize = 24.sp, color = ink)) },
        KnightDoor("Puzzles", "knight-puzzles", -118f, -279f, { actions.learn("puzzles") }) { ScanGlyph(ink, Modifier.size(24.dp, 23.dp)) },
        KnightDoor("A friend", "knight-friend", -10f, -309f, { actions.people("hub") }) { KnightGlyph(Modifier.size(21.dp, 26.dp)) },
    )
    val below = WindowInsets.navigationBars.asPaddingValues().calculateBottomPadding()
    BoxWithConstraints(Modifier.fillMaxSize().testTag("knight-menu")) {
        Box(Modifier.fillMaxSize().background(Color.Black.copy(alpha = 0.62f)).clickable(quiet, null, onClick = onClose).testTag("knight-scrim"))
        // The knight's own middle: the gold coin at the right of the bar.
        val k = (maxWidth / 402.dp).coerceIn(0.8f, 1.25f)
        val knightX: Dp = maxWidth - 41.dp
        val knightY: Dp = maxHeight - below - 39.dp
        val coin = 62.dp
        val gold = Color(0xFFE8C27A)
        Canvas(Modifier.fillMaxSize()) {
            val from = Offset(knightX.toPx(), knightY.toPx())
            for ((i, door) in doors.withIndex()) {
                val to = Offset(from.x + door.dx.dp.toPx() * k, from.y + door.dy.dp.toPx() * k)
                // Each vine bows a little, a different way for each door.
                val mid = Offset((from.x + to.x) / 2 + (if (i % 2 == 0) -1 else 1) * 22.dp.toPx(), (from.y + to.y) / 2 + 16.dp.toPx())
                val vine = Path().apply { moveTo(from.x, from.y); quadraticBezierTo(mid.x, mid.y, to.x, to.y) }
                drawPath(vine, Brush.linearGradient(listOf(Color(0xFFA66F25), gold), start = from, end = to), style = Stroke(3.dp.toPx(), cap = StrokeCap.Round))
                // Two small leaves along it.
                for (t in listOf(0.38f, 0.66f)) {
                    val u = 1 - t
                    val p = Offset(u * u * from.x + 2 * u * t * mid.x + t * t * to.x, u * u * from.y + 2 * u * t * mid.y + t * t * to.y)
                    drawCircle(gold, 3.2.dp.toPx(), Offset(p.x + 5.dp.toPx(), p.y - 4.dp.toPx()))
                }
            }
        }
        for (door in doors) {
            Column(
                Modifier
                    .offset(x = knightX + door.dx.dp * k - 45.dp, y = knightY + door.dy.dp * k - coin / 2)
                    .width(90.dp)
                    .clip(RoundedCornerShape(16.dp))
                    .clickable { onClose(); door.open() }
                    .testTag(door.tag),
                horizontalAlignment = Alignment.CenterHorizontally,
            ) {
                Box {
                    Box(
                        Modifier.size(coin)
                            .shadow(14.dp, CircleShape, ambientColor = gold, spotColor = Color(0xFFA66F25))
                            .clip(CircleShape)
                            .background(Brush.radialGradient(0f to Color(0xFFFFF1CC), 0.45f to gold, 1f to Color(0xFFA66F25), center = Offset(58f, 48f), radius = 200f))
                            .border(1.dp, Color.White.copy(alpha = 0.4f), CircleShape),
                        contentAlignment = Alignment.Center,
                    ) { door.face() }
                    if (door.waiting) KnightDoorDot(Modifier.align(Alignment.TopEnd).offset(x = 1.dp, y = (-1).dp))
                }
                Text(
                    door.title,
                    style = Type.small.copy(fontSize = 12.sp, fontWeight = FontWeight.SemiBold, color = Color.White),
                    textAlign = TextAlign.Center, maxLines = 1,
                    modifier = Modifier.padding(top = 5.dp, bottom = 2.dp),
                )
            }
        }
    }
}
