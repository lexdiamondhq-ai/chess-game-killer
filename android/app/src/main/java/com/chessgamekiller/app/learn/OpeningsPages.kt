package com.chessgamekiller.app.learn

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
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.chessgamekiller.app.Sounds
import com.chessgamekiller.app.premium.Premium
import com.chessgamekiller.app.premium.PremiumFeature
import com.chessgamekiller.app.ui.BoardArrow
import com.chessgamekiller.app.ui.GameBoard
import com.chessgamekiller.app.ui.GoldButton
import com.chessgamekiller.app.ui.Palette
import com.chessgamekiller.app.ui.QuietButton
import com.chessgamekiller.app.ui.Type
import com.chessgamekiller.app.ui.card
import com.chessgamekiller.chess.Move
import com.chessgamekiller.chess.Position
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlin.math.roundToInt

/**
 * One opening line played on a board (the iPhone's OpeningDrillRunner): the other side's moves
 * play themselves, and yours are checked against the line. Learn shows each of your moves with
 * an arrow first; Test me leaves you to play it from memory.
 */
class OpeningDrill(val moves: List<String>, val white: Boolean, val name: String, val showsMoves: Boolean) {
    var position by mutableStateOf(Position.start()); private set
    var lastMove by mutableStateOf<Move?>(null); private set
    var index by mutableIntStateOf(0); private set
    var mistakes by mutableIntStateOf(0); private set
    var arrow by mutableStateOf<BoardArrow?>(null); private set
    var message by mutableStateOf("Your move."); private set
    var tone by mutableStateOf(RoomTone.COACH); private set
    var done by mutableStateOf(false); private set
    var yourTurn by mutableStateOf(false); private set
    private var pending: Job? = null

    /** The line's next move, or null once it's played out. */
    val nextMove: String? get() = moves.getOrNull(index)

    private fun lineMove(at: Position): Move? =
        moves.getOrNull(index)?.let { Move.fromUci(it) }?.let { at.normalize(it) }?.takeIf { at.isLegal(it) }

    fun start(scope: CoroutineScope, onSound: (String) -> Unit) = advance(scope, onSound)

    fun cancel() { pending?.cancel() }

    fun played(move: Move, scope: CoroutineScope, onSound: (String) -> Unit) {
        if (done || !yourTurn) return
        val before = position
        val mine = before.normalize(move)
        if (!before.isLegal(mine)) return
        val right = lineMove(before)
        val san = before.san(mine)
        onSound(san)
        yourTurn = false
        if (right != null && mine.uci == right.uci) {
            position = before.play(mine); lastMove = mine
            index += 1
            arrow = null
            tone = RoomTone.SUCCESS
            message = "$san. Right."
            advance(scope, onSound)
        } else {
            mistakes += 1
            tone = RoomTone.WRONG
            message = "Not in this line. It's ${right?.let { before.san(it) } ?: moves.getOrElse(index) { "" }}."
            // The wrong move stands for a moment, then goes back and the right one is shown.
            position = before.play(mine); lastMove = mine
            pending?.cancel()
            pending = scope.launch {
                delay(700)
                position = before; lastMove = null
                showArrow()
                yourTurn = true
            }
        }
    }

    private fun showArrow() {
        val move = lineMove(position) ?: return
        arrow = BoardArrow(move.from, move.to, BoardArrow.Tone.GOOD)
    }

    private fun advance(scope: CoroutineScope, onSound: (String) -> Unit) {
        pending?.cancel()
        pending = scope.launch {
            while (index < moves.size && position.whiteToMove != white) {
                delay(450)
                val move = lineMove(position) ?: break
                onSound(position.san(move))
                position = position.play(move); lastMove = move
                index += 1
            }
            if (index >= moves.size || lineMove(position) == null) {
                done = true
                arrow = null
                tone = if (mistakes == 0) RoomTone.SUCCESS else RoomTone.HINT
                message = if (mistakes == 0) "Perfect. $name is in your fingers."
                else "Done, with $mistakes slip${if (mistakes == 1) "" else "s"}. It'll come back sooner."
            } else {
                if (showsMoves) showArrow()
                if (tone != RoomTone.SUCCESS || index == 0) {
                    tone = RoomTone.COACH
                    message = if (showsMoves) "Play the arrow." else "Your move."
                }
                yourTurn = true
            }
        }
    }
}

