package com.chessgamekiller.app.rooms

import android.content.Context
import android.content.SharedPreferences
import androidx.activity.compose.BackHandler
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
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.chessgamekiller.app.Progress
import com.chessgamekiller.app.Sounds
import com.chessgamekiller.app.engine.Engines
import com.chessgamekiller.app.engine.Eval
import com.chessgamekiller.app.learn.LearnTopBar
import com.chessgamekiller.app.ui.Edge
import com.chessgamekiller.app.ui.Fonts
import com.chessgamekiller.app.ui.GameBoard
import com.chessgamekiller.app.ui.GoldButton
import com.chessgamekiller.app.ui.Palette
import com.chessgamekiller.app.ui.SectionTitle
import com.chessgamekiller.app.ui.Type
import com.chessgamekiller.app.ui.card
import com.chessgamekiller.app.ui.polishedEdge
import com.chessgamekiller.chess.Game
import com.chessgamekiller.chess.GameStatus
import com.chessgamekiller.chess.Move
import com.chessgamekiller.chess.Position
import com.chessgamekiller.chess.isWhitePiece
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import kotlin.math.exp

/**
 * One endgame to play out against a defender who never slips (the iPhone's EndgameStudy): a
 * position, the side you take, and whether you must win it or hold the draw.
 */
class EndgameStudy(
    val id: String, val title: String,
    /** 1 basic, 2 classic, 3 hard. */
    val level: Int,
    val fen: String, val white: Boolean,
    /** The plan, shown before the first move. */
    val idea: String,
    /** The one thing to remember, shown after a slip. */
    val tip: String,
    /** True to win it, false to hold the draw. */
    val win: Boolean = false,
    val group: String = "Must know",
    /** Good moves in a row that hold a draw. */
    val hold: Int = 10,
) {
    val sideName: String get() = if (white) "White" else "Black"
    val levelName: String get() = listOf("Basic", "Classic", "Hard")[level.coerceIn(1, 3) - 1]
    /** "White to play and win". */
    val task: String get() = "$sideName to play and ${if (win) "win" else "draw"}"
}

/** The rules a move is judged by, as on the iPhone (EndgameJudge, EngineReferee). */
object Referee {
    /** Your result from the tablebase's word for the other side, who is to move: 1 you win, 0 a draw, -1 you lose. */
    fun result(theirCategory: String): Int = when (theirCategory) {
        "win", "syzygy-win", "maybe-win" -> -1
        "loss", "syzygy-loss", "maybe-loss" -> 1
        // A draw, or a win the 50-move rule stops.
        else -> 0
    }

    /** A score in hundredths of a pawn as winning chances, from -1 to 1. */
    fun chances(eval: Eval): Double {
        eval.mate?.let { return if (it > 0) 1.0 else -1.0 }
        val cp = (eval.cp ?: 0).coerceIn(-1000, 1000)
        return 2 / (1 + exp(-0.00368208 * cp)) - 1
    }

    /**
     * Without the tablebase: whether your move gave the goal up, from the engine's scores for
     * you before and after it. A slip when the position no longer looks won (or looks lost, for
     * a draw) and it fell a long way to get there, so a fortress the engine overrates is never one.
     */
    fun isSlip(win: Boolean, before: Eval?, after: Eval): Boolean {
        // Mating is never a slip; being mated always is.
        after.mate?.let { return it <= 0 }
        val score = after.cp ?: return false
        val fell = (before?.let { chances(it) } ?: if (win) 1.0 else 0.0) - chances(after) >= 0.2
        return if (win) score <= 90 && fell else score <= -180 && fell
    }
}

/** The Lichess tablebase: perfect knowledge of every position with seven pieces or fewer. */
internal object Tablebase {
    class Word(val category: String, val best: String?)

