package com.chessgamekiller.app.home

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.aspectRatio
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
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.chessgamekiller.app.Appearance
import com.chessgamekiller.app.BuildConfig
import com.chessgamekiller.app.Progress
import com.chessgamekiller.app.SideChoice
import com.chessgamekiller.app.game.Rival
import com.chessgamekiller.app.ui.ChessBoard
import com.chessgamekiller.app.ui.GoldButton
import com.chessgamekiller.app.ui.Palette
import com.chessgamekiller.app.ui.Pill
import com.chessgamekiller.app.ui.RivalFrame
import com.chessgamekiller.app.ui.ScanGlyph
import com.chessgamekiller.app.ui.SectionTitle
import com.chessgamekiller.app.ui.TabIcon
import com.chessgamekiller.app.ui.TabKind
import com.chessgamekiller.app.ui.Type
import com.chessgamekiller.app.ui.card

/** A tab's page: the room's soft light at the top, a serif title, then its groups. */
@Composable
private fun Page(title: String, tag: String, content: @Composable ColumnScope.() -> Unit) {
    Box(Modifier.fillMaxSize()) {
        // A breath of amethyst from the left and rose from the right, as on every iPhone screen.
        Box(
            Modifier.fillMaxWidth().height(260.dp).background(
                Brush.verticalGradient(
                    listOf(
                        if (Palette.dark) Color(0x332B1F4A) else Color(0x22B8A4F0),
                        Color.Transparent,
                    ),
                ),
            ),
        )
        Column(
            Modifier.fillMaxSize().verticalScroll(rememberScrollState()).statusBarsPadding().testTag(tag),
        ) {
            Text(
                title,
                style = Type.title.copy(fontSize = 34.sp),
                modifier = Modifier.padding(start = 20.dp, end = 20.dp, top = 18.dp),
            )
            content()
            Spacer(Modifier.navigationBarsPadding().height(110.dp))
        }
    }
}

// MARK: - Learn

@Composable
fun LearnPage(actions: HomeActions) {
    // "The Maze That Remembers" plays once, the first time Learn opens, as on the iPhone.
    val context = androidx.compose.ui.platform.LocalContext.current
    androidx.compose.runtime.LaunchedEffect(Unit) { com.chessgamekiller.app.show.Show.once(context, "learn-film") }
    Page("Learn", "page-learn") {
        com.chessgamekiller.app.learn.LearnTab(open = actions.learn, askLeo = actions.askLeo)
    }
}

// MARK: - Rooms