/** A drill's board with the coach's line under it. */
@Composable
private fun DrillBoard(drill: OpeningDrill, onMove: (Move) -> Unit) {
    GameBoard(
        position = drill.position,
        flipped = !drill.white,
        lastMove = drill.lastMove,
        arrows = listOfNotNull(drill.arrow),
        interactive = drill.yourTurn && !drill.done,
        onMove = onMove,
    )
    RoomMessage(drill.message, drill.tone, Modifier.padding(horizontal = 16.dp), tag = "opening-message")
}

/**
 * Behind the Openings door (the iPhone's OpeningsView): your repertoire with what's due, the
 * openings most players start with, and every named line a tap or a search away.
 */
@Composable
fun OpeningsPage(onBack: () -> Unit, open: (String) -> Unit) {
    val context = LocalContext.current
    remember { Openings.load(context); Repertoire.load(context); true }
    var query by rememberSaveable { mutableStateOf("") }
    val allOpen = Premium.opens(PremiumFeature.ALL_OPENINGS)
    RoomPage(
        "Learn", "Openings", "openings-page", onBack,
        intro = if (query.isEmpty()) "Pick a few lines you like and learn them. Leo brings each one back just before you'd forget it." else null,
    ) {
        SearchField(query, "Sicilian, Italian, B90…", "openings-search") { query = it }
        if (query.isBlank()) {
            RepertoireCard(onReview = { open("repertoire-review") }, onList = { open("repertoire") })
            RoomSection("Where most players start")
            for (family in Openings.popular) {
                RoomRow("♞", family.name, family.caption, "opening-family-${slug(family.name)}") { open("opening-family:${family.name}") }
            }
            RoomRow(
                "☰", "Every opening", "All ${"%,d".format(Openings.lines.size)} named lines, A to Z, with their ECO codes.",
                "openings-all", value = if (allOpen) null else "Premium",
            ) { if (allOpen) open("openings-all") else Premium.offer(PremiumFeature.ALL_OPENINGS) }
        } else if (!allOpen) {
            LimitCard(PremiumFeature.ALL_OPENINGS.limitLine, "openings-search-limit", Modifier.padding(horizontal = 16.dp, vertical = 8.dp)) { Premium.offer(PremiumFeature.ALL_OPENINGS) }
        } else {
            val found = remember(query) { Openings.search(query).take(40) }
            if (found.isEmpty()) Text(
                "No opening matches “${query.trim()}”.", style = Type.small.copy(fontSize = 14.sp),
                modifier = Modifier.padding(horizontal = 20.dp, vertical = 16.dp).testTag("openings-none"),
            )
            for (family in found) {
                RoomRow("♞", family.name, family.caption, "opening-family-${slug(family.name)}") { open("opening-family:${family.name}") }
            }
        }
    }
}

/** "queens-gambit" for "Queen's Gambit": a name as a test tag. */
fun slug(name: String): String = name.lowercase().filter { it.isLetterOrDigit() || it == ' ' }.trim().replace(' ', '-')

