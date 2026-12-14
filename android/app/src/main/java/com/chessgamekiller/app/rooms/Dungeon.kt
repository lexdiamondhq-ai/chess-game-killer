package com.chessgamekiller.app.rooms

import android.content.Context
import android.content.SharedPreferences
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.Canvas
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
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.chessgamekiller.app.R
import com.chessgamekiller.app.Sounds
import com.chessgamekiller.app.engine.Engines
import com.chessgamekiller.app.ui.Fonts
import com.chessgamekiller.app.ui.GoldButton
import com.chessgamekiller.app.ui.Type
import com.chessgamekiller.chess.Game
import com.chessgamekiller.chess.GameStatus
import com.chessgamekiller.chess.Move
import com.chessgamekiller.chess.Position
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.time.LocalDate
import java.time.temporal.ChronoUnit

/** One cell of the Dungeon: an endgame where the side to move must save a worse position. */
class DungeonCell(
    val id: String, val title: String,
    /** 1 basic, 2 classic, 3 hard. */
    val level: Int,
    val fen: String, val white: Boolean,
    /** The plan, shown before the first move. */
    val idea: String,
    /** The one thing to remember, shown after a slip. */
    val tip: String,
    /** Good moves in a row that hold the draw. */
    val hold: Int = 10,
) {
    val sideName: String get() = if (white) "White" else "Black"
    val levelName: String get() = listOf("Basic", "Classic", "Hard")[level.coerceIn(1, 3) - 1]
}

/**
 * The Dungeon's cells, as on the iPhone (DungeonCells): the nine draws to hold from its endgame
 * library, easiest first, one a day, the same for everyone that day. Holding the draw escapes the
 * cell; escapes are kept by day, so each day's cell counts once.
 */
object Dungeon {
    val cells = listOf(
        DungeonCell("square", "Square of the pawn", 1, "8/8/8/6k1/1P6/8/8/7K b - - 0 1", false,
            "Picture a square from the pawn to its queening rank. Step inside it, and your king catches the pawn.",
            "The square runs from b4 up to f8. Your king has to step into it with this move."),
        DungeonCell("rook-pawn", "Rook-pawn draw", 1, "8/3k4/1K6/P7/8/8/8/8 b - - 0 1", false,
            "A rook's pawn can't win once your king reaches the corner. Head for b8 and a8 and stay there.",
            "Run for the corner by the shortest road. Once your king is on b8 or a8, it's a draw."),
        DungeonCell("philidor", "Philidor defence", 2, "4k3/8/r7/3KP3/8/8/8/7R b - - 0 1", false,
            "Keep your rook on the sixth rank. When the pawn steps up, check from behind.",
            "Your rook guards the sixth rank to keep their king out. Once the pawn reaches it, check from behind."),
        DungeonCell("kn-kp", "Knight against pawn", 2, "8/8/7K/8/8/5N2/1p6/k7 w - - 0 1", true,
            "A knight stops a pawn by guarding the square in front of it. Put your knight where it covers b1, and keep it there.",
            "Aim the knight at b1, the queening square. Checks can buy time, but b1 is what matters."),
        DungeonCell("wrong-bishop", "Wrong-coloured bishop", 2, "8/3k4/8/P1K5/3B4/8/8/8 b - - 0 1", false,
            "Their bishop can never guard a8, the queening corner. Get your king into that corner and it can't be driven out.",
            "Head straight for the corner by c8 or c7. Once your king reaches b8 or a8, it can't be driven out."),
        DungeonCell("short-side", "Short-side defence", 3, "4k3/4r3/4P3/3K4/8/8/8/7R b - - 0 1", false,
            "Your king belongs on the short side of the pawn. That leaves the long side for your rook to check from far away.",
            "Take your king to the side with fewer files, and keep the long side for your rook's checks."),
        DungeonCell("vancura", "Vancura position", 3, "R7/6k1/P7/8/8/2K5/8/5r2 b - - 0 1", false,
            "Against a rook's pawn on the sixth, attack it from the side. A rook on the sixth rank holds everything.",
            "Put your rook on the sixth rank, beside the pawn, and check from behind when their king comes close."),
        DungeonCell("reti", "Réti's king", 3, "7K/8/k1P5/7p/8/8/8/8 w - - 0 1", true,
            "Your king looks too far from both pawns. Walk the long diagonal, and it chases two goals at once.",
            "Go down the diagonal: each step brings your king nearer their pawn and nearer to supporting yours."),
        DungeonCell("kr-kb", "Rook against bishop", 3, "8/8/8/2k5/8/8/1b6/3RK3 b - - 0 1", false,
            "Defend: keep your king in the corner that's the opposite colour of your bishop.",
            "Your bishop is on dark squares, so head for a light corner, a8 or h1, where it can block the checks."),
    )

