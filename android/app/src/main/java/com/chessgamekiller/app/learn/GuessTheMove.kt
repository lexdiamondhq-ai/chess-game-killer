package com.chessgamekiller.app.learn

import android.content.Context
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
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
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.chessgamekiller.app.Sounds
import com.chessgamekiller.app.engine.ChessEngine
import com.chessgamekiller.app.engine.Engines
import com.chessgamekiller.app.game.Judge
import com.chessgamekiller.app.home.Classics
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
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import org.json.JSONObject
import kotlin.math.roundToInt

/** A game to sit in the winner's chair for: a famous classic or a recent top game. */
class MasterGame(
    val id: String, val white: String, val black: String, val event: String, val year: Int,
    val result: String, val opening: String?, val moves: List<String>,
) {
    /** The winner; White when it was drawn. */
    val heroWhite: Boolean get() = result != "0-1"
    val heroName: String get() = if (heroWhite) white else black
    val title: String get() = "$white – $black"
    /** "Tata Steel Chess 2025", or just the event when the year isn't known. */
    val playedAt: String get() = if (year > 0 && year.toString() !in event) "$event $year" else event
    /** "Caro-Kann Defense · as White", as the list rows say it. */
    val detail: String get() {
        val side = "as ${if (heroWhite) "White" else "Black"}"
        return if (opening != null) "${opening.substringBefore(':')} · $side" else "$playedAt · $side"
    }
}

/** The games Guess the Move draws on: the Famous Games room's classics and the recent master games (masters-games.json). */
object Masters {
    @Volatile private var masterCache: List<MasterGame>? = null
    private var prefs: android.content.SharedPreferences? = null
    /** Your best score in each game, out of 100. */
    var best by mutableStateOf<Map<String, Int>>(emptyMap())
        private set

    fun parse(text: String): List<MasterGame> {
        val list = JSONObject(text).getJSONArray("games")
        return (0 until list.length()).mapNotNull { i ->
            val g = list.optJSONObject(i) ?: return@mapNotNull null
            val moves = g.optString("moves").split(' ').filter { it.isNotBlank() }
            if (moves.size < 8) null
            else MasterGame(
                g.optString("id"), g.optString("white"), g.optString("black"), g.optString("event"), g.optInt("year"),
                g.optString("result"), g.optString("opening").takeIf { it.isNotBlank() }, moves,
            )
        }
    }

    /** For the tests: a few games, kept nowhere. */
    fun use(games: List<MasterGame>) { masterCache = games }

    fun masters(context: Context): List<MasterGame> = masterCache ?: synchronized(this) {
        masterCache ?: runCatching { parse(context.assets.open("masters-games.json").bufferedReader().use { it.readText() }) }
            .getOrDefault(emptyList()).also { masterCache = it }
    }

    fun classics(context: Context): List<MasterGame> = Classics.all(context).filter { it.moves.size >= 8 }.map {
        MasterGame(it.id, it.white, it.black, it.event, it.year, it.result, null, it.moves)
    }

    fun game(context: Context, id: String): MasterGame? =
        classics(context).firstOrNull { it.id == id } ?: masters(context).firstOrNull { it.id == id }

    /** Master games that went down a line, to play through in Guess the Move. */
    fun following(context: Context, moves: List<String>, limit: Int = 8): List<MasterGame> =
        masters(context).asSequence().filter { it.moves.size >= moves.size && it.moves.subList(0, moves.size) == moves }.take(limit).toList()

    fun load(context: Context) {
        if (prefs != null) return
        val p = context.getSharedPreferences("guess", Context.MODE_PRIVATE)
        prefs = p
        best = runCatching {
            val o = JSONObject(p.getString("best", "{}") ?: "{}")
            o.keys().asSequence().associateWith { o.getInt(it) }
        }.getOrDefault(emptyMap())
    }

    /** Keeps a score when it beats the one before. */
    fun saveBest(id: String, percent: Int) {
        if (percent <= (best[id] ?: -1)) return
        best = best + (id to percent)
        prefs?.edit()?.putString("best", JSONObject(best as Map<*, *>).toString())?.apply()
    }
}