@Composable
fun SearchField(value: String, hint: String, tag: String, onChange: (String) -> Unit) {
    val shape = RoundedCornerShape(50)
    Row(
        Modifier.padding(horizontal = 16.dp, vertical = 8.dp).fillMaxWidth().clip(shape)
            .background(Palette.ink.copy(alpha = 0.07f)).border(0.75.dp, Palette.ink.copy(alpha = 0.14f), shape)
            .padding(horizontal = 16.dp, vertical = 11.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text("⌕", fontSize = 16.sp, color = Palette.inkFaint)
        Spacer(Modifier.width(8.dp))
        Box(Modifier.weight(1f)) {
            if (value.isEmpty()) Text(hint, style = Type.body.copy(fontSize = 15.sp, color = Palette.inkFaint), maxLines = 1)
            BasicTextField(
                value = value, onValueChange = onChange, singleLine = true,
                textStyle = Type.body.copy(fontSize = 15.sp, color = Palette.ink),
                cursorBrush = SolidColor(Palette.gold),
                modifier = Modifier.fillMaxWidth().testTag(tag),
            )
        }
        if (value.isNotEmpty()) Text(
            "✕", fontSize = 13.sp, color = Palette.inkSoft,
            modifier = Modifier.clip(CircleShape).clickable { onChange("") }.padding(4.dp).testTag("$tag-clear"),
        )
    }
}

/** What's due in your repertoire, with Review and the way to the whole list. */
@Composable
private fun RepertoireCard(onReview: () -> Unit, onList: () -> Unit) {
    val entries = Repertoire.entries
    val due = Repertoire.due()
    val nextDue = entries.minOfOrNull { it.due }?.let { Repertoire.whenDue(it) } ?: ""
    Column(
        Modifier.padding(horizontal = 16.dp, vertical = 8.dp).fillMaxWidth().card(padding = 16.dp, radius = 22.dp, glow = if (due.isNotEmpty()) Palette.gold else null).testTag("repertoire-card"),
        verticalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        Text("YOUR REPERTOIRE", style = Type.small.copy(fontSize = 10.5.sp, fontWeight = FontWeight.Bold, letterSpacing = 1.6.sp, color = Palette.gold))
        Text(
            when {
                entries.isEmpty() -> "Start your repertoire"
                due.isEmpty() -> "Nothing due today"
                due.size == 1 -> "1 line to review"
                else -> "${due.size} lines to review"
            },
            style = Type.heading.copy(fontSize = 19.sp), modifier = Modifier.testTag("repertoire-title"),
        )
        Text(
            when {
                entries.isEmpty() -> "Open an opening below, pick a line and tap Add. Reviews come back tomorrow, then in 3, 7, 16 and 35 days."
                due.isEmpty() -> "Every line is fresh. The next one comes back $nextDue."
                else -> "Play each line from memory. A clean run sends it further out; a slip brings it back tomorrow."
            },
            style = Type.small.copy(fontSize = 13.sp, lineHeight = 18.sp),
        )
        if (entries.isNotEmpty()) Row(Modifier.padding(top = 6.dp), horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) {
            if (due.isNotEmpty()) GoldButton("Review", modifier = Modifier.testTag("repertoire-review"), onClick = onReview)
            QuietButton("My repertoire (${entries.size})", modifier = Modifier.testTag("repertoire-open"), onClick = onList)
        }
    }
}

/** One opening's lines, shortest first: the variation, its ECO code and how it starts. */
@Composable
fun OpeningFamilyPage(name: String, onBack: () -> Unit, open: (String) -> Unit) {
    val context = LocalContext.current
    remember { Openings.load(context); true }
    val family = Openings.family(name)
    Column(Modifier.fillMaxSize().navigationBarsPadding().testTag("opening-family-page")) {
        LearnTopBar("Openings", name, onBack)
        LazyColumn(Modifier.fillMaxSize()) {
            items(family?.lines ?: emptyList(), key = { it.id }) { line ->
                LineRow(line.variation, line.eco + " · " + Notation.numbered(Notation.sanLine(line.moves, limit = 8)), "opening-line") { open("opening-line:${line.id}") }
            }
        }
    }
}

@Composable
private fun LineRow(title: String, detail: String, tag: String, value: String? = null, onClick: () -> Unit) {
    Row(
        Modifier.padding(horizontal = 16.dp, vertical = 4.dp).fillMaxWidth().clip(RoundedCornerShape(16.dp))
            .background(Palette.ink.copy(alpha = 0.05f)).clickable(onClick = onClick).padding(horizontal = 14.dp, vertical = 11.dp).testTag(tag),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
            Text(title, style = Type.body.copy(fontSize = 15.sp, fontWeight = FontWeight.SemiBold, color = Palette.ink), maxLines = 2, overflow = TextOverflow.Ellipsis)
            Text(detail, style = Type.small.copy(fontSize = 12.sp, fontFamily = FontFamily.Monospace), maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
        if (value != null) Text(value, style = Type.small.copy(fontSize = 12.sp, color = Palette.gold), modifier = Modifier.padding(start = 8.dp))
        Text("›", style = Type.heading.copy(color = Palette.inkFaint), modifier = Modifier.padding(start = 8.dp))
    }
}

/** Every opening, A to Z (Premium): each family with how many lines it holds. */
@Composable
fun OpeningsAllPage(onBack: () -> Unit, open: (String) -> Unit) {
    val context = LocalContext.current
    remember { Openings.load(context); true }
    var query by rememberSaveable { mutableStateOf("") }
    val shown = remember(query) { if (query.isBlank()) Openings.families else Openings.search(query) }
    Column(Modifier.fillMaxSize().navigationBarsPadding().testTag("openings-all-page")) {
        LearnTopBar("Openings", "Every opening", onBack)
        SearchField(query, "Sicilian, Italian, B90…", "openings-all-search") { query = it }
        LazyColumn(Modifier.fillMaxSize()) {
            items(shown, key = { it.name }) { family ->
                LineRow(family.name, family.caption, "opening-family-row") { open("opening-family:${family.name}") }
            }
        }
    }
}

/** One line (the iPhone's OpeningLineView): watch it, practice it, add it to the repertoire. */
@Composable
fun OpeningLineScreen(lineId: String, onBack: () -> Unit, openGame: (String) -> Unit) {
    val context = LocalContext.current
    remember { Openings.load(context); Repertoire.load(context); true }
    val line = Openings.line(lineId)
    if (line == null) { LaunchedEffect(lineId) { onBack() }; return }
    val scope = rememberCoroutineScope()
    val sounds = remember { Sounds(context) }
    var white by rememberSaveable(lineId) { mutableStateOf(line.whiteNatural) }
    var learn by rememberSaveable(lineId) { mutableStateOf(true) }
    var run by remember { mutableIntStateOf(0) }
    val drill = remember(lineId, white, learn, run) { OpeningDrill(line.moves, white, line.name, showsMoves = learn) }
    DisposableEffect(drill) {
        drill.start(scope) { sounds.playMove(it) }
        onDispose { drill.cancel() }
    }
    // A line played from memory earns a little, once per run.
    LaunchedEffect(drill.done) { if (drill.done && !drill.showsMoves) Training.recordPractice(if (drill.mistakes == 0) 8 else 4) }
    val games = remember(lineId) { Masters.following(context, line.moves, 6) }
    val added = Repertoire.contains(line, white)

    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).navigationBarsPadding().testTag("opening-line-page"), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        LearnTopBar(line.family, line.variation, onBack)
        Segments(
            listOf(true to "Play as White", false to "Play as Black"), white, "opening-side",
            Modifier.padding(horizontal = 16.dp), key = { if (it) "white" else "black" },
        ) { white = it }
        DrillBoard(drill) { drill.played(it, scope) { san -> sounds.playMove(san) } }
        Row(Modifier.fillMaxWidth().padding(horizontal = 16.dp), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            QuietButton("Learn", modifier = Modifier.weight(1f).testTag("opening-learn")) { learn = true; run += 1 }
            QuietButton("Test me", modifier = Modifier.weight(1f).testTag("opening-test")) {
                // Testing a line is the day's free opening drill; the same line again is free.
                if (Premium.use(PremiumFeature.OPENING_DRILL, line.id)) { learn = false; run += 1 } else Premium.offer(PremiumFeature.OPENING_DRILL)
            }
            GoldButton(if (added) "Added" else "Add", modifier = Modifier.weight(1f).testTag("opening-add"), enabled = !added) { Repertoire.add(line, white) }
        }
        // While testing, the most played move would give the answer away.
        if (drill.showsMoves || drill.done) {
            OpeningStatsPanel(drill.position, drill.nextMove, Modifier.padding(horizontal = 16.dp))
        }
        if (games.isNotEmpty()) {
            RoomSection("Masters who played this line")
            for (game in games) {
                MasterGameRow(game) { if (Premium.opens(PremiumFeature.MASTER_GAMES)) openGame(game.id) else Premium.offer(PremiumFeature.MASTER_GAMES) }
            }
        }
        Spacer(Modifier.height(24.dp))
    }
}

