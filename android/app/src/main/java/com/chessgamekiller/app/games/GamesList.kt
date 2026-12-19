package com.chessgamekiller.app.games

import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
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
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.chessgamekiller.app.game.Grade
import com.chessgamekiller.app.learn.LearnTopBar
import com.chessgamekiller.app.ui.ChessBoard
import com.chessgamekiller.app.ui.Palette
import com.chessgamekiller.app.ui.QuietButton
import com.chessgamekiller.app.ui.Type
import com.chessgamekiller.app.ui.card
import com.chessgamekiller.chess.Position

/** "today", "yesterday", "3 days ago", "2 weeks ago": when a kept game was played. */
fun whenPlayed(date: Long, now: Long = System.currentTimeMillis()): String {
    val minutes = (now - date) / 60_000
    val days = minutes / (60 * 24)
    return when {
        minutes < 1 -> "just now"
        minutes < 60 -> if (minutes == 1L) "1 minute ago" else "$minutes minutes ago"
        minutes < 60 * 24 -> (minutes / 60).let { if (it == 1L) "1 hour ago" else "$it hours ago" }
        days == 1L -> "yesterday"
        days < 7 -> "$days days ago"
        days < 30 -> (days / 7).let { if (it == 1L) "last week" else "$it weeks ago" }
        days < 365 -> (days / 30).let { if (it == 1L) "last month" else "$it months ago" }
        else -> (days / 365).let { if (it == 1L) "last year" else "$it years ago" }
    }
}

/** What a game's card says at its foot: what is left to rewrite, or how it ended. */
fun footText(game: SavedGame): String {
    val left = game.leftToRewrite
    if (game.toRewrite.isEmpty()) {
        game.playerMoments.lastOrNull { it.grade == Grade.CHECKMATE }?.let { return "Checkmate · ${it.numbered}" }
        // A game with a person is kept without grades, so it isn't called clean.
        return if (game.isPlayersOwn) "A clean game" else "Ready to replay"
    }
    if (left == 0) return "All rewritten"
    return if (left == 1) "1 moment to rewrite" else "$left moments to rewrite"
}

/**
 * Your games (Rewind/RewindGamesView.swift): every game you've finished, newest first, each with
 * its line and how many moments are left to rewrite. Tap one to rewind it.
 */