    suspend fun ask(fen: String): Word? = withContext(Dispatchers.IO) {
        runCatching {
            val connection = (URL("https://tablebase.lichess.ovh/standard?fen=" + fen.replace(" ", "_")).openConnection() as HttpURLConnection).apply {
                connectTimeout = 5_000
                readTimeout = 5_000
                setRequestProperty("Accept", "application/json")
            }
            try {
                if (connection.responseCode !in 200..299) return@runCatching null
                val o = JSONObject(connection.inputStream.bufferedReader().use { it.readText() })
                val category = o.optString("category")
                if (category.isBlank() || category == "unknown") null
                else Word(category, o.optJSONArray("moves")?.optJSONObject(0)?.optString("uci")?.takeIf { it.length >= 4 })
            } finally {
                connection.disconnect()
            }
        }.getOrNull()
    }
}

/**
 * Learn's Endgames, as on the iPhone: the twenty-two positions every player must know, read from
 * the same file (assets/endgames.json), and which of them you have solved.
 */
object Endgames {
    private var prefs: SharedPreferences? = null
    var studies: List<EndgameStudy> = emptyList()
        private set
    var solved by mutableStateOf<Set<String>>(emptySet())
        private set

    fun parse(json: String): List<EndgameStudy> {
        val list = JSONObject(json).getJSONArray("endgames")
        return (0 until list.length()).map { i ->
            val o = list.getJSONObject(i)
            EndgameStudy(
                o.getString("id"), o.getString("title"), o.optInt("level", 1), o.getString("fen"), o.optString("side") != "black",
                o.optString("idea"), o.optString("tip"), win = o.optString("goal") == "win", group = o.optString("group", "Must know"),
                hold = o.optInt("hold", 10),
            )
        }
    }

    fun load(context: Context) {
        if (prefs != null) return
        val p = context.getSharedPreferences("endgames", Context.MODE_PRIVATE)
        prefs = p
        studies = runCatching { parse(context.assets.open("endgames.json").bufferedReader().use { it.readText() }) }.getOrDefault(emptyList())
        solved = p.getStringSet("solved", emptySet())!!.toSet()
    }

    fun study(id: String): EndgameStudy? = studies.firstOrNull { it.id == id }

    /** The first one not solved yet, in the library's order. */
    val next: EndgameStudy? get() = studies.firstOrNull { it.id !in solved } ?: studies.firstOrNull()

    fun markSolved(study: EndgameStudy) {
        solved = solved + study.id
        prefs?.edit()?.putStringSet("solved", solved)?.apply()
    }
}