    private var prefs: SharedPreferences? = null

    /** For the tests: the day the Dungeon believes it is, so the cell of the day is a known one. */
    private var posedDay: LocalDate? = null
    private fun now(): LocalDate = posedDay ?: LocalDate.now()

    /** For the tests: a clean dungeon on a given day, kept in memory only. No day puts the real one back. */
    fun pose(day: LocalDate? = null, escapes: Map<String, String> = emptyMap()) {
        posedDay = day
        this.escapes = if (day == null) stored() else escapes
    }

    /** The day ("2026-12-14") to the cell escaped that day. */
    var escapes by mutableStateOf<Map<String, String>>(emptyMap())
        private set

    fun load(context: Context) {
        if (prefs != null) return
        prefs = context.getSharedPreferences("dungeon", Context.MODE_PRIVATE)
        escapes = stored()
    }

    private fun stored(): Map<String, String> = runCatching {
        val o = JSONObject(prefs?.getString("escapes", "{}") ?: "{}")
        o.keys().asSequence().associateWith { o.getString(it) }
    }.getOrDefault(emptyMap())

    /** Days since 2026-01-01 on the phone's calendar: the cell turns at midnight. */
    fun dayNumber(date: LocalDate = LocalDate.now()): Int = ChronoUnit.DAYS.between(LocalDate.of(2026, 1, 1), date).toInt()

    fun today(date: LocalDate = now()): DungeonCell = cells[Math.floorMod(dayNumber(date), cells.size)]

    /** "Cell 5": where today's cell stands among the nine. */
    fun number(cell: DungeonCell): Int = cells.indexOf(cell) + 1

    val escapedCount: Int get() = escapes.size
    val escapedCells: Set<String> get() = escapes.values.toSet()
    fun escapedToday(date: LocalDate = now()): Boolean = date.toString() in escapes

    fun markEscaped(cell: DungeonCell, date: LocalDate = now()) {
        escapes = escapes + (date.toString() to cell.id)
        if (posedDay == null) prefs?.edit()?.putString("escapes", JSONObject(escapes as Map<*, *>).toString())?.apply()
    }

    /**
     * Whether a move gave the draw away, from the tablebase's word on the position after it (for
     * the side then to move, the jailer): a slip when the jailer now wins. A win that the 50-move
     * rule would stop still counts as held.
     */
    fun givesItAway(jailersCategory: String): Boolean = jailersCategory in setOf("win", "syzygy-win", "maybe-win")

    /**
     * The same question without the tablebase, from the engine's scores for you before and after
     * the move (in hundredths of a pawn): a slip when the position now looks lost and it fell a
     * long way to get there, so a fortress the engine overrates is never called a slip.
     */
    fun looksGivenAway(before: Int, after: Int): Boolean = after <= -250 && before - after >= 200
}