/** One game's row: the players, the opening or the event, the side you take, and your best. */
@Composable
fun MasterGameRow(game: MasterGame, onClick: () -> Unit) {
    val best = Masters.best[game.id]
    Row(
        Modifier.padding(horizontal = 16.dp, vertical = 4.dp).fillMaxWidth().clip(RoundedCornerShape(16.dp))
            .background(Palette.ink.copy(alpha = 0.05f)).clickable(onClick = onClick).padding(horizontal = 14.dp, vertical = 11.dp).testTag("guess-game"),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(game.title, style = Type.body.copy(fontSize = 15.sp, fontWeight = FontWeight.SemiBold, color = Palette.ink), maxLines = 1, overflow = TextOverflow.Ellipsis)
            Text(game.detail, style = Type.small.copy(fontSize = 12.5.sp), maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
        if (best != null) Text("Best $best%", style = Type.small.copy(fontSize = 12.sp, fontWeight = FontWeight.SemiBold, color = Palette.gold), modifier = Modifier.padding(start = 8.dp))
        Text("›", style = Type.heading.copy(color = Palette.inkFaint), modifier = Modifier.padding(start = 8.dp))
    }
}

/**
 * One game in Guess the Move (the iPhone's GuessRunner): the other side's moves play themselves,
 * and each of the winner's is yours to guess. The master's own move is worth 10; anything else
 * is checked by the engine and earns up to 9 by how much it gives up.
 */
class GuessRun(val game: MasterGame, private val engine: ChessEngine?) {
    enum class Phase { WATCHING, GUESSING, CHECKING, FINISHED }

    var position by mutableStateOf(Position.start()); private set
    var lastMove by mutableStateOf<Move?>(null); private set
    var phase by mutableStateOf(Phase.WATCHING); private set
    var message by mutableStateOf("You're ${game.heroName}. Guess each of their moves."); private set
    var tone by mutableStateOf(RoomTone.COACH); private set
    var arrow by mutableStateOf<BoardArrow?>(null); private set
    var points by mutableIntStateOf(0); private set
    var guesses by mutableIntStateOf(0); private set
    var exact by mutableIntStateOf(0); private set
    private var index = 0
    private var pending: Job? = null

    val maxPoints: Int get() = guesses * 10
    val percent: Int get() = if (maxPoints == 0) 0 else (points.toDouble() / maxPoints * 100).roundToInt()

    private fun gameMove(at: Position): Move? =
        game.moves.getOrNull(index)?.let { Move.fromUci(it) }?.let { at.normalize(it) }?.takeIf { at.isLegal(it) }

    fun start(scope: CoroutineScope, onSound: (String) -> Unit) = advance(scope, onSound)

    fun cancel() { pending?.cancel() }

    private fun advance(scope: CoroutineScope, onSound: (String) -> Unit) {
        pending?.cancel()
        pending = scope.launch {
            while (index < game.moves.size && position.whiteToMove != game.heroWhite) {
                delay(550)
                val move = gameMove(position) ?: break
                onSound(position.san(move))
                position = position.play(move); lastMove = move
                index += 1
            }
            if (index >= game.moves.size || gameMove(position) == null) finish() else phase = Phase.GUESSING
        }
    }

    fun played(move: Move, scope: CoroutineScope, onSound: (String) -> Unit) {
        if (phase != Phase.GUESSING) return
        val before = position
        val mine = before.normalize(move)
        if (!before.isLegal(mine)) return
        val master = gameMove(before) ?: return
        val san = before.san(mine)
        val masterSan = before.san(master)
        onSound(san)
        guesses += 1
        if (mine.uci == master.uci) {
            points += 10
            exact += 1
            tone = RoomTone.SUCCESS
            message = "$san! That's exactly what ${game.heroName} played. +10"
            arrow = null
            position = before.play(mine); lastMove = mine
            index += 1
            phase = Phase.WATCHING
            advance(scope, onSound)
            return
        }
        phase = Phase.CHECKING
        tone = RoomTone.COACH
        message = "$san? Let's see what Stockfish thinks…"
        position = before.play(mine); lastMove = mine
        pending = scope.launch {
            val score = score(before, mine, master)
            position = before; lastMove = null
            if (score != null) {
                points += score
                when {
                    score >= 8 -> { tone = RoomTone.SUCCESS; message = "Just as strong as the grandmaster's $masterSan. +$score" }
                    score >= 4 -> { tone = RoomTone.HINT; message = "Decent. ${game.heroName} played $masterSan. +$score" }
                    score >= 1 -> { tone = RoomTone.HINT; message = "Playable, but $masterSan was much stronger. +$score" }
                    else -> { tone = RoomTone.WRONG; message = "That one hurts. The grandmaster played $masterSan." }
                }
            } else {
                // Unchecked guesses don't count either way.
                guesses -= 1
                tone = RoomTone.COACH
                message = "I couldn't check that one, so it doesn't count. ${game.heroName} played $masterSan."
            }
            arrow = BoardArrow(master.from, master.to, BoardArrow.Tone.GOOD)
            delay(900)
            onSound(masterSan)
            position = before.play(master); lastMove = master
            index += 1
            delay(500)
            arrow = null
            phase = Phase.WATCHING
            advance(scope, onSound)
        }
    }

    /**
     * 0 to 9 by how much winning chance the guess gives up compared with the master's move.
     * Null when the engine couldn't check it.
     */
    private suspend fun score(before: Position, mine: Move, master: Move): Int? {
        val engine = engine ?: return null
        val mineLine = engine.analyze(before.play(mine).fen, 14, 1, 700).firstOrNull() ?: return null
        val masterLine = engine.analyze(before.play(master).fen, 14, 1, 700).firstOrNull() ?: return null
        val loss = Judge.winningChances(masterLine.eval.flipped()) - Judge.winningChances(mineLine.eval.flipped())
        return when {
            loss < 0.03 -> 9
            loss < 0.08 -> 6
            loss < 0.15 -> 4
            loss < 0.3 -> 2
            else -> 0
        }
    }

    private fun finish() {
        phase = Phase.FINISHED
        arrow = null
        tone = RoomTone.SUCCESS
        message = "Game over: ${game.result}. You found $exact of $guesses moves exactly."
        if (guesses > 0) Masters.saveBest(game.id, percent)
    }
}

/** The games to pick from (the iPhone's Guess the Move list): Classics or Master games, with a search. */
@Composable
fun GuessGamesPage(onBack: () -> Unit, open: (String) -> Unit) {
    val context = LocalContext.current
    remember { Masters.load(context); true }
    var classics by rememberSaveable { mutableStateOf(true) }
    var query by rememberSaveable { mutableStateOf("") }
    val all = remember(classics) { if (classics) Masters.classics(context) else Masters.masters(context) }
    val shown = remember(all, query) {
        val q = query.trim()
        if (q.isEmpty()) all
        else all.filter { g -> listOf(g.white, g.black, g.event, g.opening ?: "").any { it.contains(q, ignoreCase = true) } }
    }
    Column(Modifier.fillMaxSize().navigationBarsPadding().testTag("guess-page")) {
        LearnTopBar("Calculation", "Guess the Move", onBack)
        Text(
            "Pick a game. Guess each of the winner's moves; the closer your guess, the more points.",
            style = Type.small.copy(fontSize = 14.sp, lineHeight = 20.sp), modifier = Modifier.padding(horizontal = 20.dp, vertical = 6.dp),
        )
        Segments(
            listOf(true to "Classics", false to "Master games"), classics, "guess-shelf",
            Modifier.padding(horizontal = 16.dp, vertical = 6.dp), key = { if (it) "classics" else "masters" },
        ) { classics = it }
        SearchField(query, "Player, event or opening", "guess-search") { query = it }
        if (shown.isEmpty()) Text(
            "No game matches “${query.trim()}”.", style = Type.small.copy(fontSize = 14.sp),
            modifier = Modifier.padding(horizontal = 20.dp, vertical = 16.dp),
        )
        LazyColumn(Modifier.fillMaxSize()) {
            items(shown, key = { it.id }) { game -> MasterGameRow(game) { open("guess:${game.id}") } }
        }
    }
}

/** One game, guessed move by move (the iPhone's GuessTheMoveView). */
@Composable
fun GuessTheMoveScreen(gameId: String, onExit: () -> Unit) {
    val context = LocalContext.current
    remember { Masters.load(context); true }
    val game = remember(gameId) { Masters.game(context, gameId) }
    if (game == null) { LaunchedEffect(gameId) { onExit() }; return }
    val scope = rememberCoroutineScope()
    val sounds = remember { Sounds(context) }
    val engine = remember { Engines.get(context) }
    var round by remember { mutableIntStateOf(0) }
    val previousBest = remember(gameId, round) { Masters.best[gameId] }
    val run = remember(gameId, round) { GuessRun(game, engine) }
    DisposableEffect(run) {
        run.start(scope) { sounds.playMove(it) }
        onDispose { run.cancel() }
    }
    val finished = run.phase == GuessRun.Phase.FINISHED
    LaunchedEffect(finished) { if (finished && run.guesses > 0) Training.recordPractice(maxOf(10, run.percent / 3)) }

    Column(Modifier.fillMaxSize().navigationBarsPadding().testTag("guess-screen")) {
        RoomHeader(
            game.title, game.playedAt, "guess-close",
            trailing = {
                Text(
                    if (run.guesses == 0) "★ —" else "★ ${run.points} / ${run.maxPoints}",
                    style = Type.small.copy(fontSize = 13.sp, fontWeight = FontWeight.SemiBold, color = Palette.gold, fontFeatureSettings = "tnum"),
                    modifier = Modifier.testTag("guess-points"),
                )
            },
            onClose = onExit,
        )
        Column(Modifier.weight(1f).verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(12.dp, Alignment.CenterVertically)) {
            GameBoard(
                position = run.position,
                flipped = !game.heroWhite,
                lastMove = run.lastMove,
                arrows = listOfNotNull(run.arrow),
                interactive = run.phase == GuessRun.Phase.GUESSING,
                onMove = { run.played(it, scope) { san -> sounds.playMove(san) } },
            )
            RoomMessage(run.message, run.tone, Modifier.padding(horizontal = 16.dp), tag = "guess-message")
            if (finished) {
                Column(
                    Modifier.padding(horizontal = 16.dp).fillMaxWidth().card(padding = 16.dp, radius = 20.dp, glow = Palette.gold).testTag("guess-result"),
                    verticalArrangement = Arrangement.spacedBy(8.dp), horizontalAlignment = Alignment.CenterHorizontally,
                ) {
                    Text("You scored ${run.percent}%", style = Type.heading.copy(fontSize = 20.sp))
                    if (previousBest != null) Text(
                        if (run.percent > previousBest) "A new best. Your last best was $previousBest%." else "Your best here is $previousBest%.",
                        style = Type.small.copy(fontSize = 13.sp),
                    )
                    Row(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) {
                        QuietButton("Play again", modifier = Modifier.testTag("guess-again")) { round += 1 }
                        GoldButton("Done", modifier = Modifier.testTag("guess-done"), onClick = onExit)
                    }
                }
            }
        }
    }
}