/** The Endgames page: what is next, then every position by group, ticked once solved. */
@Composable
fun EndgamesPage(onBack: () -> Unit, open: (String) -> Unit) {
    val context = LocalContext.current
    remember { Endgames.load(context); true }
    val studies = Endgames.studies
    val solved = Endgames.solved
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).navigationBarsPadding().testTag("endgames-page")) {
        LearnTopBar("Learn", "Endgames", onBack)
        Text(
            "Close games are decided here. Learn the positions every player must know, against a defender who never slips.",
            style = Type.small.copy(fontSize = 14.sp, lineHeight = 20.sp), modifier = Modifier.padding(horizontal = 20.dp, vertical = 6.dp),
        )
        Endgames.next?.let { next ->
            val frame = RoundedCornerShape(24.dp)
            Column(
                Modifier.padding(start = 16.dp, end = 16.dp, top = 10.dp).fillMaxWidth().polishedEdge(frame, Edge.LIT).card(padding = 18.dp, hero = true),
                verticalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                Row {
                    Text("NEXT UP", style = Type.small.copy(fontSize = 10.5.sp, fontWeight = FontWeight.Bold, letterSpacing = 1.4.sp, color = Palette.gold), modifier = Modifier.weight(1f))
                    Text("${studies.indexOf(next) + 1} of ${studies.size}", style = Type.small.copy(fontSize = 12.sp))
                }
                Text(next.title, style = Type.title.copy(fontSize = 22.sp), modifier = Modifier.testTag("endgames-next"))
                Text(next.task, style = Type.small.copy(fontSize = 12.5.sp, fontWeight = FontWeight.SemiBold, color = Palette.gold))
                Text(next.idea, style = Type.small.copy(fontSize = 14.sp, lineHeight = 20.sp))
                val bar = RoundedCornerShape(50)
                Box(Modifier.padding(top = 4.dp).fillMaxWidth().height(4.dp).clip(bar).background(Palette.ink.copy(alpha = 0.1f))) {
                    val done = if (studies.isEmpty()) 0f else solved.count { id -> studies.any { it.id == id } }.toFloat() / studies.size
                    Box(Modifier.fillMaxWidth(done.coerceIn(0.01f, 1f)).height(4.dp).clip(bar).background(Palette.gold))
                }
                GoldButton("▶  Play", modifier = Modifier.fillMaxWidth().padding(top = 4.dp).testTag("endgames-play")) { open(next.id) }
            }
        }
        for ((group, list) in studies.groupBy { it.group }) {
            SectionTitle(group, note = "${list.count { it.id in solved }} of ${list.size}")
            Column(Modifier.padding(horizontal = 16.dp).fillMaxWidth().card(padding = 6.dp, radius = 20.dp)) {
                for (study in list) {
                    val done = study.id in solved
                    Row(
                        Modifier.fillMaxWidth().clickable { open(study.id) }.padding(horizontal = 10.dp, vertical = 10.dp).testTag("endgame-${study.id}"),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Box(
                            Modifier.size(28.dp).clip(CircleShape).background(if (done) Palette.gold else Color.Transparent)
                                .border(1.dp, Palette.gold.copy(alpha = if (done) 1f else 0.45f), CircleShape),
                            contentAlignment = Alignment.Center,
                        ) { Text(if (done) "✓" else "${study.level}", fontSize = 12.sp, fontWeight = FontWeight.Bold, color = if (done) Palette.onMetal else Palette.gold) }
                        Spacer(Modifier.width(12.dp))
                        Column(Modifier.weight(1f)) {
                            Text(study.title, style = Type.heading.copy(fontSize = 16.5.sp), maxLines = 1)
                            Text(study.task, style = Type.small.copy(fontSize = 12.sp), maxLines = 1)
                        }
                        Text("›", style = Type.heading.copy(color = Palette.inkFaint))
                    }
                }
            }
        }
        Spacer(Modifier.height(24.dp))
    }
}

private enum class StudyPhase { PLAYING, THINKING, DONE }

/**
 * One endgame on the board, your side to move (the iPhone's EndgameRunner). Each good move
 * counts; a move that gives the goal away is named, explained with the tip and taken back. The
 * other side answers with the tablebase's best move, or the engine's with no signal. A win is
 * done at mate, a new queen, or their bare king; a draw once it is held long enough.
 * [castle] wears the Dungeon's night colors; otherwise the page follows the app's look.
 */
