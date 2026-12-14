package com.chessgamekiller.app.home

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.chessgamekiller.app.Progress
import com.chessgamekiller.app.R
import com.chessgamekiller.app.learn.BoardThumb
import com.chessgamekiller.app.learn.Dna
import com.chessgamekiller.app.ui.Edge
import com.chessgamekiller.app.ui.Palette
import com.chessgamekiller.app.ui.Pill
import com.chessgamekiller.app.ui.Polish
import com.chessgamekiller.app.ui.Type
import com.chessgamekiller.app.ui.card
import com.chessgamekiller.app.ui.polishedEdge

/**
 * Home's light at one time of day (the iPhone's HomeSky): the two glows at the top and how many
 * stars show. Warm peach at dawn, gold at noon, violet and rose at dusk, and deep blue with a few
 * still stars at night.
 */
internal class SkyLight(val left: Color, val right: Color, val stars: Float) {
    companion object {
        private val evening = SkyLight(Color(0xFF8B6CFF), Color(0xFFF0708A), 0f)
        private val night = SkyLight(Color(0xFF3A4FB4), Color(0xFF5B47B0), 1f)
        private val dawn = SkyLight(Color(0xFFFFA46E), Color(0xFFF0708A), 0f)
        private val noon = SkyLight(Color(0xFFF2C25E), Color(0xFFE89A52), 0f)

        /** The sky's set points through the day, by the hour: it rests at each and slides between. */
        private val marks = listOf(
            0f to night, 5f to night, 7f to dawn, 10.5f to noon, 14.5f to noon, 18f to evening, 20f to evening, 22f to night, 24f to night,
        )

        fun at(hour: Float): SkyLight {
            val h = hour.coerceIn(0f, 24f)
            val upper = marks.indexOfFirst { it.first >= h }
            if (upper <= 0) return marks[0].second
            val (h0, a) = marks[upper - 1]
            val (h1, b) = marks[upper]
            val t = if (h1 > h0) (h - h0) / (h1 - h0) else 0f
            val eased = t * t * (3 - 2 * t)
            return SkyLight(lerp(a.left, b.left, eased), lerp(a.right, b.right, eased), a.stars + (b.stars - a.stars) * eased)
        }

        /** The sky at the hour on the phone's clock; the night sky under the tap tests, so their pictures match. */
        fun now(): SkyLight {
            if (com.chessgamekiller.app.show.UnderTest.on) return night
            val clock = java.util.Calendar.getInstance()
            return at(clock.get(java.util.Calendar.HOUR_OF_DAY) + clock.get(java.util.Calendar.MINUTE) / 60f)
        }
    }

    /** The strip of sky behind Home's header: the left glow, the dark between, the right glow. */
    fun strip(): Brush {
        val base = Palette.night
        val k = if (Palette.dark) 1f else 0.5f
        return Brush.horizontalGradient(
            listOf(lerp(base, left, 0.44f * k), lerp(base, lerp(left, right, 0.5f), 0.1f * k), lerp(base, right, 0.36f * k)),
        )
    }
}

private val eyebrow get() = Type.small.copy(fontSize = 10.sp, fontWeight = FontWeight.Bold, letterSpacing = 1.2.sp, color = Palette.gold)

/**
 * Playing people, at the top of Home's page as on the iPhone: a game where it is your move in a
 * gold edge, then the slim Play a friend row.
 */
