package com.chessgamekiller.app.home

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.ui.input.pointer.pointerInput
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
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import kotlinx.coroutines.launch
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

/**
 * A page over Home, as on the iPhone: the room's soft light at the top, a bar with ••• at the left
 * (when the page has more to offer) and Done at the right, a serif title, then its groups.
 */
@Composable
fun Page(
    title: String, tag: String, onDone: () -> Unit, doneTag: String,
    more: (() -> Unit)? = null, moreTag: String = "",
    content: @Composable ColumnScope.() -> Unit,
) {
    androidx.activity.compose.BackHandler(onBack = onDone)
    // Taps stop at the page: nothing under it (Home's bar, when Settings covers it) can be pressed through it.
    Box(Modifier.fillMaxSize().background(Palette.night).pointerInput(Unit) { detectTapGestures { } }) {
        // The room's light, as on every iPhone screen: a champagne pool from overhead.
        com.chessgamekiller.app.ui.RoomLight(Modifier.fillMaxWidth().height(320.dp))
        Column(
            Modifier.fillMaxSize().verticalScroll(rememberScrollState()).statusBarsPadding().testTag(tag),
        ) {
            Row(Modifier.fillMaxWidth().padding(start = 16.dp, end = 16.dp, top = 10.dp), verticalAlignment = Alignment.CenterVertically) {
                if (more != null) Box(
                    Modifier.size(38.dp).clip(androidx.compose.foundation.shape.CircleShape).background(Palette.ink.copy(alpha = 0.07f))
                        .border(0.75.dp, Palette.ink.copy(alpha = 0.18f), androidx.compose.foundation.shape.CircleShape)
                        .clickable(onClick = more).testTag(moreTag),
                    contentAlignment = Alignment.Center,
                ) { Text("•••", style = Type.button.copy(fontSize = 12.sp, color = Palette.ink)) }
                Spacer(Modifier.weight(1f))
                Pill("Done", modifier = Modifier.testTag(doneTag), onClick = onDone)
            }
            Text(
                title,
                style = Type.title.copy(fontSize = 34.sp),
                modifier = Modifier.padding(start = 20.dp, end = 20.dp, top = 6.dp),
            )
            content()
            Spacer(Modifier.navigationBarsPadding().height(110.dp))
        }
    }
}

// MARK: - Learn

@Composable
fun LearnPage(actions: HomeActions, onDone: () -> Unit) {
    // "The Maze That Remembers" plays once, the first time Learn opens, as on the iPhone; ••• plays it again.
    val context = androidx.compose.ui.platform.LocalContext.current
    androidx.compose.runtime.LaunchedEffect(Unit) { com.chessgamekiller.app.show.Show.once(context, "learn-film") }
    Page(
        "Learn", "page-learn", onDone = onDone, doneTag = "learn-done",
        more = { com.chessgamekiller.app.show.Show.again(context, "learn-film") }, moreTag = "learn-more",
    ) {
        com.chessgamekiller.app.learn.LearnTab(open = actions.learn, askLeo = actions.askLeo)
    }
}

// MARK: - Settings

/**
 * Settings, behind the You panel as on the iPhone: your numbers, the look, the side you play, the
 * board and its pieces, sound, Premium, and the app's own small print.
 */