/**
 * "How people play here" (the iPhone's OpeningStatsPanel): the moves masters, or players at
 * your level, choose in this position, how often, and how each one turns out.
 */
@Composable
fun OpeningStatsPanel(position: Position, lineMove: String?, modifier: Modifier = Modifier) {
    val context = LocalContext.current
    var ready by remember { mutableStateOf(OpeningStats.loaded) }
    LaunchedEffect(Unit) { if (!ready) { withContext(Dispatchers.IO) { OpeningStats.load(context) }; ready = true } }
    var masters by rememberSaveable { mutableStateOf(true) }
    // "Your level" is Premium's; free players see the masters.
    val levelOpen = Premium.opens(PremiumFeature.MASTER_GAMES)
    val band = OpeningStats.bandFor(Training.puzzleRating)
    val book = if (masters || !levelOpen) "m" else band.toString()
    val marked = lineMove?.takeIf { Notation.san(it, position) != null }
    Column(modifier.fillMaxWidth().card(padding = 14.dp, radius = 20.dp).testTag("opening-stats"), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Text("HOW PEOPLE PLAY HERE", style = Type.small.copy(fontSize = 10.5.sp, fontWeight = FontWeight.Bold, letterSpacing = 1.6.sp, color = Palette.gold))
        Segments(listOf(true to "Masters", false to "Your level"), masters || !levelOpen, "stats-book", key = { if (it) "masters" else "level" }) {
            if (!it && !levelOpen) Premium.offer(PremiumFeature.MASTER_GAMES) else masters = it
        }
        val entry = if (ready) OpeningStats.entry(position.fen, book) else null
        if (entry == null) {
            Text(
                if (!ready) "Reading the games…"
                else "Too few ${if (book == "m") "master games" else "games at this level"} reached this position to count.",
                style = Type.small.copy(fontSize = 13.sp, lineHeight = 18.sp), modifier = Modifier.testTag("opening-stats-none"),
            )
        } else {
            for (move in entry.moves.take(4)) StatsRow(move, entry.total, position, isLine = move.uci == marked)
            val games = "%,d".format(entry.total)
            val whose = if (book == "m") "$games games between players rated 2400+" else "$games Lichess games, players ${OpeningStats.bandRange(band)}"
            val san = marked?.let { Notation.san(it, position) }
            val share = marked?.let { entry.share(it) } ?: 0.0
            Text(
                when {
                    marked == null || san == null -> "$whose."
                    share == 0.0 -> "$whose. This line's move, $san, is rare here."
                    entry.moves.firstOrNull()?.uci == marked -> "$whose. $san is the most played move."
                    else -> "$whose. $san is played ${(share * 100).roundToInt()}% of the time."
                },
                style = Type.small.copy(fontSize = 11.5.sp, lineHeight = 16.sp), modifier = Modifier.testTag("opening-stats-note"),
            )
        }
    }
}