@Composable
fun GamesScreen(onBack: () -> Unit, onOpen: (String) -> Unit) {
    val context = LocalContext.current
    remember { Vault.load(context); DeepReviews.start(context); true }
    val games = Vault.games
    var deleting by remember { mutableStateOf<SavedGame?>(null) }
    // The system's Back goes back one screen, like the arrow, not out of the app.
    androidx.activity.compose.BackHandler(onBack = onBack)
    // Games against people are kept without grades: Leo reads your side of them while this list is open.
    LaunchedEffect(Unit) { QuietGrader.run(com.chessgamekiller.app.engine.Engines.get(context)) }

    // Its own page: opened from the You panel there is nothing behind it.
    Column(Modifier.fillMaxSize().background(Palette.night).testTag("games")) {
        LearnTopBar("Rewind", "Your games", onBack)
        if (games.isEmpty()) {
            Column(Modifier.fillMaxWidth().padding(top = 96.dp, start = 28.dp, end = 28.dp).testTag("games-empty"), horizontalAlignment = Alignment.CenterHorizontally) {
                Box(
                    Modifier.size(64.dp).clip(CircleShape).background(Palette.gold.copy(alpha = 0.14f)).border(0.75.dp, Palette.gold.copy(alpha = 0.4f), CircleShape),
                    contentAlignment = Alignment.Center,
                ) { Text("⚔", fontSize = 28.sp, color = Palette.gold) }
                Text("No games yet", style = Type.heading.copy(fontSize = 20.sp), modifier = Modifier.padding(top = 16.dp))
                Text(
                    "Finish a game and it lands here. Rewind it to see the moments that mattered, then go back and fix them.",
                    style = Type.body.copy(fontSize = 15.sp, lineHeight = 21.sp, color = Palette.inkSoft), textAlign = TextAlign.Center, modifier = Modifier.padding(top = 8.dp),
                )
            }
            return@Column
        }
        LazyColumn(
            Modifier.fillMaxSize().navigationBarsPadding().padding(horizontal = 16.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            item(key = "week") { WeekCard(onOpen) }
            items(games, key = { it.id }) { game ->
                GameCard(game, onOpen = { onOpen(game.id) }, onDelete = { deleting = game })
            }
            item(key = "foot") { Spacer(Modifier.height(18.dp)) }
        }
    }

    deleting?.let { game ->
        AlertDialog(
            onDismissRequest = { deleting = null },
            containerColor = Palette.card,
            title = { Text("Delete this game?", style = Type.heading) },
            text = { Text("Your game against ${game.opponent} leaves Your games, with its moments and Leo's review.", style = Type.body) },
            confirmButton = { QuietButton("Delete", modifier = Modifier.testTag("games-delete-confirm")) { Vault.delete(game.id); deleting = null } },
            dismissButton = { QuietButton("Keep it") { deleting = null } },
        )
    }
}

/** This week: how many moments you have rewritten, how many are left, and the next game with one. */
@Composable
private fun WeekCard(onOpen: (String) -> Unit) {
    val fixed = Vault.rewrittenThisWeek()
    val left = Vault.leftThisWeek()
    val next = Vault.games.firstOrNull { it.leftToRewrite > 0 }
    Column(Modifier.padding(top = 8.dp).fillMaxWidth().card(padding = 18.dp, radius = 22.dp, glow = Palette.gold).testTag("games-week")) {
        Text("THIS WEEK", style = Type.small.copy(fontSize = 10.sp, fontWeight = FontWeight.Bold, letterSpacing = 1.2.sp, color = Palette.gold))
        Row(Modifier.fillMaxWidth().padding(top = 6.dp), verticalAlignment = Alignment.Bottom) {
            Stat(fixed, "rewritten", "games-week-fixed")
            Spacer(Modifier.width(22.dp))
            Stat(left, "left", "games-week-left")
            Spacer(Modifier.weight(1f))
            if (next != null) Text(
                "Next ›", style = Type.button.copy(fontSize = 14.sp, color = Palette.ink),
                modifier = Modifier.clip(RoundedCornerShape(50)).clickable { onOpen(next.id) }.padding(horizontal = 8.dp, vertical = 8.dp).testTag("games-week-next"),
            )
        }
    }
}

@Composable
private fun Stat(value: Int, label: String, tag: String) {
    Row(verticalAlignment = Alignment.Bottom) {
        Text("$value", style = Type.title.copy(fontSize = 26.sp), modifier = Modifier.testTag(tag))
        Text(label, style = Type.small.copy(fontSize = 14.sp), modifier = Modifier.padding(start = 5.dp, bottom = 4.dp))
    }
}

/** The small colored word for how a game ended. */
@Composable
fun ResultTag(result: GameResult, modifier: Modifier = Modifier) {
    val color = RewindColors.of(result)
    Text(
        result.title.uppercase(), maxLines = 1,
        style = Type.small.copy(fontSize = 10.sp, fontWeight = FontWeight.Bold, letterSpacing = 1.2.sp, color = color),
        modifier = modifier.clip(RoundedCornerShape(50)).background(color.copy(alpha = if (Palette.dark) 0.17f else 0.10f))
            .border(0.75.dp, color.copy(alpha = 0.35f), RoundedCornerShape(50)).padding(horizontal = 7.dp, vertical = 3.dp),
    )
}

/** The rival's coin, or a quiet mark for a game with a person or one brought in from the web. */
@Composable
fun OpponentCoin(game: SavedGame, size: Int = 32) {
    val rival = game.theRival
    if (rival != null) {
        Image(painterResource(rival.portrait), contentDescription = null, modifier = Modifier.size(size.dp).clip(CircleShape))
    } else {
        Box(Modifier.size(size.dp).clip(CircleShape).background(Palette.ink.copy(alpha = 0.08f)), contentAlignment = Alignment.Center) {
            Text(if (game.isImported) "◍" else "☺", fontSize = (size / 2).sp, color = Palette.inkSoft)
        }
    }
}

/** One game in the list: the final position, who it was against, and its line. */
@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun GameCard(game: SavedGame, onOpen: () -> Unit, onDelete: () -> Unit) {
    val shape = RoundedCornerShape(22.dp)
    val position = remember(game.id, game.finalFen) { Position.fromFen(game.finalFen) ?: Position.start() }
    val resultColor = RewindColors.of(game.result)
    val footColor: Color = if (game.toRewrite.isEmpty() || game.leftToRewrite == 0) RewindColors.gold else RewindColors.amber
    Row(
        Modifier.fillMaxWidth().card(padding = 14.dp, radius = 22.dp).clip(shape)
            .combinedClickable(onClick = onOpen, onLongClick = onDelete, onLongClickLabel = "Delete game").testTag("game-card-${game.id}"),
    ) {
        ChessBoard(
            position, Modifier.size(104.dp).clip(RoundedCornerShape(8.dp)), flipped = !game.playerIsWhite,
            interactive = false, coordinates = false, tagged = false,
        )
        Column(Modifier.weight(1f).padding(start = 14.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Row(verticalAlignment = Alignment.Top) {
                OpponentCoin(game)
                Column(Modifier.weight(1f).padding(start = 10.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(game.opponent, style = Type.heading.copy(fontSize = 16.sp), maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f))
                        ResultTag(game.result, Modifier.padding(start = 4.dp))
                    }
                    Text("${game.movesLabel} · ${whenPlayed(game.date)}", style = Type.small.copy(fontSize = 12.sp), maxLines = 1, overflow = TextOverflow.Ellipsis)
                }
            }
            LifelineSpark(game, resultColor, Modifier.fillMaxWidth().height(30.dp))
            Row(verticalAlignment = Alignment.CenterVertically) {
                Box(Modifier.size(7.dp).clip(CircleShape).background(footColor))
                Text(
                    footText(game), style = Type.small.copy(fontSize = 12.sp, fontWeight = FontWeight.SemiBold), maxLines = 1, overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.weight(1f).padding(start = 6.dp).testTag("game-foot-${game.id}"),
                )
                Text("Rewind ›", style = Type.small.copy(fontSize = 12.sp, fontWeight = FontWeight.SemiBold, color = Palette.ink))
            }
        }
    }
}

/** The newest few games in a short list (the Chess DNA page), each a tap from Rewind, then the way to all of them. */
@Composable
fun RecentGames(games: List<SavedGame>, onOpen: (String) -> Unit, onAll: () -> Unit, modifier: Modifier = Modifier, count: Int = 3) {
    Column(modifier.fillMaxWidth().card(padding = 0.dp).testTag("recent-games")) {
        for (game in games.take(count)) {
            Row(
                Modifier.fillMaxWidth().clickable(onClickLabel = "Rewind the game") { onOpen(game.id) }.padding(horizontal = 16.dp, vertical = 12.dp).testTag("recent-game-${game.id}"),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                OpponentCoin(game, 34)
                Column(Modifier.weight(1f).padding(start = 12.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(game.opponent, style = Type.heading.copy(fontSize = 15.sp), maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f, fill = false))
                        Text(
                            game.result.title, maxLines = 1,
                            style = Type.small.copy(fontSize = 12.sp, fontWeight = FontWeight.Bold, color = if (game.result == GameResult.WIN) Palette.gold else Palette.inkSoft),
                            modifier = Modifier.padding(start = 6.dp),
                        )
                    }
                    val parts = listOfNotNull(game.accuracy?.let { "$it% accuracy" }, game.movesLabel, whenPlayed(game.date))
                    Text(parts.joinToString(" · "), style = Type.small.copy(fontSize = 12.sp), maxLines = 1, overflow = TextOverflow.Ellipsis)
                }
                if (game.leftToRewrite > 0) Text("${game.leftToRewrite} to fix", style = Type.small.copy(fontSize = 12.sp, fontWeight = FontWeight.SemiBold), maxLines = 1)
                Text("  ›", style = Type.small.copy(fontSize = 14.sp, color = Palette.inkFaint))
            }
            Box(Modifier.padding(start = 62.dp).fillMaxWidth().height(0.7.dp).background(Palette.line))
        }
        Row(
            Modifier.fillMaxWidth().clickable(onClick = onAll).padding(horizontal = 16.dp, vertical = 14.dp).testTag("recent-games-all"),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(
                if (games.size > count) "All ${games.size} games" else "Open Rewind",
                style = Type.button.copy(fontSize = 14.sp, color = Palette.gold), modifier = Modifier.weight(1f),
            )
            Text("›", style = Type.small.copy(fontSize = 14.sp, color = Palette.inkFaint))
        }
    }
}
