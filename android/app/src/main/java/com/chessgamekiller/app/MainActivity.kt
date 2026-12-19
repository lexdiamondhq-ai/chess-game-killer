package com.chessgamekiller.app

import android.app.Application
import android.content.Intent
import android.graphics.Color as AndroidColor
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.SystemBarStyle
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.unit.dp
import com.chessgamekiller.app.analyze.AnalyzeScreen
import com.chessgamekiller.app.analyze.AnalyzeStart
import com.chessgamekiller.app.game.GameScreen
import com.chessgamekiller.app.game.Rival
import com.chessgamekiller.app.home.HomeActions
import com.chessgamekiller.app.home.HomeScreen
import com.chessgamekiller.app.home.ReplayScreen
import com.chessgamekiller.app.ui.BeautyTheme
import com.chessgamekiller.app.ui.GoldButton
import com.chessgamekiller.app.ui.Palette
import com.chessgamekiller.app.ui.QuietButton
import com.chessgamekiller.app.ui.TabKind
import com.chessgamekiller.app.ui.Type
import kotlinx.coroutines.launch

class BeautyApp : Application()

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        Progress.load(this)
        AppCheck.start(this)
        com.chessgamekiller.app.premium.Premium.load(this)
        com.chessgamekiller.app.premium.PlayStore.start(this)
        com.chessgamekiller.app.learn.Training.load(this)
        com.chessgamekiller.app.learn.Dna.load(this)
        com.chessgamekiller.app.army.Army.load(this)
        com.chessgamekiller.app.rooms.Dungeon.load(this)
        com.chessgamekiller.app.online.Online.load(this)
        com.chessgamekiller.app.games.Vault.load(this)
        com.chessgamekiller.app.game.KeptGames.load(this)
        com.chessgamekiller.app.first.TipBook.load(this)
        com.chessgamekiller.app.you.Portraits.load(this)
        com.chessgamekiller.app.remind.DailyReminders.load(this)
        com.chessgamekiller.app.games.DeepReviews.start(this)
        com.chessgamekiller.app.online.Alerts.start(this)
        com.chessgamekiller.app.online.Alerts.register(this)
        // Only a fresh start reads the link that opened the app: a rebuilt screen keeps the same
        // intent, and reading it again opened the same game (or Today's Move) a second time.
        if (savedInstanceState == null) Links.take(intent)
        enableEdgeToEdge()
        setContent {
            val dark = when (Progress.appearance) {
                Appearance.SYSTEM -> isSystemInDarkTheme()
                Appearance.LIGHT -> false
                Appearance.DARK -> true
            }
            if (Palette.dark != dark) Palette.dark = dark
            // The clock and battery in ink that reads on the page.
            LaunchedEffect(dark) {
                val style = if (dark) SystemBarStyle.dark(AndroidColor.TRANSPARENT)
                else SystemBarStyle.light(AndroidColor.TRANSPARENT, AndroidColor.TRANSPARENT)
                enableEdgeToEdge(statusBarStyle = style, navigationBarStyle = style)
            }
            BeautyTheme { App() }
        }
    }

    override fun onResume() {
        super.onResume()
        // Back from Google Play, or from days away: ask whether Premium is on.
        com.chessgamekiller.app.premium.PlayStore.refresh()
        // The daily reminders are planned again from today, each time the app comes up.
        com.chessgamekiller.app.remind.DailyReminders.refresh(this)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        Links.take(intent)
    }
}

/** A challenge link opened from Messages, a browser or an alert: the game's code, waiting for the app to open it. */
object Links {
    var code by mutableStateOf<String?>(null)
    /** The daily reminder was tapped: Today's Move is asked for. */
    var daily by mutableStateOf(false)

    fun take(intent: Intent?) {
        if (intent?.getStringExtra("link") == "daily") { daily = true; return }
        // An alert's tap: Firebase hands the alert's data as extras.
        (intent?.getStringExtra("game") ?: intent?.getStringExtra("code"))?.let { found ->
            if (found.length == 6) { code = found.uppercase(); return }
        }
        val uri = intent?.data ?: return
        val parts = uri.pathSegments.orEmpty()
        val found = when {
            uri.scheme == "chessgamekiller" -> (listOfNotNull(uri.host) + parts).let { p -> p.getOrNull(p.indexOfFirst { it == "c" || it == "challenge" } + 1) }
            parts.firstOrNull() == "c" -> parts.getOrNull(1)
            else -> null
        }
        code = found?.uppercase()?.takeIf { it.length == 6 }
    }
}