@Composable
fun RoomsPage(actions: HomeActions) {
    val context = LocalContext.current
    val games = remember { Classics.all(context) }
    Page("Rooms", "page-rooms") {
        SectionTitle("Play people", note = com.chessgamekiller.app.online.Online.username?.let { "@$it" })
        Column(Modifier.padding(horizontal = 16.dp).fillMaxWidth().card(padding = 16.dp, glow = Palette.rose), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Text("Friends on iPhone or Android, or someone new online.", style = Type.small)
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Pill("Challenge a friend", main = true, modifier = Modifier.testTag("rooms-challenge")) { actions.people("challenge") }
                Pill("Play online", modifier = Modifier.testTag("rooms-online")) { actions.people("lobby") }
            }
            Pill("Your games and challenges", modifier = Modifier.testTag("rooms-people")) { actions.people("hub") }
        }
        SectionTitle("The rivals' hall", note = "${Progress.beaten.size} of ${Rival.entries.size} beaten")
        Column(Modifier.padding(horizontal = 16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            for (rival in Rival.entries) {
                Row(
                    Modifier.fillMaxWidth().card(padding = 14.dp, glow = rival.hue).testTag("hall-${rival.name.lowercase()}"),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    RivalFrame(rival, 92.dp)
                    Spacer(Modifier.width(14.dp))
                    Column(Modifier.weight(1f)) {
                        val numeral = listOf("I", "II", "III", "IV", "V")[rival.ordinal]
                        val done = if (rival.name in Progress.beaten) " · BEATEN" else ""
                        Text("$numeral · ${rival.film.uppercase()}$done", style = Type.small.copy(fontSize = 10.sp, fontWeight = FontWeight.Bold, letterSpacing = 1.1.sp, color = Palette.gold), maxLines = 1)
                        Text(rival.title, style = Type.title.copy(fontSize = 22.sp, fontWeight = FontWeight.Normal), maxLines = 1)
                        Text(rival.lore, style = Type.small.copy(fontSize = 12.5.sp), maxLines = 2)
                        Pill(rival.faceLabel, main = true, icon = "▶", modifier = Modifier.padding(top = 8.dp).testTag("face-${rival.name.lowercase()}")) { actions.play(rival) }
                    }
                }
            }
        }
        SectionTitle("Famous games", note = "${games.size} games")
        Column(Modifier.padding(horizontal = 16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            for (game in games) {
                Row(
                    Modifier.fillMaxWidth().card(padding = 12.dp).clickable { actions.replay(game) },
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Box(Modifier.size(64.dp).clip(RoundedCornerShape(5.dp))) {
                        ChessBoard(position = game.frames.last(), flipped = game.flipped, interactive = false, coordinates = false, tagged = false)
                    }
                    Spacer(Modifier.width(12.dp))
                    Column(Modifier.weight(1f)) {
                        Text(game.title, style = Type.heading.copy(fontSize = 17.sp), maxLines = 1)
                        Text(game.players, style = Type.small.copy(fontSize = 12.sp), maxLines = 1)
                        Text(game.story, style = Type.small.copy(fontSize = 12.sp, color = Palette.inkFaint), maxLines = 2)
                    }
                }
            }
        }
    }
}

// MARK: - You

@Composable
fun YouPage() {
    Page("You", "page-you") {
        Row(
            Modifier.padding(horizontal = 16.dp, vertical = 16.dp).fillMaxWidth().card(padding = 12.dp),
            horizontalArrangement = Arrangement.SpaceEvenly,
        ) {
            Stat(Progress.rating?.toString() ?: "New", "Rating")
            Stat("${Progress.games}", "Games")
            Stat("${Progress.wins}", "Wins")
            Stat("${Progress.streak}", "Streak")
        }
        SectionTitle("Appearance")
        Choices(Appearance.entries.map { it.label }, Appearance.entries.indexOf(Progress.appearance), "appearance") {
            Progress.chooseAppearance(Appearance.entries[it])
        }
        SectionTitle("Play as")
        Choices(SideChoice.entries.map { it.label }, SideChoice.entries.indexOf(Progress.side), "side") {
            Progress.chooseSide(SideChoice.entries[it])
        }
        SectionTitle("Board")
        Choices(listOf("Tilted", "Flat"), if (Progress.tilted) 0 else 1, "board") { Progress.chooseTilted(it == 0) }
        Column(Modifier.padding(horizontal = 16.dp).padding(top = 10.dp).fillMaxWidth().card(padding = 4.dp)) {
            Toggle("Confirm moves", "Asks before your move is sent, in games against people. Not in Blitz or Bullet.", Progress.confirmMoves, "toggle-confirm") { Progress.chooseConfirmMoves(it) }
        }
        SectionTitle("Pieces", note = Progress.pieceSet.title)
        PieceSets()
        SectionTitle("Sound")
        Column(Modifier.padding(horizontal = 16.dp).fillMaxWidth().card(padding = 4.dp)) {
            Toggle("Board sounds", "Wooden pieces on every move", Progress.soundsOn, "toggle-sounds") { Progress.chooseSounds(it) }
            Box(Modifier.padding(horizontal = 14.dp).fillMaxWidth().height(0.7.dp).background(Palette.line))
            Toggle("Home music", "\"The Long Winter\" on Today", Progress.musicOn, "toggle-music") { Progress.chooseMusic(it) }
            Box(Modifier.padding(horizontal = 14.dp).fillMaxWidth().height(0.7.dp).background(Palette.line))
            Toggle("Rival themes", "Each rival's music under the game", Progress.themesOn, "toggle-themes") { Progress.chooseThemes(it) }
        }
        SectionTitle("Premium")
        run {
            val premium = com.chessgamekiller.app.premium.Premium
            Row(
                Modifier.padding(horizontal = 16.dp).fillMaxWidth().card(padding = 16.dp, glow = Palette.gold).clickable { premium.offer() }.testTag("you-premium"),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text("♛", style = Type.title.copy(fontSize = 26.sp, color = Palette.gold))
                Spacer(Modifier.width(12.dp))
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                    Text(if (premium.isPremium) "Premium is on" else "Premium", style = Type.heading.copy(fontSize = 17.sp))
                    Text(
                        if (premium.isPremium) "Everything is open. Tap to manage your plan." else "Every rival and lesson, unlimited puzzles, and Leo every day.",
                        style = Type.small.copy(fontSize = 12.sp),
                    )
                }
                Text("›", style = Type.body.copy(color = Palette.gold, fontSize = 18.sp))
            }
        }
        SectionTitle("About")
        Column(Modifier.padding(horizontal = 16.dp).fillMaxWidth().card(), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Text("Beauty of Chess for Android", style = Type.heading.copy(fontSize = 17.sp))
            Text("Version ${BuildConfig.VERSION_NAME} (${BuildConfig.VERSION_CODE}) · test build", style = Type.small)
            Text("Rivals play with Stockfish 17 (GPL v3), on your phone.", style = Type.small.copy(color = Palette.inkFaint))
        }
        // The pages the store asks every app to show: how your data is handled, and where to get help.
        val links = androidx.compose.ui.platform.LocalUriHandler.current
        Column(Modifier.padding(horizontal = 16.dp).padding(top = 10.dp).fillMaxWidth().card(padding = 4.dp)) {
            LinkRow("Privacy Policy", "link-privacy") { runCatching { links.openUri("https://play.chess-game-killer.workers.dev/privacy/") } }
            Box(Modifier.padding(horizontal = 14.dp).fillMaxWidth().height(0.7.dp).background(Palette.line))
            LinkRow("Help and support", "link-support") { runCatching { links.openUri("https://play.chess-game-killer.workers.dev/support/") } }
            Box(Modifier.padding(horizontal = 14.dp).fillMaxWidth().height(0.7.dp).background(Palette.line))
            LinkRow("Licenses: Stockfish source code", "link-licenses") { runCatching { links.openUri("https://github.com/official-stockfish/Stockfish") } }
        }
        Spacer(Modifier.height(24.dp))
    }
}

