package com.chessgamekiller.app.rooms

import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.ColorMatrix
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.chessgamekiller.app.Progress
import com.chessgamekiller.app.R
import com.chessgamekiller.app.game.Rival
import com.chessgamekiller.app.ui.Fonts
import com.chessgamekiller.app.ui.Type

/**
 * The Trophy Hall, as on the iPhone (TrophyHallView): every rival carved as a stone bust under
 * glass, lit once you have beaten him; your best wins; and your records.
 */
@OptIn(ExperimentalFoundationApi::class)
@Composable
fun TrophyHall(onBack: () -> Unit) {
    CastleRoom("Trophy Hall", "room-trophy-hall-film", R.drawable.portal_trophy_hall, "trophy-hall", "trophy-close", onBack) {
        Text(
            "Every rival you beat is carved in stone here.",
            style = Type.small.copy(fontSize = 14.sp, color = Castle.ink2), textAlign = TextAlign.Center,
            modifier = Modifier.fillMaxWidth().padding(top = 4.dp, bottom = 14.dp),
        )
        val rivals = Rival.entries
        val beaten = rivals.count { it.name in Progress.beaten }
        // The hall opens on the newest bust carved, or on the first rival.
        val pager = rememberPagerState(initialPage = (rivals.indexOfLast { it.name in Progress.beaten }).coerceAtLeast(0)) { rivals.size }
        HorizontalPager(state = pager, pageSpacing = 12.dp, contentPadding = PaddingValues(horizontal = 44.dp), modifier = Modifier.testTag("trophy-pager")) { page ->
            Bust(rivals[page])
        }
        Row(Modifier.fillMaxWidth().padding(top = 12.dp), horizontalArrangement = Arrangement.spacedBy(6.dp, Alignment.CenterHorizontally)) {
            rivals.indices.forEach { i ->
                val on = i == pager.currentPage
                Box(Modifier.size(if (on) 14.dp else 5.dp, 5.dp).clip(CircleShape).background(if (on) Castle.gold else Castle.gold.copy(alpha = 0.3f)))
            }
        }
        Text(
            when (beaten) {
                0 -> "Beat the Apprentice to carve your first bust."
                rivals.size -> "All six rivals beaten. The hall is full."
                else -> "$beaten of ${rivals.size} rivals beaten · swipe to walk the hall"
            },
            style = Type.small.copy(fontSize = 13.sp, fontWeight = FontWeight.SemiBold, color = if (beaten == 0) Castle.ink2 else Castle.gold),
            textAlign = TextAlign.Center,
            modifier = Modifier.fillMaxWidth().padding(top = 10.dp).testTag("trophy-count"),
        )

        CastleTitle("Best wins")
        val wins = Progress.bestWins
        if (wins.isEmpty()) {
            Text(
                "Your best wins will hang here.",
                style = Type.small.copy(fontSize = 14.sp, color = Castle.ink2),
                modifier = Modifier.fillMaxWidth().castleCard(),
            )
        } else Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            for ((win, rival) in wins.mapNotNull { w -> rivals.firstOrNull { it.name == w.rival }?.let { w to it } }) {
                Row(Modifier.fillMaxWidth().castleCard(padding = 12.dp), verticalAlignment = Alignment.CenterVertically) {
                    Image(painterResource(rival.portrait), contentDescription = null, modifier = Modifier.size(40.dp))
                    Spacer(Modifier.width(12.dp))
                    Column(Modifier.weight(1f)) {
                        Text("Beat ${rival.lowerName}", style = Type.title.copy(fontSize = 18.sp, fontWeight = FontWeight.Normal, color = Castle.ink), maxLines = 1)
                        Text(
                            "${win.dayText} · ${win.moves} ${if (win.moves == 1) "move" else "moves"}",
                            style = Type.small.copy(fontSize = 12.sp, color = Castle.ink2), maxLines = 1,
                        )
                    }
                    win.accuracy?.let { Text("$it%", style = Type.title.copy(fontSize = 20.sp, fontWeight = FontWeight.Normal, color = Castle.gold, fontFeatureSettings = "tnum")) }
                }
            }
        }

        CastleTitle("Records")
        val records = listOf(
            Triple("♛", "${Progress.wins}", if (Progress.wins == 1) "Win" else "Wins"),
            Triple("✦", "${Progress.longestRun}", "Wins in a row"),
            Triple("◎", Progress.bestAccuracy?.let { "$it%" } ?: "–", "Best accuracy"),
            Triple("♞", "${com.chessgamekiller.app.learn.Training.puzzleRating}", "Best puzzle rating"),
            Triple("☼", "${Progress.streak}", "Day streak"),
            Triple("◆", "${Dungeon.escapedCount}", "Dungeon escapes"),
        )
        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            for (row in records.chunked(3)) {
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    for ((mark, value, label) in row) {
                        Column(Modifier.weight(1f).castleCard(padding = 12.dp).height(86.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Center) {
                            Text(mark, style = Type.small.copy(fontSize = 14.sp, color = Castle.gold))
                            Text(value, style = Type.title.copy(fontSize = 24.sp, fontWeight = FontWeight.Normal, color = Castle.ink, fontFeatureSettings = "tnum"), maxLines = 1)
                            Text(label, style = Type.small.copy(fontSize = 10.5.sp, color = Castle.ink2), textAlign = TextAlign.Center, maxLines = 2)
                        }
                    }
                }
            }
        }
    }
}