@Composable
internal fun FriendRows(actions: HomeActions, modifier: Modifier = Modifier) {
    val online = com.chessgamekiller.app.online.Online
    LaunchedEffect(Unit) {
        if (online.loaded) {
            online.refresh()
            runCatching { online.loadInbox() }
        }
    }
    val yourMove = online.games.firstOrNull { it.yourTurn }
    val invites = online.invites.size
    Column(modifier, verticalArrangement = Arrangement.spacedBy(10.dp)) {
        if (yourMove != null) {
            val shape = RoundedCornerShape(20.dp)
            Row(
                Modifier.fillMaxWidth().polishedEdge(shape, Edge.LIT).card(padding = 12.dp, radius = 20.dp)
                    .clickable { actions.openGame(yourMove.code) }.testTag("home-your-move"),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                JewelTile(Jewel.RUBY, 40.dp) { Text("♞", fontSize = 20.sp, color = JewelGold) }
                Spacer(Modifier.width(12.dp))
                Column(Modifier.weight(1f)) {
                    Text("YOUR MOVE", style = eyebrow)
                    Text("vs ${yourMove.opponent ?: "your friend"}", style = Type.title.copy(fontSize = 19.sp, fontWeight = FontWeight.Normal), maxLines = 1)
                }
                Pill("Move →", main = true) { actions.openGame(yourMove.code) }
            }
        }
        Row(
            Modifier.fillMaxWidth().card(padding = 12.dp, radius = 20.dp).clickable { actions.people("hub") }.testTag("home-friends"),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Box(
                Modifier.size(34.dp).clip(CircleShape).border(0.9.dp, Polish.outline(), CircleShape),
                contentAlignment = Alignment.Center,
            ) { Text("♞", fontSize = 17.sp, color = Palette.gold) }
            Spacer(Modifier.width(12.dp))
            Column(Modifier.weight(1f)) {
                Text(
                    if (invites > 0) (if (invites == 1) "1 challenge for you" else "$invites challenges for you") else "Play a friend",
                    style = Type.title.copy(fontSize = 17.sp, fontWeight = FontWeight.Normal), maxLines = 1,
                )
                Text(
                    online.username?.let { "You're @$it · iPhone and Android" } ?: "Send a game to anyone you know",
                    style = Type.small.copy(fontSize = 11.5.sp), maxLines = 1,
                )
            }
            Pill(if (invites > 0) "Open →" else "Invite →", main = invites > 0) { actions.people("hub") }
        }
    }
}

/**
 * Home's Chess DNA card, as on the iPhone (Home A Lift, 2026-12-13): lifted in a gold frame under
 * Next game, your style's name carved in Cinzel capitals, four lines for how you play (Aggression,
 * Risk, Patience, Endgames), and your Weapon and your Leak. Before Leo has read enough games it
 * says how many are left.
 */
@Composable
internal fun DnaHomeCard(actions: HomeActions, modifier: Modifier = Modifier) {
    val style = Dna.style()
    val graded = Dna.graded.size
    val frame = RoundedCornerShape(24.dp)
    Column(
        modifier.fillMaxWidth().polishedEdge(frame, Edge.LIT).card(padding = 16.dp, hero = true).clickable { actions.learn("dna") }.testTag("home-dna"),
        verticalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Box(
                Modifier.size(2.dp, 56.dp).clip(CircleShape)
                    .background(Brush.verticalGradient(listOf(Palette.gold, Palette.gold.copy(alpha = 0.15f)))),
            )
            Spacer(Modifier.width(12.dp))
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                Text(if (style != null) "YOUR STYLE" else "STILL READING YOU", style = eyebrow)
                Text(
                    (style?.first ?: "Your style, named").uppercase(),
                    style = androidx.compose.ui.text.TextStyle(fontFamily = com.chessgamekiller.app.ui.Fonts.carved, fontWeight = FontWeight.Bold, fontSize = 18.sp, letterSpacing = 1.4.sp, color = Palette.ink),
                    maxLines = 1, overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis,
                    modifier = Modifier.testTag("home-dna-style"),
                )
                val left = (Dna.gamesToName - graded).coerceAtLeast(1)
                Text(
                    style?.second ?: "Play $left more ${if (left == 1) "game" else "games"} and Leo will read how you play.",
                    style = Type.small.copy(fontSize = 12.5.sp, lineHeight = 17.sp), maxLines = 3,
                )
            }
            Spacer(Modifier.width(12.dp))
            JewelTile(if (style != null) Jewel.SAPPHIRE else Jewel.AMBER, 48.dp) { Text("✦", fontSize = 22.sp, color = JewelGold) }
        }
        if (graded > 0) {
            for (pair in Dna.dials().chunked(2)) {
                Row(horizontalArrangement = Arrangement.spacedBy(18.dp)) {
                    for (dial in pair) DialLine(dial.name, dial.word, dial.amount, Modifier.weight(1f))
                }
            }
            val weapon = Dna.goodAt().firstOrNull()
            val leak = Dna.workOn().firstOrNull { it.area != weapon?.area }
            if (weapon != null || leak != null) {
                Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    if (weapon != null) TraitPlate("WEAPON", weapon.title, if (Palette.dark) Color(0xFF5CCB94) else Color(0xFF1C7A4E), "✓", Modifier.weight(1f))
                    if (leak != null) TraitPlate("LEAK", leak.title, if (Palette.dark) Color(0xFFE39A6A) else Color(0xFFB0562A), "↯", Modifier.weight(1f))
                }
            }
        }
    }
}