@Composable
private fun Stat(value: String, label: String) {
    Column(horizontalAlignment = Alignment.CenterHorizontally) {
        Text(value, style = Type.title.copy(fontSize = 24.sp, fontWeight = FontWeight.Normal))
        Text(label.uppercase(), style = Type.small.copy(fontSize = 9.sp, fontWeight = FontWeight.Bold, letterSpacing = 1.2.sp, color = Palette.gold))
    }
}

@Composable
private fun Choices(labels: List<String>, selected: Int, tag: String, onPick: (Int) -> Unit) {
    val shape = RoundedCornerShape(50)
    Row(
        Modifier.padding(horizontal = 16.dp).fillMaxWidth().clip(shape).background(Palette.card)
            .border(com.chessgamekiller.app.ui.Polish.width(com.chessgamekiller.app.ui.Edge.WELL), com.chessgamekiller.app.ui.Polish.edge(com.chessgamekiller.app.ui.Edge.WELL), shape).padding(4.dp),
    ) {
        labels.forEachIndexed { i, label ->
            val on = i == selected
            Box(
                Modifier.weight(1f).height(40.dp).clip(shape)
                    .background(if (on) Brush.verticalGradient(listOf(Palette.goldTop, Palette.goldFoot)) else Brush.verticalGradient(listOf(Color.Transparent, Color.Transparent)))
                    .clickable { onPick(i) }
                    .testTag("$tag-${label.lowercase()}"),
                contentAlignment = Alignment.Center,
            ) {
                Text(label, style = Type.button.copy(fontSize = 14.sp, color = if (on) Palette.onMetal else Palette.inkSoft))
            }
        }
    }
}