/** One rival's bust in its glass case on a stand: lit in gold once beaten, grey and dim before. */
@Composable
private fun Bust(rival: Rival) {
    val beaten = rival.name in Progress.beaten
    val shape = RoundedCornerShape(26.dp)
    Column(Modifier.fillMaxWidth().testTag("trophy-${rival.name.lowercase()}"), horizontalAlignment = Alignment.CenterHorizontally) {
        Box(
            Modifier.fillMaxWidth().height(300.dp)
                .clip(shape)
                .background(Brush.verticalGradient(listOf(Color.White.copy(alpha = 0.09f), Color.White.copy(alpha = 0.02f))))
                .drawBehind {
                    // The halo behind a bust you have earned.
                    if (beaten) drawCircle(
                        Brush.radialGradient(listOf(Castle.gold.copy(alpha = 0.34f), Color.Transparent), center = Offset(size.width / 2, size.height * 0.42f), radius = size.width * 0.6f),
                        radius = size.width * 0.6f, center = Offset(size.width / 2, size.height * 0.42f),
                    )
                }
                .border(0.9.dp, Brush.verticalGradient(listOf(Color.White.copy(alpha = if (beaten) 0.4f else 0.2f), Color.White.copy(alpha = 0.05f))), shape),
            contentAlignment = Alignment.BottomCenter,
        ) {
            Image(
                painterResource(rival.bust), contentDescription = null, contentScale = ContentScale.Fit,
                colorFilter = if (beaten) null else ColorFilter.colorMatrix(ColorMatrix().apply { setToSaturation(0f) }),
                alpha = if (beaten) 1f else 0.38f,
                modifier = Modifier.fillMaxSize().padding(top = 18.dp),
            )
        }
        // The stand: his name cut into it, and when he fell.
        Column(
            Modifier.fillMaxWidth(0.86f).clip(RoundedCornerShape(bottomStart = 10.dp, bottomEnd = 10.dp))
                .background(Brush.verticalGradient(listOf(Color(0xFF34302A), Color(0xFF1A1815)))).padding(vertical = 10.dp, horizontal = 8.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Text(
                rival.title.uppercase(),
                style = TextStyle(fontFamily = Fonts.carved, fontWeight = FontWeight.Bold, fontSize = 15.sp, letterSpacing = 2.sp, color = if (beaten) Castle.gold else Castle.ink.copy(alpha = 0.75f)),
                maxLines = 1,
            )
            val first = Progress.firstWins[rival.name]
            Text(
                when {
                    !beaten -> "Unclaimed · Defeat to unveil"
                    first == null -> "Beaten"
                    else -> "Beaten ${first.dayText} · ${first.moves} ${if (first.moves == 1) "move" else "moves"}"
                },
                style = Type.small.copy(fontSize = 11.sp, color = Castle.ink2), maxLines = 1,
            )
        }
    }
}