/**
 * One line of how someone plays: its name at the left, its word at the right in gold, and a fine
 * line with a gold bead on it. On a rival's page it is drawn for the dark ([onDark]).
 */
@Composable
internal fun DialLine(name: String, word: String, amount: Float?, modifier: Modifier = Modifier, onDark: Boolean = false) {
    val track = if (onDark) Color.White.copy(alpha = 0.16f) else Palette.line
    val gold = if (onDark) Color(0xFFE8C27A) else Palette.gold
    val ink = if (onDark) Color.White else Palette.ink
    Column(modifier, verticalArrangement = Arrangement.spacedBy(7.dp)) {
        Row(verticalAlignment = Alignment.Bottom) {
            Text(name, style = Type.body.copy(fontSize = 13.5.sp, fontWeight = FontWeight.SemiBold, color = ink), maxLines = 1, modifier = Modifier.weight(1f))
            Text(
                word,
                style = Type.small.copy(fontSize = 10.5.sp, fontWeight = FontWeight.SemiBold, color = if (amount == null) ink.copy(alpha = 0.5f) else gold),
                maxLines = 1,
            )
        }
        Canvas(Modifier.fillMaxWidth().height(8.dp)) {
            val y = size.height / 2
            val bead = 3.5.dp.toPx()
            drawLine(track, Offset(0f, y), Offset(size.width, y), strokeWidth = 2.dp.toPx(), cap = StrokeCap.Round)
            val at = amount ?: return@Canvas
            val x = (size.width * at).coerceIn(bead, size.width - bead)
            drawLine(gold, Offset(0f, y), Offset(x, y), strokeWidth = 2.dp.toPx(), cap = StrokeCap.Round)
            drawCircle(gold, bead, Offset(x, y))
        }
    }
}

/** Your Weapon or your Leak: a small tinted plate. */
@Composable
fun TraitPlate(label: String, text: String, tint: Color, mark: String, modifier: Modifier = Modifier) {
    val shape = RoundedCornerShape(14.dp)
    Row(
        modifier.clip(shape).background(tint.copy(alpha = if (Palette.dark) 0.14f else 0.09f))
            .border(0.75.dp, tint.copy(alpha = 0.35f), shape).padding(horizontal = 12.dp, vertical = 10.dp),
    ) {
        Text(mark, style = Type.small.copy(fontSize = 12.sp, fontWeight = FontWeight.Bold, color = tint))
        Spacer(Modifier.width(8.dp))
        Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(label, style = eyebrow.copy(fontSize = 9.sp, color = tint))
            Text(text, style = Type.small.copy(fontSize = 12.5.sp, fontWeight = FontWeight.SemiBold, color = Palette.ink), maxLines = 2)
        }
    }
}