/** The Lichess tablebase: perfect knowledge of every position with seven pieces or fewer. */
private object Tablebase {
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

/** A small lock, shut or swung open. */
@Composable
private fun Lock(open: Boolean, color: Color, modifier: Modifier = Modifier) {
    Canvas(modifier) {
        val w = size.width
        val h = size.height
        val body = Size(w * 0.72f, h * 0.48f)
        val left = (w - body.width) / 2
        drawRoundRect(color, topLeft = Offset(left, h - body.height), size = body, cornerRadius = CornerRadius(w * 0.12f))
        // The shackle: over the body when shut, lifted and turned aside when open.
        val shackle = Size(w * 0.42f, h * 0.5f)
        val x = if (open) left - shackle.width * 0.42f else (w - shackle.width) / 2
        val y = if (open) h * 0.02f else h * 0.1f
        drawArc(color, 180f, 180f, false, topLeft = Offset(x, y), size = shackle, style = Stroke(w * 0.11f, cap = StrokeCap.Round))
        drawLine(color, Offset(x + shackle.width, y + shackle.height / 2), Offset(x + shackle.width, h - body.height + 2f), strokeWidth = w * 0.11f)
        if (!open) drawLine(color, Offset(x, y + shackle.height / 2), Offset(x, h - body.height + 2f), strokeWidth = w * 0.11f)
    }
}

/**
 * The Dungeon, as on the iPhone (Alex's pick, 2026-11-14): you start in a losing spot and must
 * save the game to escape. A new cell opens each day; the nine locks show the cells you are out of.
 */
@Composable
fun DungeonRoom(onBack: () -> Unit) {
    val context = LocalContext.current
    remember { Dungeon.load(context); true }
    /** The cell that was entered, kept until it is left: at midnight today's cell becomes another one. */
    var playing by rememberSaveable { mutableStateOf<String?>(null) }
    val entered = playing?.let { id -> Dungeon.cells.firstOrNull { it.id == id } }
    if (entered != null) {
        DungeonCellScreen(entered, onLeave = { playing = null })
        return
    }
    val cell = Dungeon.today()
    val escaped = Dungeon.escapedToday()
    CastleRoom("The Dungeon", "room-dungeon-film", R.drawable.portal_dungeon, "dungeon", "dungeon-close", onBack) {
        Text(
            "You start in a losing spot. Save the game to escape. A new cell opens each day.",
            style = Type.small.copy(fontSize = 14.sp, lineHeight = 20.sp, color = Castle.ink2), textAlign = TextAlign.Center,
            modifier = Modifier.fillMaxWidth().padding(top = 4.dp, bottom = 16.dp),
        )
        Column(Modifier.fillMaxWidth().castleCard(padding = 18.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Lock(open = escaped, color = Castle.gold, modifier = Modifier.size(18.dp))
                Spacer(Modifier.width(8.dp))
                Text(
                    "TODAY'S CELL · ${Dungeon.number(cell)} · ${cell.levelName}",
                    style = Type.small.copy(fontSize = 10.5.sp, fontWeight = FontWeight.Bold, letterSpacing = 1.4.sp, color = Castle.gold), maxLines = 1,
                    modifier = Modifier.testTag("dungeon-today"),
                )
            }
            Text(cell.title, style = Type.title.copy(fontSize = 24.sp, fontWeight = FontWeight.Normal, color = Castle.ink))
            Text(
                if (escaped) "You escaped today. A new cell opens tomorrow."
                else "Play ${cell.sideName}. Hold on for ${cell.hold} good moves and the door opens.",
                style = Type.small.copy(fontSize = 14.sp, lineHeight = 20.sp, color = Castle.ink2),
            )
            if (escaped) {
                val pill = RoundedCornerShape(50)
                Box(
                    Modifier.fillMaxWidth().height(50.dp).clip(pill).background(Color.White.copy(alpha = 0.06f)).border(0.75.dp, Castle.edge, pill)
                        .clickable { playing = cell.id }.testTag("dungeon-enter"),
                    contentAlignment = Alignment.Center,
                ) { Text("Play it again", style = Type.button.copy(color = Castle.ink)) }
            } else {
                GoldButton("Enter the cell", modifier = Modifier.fillMaxWidth().testTag("dungeon-enter")) { playing = cell.id }
            }
        }
        CastleTitle("The cells")
        val out = Dungeon.escapedCells
        Column(Modifier.fillMaxWidth().castleCard(padding = 14.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Row {
                for (each in Dungeon.cells) {
                    Box(Modifier.weight(1f), contentAlignment = Alignment.Center) {
                        Lock(open = each.id in out, color = if (each.id in out) Castle.gold else Castle.ink2.copy(alpha = 0.45f), modifier = Modifier.size(19.dp))
                    }
                }
            }
            Text(
                "${Dungeon.cells.count { it.id in out }} of ${Dungeon.cells.size} cells escaped",
                style = Type.small.copy(fontSize = 13.sp, fontWeight = FontWeight.SemiBold, color = Castle.ink2),
                modifier = Modifier.testTag("dungeon-count"),
            )
        }
    }
}

private enum class CellPhase { PLAYING, THINKING, ESCAPED }

/**
 * Inside a cell: the endgame on the board, your side to move. Each good move counts toward the
 * door; a move that gives the draw away is named, explained and taken back. The jailer answers
 * with the tablebase's best move (or the engine's, with no signal).
 */
@Composable
private fun DungeonCellScreen(cell: DungeonCell, onLeave: () -> Unit) {
    BackHandler(onBack = onLeave)
    val context = LocalContext.current
    val engine = remember { Engines.get(context) }
    val sounds = remember { Sounds(context) }
    val scope = rememberCoroutineScope()
    var game by remember { mutableStateOf(Game(Position.fromFen(cell.fen) ?: Position.start())) }
    var version by remember { mutableIntStateOf(0) }
    var phase by remember { mutableStateOf(CellPhase.PLAYING) }
    var held by remember { mutableIntStateOf(0) }
    var message by remember { mutableStateOf(cell.idea) }
    var wrong by remember { mutableStateOf(false) }

    @Suppress("UNUSED_VARIABLE") val tick = version
    val position = game.position

    fun escape() {
        phase = CellPhase.ESCAPED
        wrong = false
        message = "You held it. The door swings open."
        Dungeon.markEscaped(cell)
        sounds.playEnd(true)
        com.chessgamekiller.app.Progress.markActiveDay()
    }

    fun restart(saying: String) {
        game = Game(Position.fromFen(cell.fen) ?: Position.start())
        held = 0; wrong = true; message = saying; phase = CellPhase.PLAYING; version++
    }

    fun play(move: Move) {
        if (phase != CellPhase.PLAYING || position.whiteToMove != cell.white) return
        val before = game.position
        val played = runCatching { game.play(move) }.getOrNull() ?: return
        sounds.playMove(played.san)
        version++
        phase = CellPhase.THINKING
        scope.launch {
            // A move that ends the game can only end it level: the draw is held for good.
            if (game.isOver) { escape(); return@launch }
            val after = game.position
            val word = Tablebase.ask(after.fen)
            var reply = word?.best
            val slip = if (word != null) Dungeon.givesItAway(word.category) else {
                // No signal: the engine on the phone judges, against its own score before the move.
                val then = engine.analyze(before.fen, 16, 1, 1200).firstOrNull()?.eval?.sortValue ?: 0
                val now = engine.analyze(after.fen, 16, 1, 1200).firstOrNull()
                reply = now?.moves?.firstOrNull()
                Dungeon.looksGivenAway(then, -(now?.eval?.sortValue ?: 0))
            }
            if (slip) {
                wrong = true
                message = "${played.san} loses. ${cell.tip}"
                delay(1500)
                game.undo(); version++
                phase = CellPhase.PLAYING
                return@launch
            }
            held += 1
            wrong = false
            if (held >= cell.hold) { escape(); return@launch }
            message = listOf("Good. That holds.", "Yes. Still a draw.", "Right. Keep going.", "That holds the line.")[held % 4]
            delay(350)
            val answer = reply ?: engine.chooseMove(after.fen, 20, null, 600)
            val answered = answer?.let { game.playUci(it) }
            if (answered == null) { restart("The jailer lost his place. The cell starts again."); return@launch }
            sounds.playMove(answered.san)
            version++
            when {
                game.status == GameStatus.CHECKMATE -> { delay(900); restart("Checkmate. The cell starts again.") }
                game.isOver -> escape()
                else -> phase = CellPhase.PLAYING
            }
        }
    }

    Box(Modifier.fillMaxSize().background(Castle.stone).testTag("cell")) {
        Column(Modifier.fillMaxSize().statusBarsPadding().navigationBarsPadding().verticalScroll(rememberScrollState())) {
            Box(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 10.dp)) {
                Box(
                    Modifier.align(Alignment.CenterStart).size(40.dp).clip(CircleShape).background(Color.White.copy(alpha = 0.08f))
                        .border(0.75.dp, Color.White.copy(alpha = 0.22f), CircleShape).clickable(onClick = onLeave).testTag("cell-close"),
                    contentAlignment = Alignment.Center,
                ) { Text("✕", style = Type.button.copy(fontSize = 14.sp, color = Color.White.copy(alpha = 0.9f))) }
                Column(Modifier.align(Alignment.Center), horizontalAlignment = Alignment.CenterHorizontally) {
                    Text(
                        "CELL ${Dungeon.number(cell)}",
                        style = TextStyle(fontFamily = Fonts.carved, fontWeight = FontWeight.Bold, fontSize = 15.sp, letterSpacing = 4.sp, color = Castle.gold),
                    )
                    Text("${cell.sideName} to play and draw", style = Type.small.copy(fontSize = 12.sp, color = Castle.ink2))
                }
            }
            Column(Modifier.padding(horizontal = 16.dp).fillMaxWidth().castleCard(padding = 14.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Text(cell.title, style = Type.title.copy(fontSize = 20.sp, fontWeight = FontWeight.Normal, color = Castle.ink), modifier = Modifier.testTag("cell-title"))
                Text(
                    message,
                    style = Type.small.copy(fontSize = 13.5.sp, lineHeight = 19.sp, color = when { wrong -> Color(0xFFE39A6A); phase == CellPhase.ESCAPED -> Castle.gold; else -> Castle.ink2 }),
                    modifier = Modifier.testTag("cell-message"),
                )
            }
            Spacer(Modifier.height(12.dp))
            com.chessgamekiller.app.ui.GameBoard(
                position = position,
                flipped = !cell.white,
                lastMove = game.lastMove,
                interactive = phase == CellPhase.PLAYING && position.whiteToMove == cell.white,
                onMove = ::play,
            )
            // The door: one bead for each good move it takes.
            Row(Modifier.fillMaxWidth().padding(top = 14.dp), horizontalArrangement = Arrangement.spacedBy(6.dp, Alignment.CenterHorizontally), verticalAlignment = Alignment.CenterVertically) {
                repeat(cell.hold) { i ->
                    val on = i < held || phase == CellPhase.ESCAPED
                    Box(Modifier.size(9.dp).clip(CircleShape).background(if (on) Castle.gold else Color.White.copy(alpha = 0.14f)))
                }
            }
            Text(
                if (phase == CellPhase.ESCAPED) "Escaped" else "Held $held of ${cell.hold}",
                style = Type.small.copy(fontSize = 13.sp, fontWeight = FontWeight.SemiBold, color = if (phase == CellPhase.ESCAPED) Castle.gold else Castle.ink2),
                textAlign = TextAlign.Center, modifier = Modifier.fillMaxWidth().padding(top = 8.dp).testTag("cell-held"),
            )
            if (phase == CellPhase.ESCAPED) {
                GoldButton("Leave the cell", modifier = Modifier.padding(horizontal = 16.dp).padding(top = 16.dp).fillMaxWidth().testTag("cell-leave"), onClick = onLeave)
            }
            Spacer(Modifier.height(20.dp))
        }
    }
}