/** One move: its notation, how often it's played, and a white, draw, black result bar. */
@Composable
private fun StatsRow(move: OpeningStats.Played, total: Int, position: Position, isLine: Boolean) {
    val san = Notation.san(move.uci, position) ?: move.uci
    val share = if (total == 0) 0 else (move.games.toDouble() / total * 100).roundToInt()
    val score = (move.score(position.whiteToMove) * 100).roundToInt()
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        Row(Modifier.width(70.dp), verticalAlignment = Alignment.CenterVertically) {
            Text(san, style = Type.body.copy(fontSize = 14.sp, fontWeight = FontWeight.SemiBold, fontFamily = FontFamily.Monospace, color = Palette.ink), maxLines = 1)
            if (isLine) Box(Modifier.padding(start = 4.dp).size(6.dp).clip(CircleShape).background(Palette.gold))
        }
        Text("$share%", style = Type.small.copy(fontSize = 12.sp, fontWeight = FontWeight.SemiBold, color = Palette.ink, fontFeatureSettings = "tnum"), modifier = Modifier.width(38.dp), maxLines = 1)
        Row(Modifier.weight(1f).height(8.dp).clip(CircleShape).border(0.5.dp, Palette.ink.copy(alpha = 0.18f), CircleShape)) {
            val white = move.whiteShare.toFloat().coerceIn(0f, 1f)
            val draw = move.drawShare.toFloat().coerceIn(0f, 1f - white)
            val black = (1f - white - draw).coerceAtLeast(0f)
            if (white > 0f) Box(Modifier.weight(white).height(8.dp).background(Color(0xFFEBEBEB)))
            if (draw > 0f) Box(Modifier.weight(draw).height(8.dp).background(Color(0xFF8C8C8C)))
            if (black > 0f) Box(Modifier.weight(black).height(8.dp).background(Color(0xFF292929)))
        }
        Text("$score", style = Type.small.copy(fontSize = 11.sp, fontFeatureSettings = "tnum"), modifier = Modifier.width(24.dp), maxLines = 1)
    }
}