/** Which screen is up. Kept as plain strings so it survives the app being put away. */
@Composable
fun App() {
    // The very first open starts on the welcome's four pages; every other one on Home.
    var screen by rememberSaveable { mutableStateOf(if (com.chessgamekiller.app.first.Welcome.shouldShow()) "first-run" else "home") }
    /** The rival the welcome's Play asked for, waiting for the intro film to end. */
    var afterIntro by rememberSaveable { mutableStateOf<String?>(null) }
    var tab by rememberSaveable { mutableStateOf(TabKind.TODAY) }
    var rivalName by rememberSaveable { mutableStateOf(Rival.APPRENTICE.name) }
    var playWhite by rememberSaveable { mutableStateOf(true) }
    var analyzeFen by rememberSaveable { mutableStateOf<String?>(null) }
    var analyzeStart by rememberSaveable { mutableStateOf(AnalyzeStart.POSITION) }
    var analyzeFrom by rememberSaveable { mutableStateOf("home") }
    var replayId by rememberSaveable { mutableStateOf("") }
    var replayFrom by rememberSaveable { mutableStateOf("home") }
    var optionsFor by rememberSaveable { mutableStateOf<String?>(null) }
    var choosingAnalyze by rememberSaveable { mutableStateOf(false) }
    var learnRoute by rememberSaveable { mutableStateOf("today") }
    var peopleRoute by rememberSaveable { mutableStateOf("hub") }
    var friendCode by rememberSaveable { mutableStateOf("") }
    /** Where a rival's page was opened from, so its cross goes back there. */
    var rivalFrom by rememberSaveable { mutableStateOf("home") }
    /** The kept game Rewind is showing, and where it was opened from. */
    var rewindId by rememberSaveable { mutableStateOf("") }
    var rewindFrom by rememberSaveable { mutableStateOf("games") }
    var rewindReview by rememberSaveable { mutableStateOf(false) }
    /** Where Your games was opened from. */
    var gamesFrom by rememberSaveable { mutableStateOf("home") }
    /** The kept game on the analysis board, when one was opened from Analyze › Your games. */
    var analyzeGame by rememberSaveable { mutableStateOf<String?>(null) }
    var linkProblem by remember { mutableStateOf<String?>(null) }
    /** The rival game under way that Resume asked for (KeptGames), or null for a new game. */
    var resumeId by rememberSaveable { mutableStateOf<String?>(null) }
    /** A game link or alert tapped during a game on the clock: it opens once that game's screen is left. */
    var heldLink by rememberSaveable { mutableStateOf<String?>(null) }
    var heldNote by remember { mutableStateOf(false) }

    fun openGame(code: String) { friendCode = code; screen = "friend" }
    val appScope = androidx.compose.runtime.rememberCoroutineScope()

    // A challenge link: take the seat (or get yours back) and open the game.
    val online = com.chessgamekiller.app.online.Online
    /** A game against a person with its clock running is on the screen: nothing pulls you out of it. */
    val onTheClock = screen == "friend" && online.games.any { it.code == friendCode && it.timed }
    val linked = Links.code
    LaunchedEffect(linked) {
        val code = linked ?: return@LaunchedEffect
        Links.code = null
        // The game already on the screen: nothing to do.
        if (screen == "friend" && code == friendCode) return@LaunchedEffect
        // As on the iPhone: "Finish this game first. The other challenge opens after it."
        // (A rival game needs no such care: it is saved move by move and waits on Home as Resume.)
        if (onTheClock) { heldLink = code; heldNote = true; return@LaunchedEffect }
        // A rematch made while this phone was elsewhere, or the daily seek's game: the seat is
        // already ours under another token, so look for it before sitting down as a stranger.
        // On the app's own scope: clearing Links.code above restarts this effect, which would
        // cut the request off half way (the seat taken on the server, an error on the phone).
        appScope.launch {
            runCatching { online.findSeat(code) }
            val result = runCatching {
                com.chessgamekiller.app.online.PlayServer.join(code, online.shownName, online.player, online.ticket(code)?.token)
            }
            result.onSuccess { t -> online.remember(t); openGame(t.code) }
                .onFailure { e -> linkProblem = e.message }
        }
    }
    // The held link opens once that game's screen is left (its end is yours to look at first).
    LaunchedEffect(heldLink, screen) {
        val code = heldLink ?: return@LaunchedEffect
        if (screen == "friend") return@LaunchedEffect
        heldLink = null; heldNote = false
        Links.code = code
    }

    // The Kintsugi Resonance opening as the app starts (not under the tap tests, and not when coming back).
    var opened by rememberSaveable { mutableStateOf(com.chessgamekiller.app.show.UnderTest.on) }
    val context = androidx.compose.ui.platform.LocalContext.current

    fun play(rival: Rival) {
        // Free players climb the rivals in order; Premium opens all six.
        if (!com.chessgamekiller.app.premium.Premium.rivalOpen(rival)) {
            com.chessgamekiller.app.premium.Premium.offer(com.chessgamekiller.app.premium.PremiumFeature.RIVALS)
            return
        }
        rivalName = rival.name
        // A game under way against this rival is picked up where it stopped, with no film first.
        com.chessgamekiller.app.game.KeptGames.of(rival)?.let { kept ->
            playWhite = kept.playWhite
            resumeId = kept.id
            screen = "game"
            return
        }
        resumeId = null
        playWhite = when (Progress.side) {
            SideChoice.WHITE -> true
            SideChoice.BLACK -> false
            SideChoice.RANDOM -> Math.random() < 0.5
        }
        // The rival's welcome film first, every time, as on the iPhone; Face starts the game.
        screen = "welcome"
    }

    fun analyze(start: AnalyzeStart, fen: String? = null, from: String = "home", game: String? = null) {
        analyzeFen = fen; analyzeStart = start; analyzeFrom = from; analyzeGame = game; screen = "analyze"
    }

    // A tap on the daily reminder opens Today's Move.
    val reminded = Links.daily
    LaunchedEffect(reminded) {
        if (!reminded) return@LaunchedEffect
        Links.daily = false
        // Only from Home: a game or a lesson under way is never swept aside by a reminder.
        if (screen == "home") { learnRoute = "daily"; screen = "learn" }
    }

    // The welcome's first game starts once the intro film over it has ended.
    val filmUp = com.chessgamekiller.app.show.Show.film != null
    LaunchedEffect(filmUp, afterIntro) {
        val name = afterIntro ?: return@LaunchedEffect
        if (filmUp) return@LaunchedEffect
        afterIntro = null
        play(Rival.valueOf(name))
    }

    // One place for the game in the tree, so its state lives on while Analyze sits over it.
    Box {
        if (screen == "game" || (screen == "analyze" && analyzeFrom == "game") || (screen == "rewind" && rewindFrom == "game")) {
            GameScreen(
                rival = Rival.valueOf(rivalName),
                playWhite = playWhite,
                onExit = { screen = "home" },
                onAnalyze = { fen -> analyze(AnalyzeStart.POSITION, fen, "game") },
                onPractice = { learnRoute = "fix:ALL"; screen = "learn" },
                onRewind = { rewindId = it; rewindFrom = "game"; rewindReview = false; screen = "rewind" },
                resumeId = resumeId,
            )
        }
        if (screen == "replay" || (screen == "analyze" && analyzeFrom == "replay")) {
            ReplayScreen(
                gameId = replayId,
                onExit = { screen = replayFrom },
                onAnalyze = { fen -> analyze(AnalyzeStart.POSITION, fen, "replay") },
            )
        }
        if (screen == "learn" || (screen == "analyze" && analyzeFrom == "learn")) {
            com.chessgamekiller.app.learn.LearnHost(
                start = learnRoute,
                onExit = { screen = "home" },
                onPlay = ::play,
                onAskLeo = { analyze(AnalyzeStart.POSITION, from = "learn") },
            )
        }
        if (screen == "people") {
            com.chessgamekiller.app.online.PeopleHost(
                start = peopleRoute,
                onExit = { screen = "home" },
                onOpenGame = ::openGame,
            )
        }
        if (screen == "friend" || (screen == "analyze" && analyzeFrom == "friend")) {
            com.chessgamekiller.app.online.FriendGameScreen(
                code = friendCode,
                onExit = { peopleRoute = "hub"; screen = "people" },
                onOpen = ::openGame,
                onAnalyze = { fen -> analyze(AnalyzeStart.POSITION, fen, "friend") },
                onReview = { rewindId = it; rewindFrom = "friend"; rewindReview = false; screen = "rewind" },
            )
        }
        if (screen == "hall") {
            // A poster's button opens the rival's own page, as on the iPhone; Play is there.
            com.chessgamekiller.app.home.RivalsHall(onBack = { screen = "home" }, onFace = { rivalName = it.name; rivalFrom = "hall"; screen = "rival" })
        }
        if (screen == "rival") {
            com.chessgamekiller.app.home.RivalPage(rival = Rival.valueOf(rivalName), onBack = { screen = rivalFrom }, onPlay = ::play)
        }
        if (screen == "famous") {
            com.chessgamekiller.app.home.FamousGames(onBack = { screen = "home" }, onOpen = { replayId = it.id; replayFrom = "famous"; screen = "replay" })
        }
        if (screen == "trophy") com.chessgamekiller.app.rooms.TrophyHall(onBack = { screen = "home" })
        if (screen == "dungeon") com.chessgamekiller.app.rooms.DungeonRoom(onBack = { screen = "home" })
        if (screen == "army") com.chessgamekiller.app.army.ArmyPage(onDone = { screen = "home" })
        if (screen == "analyze-games") {
            com.chessgamekiller.app.games.AnalyzeGamesScreen(
                onBack = { screen = "home" },
                onOpen = { analyze(AnalyzeStart.POSITION, from = "analyze-games", game = it.id) },
            )
        }
        if (screen == "games") {
            com.chessgamekiller.app.games.GamesScreen(
                onBack = { screen = gamesFrom },
                onOpen = { rewindId = it; rewindFrom = "games"; rewindReview = false; screen = "rewind" },
            )
        }
        if (screen == "rewind") {
            com.chessgamekiller.app.games.RewindScreen(
                gameId = rewindId,
                onBack = { screen = rewindFrom },
                opensReview = rewindReview,
                onPlayAgain = { kept -> kept.theRival?.let { play(it) } },
            )
        }
        if (screen == "welcome") {
            com.chessgamekiller.app.show.RivalWelcome(
                rival = Rival.valueOf(rivalName),
                begin = { screen = "game" },
                back = { screen = "home" },
            )
        }
        if (screen == "analyze") {
            AnalyzeScreen(
                start = analyzeStart,
                startFen = analyzeFen,
                onExit = { screen = analyzeFrom },
                gameId = analyzeGame,
            )
        }
        if (screen == "home") {
            HomeScreen(
                tab = tab,
                onTab = { tab = it },
                actions = HomeActions(
                    play = ::play,
                    options = { optionsFor = it.name },
                    analyze = { choosingAnalyze = true },
                    scanPhoto = { analyze(AnalyzeStart.PICK_PHOTO) },
                    takePhoto = { analyze(AnalyzeStart.TAKE_PHOTO) },
                    askLeo = { analyze(AnalyzeStart.POSITION) },
                    replay = { replayId = it.id; replayFrom = "home"; screen = "replay" },
                    learn = { learnRoute = it; screen = "learn" },
                    people = { peopleRoute = it; screen = "people" },
                    openGame = ::openGame,
                    // The big jumps go through the kintsugi knight; the castle's rooms through its doors.
                    hall = { com.chessgamekiller.app.show.Curtain.knight(hero = true) { screen = "hall" } },
                    famous = { com.chessgamekiller.app.show.Curtain.castleDoors { screen = "famous" } },
                    rival = { rivalName = it.name; rivalFrom = "home"; screen = "rival" },
                    trophy = { com.chessgamekiller.app.show.Curtain.castleDoors { screen = "trophy" } },
                    dungeon = { com.chessgamekiller.app.show.Curtain.castleDoors { screen = "dungeon" } },
                    army = { com.chessgamekiller.app.show.Curtain.knight { screen = "army" } },
                    games = { com.chessgamekiller.app.show.Curtain.knight { gamesFrom = "home"; screen = "games" } },
                ),
            )
        }
        // The first run: four short pages, then the intro film once, then the first game or Home.
        if (screen == "first-run") {
            com.chessgamekiller.app.first.WelcomeFlow { start, rival ->
                screen = "home"
                com.chessgamekiller.app.show.Show.once(context, "intro-film")
                if (start) afterIntro = rival.name
            }
        }
        // The Premium page, over whatever asked for it.
        com.chessgamekiller.app.premium.PremiumOffer()
        // Learn's, Chess DNA's and the rooms' films, the first time; then the opening over everything.
        com.chessgamekiller.app.show.ShowFilm()
        // The knight and the castle doors between screens, over all of them.
        com.chessgamekiller.app.show.CurtainHost()
        if (!opened) {
            com.chessgamekiller.app.show.Opening {
                opened = true
                // "Road to the Throne" plays once, after the first opening; on the very first
                // open it waits for the welcome's pages.
                if (screen != "first-run") com.chessgamekiller.app.show.Show.once(context, "intro-film")
            }
        }
        // The tap tests look at the opening held still.
        com.chessgamekiller.app.show.OpeningStill.at?.let { com.chessgamekiller.app.show.Opening(frozenAt = it) {} }
    }

    if (heldNote) {
        AlertDialog(
            onDismissRequest = { heldNote = false },
            containerColor = Palette.card,
            title = { Text("Finish this game first", style = Type.heading) },
            text = { Text("The other game opens after it.", style = Type.body) },
            confirmButton = { QuietButton("OK") { heldNote = false } },
        )
    }

    linkProblem?.let { why ->
        AlertDialog(
            onDismissRequest = { linkProblem = null },
            containerColor = Palette.card,
            title = { Text("Couldn't open that game", style = Type.heading) },
            text = { Text(why, style = Type.body) },
            confirmButton = { QuietButton("OK") { linkProblem = null } },
        )
    }

    // A rival's Options: which side you take.
    optionsFor?.let { name ->
        val rival = Rival.valueOf(name)
        AlertDialog(
            onDismissRequest = { optionsFor = null },
            containerColor = Palette.card,
            title = { Text(rival.title, style = Type.heading) },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    Text("Play as", style = Type.small)
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        for (choice in SideChoice.entries) {
                            val on = Progress.side == choice
                            if (on) GoldButton(choice.label, modifier = Modifier.weight(1f).testTag("option-${choice.name.lowercase()}")) { Progress.chooseSide(choice) }
                            else QuietButton(choice.label, modifier = Modifier.weight(1f).testTag("option-${choice.name.lowercase()}")) { Progress.chooseSide(choice) }
                        }
                    }
                    Text("No clock. ${rival.blurb}", style = Type.small)
                }
            },
            confirmButton = { GoldButton(rival.faceLabel, modifier = Modifier.testTag("option-play")) { optionsFor = null; play(rival) } },
            dismissButton = { QuietButton("Close") { optionsFor = null } },
        )
    }

    // Analyze from the bar: a photo, the camera, or a board to set up.
    if (choosingAnalyze) {
        AlertDialog(
            onDismissRequest = { choosingAnalyze = false },
            containerColor = Palette.card,
            title = { Text("Analyze", style = Type.heading) },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    Text("Snap any board: a real one or a screenshot. Stockfish shows the best moves, and Leo talks it over.", style = Type.small)
                    GoldButton("Scan a photo", modifier = Modifier.fillMaxWidth().testTag("analyze-photo")) { choosingAnalyze = false; analyze(AnalyzeStart.PICK_PHOTO) }
                    QuietButton("Take a photo", modifier = Modifier.fillMaxWidth().testTag("analyze-camera")) { choosingAnalyze = false; analyze(AnalyzeStart.TAKE_PHOTO) }
                    QuietButton("Set up a board", modifier = Modifier.fillMaxWidth().testTag("home-board")) { choosingAnalyze = false; analyze(AnalyzeStart.POSITION) }
                    // Saved games first, then the rest, to step through move by move.
                    QuietButton("★ Your games", modifier = Modifier.fillMaxWidth().testTag("analyze-games")) { choosingAnalyze = false; screen = "analyze-games" }
                }
            },
            confirmButton = {},
        )
    }
}