/** For today's hero, as on the iPhone: Today's Move, its board, and one gold Play. */
@Composable
internal fun TodaysMoveHero(actions: HomeActions, modifier: Modifier = Modifier) {
    val context = LocalContext.current
    val library = remember { com.chessgamekiller.app.learn.Library.get(context) }
    val puzzle = remember { library.dailyPuzzle() }
    val played = com.chessgamekiller.app.learn.Training.playedDailyToday
    Row(
        modifier.fillMaxWidth().card(padding = 14.dp, hero = true).clickable { actions.learn("daily") }.testTag("tile-daily"),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        if (puzzle != null) {
            BoardThumb(puzzle.shownFen, Modifier.size(108.dp).border(0.75.dp, Polish.edge(Edge.CARD), RoundedCornerShape(6.dp)))
            Spacer(Modifier.width(14.dp))
        }
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
            Text("TODAY'S MOVE", style = eyebrow)
            Text(
                if (played) "Played today" else (puzzle?.headline ?: "One move a day"),
                style = Type.title.copy(fontSize = 21.sp, fontWeight = FontWeight.Normal, lineHeight = 26.sp), maxLines = 2,
            )
            Text(
                when {
                    played -> "Next one tomorrow"
                    Progress.streak > 0 -> "Keep your ${Progress.streak}-day streak"
                    else -> "One move a day, the same for everyone"
                },
                style = Type.small.copy(fontSize = 12.sp), maxLines = 1,
            )
            if (!played) Pill("Play", main = true, icon = "▶", modifier = Modifier.padding(top = 7.dp)) { actions.learn("daily") }
        }
    }
}

/**
 * The four rooms as picture doors, as on the iPhone's Rooms sheet: New game (the rivals' hall),
 * the Trophy Hall, Famous Games and the Dungeon. Each is an arch with what is inside and its name
 * at the foot. [leave] runs first, so the sheet closes behind you.
 */
@Composable
fun RoomDoors(actions: HomeActions, modifier: Modifier = Modifier, leave: () -> Unit = {}) {
    Column(modifier, verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            PortalDoor("New game", "Six rivals to climb", R.drawable.portal_new_game, Modifier.weight(1f).testTag("door-new-game")) { leave(); actions.hall() }
            PortalDoor("Trophy Hall", "Every rival you beat, in stone", R.drawable.portal_trophy_hall, Modifier.weight(1f).testTag("door-trophy-hall")) { leave(); actions.trophy() }
        }
        Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            PortalDoor("Famous Games", "The classics, move by move", R.drawable.portal_famous_games, Modifier.weight(1f).testTag("door-famous-games")) { leave(); actions.famous() }
            PortalDoor("The Dungeon", "A losing spot to save, each day", R.drawable.portal_dungeon, Modifier.weight(1f).testTag("door-dungeon")) { leave(); actions.dungeon() }
        }
    }
}

@Composable
private fun PortalDoor(title: String, detail: String, art: Int, modifier: Modifier = Modifier, onClick: () -> Unit) {
    val shape = RoundedCornerShape(20.dp)
    Box(
        modifier.height(172.dp)
            .shadow(10.dp, shape, ambientColor = Color.Black.copy(alpha = 0.5f), spotColor = Color.Black.copy(alpha = 0.5f))
            .clip(shape)
            .background(Color(0xFF0B0C0F))
            .border(0.75.dp, Polish.edge(Edge.CARD, dark = true), shape)
            .clickable(onClick = onClick),
    ) {
        Image(
            painterResource(art), contentDescription = null,
            contentScale = ContentScale.Crop, alignment = Alignment.TopCenter, modifier = Modifier.fillMaxSize(),
        )
        Box(Modifier.fillMaxSize().background(Brush.verticalGradient(0.5f to Color.Transparent, 1f to Color.Black.copy(alpha = 0.9f))))
        Column(Modifier.align(Alignment.BottomStart).padding(horizontal = 14.dp, vertical = 12.dp)) {
            Text(title, style = Type.button.copy(fontSize = 15.5.sp, fontWeight = FontWeight.Bold, color = Color.White), maxLines = 1)
            Text(detail, style = Type.small.copy(fontSize = 11.sp, color = Color.White.copy(alpha = 0.66f)), maxLines = 1)
        }
    }
}