@Composable
fun SettingsPage(onDone: () -> Unit, onGuide: () -> Unit = {}) {
    Page("Settings", "page-you", onDone = onDone, doneTag = "settings-done") {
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
        Choices(listOf("3D", "Flat"), if (Progress.tilted) 0 else 1, "board") { Progress.chooseTilted(it == 0) }
        Column(Modifier.padding(horizontal = 16.dp).padding(top = 10.dp).fillMaxWidth().card(padding = 4.dp)) {
            Toggle("Confirm moves", "Asks before your move is sent, in games against people. Not in Blitz or Bullet.", Progress.confirmMoves, "toggle-confirm") { Progress.chooseConfirmMoves(it) }
            Box(Modifier.padding(horizontal = 14.dp).fillMaxWidth().height(0.7.dp).background(Palette.line))
            Toggle("Coordinates", "The letters and numbers along the flat board's edge. Off hides them.", Progress.coordinatesOn, "toggle-coordinates") { Progress.chooseCoordinates(it) }
        }
        SectionTitle("Pieces", note = Progress.pieceSet.title)
        PieceSets()
        SectionTitle("Coach")
        Column(Modifier.padding(horizontal = 16.dp).fillMaxWidth().card(padding = 4.dp)) {
            Toggle("Move hints", "Leo's picks are ready each time you open the coach. Off for a fair game: they wait until you ask.", Progress.moveHints, "toggle-hints") { Progress.chooseMoveHints(it) }
            Box(Modifier.padding(horizontal = 14.dp).fillMaxWidth().height(0.7.dp).background(Palette.line))
            Toggle("Runner-up in the coach", "The coach lists a second choice too.", Progress.runnerUp, "toggle-runner-up") { Progress.chooseRunnerUp(it) }
            Box(Modifier.padding(horizontal = 14.dp).fillMaxWidth().height(0.7.dp).background(Palette.line))
            Toggle("Move grades", "Rates each move you play, from Best to Blunder.", Progress.moveGrades, "toggle-grades") { Progress.chooseMoveGrades(it) }
            Box(Modifier.padding(horizontal = 14.dp).fillMaxWidth().height(0.7.dp).background(Palette.line))
            Toggle("Coach's voice", "Leo reads lessons and answers aloud. The words always show.", Progress.coachVoice, "toggle-voice") { Progress.chooseCoachVoice(it) }
        }
        run {
            // Game review: how deep Leo looks in Rewind. The same choice as the switch there.
            val context = androidx.compose.ui.platform.LocalContext.current
            val levels = com.chessgamekiller.app.games.ReviewLevel.entries
            var level by remember { mutableStateOf(com.chessgamekiller.app.games.RewindSettings.level(context)) }
            SectionTitle("Game review")
            Choices(levels.map { it.title }, levels.indexOf(level), "review") {
                level = levels[it]
                com.chessgamekiller.app.games.RewindSettings.keep(context, level)
            }
            Text(level.blurb, style = Type.small.copy(fontSize = 12.sp), modifier = Modifier.padding(horizontal = 20.dp).padding(top = 8.dp).testTag("review-blurb"))
        }
        SectionTitle("Sound and feel")
        Column(Modifier.padding(horizontal = 16.dp).fillMaxWidth().card(padding = 4.dp)) {
            Toggle("Board sounds", "Wooden pieces on every move", Progress.soundsOn, "toggle-sounds") { Progress.chooseSounds(it) }
            Box(Modifier.padding(horizontal = 14.dp).fillMaxWidth().height(0.7.dp).background(Palette.line))
            Toggle("Home music", "\"The Long Winter\" on Today", Progress.musicOn, "toggle-music") { Progress.chooseMusic(it) }
            Box(Modifier.padding(horizontal = 14.dp).fillMaxWidth().height(0.7.dp).background(Palette.line))
            Toggle("Rival themes", "Each rival's music under the game", Progress.themesOn, "toggle-themes") { Progress.chooseThemes(it) }
            Box(Modifier.padding(horizontal = 14.dp).fillMaxWidth().height(0.7.dp).background(Palette.line))
            Toggle("Haptics", "A light tap as each move lands and on the coach", Progress.hapticsOn, "toggle-haptics") { Progress.chooseHaptics(it) }
            Box(Modifier.padding(horizontal = 14.dp).fillMaxWidth().height(0.7.dp).background(Palette.line))
            Toggle("Rival banter", "Rivals talk to you during the game.", Progress.banterOn, "toggle-banter") { Progress.chooseBanter(it) }
            Box(Modifier.padding(horizontal = 14.dp).fillMaxWidth().height(0.7.dp).background(Palette.line))
            // The daily reminder: planned on the phone, at most one a day. Turning it on asks for alerts once.
            val reminders = com.chessgamekiller.app.remind.DailyReminders
            val phone = androidx.compose.ui.platform.LocalContext.current
            val askAlerts = androidx.activity.compose.rememberLauncherForActivityResult(androidx.activity.result.contract.ActivityResultContracts.RequestPermission()) { reminders.refresh(phone) }
            Toggle("Daily reminder", "One a day at the hour you usually play, only on a day you haven't played yet.", reminders.on, "toggle-reminder") { on ->
                reminders.choose(phone, on)
                if (on && !com.chessgamekiller.app.online.Alerts.allowed(phone) && android.os.Build.VERSION.SDK_INT >= 33) {
                    runCatching { askAlerts.launch(android.Manifest.permission.POST_NOTIFICATIONS) }
                }
            }
        }
        SectionTitle("Premium")
        run {
            val premium = com.chessgamekiller.app.premium.Premium
            Row(
                Modifier.padding(horizontal = 16.dp).fillMaxWidth().card(padding = 16.dp, hero = true).clickable { premium.offer() }.testTag("you-premium"),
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
        SectionTitle("Help")
        Column(Modifier.padding(horizontal = 16.dp).fillMaxWidth().card(padding = 4.dp)) {
            LinkRow("How it works", "settings-guide", onClick = onGuide)
        }
        SectionTitle("About")
        Column(Modifier.padding(horizontal = 16.dp).fillMaxWidth().card(), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Text("Beauty of Chess for Android", style = Type.heading.copy(fontSize = 17.sp))
            Text("Version ${BuildConfig.VERSION_NAME} (${BuildConfig.VERSION_CODE})", style = Type.small)
            Text("Rivals play with Stockfish 17 (GPL v3), on your phone.", style = Type.small.copy(color = Palette.inkFaint))
            // The typefaces, each under the SIL Open Font License 1.1 (the licence texts ship in assets/licenses).
            Text(
                "Fonts: Geist (the Geist Project Authors), Cinzel and Cinzel Decorative (Natanael Gama), Cormorant Garamond (the Cormorant Project Authors), " +
                    "Source Serif (Adobe), Creepster (Sideshow) and New Rocker (Impallari Type), each under the SIL Open Font License 1.1.",
                style = Type.small.copy(color = Palette.inkFaint), modifier = Modifier.testTag("about-fonts"),
            )
        }
        // The pages the store asks every app to show: how your data is handled, and where to get help.
        val links = androidx.compose.ui.platform.LocalUriHandler.current
        Column(Modifier.padding(horizontal = 16.dp).padding(top = 10.dp).fillMaxWidth().card(padding = 4.dp)) {
            LinkRow("Privacy Policy", "link-privacy") { runCatching { links.openUri("https://play.chess-game-killer.workers.dev/privacy/") } }
            Box(Modifier.padding(horizontal = 14.dp).fillMaxWidth().height(0.7.dp).background(Palette.line))
            LinkRow("Terms of Use", "link-terms") { runCatching { links.openUri("https://play.chess-game-killer.workers.dev/terms/") } }
            Box(Modifier.padding(horizontal = 14.dp).fillMaxWidth().height(0.7.dp).background(Palette.line))
            LinkRow("Help and support", "link-support") { runCatching { links.openUri("https://play.chess-game-killer.workers.dev/support/") } }
            Box(Modifier.padding(horizontal = 14.dp).fillMaxWidth().height(0.7.dp).background(Palette.line))
            LinkRow("Licenses: Stockfish source code", "link-licenses") { runCatching { links.openUri("https://github.com/official-stockfish/Stockfish") } }
            Box(Modifier.padding(horizontal = 14.dp).fillMaxWidth().height(0.7.dp).background(Palette.line))
            LinkRow("Licenses: the fonts (SIL OFL 1.1)", "link-font-license") { runCatching { links.openUri("https://openfontlicense.org/open-font-license-official-text/") } }
        }
        // Delete my account (the stores ask for it inside the app): what the game server keeps for this phone.
        DeleteAccountRow()
        Spacer(Modifier.height(24.dp))
    }
}

/** Settings > Delete my account: asks first, deletes on the game server, then says how it went. */
@Composable
private fun DeleteAccountRow() {
    val online = com.chessgamekiller.app.online.Online
    val scope = androidx.compose.runtime.rememberCoroutineScope()
    var confirming by remember { mutableStateOf(false) }
    var deleting by remember { mutableStateOf(false) }
    var answer by remember { mutableStateOf<String?>(null) }
    Column(Modifier.padding(horizontal = 16.dp).padding(top = 10.dp).fillMaxWidth().card(padding = 4.dp)) {
        LinkRow(if (deleting) "Deleting…" else "Delete my account", "settings-delete-account") { if (!deleting) confirming = true }
    }
    if (confirming) {
        androidx.compose.material3.AlertDialog(
            onDismissRequest = { confirming = false },
            containerColor = Palette.card,
            title = { Text("Delete your account?", style = Type.heading) },
            text = {
                Text(
                    "Your @username, friends, online rating, challenges and game alerts are deleted from our server for good. " +
                        "Online games you already played keep the name you used until they expire, 30 days after they end. " +
                        "Your progress on this phone and your Premium plan stay.",
                    style = Type.body,
                )
            },
            confirmButton = {
                com.chessgamekiller.app.ui.QuietButton("Delete my account", modifier = Modifier.testTag("settings-delete-confirm")) {
                    confirming = false
                    deleting = true
                    scope.launch {
                        answer = runCatching { online.deleteAccount() }.fold(
                            onSuccess = { "Your account is deleted. If you play online again, you start fresh as a new player." },
                            onFailure = { "Your account couldn't be deleted just now. Check your connection and try again." },
                        )
                        deleting = false
                    }
                }
            },
            dismissButton = { com.chessgamekiller.app.ui.QuietButton("Cancel") { confirming = false } },
        )
    }
    answer?.let { words ->
        androidx.compose.material3.AlertDialog(
            onDismissRequest = { answer = null },
            containerColor = Palette.card,
            title = { Text("Delete my account", style = Type.heading) },
            text = { Text(words, style = Type.body, modifier = Modifier.testTag("settings-delete-answer")) },
            confirmButton = { com.chessgamekiller.app.ui.QuietButton("OK") { answer = null } },
        )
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
                            .border(if (on) 1.5.dp else 0.75.dp, if (on) Palette.gold else Palette.ink.copy(alpha = 0.16f), shape)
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