/** The lines you are learning, with when each comes back, and Remove. */
@Composable
fun RepertoirePage(onBack: () -> Unit, open: (String) -> Unit) {
    val context = LocalContext.current
    remember { Repertoire.load(context); true }
    RoomPage("Openings", "My repertoire", "repertoire-page", onBack) {
        if (Repertoire.entries.isEmpty()) Text(
            "No lines yet. Open an opening, pick a line and tap Add.", style = Type.small.copy(fontSize = 14.sp),
            modifier = Modifier.padding(horizontal = 20.dp, vertical = 16.dp),
        )
        for (entry in Repertoire.entries) {
            Row(
                Modifier.padding(horizontal = 16.dp, vertical = 4.dp).fillMaxWidth().clip(RoundedCornerShape(16.dp))
                    .background(Palette.ink.copy(alpha = 0.05f)).clickable { open("opening-line:${entry.lineId}") }.padding(start = 14.dp, top = 6.dp, bottom = 6.dp, end = 4.dp).testTag("repertoire-entry"),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                    Text(entry.name, style = Type.body.copy(fontSize = 15.sp, fontWeight = FontWeight.SemiBold, color = Palette.ink), maxLines = 2, overflow = TextOverflow.Ellipsis)
                    Text("${if (entry.white) "White" else "Black"} · next ${Repertoire.whenDue(entry.due)}", style = Type.small.copy(fontSize = 12.sp), maxLines = 1)
                }
                QuietButton("Remove", modifier = Modifier.testTag("repertoire-remove")) { Repertoire.remove(entry) }
            }
        }
    }
}

/** The day's review (the iPhone's RepertoireReview): each due line from memory, one after another. */
@Composable
fun RepertoireReviewScreen(onExit: () -> Unit) {
    val context = LocalContext.current
    remember { Repertoire.load(context); true }
    val scope = rememberCoroutineScope()
    val sounds = remember { Sounds(context) }
    val entries = remember { Repertoire.due() }
    var at by remember { mutableIntStateOf(0) }
    if (entries.isEmpty()) { LaunchedEffect(Unit) { onExit() }; return }
    val entry = entries[at.coerceIn(0, entries.size - 1)]
    val drill = remember(entry.id) { OpeningDrill(entry.moves, entry.white, entry.name, showsMoves = false) }
    DisposableEffect(drill) {
        drill.start(scope) { sounds.playMove(it) }
        onDispose { drill.cancel() }
    }
    LaunchedEffect(drill.done) {
        if (drill.done) {
            Repertoire.reviewed(entry, clean = drill.mistakes == 0)
            Training.recordPractice(if (drill.mistakes == 0) 8 else 4)
        }
    }
    Column(Modifier.fillMaxSize().navigationBarsPadding().testTag("repertoire-review-page")) {
        RoomHeader(entry.name, "Line ${at + 1} of ${entries.size}", "review-close", onClose = onExit)
        Column(Modifier.weight(1f).verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(12.dp, Alignment.CenterVertically)) {
            DrillBoard(drill) { drill.played(it, scope) { san -> sounds.playMove(san) } }
            if (drill.done) GoldButton(
                if (at + 1 < entries.size) "Next line" else "Done",
                modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp).testTag("review-next"),
            ) { if (at + 1 < entries.size) at += 1 else onExit() }
        }
    }
}