@Composable
private fun LinkRow(title: String, tag: String, onClick: () -> Unit) {
    Row(
        Modifier.fillMaxWidth().clickable(onClick = onClick).padding(horizontal = 14.dp, vertical = 14.dp).testTag(tag),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(title, style = Type.body.copy(fontWeight = FontWeight.SemiBold), modifier = Modifier.weight(1f))
        Text("›", style = Type.body.copy(color = Palette.gold, fontSize = 18.sp))
    }
}

@Composable
private fun Toggle(title: String, detail: String, on: Boolean, tag: String, onChange: (Boolean) -> Unit) {
    Row(
        Modifier.fillMaxWidth().clickable { onChange(!on) }.padding(horizontal = 14.dp, vertical = 12.dp).testTag(tag),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Column(Modifier.weight(1f)) {
            Text(title, style = Type.body.copy(fontWeight = FontWeight.SemiBold))
            Text(detail, style = Type.small.copy(fontSize = 12.sp))
        }
        Switch(
            checked = on, onCheckedChange = onChange,
            colors = SwitchDefaults.colors(checkedTrackColor = Palette.gold, checkedThumbColor = Color.White),
        )
    }
}

/**
 * The six piece sets of the tilted board, as the iPhone's Settings > Pieces: each set's knight on
 * the gilded stone, its name and what it is made of; the chosen one lit in gold.
 */
@Composable
private fun PieceSets() {
    val tiles = mapOf(
        com.chessgamekiller.app.ui.PieceSet.STONE to com.chessgamekiller.app.R.drawable.pieceset_stone,
        com.chessgamekiller.app.ui.PieceSet.BLACK_PEARL to com.chessgamekiller.app.R.drawable.pieceset_blackpearl,
        com.chessgamekiller.app.ui.PieceSet.JADE to com.chessgamekiller.app.R.drawable.pieceset_jade,
        com.chessgamekiller.app.ui.PieceSet.CRYSTAL to com.chessgamekiller.app.R.drawable.pieceset_crystal,
        com.chessgamekiller.app.ui.PieceSet.SOVEREIGN to com.chessgamekiller.app.R.drawable.pieceset_sovereign,
        com.chessgamekiller.app.ui.PieceSet.PORCELAIN to com.chessgamekiller.app.R.drawable.pieceset_porcelain,
    )
    Column(Modifier.padding(horizontal = 16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        for (row in tiles.entries.chunked(3)) {
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                for ((set, tile) in row) {
                    val on = Progress.pieceSet == set
                    val shape = RoundedCornerShape(18.dp)
                    Column(
                        Modifier.weight(1f).clip(shape).background(Palette.card)
                            .border(if (on) 1.5.dp else 0.8.dp, if (on) Palette.gold else Palette.gold.copy(alpha = 0.3f), shape)
                            .clickable { Progress.choosePieceSet(set) }
                            .padding(bottom = 10.dp)
                            .testTag("pieces-${set.id.lowercase()}"),
                        horizontalAlignment = Alignment.CenterHorizontally,
                    ) {
                        androidx.compose.foundation.Image(
                            androidx.compose.ui.res.painterResource(tile), null,
                            contentScale = androidx.compose.ui.layout.ContentScale.Crop,
                            modifier = Modifier.fillMaxWidth().aspectRatio(1f),
                        )
                        Text(set.title, style = Type.button.copy(fontSize = 13.sp, color = if (on) Palette.gold else Palette.ink), maxLines = 1,
                            modifier = Modifier.padding(top = 8.dp, start = 6.dp, end = 6.dp))
                    }
                }
            }
        }
        Text(Progress.pieceSet.blurb, style = Type.small, modifier = Modifier.padding(start = 4.dp))
    }
}
