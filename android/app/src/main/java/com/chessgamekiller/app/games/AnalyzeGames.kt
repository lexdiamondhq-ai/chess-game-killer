package com.chessgamekiller.app.games

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.chessgamekiller.app.learn.LearnTopBar
import com.chessgamekiller.app.ui.Palette
import com.chessgamekiller.app.ui.Type

/**
 * Analyze › Your games (Views/AnalyzeGamesList.swift): the games saved for analysis first, kept for
 * good, then every other game, newest first. Tap one to step through it on the analysis board; tap
 * its star to save it or take it off the saved list.
 */
@Composable
fun AnalyzeGamesScreen(onBack: () -> Unit, onOpen: (SavedGame) -> Unit) {
    val context = LocalContext.current
    remember { Vault.load(context); true }
    val saved = Vault.starredGames
    val recent = Vault.unstarredGames
    // The system's Back goes back one screen, like the arrow, not out of the app.
    androidx.activity.compose.BackHandler(onBack = onBack)
    Column(Modifier.fillMaxSize().background(Palette.night).testTag("analyze-games-page")) {
        LearnTopBar("Analyze", "Your games", onBack)
        LazyColumn(
            Modifier.fillMaxSize().navigationBarsPadding().padding(horizontal = 20.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            if (saved.isEmpty() && recent.isEmpty()) {
                item {
                    Text(
                        "Your games show up here once you've played one. Tap ☆ Save at the end of a game, or in ••• while you play, to keep it at the top.",
                        style = Type.body.copy(fontSize = 15.sp, lineHeight = 21.sp, color = Palette.inkSoft), modifier = Modifier.padding(top = 12.dp).testTag("analyze-games-empty"),
                    )
                }
            } else {
                item { SectionTitle("★ Saved") }
                if (saved.isEmpty()) item {
                    Text(
                        "Tap ☆ Save at the end of a game, or in ••• while you play, and it stays here for good.",
                        style = Type.small.copy(fontSize = 13.sp, lineHeight = 18.sp), modifier = Modifier.padding(start = 4.dp, bottom = 6.dp),
                    )
                }
                items(saved, key = { it.id }) { GameRow(it, onOpen) }
                if (recent.isNotEmpty()) {
                    item { SectionTitle("Recent", Modifier.padding(top = 10.dp)) }
                    items(recent, key = { it.id }) { GameRow(it, onOpen) }
                }
            }
            item { Spacer(Modifier.height(18.dp)) }
        }
    }
}

@Composable
private fun SectionTitle(text: String, modifier: Modifier = Modifier) {
    Text(
        text.uppercase(), style = Type.small.copy(fontSize = 11.sp, fontWeight = FontWeight.SemiBold, letterSpacing = 1.4.sp, color = Palette.gold),
        modifier = modifier.padding(start = 4.dp, top = 6.dp),
    )
}

@Composable
private fun GameRow(game: SavedGame, onOpen: (SavedGame) -> Unit) {
    val starred = Vault.isStarred(game.id)
    val shape = RoundedCornerShape(16.dp)
    Row(
        Modifier.fillMaxWidth().clip(shape).background(Palette.card).padding(start = 12.dp, top = 4.dp, bottom = 4.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Row(
            Modifier.weight(1f).clip(RoundedCornerShape(12.dp)).clickable(onClickLabel = "Step through it on the analysis board") { onOpen(game) }
                .padding(vertical = 6.dp).testTag("analyze-game-${game.id}"),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            OpponentCoin(game, 34)
            Column(Modifier.weight(1f).padding(start = 12.dp)) {
                Text(game.opponent, style = Type.heading.copy(fontSize = 15.sp), maxLines = 1, overflow = TextOverflow.Ellipsis)
                Text("${game.result.title} · ${game.movesLabel} · ${whenPlayed(game.date)}", style = Type.small.copy(fontSize = 12.sp), maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
        }
        Box(
            Modifier.size(44.dp).clip(CircleShape).clickable(onClickLabel = if (starred) "Take it off the saved list" else "Save for analysis") { Vault.toggleStar(game.id) }
                .testTag("analyze-star-${game.id}"),
            contentAlignment = Alignment.Center,
        ) { Text(if (starred) "★" else "☆", fontSize = 20.sp, color = if (starred) Palette.gold else Palette.inkFaint) }
    }
}