@Composable
fun EndgameScreen(
    study: EndgameStudy, eyebrow: String, castle: Boolean, doneWord: String, leaveWord: String,
    onSolved: () -> Unit, onLeave: () -> Unit,
) {
    BackHandler(onBack = onLeave)
    val context = LocalContext.current
    val engine = remember { Engines.get(context) }
    val sounds = remember { Sounds(context) }
    val scope = rememberCoroutineScope()
    val start = remember(study.id) { Position.fromFen(study.fen) ?: Position.start() }
    var game by remember(study.id) { mutableStateOf(Game(start)) }
    var version by remember { mutableIntStateOf(0) }
    var phase by remember { mutableStateOf(StudyPhase.PLAYING) }
    var made by remember { mutableIntStateOf(0) }
    var message by remember { mutableStateOf(study.idea) }
    var wrong by remember { mutableStateOf(false) }

    val ink = if (castle) Castle.ink else Palette.ink
    val soft = if (castle) Castle.ink2 else Palette.inkSoft
    val gold = if (castle) Castle.gold else Palette.gold
    val page = if (castle) Castle.stone else Palette.night

    @Suppress("UNUSED_VARIABLE") val tick = version
    val position = game.position

    fun theirs(p: Position): List<Char> = (0 until 64).map { p[it] }.filter { it != '.' && isWhitePiece(it) != study.white }
    val theyHadPieces = remember(study.id) { theirs(start).any { it.uppercaseChar() != 'K' } }
    val theyHadPawns = remember(study.id) { theirs(start).any { it.uppercaseChar() == 'P' } }
    fun moves(n: Int) = if (n == 1) "1 move" else "$n moves"

    fun succeed(saying: String) {
        phase = StudyPhase.DONE
        wrong = false
        message = saying
        onSolved()
        sounds.playEnd(true)
        Progress.markActiveDay()
    }

    fun restart(saying: String) {
        game = Game(start)
        made = 0; wrong = true; message = saying; phase = StudyPhase.PLAYING; version++
    }

    fun play(move: Move) {
        if (phase != StudyPhase.PLAYING || position.whiteToMove != study.white) return
        val before = game.position
        val played = runCatching { game.play(move) }.getOrNull() ?: return
        sounds.playMove(played.san)
        version++
        phase = StudyPhase.THINKING
        scope.launch {
            suspend fun takeBack(saying: String) {
                wrong = true
                message = saying
                delay(1600)
                game.undo(); version++
                phase = StudyPhase.PLAYING
            }
            // Your move ended the game on the board.
            if (game.isOver) {
                when {
                    game.status == GameStatus.CHECKMATE -> { made += 1; succeed("Checkmate in ${moves(made)}.") }
                    !study.win -> { made += 1; succeed("A draw on the board. Held!") }
                    game.status == GameStatus.STALEMATE -> takeBack("${played.san} is stalemate, and the win is gone. ${study.tip}")
                    else -> takeBack("${played.san} lets it end in a draw. ${study.tip}")
                }
                return@launch
            }
            val after = game.position
            val word = Tablebase.ask(after.fen)
            var reply = word?.best
            // Your result after a move that gave the goal away (0 a draw, -1 a loss), or null when it holds.
            val slip: Int? = if (word != null) Referee.result(word.category).takeIf { it < (if (study.win) 1 else 0) } else {
                val then = engine.analyze(before.fen, 16, 1, 1200).firstOrNull()?.eval
                val now = engine.analyze(after.fen, 16, 1, 1200).firstOrNull()
                reply = now?.moves?.firstOrNull()
                val mine = now?.eval?.flipped()
                if (mine != null && Referee.isSlip(study.win, then, mine)) (if (study.win) 0 else -1) else null
            }
            if (slip != null) {
                val what = when { !study.win -> "loses."; slip == 0 -> "lets the win slip to a draw."; else -> "even loses." }
                takeBack("${played.san} $what ${study.tip}")
                return@launch
            }
            made += 1
            wrong = false
            val left = theirs(after)
            val finish = when {
                study.win && played.move.promotion != null -> "A new queen, and the win is safe. Well played."
                study.win && theyHadPieces && left.all { it.uppercaseChar() == 'K' } -> "Only their king is left, and the win is safe. Well played."
                !study.win && theyHadPawns && left.none { it.uppercaseChar() == 'P' } -> "No pawns left to win with. Held!"
                !study.win && made >= study.hold -> "Held! ${moves(made)} against perfect play."
                else -> null
            }
            if (finish != null) { succeed(finish); return@launch }
            message = (if (study.win) listOf("Good. Still winning.", "That keeps the win.", "Still winning. Keep going.")
            else listOf("Good. The draw holds.", "Still holding.", "That holds too."))[(made - 1) % 3]
            delay(350)
            val answer = reply ?: engine.chooseMove(after.fen, 20, null, 600)
            val answered = answer?.let { game.playUci(it) }
            if (answered == null) { restart("The other side lost its place. Start again."); return@launch }
            sounds.playMove(answered.san)
            version++
            when {
                game.status == GameStatus.CHECKMATE -> { delay(900); restart("Checkmate: that one got away. ${study.tip}") }
                game.isOver && !study.win -> succeed("A draw on the board. Held!")
                game.isOver -> { delay(900); restart("A draw, and the win is gone. ${study.tip}") }
                else -> phase = StudyPhase.PLAYING
            }
        }
    }

    Box(Modifier.fillMaxSize().background(page).testTag("cell")) {
        Column(Modifier.fillMaxSize().statusBarsPadding().navigationBarsPadding().verticalScroll(rememberScrollState())) {
            Box(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 10.dp)) {
                Box(
                    Modifier.align(Alignment.CenterStart).size(40.dp).clip(CircleShape).background(ink.copy(alpha = 0.08f))
                        .border(0.75.dp, ink.copy(alpha = 0.22f), CircleShape).clickable(onClick = onLeave).testTag("cell-close"),
                    contentAlignment = Alignment.Center,
                ) { Text("✕", style = Type.button.copy(fontSize = 14.sp, color = ink.copy(alpha = 0.9f))) }
                Column(Modifier.align(Alignment.Center), horizontalAlignment = Alignment.CenterHorizontally) {
                    Text(
                        eyebrow.uppercase(),
                        style = TextStyle(fontFamily = Fonts.carved, fontWeight = FontWeight.Bold, fontSize = 15.sp, letterSpacing = 4.sp, color = gold),
                    )
                    Text(study.task, style = Type.small.copy(fontSize = 12.sp, color = soft))
                }
            }
            Column(
                Modifier.padding(horizontal = 16.dp).fillMaxWidth().then(if (castle) Modifier.castleCard(padding = 14.dp) else Modifier.card(padding = 14.dp, radius = 20.dp)),
                verticalArrangement = Arrangement.spacedBy(4.dp),
            ) {
                Text(study.title, style = Type.title.copy(fontSize = 20.sp, fontWeight = FontWeight.Normal, color = ink), modifier = Modifier.testTag("cell-title"))
                Text(
                    message,
                    style = Type.small.copy(fontSize = 13.5.sp, lineHeight = 19.sp, color = when { wrong -> Color(0xFFE39A6A); phase == StudyPhase.DONE -> gold; else -> soft }),
                    modifier = Modifier.testTag("cell-message"),
                )
            }
            Spacer(Modifier.height(12.dp))
            GameBoard(
                position = position,
                flipped = !study.white,
                lastMove = game.lastMove,
                interactive = phase == StudyPhase.PLAYING && position.whiteToMove == study.white,
                onMove = ::play,
            )
            // A draw to hold shows one bead for each good move it takes.
            if (!study.win) Row(
                Modifier.fillMaxWidth().padding(top = 14.dp), horizontalArrangement = Arrangement.spacedBy(6.dp, Alignment.CenterHorizontally),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                repeat(study.hold) { i ->
                    val on = i < made || phase == StudyPhase.DONE
                    Box(Modifier.size(9.dp).clip(CircleShape).background(if (on) gold else ink.copy(alpha = 0.14f)))
                }
            }
            Text(
                when {
                    phase == StudyPhase.DONE -> doneWord
                    study.win -> if (made == 0) "Your move" else "${moves(made)} played"
                    else -> "Held $made of ${study.hold}"
                },
                style = Type.small.copy(fontSize = 13.sp, fontWeight = FontWeight.SemiBold, color = if (phase == StudyPhase.DONE) gold else soft),
                textAlign = TextAlign.Center, modifier = Modifier.fillMaxWidth().padding(top = if (study.win) 14.dp else 8.dp).testTag("cell-held"),
            )
            if (phase == StudyPhase.DONE) {
                GoldButton(leaveWord, modifier = Modifier.padding(horizontal = 16.dp).padding(top = 16.dp).fillMaxWidth().testTag("cell-leave"), onClick = onLeave)
            }
            Spacer(Modifier.height(20.dp))
        }
    }
}
