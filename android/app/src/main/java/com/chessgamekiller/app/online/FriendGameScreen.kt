package com.chessgamekiller.app.online

import android.content.Intent
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.DragHandle
import androidx.compose.material.icons.filled.MoreVert
import androidx.compose.material.icons.filled.Repeat
import androidx.compose.material.icons.outlined.ChatBubbleOutline
import androidx.compose.material.icons.outlined.Flag
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import com.chessgamekiller.app.Sounds
import com.chessgamekiller.app.ui.ChessBoard
import com.chessgamekiller.app.ui.Edge
import com.chessgamekiller.app.ui.GoldButton
import com.chessgamekiller.app.ui.KnightGlyph
import com.chessgamekiller.app.ui.Palette
import com.chessgamekiller.app.ui.QuietButton
import com.chessgamekiller.app.ui.RoomLight
import com.chessgamekiller.app.ui.Type
import com.chessgamekiller.app.ui.card
import com.chessgamekiller.app.ui.polishedEdge
import com.chessgamekiller.chess.Move
import com.chessgamekiller.chess.Position
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/**
 * A game against a person, on the same server as the iPhone: live moves both ways, clocks, a draw
 * offer, resign, chat and a rematch. Fair play as on the iPhone: no hints or analysis until it's over.
 */
@Composable
fun FriendGameScreen(
    code: String, onExit: () -> Unit, onOpen: (String) -> Unit, onAnalyze: (String) -> Unit,
    /** Review game, once it is over: opens the kept game in Rewind, by its id. */
    onReview: ((String) -> Unit)? = null,
) {
    val context = LocalContext.current
    val sounds = remember { Sounds(context) }
    val scope = rememberCoroutineScope()
    val ticket = remember(code) { Online.ticket(code) }
    if (ticket == null) {
        LaunchedEffect(Unit) { onExit() }
        return
    }
    val seat = ticket.seat
    val them = other(seat)

    var state by remember(code) { mutableStateOf<GameState?>(null) }
    /** A move shown at once while the server checks it. */
    var pending by remember(code) { mutableStateOf<Move?>(null) }
    /** A move set down but not sent yet: the gold Play bar asks first (You > Confirm moves). */
    var held by remember(code) { mutableStateOf<Move?>(null) }
    var connected by remember(code) { mutableStateOf(false) }
    var ended by remember(code) { mutableStateOf<String?>(null) }
    var note by remember(code) { mutableStateOf<String?>(null) }
    var error by remember(code) { mutableStateOf<String?>(null) }
    var confirmResign by remember { mutableStateOf(false) }
    var chatOpen by remember { mutableStateOf(false) }
    /** The More menu: report the other player, or block them (the store rules ask for both). */
    var menuOpen by remember { mutableStateOf(false) }
    /** A report or a block waiting on its yes: "report_name", "report_cheating", "report_chat" or "block". */
    var confirming by remember { mutableStateOf<String?>(null) }
    var reported by remember(code) { mutableStateOf(setOf<String>()) }
    /** You blocked the other player in this game: their chat is hidden. */
    val blocked = Online.isBlocked(code)
    var lastSeenChat by remember(code) { mutableLongStateOf(0L) }
    var tick by remember { mutableLongStateOf(System.currentTimeMillis()) }

    /** A checkmate's ending by torchlight, as against the rivals. */
    var finale by remember { mutableStateOf<com.chessgamekiller.app.game.TorchFinale?>(null) }
    var finaleWon by remember { mutableStateOf<Boolean?>(null) }

    fun take(next: GameState) {
        val before = state
        if (before != null && next.moves.size < before.moves.size && next.code == before.code) return
        // Their move: the sound of it.
        if (before != null && next.moves.size > before.moves.size && next.moves.size % 2 == (if (them == "white") 1 else 0)) {
            next.san.lastOrNull()?.let { sounds.playMove(it) }
        }
        if (before != null && !before.over && next.over) {
            val won = if (next.winner == null) null else next.winner == seat
            val torch = Position.fromFen(next.fen)
                ?.takeIf { it.inCheck && it.legalMoves().isEmpty() }
                ?.let { com.chessgamekiller.app.game.TorchFinale.of(it, com.chessgamekiller.chess.GameStatus.CHECKMATE, playWhite = seat == "white") }
            if (torch != null) {
                finale = torch; finaleWon = won
                sounds.playHorn()
            } else sounds.playEnd(won)
        }
        // The game moved on under a move still in the hand: put it back.
        if (before == null || next.moves.size != before.moves.size || next.over) held = null
        state = next
        pending = null
        Online.update(next)
        // Both asked for a rematch: the server made the new game, and this seat's token works there.
        Online.takeRematch(next)?.let(onOpen)
    }

    suspend fun reload() {
        runCatching { PlayServer.join(code, Online.shownName, Online.player, ticket.token) }
            .onSuccess { t -> t.game?.let(::take) }
            .onFailure { e ->
                if ((e as? PlayError)?.status == 401 || (e as? PlayError)?.status == 404) ended = "refused"
                else runCatching { PlayServer.game(code, ticket.token) }.onSuccess(::take).onFailure { error = it.message }
            }
    }

    // The live line, and a check every 3 s while it's down.
    DisposableEffect(code) {
        val live = LiveGame(
            code, ticket.token,
            onState = ::take,
            onNotice = { n ->
                note = when (n.kind) {
                    "joined" -> "Your friend sat down. Game on."
                    "draw_offer" -> "They offer a draw."
                    "draw_declined" -> "They said no to a draw."
                    "rematch_offer" -> "They want a rematch."
                    "away" -> "They left the game."
                    "back" -> "They're back."
                    "screenshot" -> "They took a screenshot."
                    "chat" -> null
                    else -> null
                } ?: note
            },
            onConnected = { connected = it },
            onEnd = { ended = it },
        )
        live.start()
        onDispose { live.stop() }
    }
    LaunchedEffect(code) {
        reload()
        while (true) {
            delay(3000)
            if (!connected && ended == null) runCatching { PlayServer.game(code, ticket.token) }.onSuccess(::take)
        }
    }
    // The clocks tick.
    LaunchedEffect(code) { while (true) { delay(250); tick = System.currentTimeMillis() } }

    // Away and back: the other side sees when you put the app down.
    val owner = LocalLifecycleOwner.current
    DisposableEffect(owner, code) {
        val observer = LifecycleEventObserver { _, event ->
            val type = when (event) { Lifecycle.Event.ON_STOP -> "away"; Lifecycle.Event.ON_START -> "back"; else -> null }
            if (type != null && state?.over == false && state?.waiting == false) {
                scope.launch { runCatching { PlayServer.act(code, type, ticket.token) } }
            }
        }
        owner.lifecycle.addObserver(observer)
        onDispose { owner.lifecycle.removeObserver(observer) }
    }

    fun act(type: String, text: String? = null) {
        scope.launch {
            runCatching { PlayServer.act(code, type, ticket.token, text) }
                .onSuccess(::take)
                .onFailure { e -> error = e.message; (e as? PlayError)?.game?.let(::take) }
        }
    }

    /** A report, a block or an unblock: sent to the server, then said back in the note under the board. */
    fun safety(type: String) {
        val name = state?.seat(them)?.name ?: "Your friend"
        scope.launch {
            runCatching { PlayServer.act(code, type, ticket.token) }
                .onSuccess { next ->
                    take(next)
                    error = null
                    when (type) {
                        "block" -> { Online.setBlocked(code, true); chatOpen = false; note = "$name is blocked." }
                        "unblock" -> { Online.setBlocked(code, false); lastSeenChat = System.currentTimeMillis(); note = "$name is unblocked." }
                        else -> {
                            reported = reported + type
                            note = when (type) {
                                "report_name" -> "Thanks. The name is hidden and we'll take a look."
                                "report_chat" -> "Thanks. We'll read the chat and take a look."
                                else -> "Thanks. We'll take a look at this game."
                            }
                        }
                    }
                }
                .onFailure { e -> error = e.message }
        }
    }

    val s = state
    val inHand = pending ?: held
    val shownFen = remember(s?.fen, inHand) {
        val base = s?.let { Position.fromFen(it.fen) }
        if (base != null && inHand != null) runCatching { base.play(inHand).fen }.getOrNull() ?: base.fen else base?.fen
    }
    val position = shownFen?.let { Position.fromFen(it) } ?: Position.start()
    val myTurn = s != null && s.status == "active" && s.turn == seat && pending == null
    val lastMove = inHand ?: s?.moves?.lastOrNull()?.let { Move.fromUci(it) }
    /** "Nf3", for the Play bar. */
    val heldSan = held?.let { m -> s?.let { Position.fromFen(it.fen) }?.let { runCatching { it.san(m) }.getOrNull() } }

    fun send(legal: Move) {
        val now = state ?: return
        held = null
        pending = legal
        error = null
        scope.launch {
            runCatching { PlayServer.move(code, legal.uci, now.moves.size, ticket.token) }
                .onSuccess(::take)
                .onFailure { e ->
                    pending = null
                    val pe = e as? PlayError
                    pe?.game?.let(::take)
                    if (pe?.code != "stale") error = e.message
                }
        }
    }

    fun play(move: Move) {
        val now = state ?: return
        if (!myTurn || held != null) return
        val base = Position.fromFen(now.fen) ?: return
        val legal = base.normalize(move)
        if (!base.isLegal(legal)) return
        sounds.playMove(base.san(legal))
        // Confirm moves, as on the iPhone: asked in games against people, never in Blitz or Bullet.
        if (com.chessgamekiller.app.Progress.confirmMoves && !isQuickGame(now.clock)) held = legal else send(legal)
    }

    BackHandler { onExit() }

    val unread = if (blocked) 0 else s?.chat?.count { it.seat == them && it.at > lastSeenChat } ?: 0
    /** Flip turns the board round for a look from the other side. */
    var turned by remember(code) { mutableStateOf(false) }

    Box(Modifier.fillMaxSize().background(Palette.night).testTag("friend-game")) {
        RoomLight(Modifier.fillMaxWidth().height(300.dp))
        Column(Modifier.fillMaxSize().statusBarsPadding().navigationBarsPadding()) {
            // The top bar, as on the iPhone: a round glass cross, "vs Chris", and the clock in words.
            Box(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 8.dp)) {
                Box(
                    Modifier.size(40.dp).glass(CircleShape).clickable(onClickLabel = "Back", onClick = onExit).testTag("friend-back"),
                    contentAlignment = Alignment.Center,
                ) { Icon(Icons.Filled.Close, contentDescription = "Back", tint = Palette.ink, modifier = Modifier.size(18.dp)) }
                // More: report or block, once someone sits across the board.
                if (s != null && !s.waiting && s.reason != "cancelled") {
                    val theirName = s.seat(them).name ?: "your friend"
                    Box(Modifier.align(Alignment.CenterEnd)) {
                        Box(
                            Modifier.size(40.dp).glass(CircleShape).clickable(onClickLabel = "More") { menuOpen = true }.testTag("friend-more"),
                            contentAlignment = Alignment.Center,
                        ) { Icon(Icons.Filled.MoreVert, contentDescription = "More", tint = Palette.ink, modifier = Modifier.size(18.dp)) }
                        DropdownMenu(expanded = menuOpen, onDismissRequest = { menuOpen = false }, containerColor = Palette.card) {
                            Text("REPORT ${theirName.uppercase()}", style = Type.label, modifier = Modifier.padding(horizontal = 12.dp, vertical = 6.dp))
                            for ((type, title, done) in listOf(
                                Triple("report_name", "Offensive name", "Name reported"),
                                Triple("report_cheating", "Cheating", "Cheating reported"),
                                Triple("report_chat", "Offensive chat", "Chat reported"),
                            )) {
                                DropdownMenuItem(
                                    text = { Text(if (type in reported) done else title, style = Type.body) },
                                    enabled = type !in reported,
                                    onClick = { menuOpen = false; confirming = type },
                                    modifier = Modifier.testTag("friend-$type"),
                                )
                            }
                            if (blocked) {
                                DropdownMenuItem(
                                    text = { Text("Unblock $theirName", style = Type.body) },
                                    onClick = { menuOpen = false; safety("unblock") },
                                    modifier = Modifier.testTag("friend-unblock"),
                                )
                            } else {
                                DropdownMenuItem(
                                    text = { Text("Block $theirName", style = Type.body.copy(color = Palette.bad)) },
                                    onClick = { menuOpen = false; confirming = "block" },
                                    modifier = Modifier.testTag("friend-block"),
                                )
                            }
                        }
                    }
                }
                Column(Modifier.align(Alignment.Center).padding(horizontal = 56.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                    Text(
                        when {
                            s == null || s.waiting -> if (s?.online == true) "Online game" else "Friend game"
                            else -> "vs ${s?.seat(them)?.name ?: "your friend"}"
                        },
                        style = Type.heading.copy(fontSize = 19.sp), maxLines = 1,
                    )
                    Text(
                        if (!connected && s?.over == false) "Reconnecting" else s?.let { describeClock(it) } ?: "",
                        style = Type.small.copy(fontSize = 12.sp, color = Palette.inkFaint), maxLines = 1,
                    )
                }
            }

            Column(Modifier.weight(1f).verticalScroll(rememberScrollState())) {
                Text(
                    statusLine(s, seat, pending != null, ended),
                    style = Type.heading.copy(fontSize = 16.sp, color = if (myTurn || s?.over == true) Palette.gold else Palette.inkSoft, textAlign = TextAlign.Center),
                    modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp).padding(bottom = 4.dp).testTag("friend-status"),
                )

                if (s != null && s.waiting) {
                    WaitingCard(s, onShare = {
                        val link = "$PLAY_SERVER/c/${s.code}"
                        val send = Intent(Intent.ACTION_SEND).setType("text/plain")
                            .putExtra(Intent.EXTRA_TEXT, "Play me at chess in Beauty of Chess: $link")
                        context.startActivity(Intent.createChooser(send, "Send your challenge"))
                    }, onCancel = { act("cancel") })
                }

                Plate(s, them, tick, seat = seat)
                Box {
                    com.chessgamekiller.app.game.TorchStage(
                        finale = finale,
                        flipped = (seat == "black") != turned,
                        modifier = Modifier.padding(horizontal = 6.dp),
                        onDone = {
                            if (finale != null) {
                                finale = null
                                sounds.playEnd(finaleWon)
                            }
                        },
                    ) {
                        com.chessgamekiller.app.ui.GameBoard(
                            position = position,
                            flipped = (seat == "black") != turned,
                            lastMove = lastMove,
                            interactive = myTurn && held == null,
                            onMove = ::play,
                        )
                    }
                    // A tap on the board takes the move in your hand back.
                    if (held != null) Box(Modifier.matchParentSize().clickable(remember { MutableInteractionSource() }, null) { held = null }.testTag("confirm-board"))
                }
                Box {
                    Plate(s, seat, tick, seat = seat)
                    if (held != null) PlayMoveBar(heldSan ?: "this move", onPlay = { held?.let(::send) }, onTakeBack = { held = null }, modifier = Modifier.matchParentSize())
                }

                // The moves in a glass pill, beside the Tilted / Flat switch.
                val pill = RoundedCornerShape(50)
                Row(
                    Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 6.dp),
                    verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    Box(Modifier.weight(1f).height(38.dp).glass(pill, Edge.PILL), contentAlignment = Alignment.CenterStart) {
                        Text(
                            s?.san?.chunked(2)?.mapIndexed { i, pair -> "${i + 1}. ${pair.joinToString(" ")}" }?.joinToString("  ")?.ifEmpty { null }
                                ?: if (seat == "white") "You have White. Tap a piece, then its square." else "You have Black.",
                            style = Type.small.copy(fontSize = 13.sp), maxLines = 1,
                            modifier = Modifier.horizontalScroll(rememberScrollState(), reverseScrolling = true)
                                .padding(horizontal = 14.dp).testTag("friend-moves"),
                        )
                    }
                    Row(Modifier.height(38.dp).glass(pill, Edge.PILL).padding(3.dp)) {
                        Segment("3D", com.chessgamekiller.app.Progress.tilted, "friend-tilted") { com.chessgamekiller.app.Progress.chooseTilted(true) }
                        Segment("Flat", !com.chessgamekiller.app.Progress.tilted, "friend-flat") { com.chessgamekiller.app.Progress.chooseTilted(false) }
                    }
                }

                (error ?: note)?.let {
                    Text(it, style = Type.small.copy(color = if (error != null) Palette.bad else Palette.gold),
                        modifier = Modifier.padding(horizontal = 18.dp, vertical = 4.dp).testTag("friend-note"))
                }
                Spacer(Modifier.height(8.dp))
            }

            // The foot of the screen stays put: the end of the game, or the glass bar.
            if (s != null && s.over) {
                // The finished game goes to Your games at once, with no grades; Leo reads your side of it while this screen is open.
                var keptId by remember(code) { mutableStateOf<String?>(null) }
                LaunchedEffect(code, s.moves.size) {
                    keptId = com.chessgamekiller.app.games.PeopleGames.keep(context, s, seat)?.id
                    if (keptId != null) com.chessgamekiller.app.games.QuietGrader.run(com.chessgamekiller.app.engine.Engines.get(context))
                }
                Column(Modifier.padding(horizontal = 16.dp, vertical = 10.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    val asked = s.rematchBy
                    // A rematch already made (while this phone was elsewhere) is opened, not asked for again.
                    val made = s.rematchCode?.takeIf { Online.ticket(it) != null }
                    GoldButton(
                        when { made != null -> "Open the rematch"; asked == null -> "Rematch"; asked == seat -> "Waiting for them…"; else -> "Accept the rematch" },
                        enabled = made != null || (asked != seat && s.reason != "cancelled"),
                        modifier = Modifier.fillMaxWidth().testTag("friend-rematch"),
                    ) { if (made != null) onOpen(made) else act("rematch") }
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        QuietButton("Look it over", modifier = Modifier.weight(1f).testTag("friend-analyze")) { onAnalyze(s.fen) }
                        QuietButton(if (unread > 0) "Chat ($unread)" else "Chat", enabled = s.reason != "cancelled" && !blocked, modifier = Modifier.weight(1f).testTag("friend-chat")) {
                            chatOpen = true; lastSeenChat = System.currentTimeMillis()
                        }
                    }
                    val kept = keptId
                    if (kept != null && onReview != null) {
                        QuietButton("Review game", modifier = Modifier.fillMaxWidth().testTag("friend-review")) { onReview(kept) }
                    }
                }
            } else if (s != null && !s.waiting) {
                val offered = s.drawOffer
                if (offered == them) {
                    Row(
                        Modifier.fillMaxWidth().padding(horizontal = 16.dp).padding(top = 6.dp),
                        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp),
                    ) {
                        GoldButton("Accept draw", modifier = Modifier.weight(1f).testTag("friend-accept-draw")) { act("accept_draw") }
                        QuietButton("No", modifier = Modifier.weight(0.6f).testTag("friend-decline-draw")) { act("decline_draw") }
                    }
                }
                Row(
                    Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 10.dp).glass(RoundedCornerShape(24.dp)).padding(horizontal = 6.dp, vertical = 4.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    BarItem(
                        if (offered == seat) "Offered" else "Draw", Icons.Filled.DragHandle, "friend-draw", Modifier.weight(1f),
                        enabled = offered == null && s.moves.size >= 2,
                    ) { act("offer_draw") }
                    BarItem(if (s.moves.size < 2) "Abort" else "Resign", Icons.Outlined.Flag, "friend-resign", Modifier.weight(1f)) {
                        if (s.moves.size < 2) act("abort") else confirmResign = true
                    }
                    BarItem("Chat", Icons.Outlined.ChatBubbleOutline, "friend-chat", Modifier.weight(1f), enabled = !blocked, dot = unread > 0) {
                        chatOpen = true; lastSeenChat = System.currentTimeMillis()
                    }
                    BarItem("Flip", Icons.Filled.Repeat, "friend-flip", Modifier.weight(1f)) { turned = !turned }
                }
            }
        }
    }

    if (confirmResign) {
        AlertDialog(
            onDismissRequest = { confirmResign = false },
            containerColor = Palette.card,
            title = { Text("Resign this game?", style = Type.heading) },
            text = { Text("${s?.seat(them)?.name ?: "Your friend"} takes the win.", style = Type.body) },
            confirmButton = { QuietButton("Resign", modifier = Modifier.testTag("friend-resign-confirm")) { confirmResign = false; act("resign") } },
            dismissButton = { QuietButton("Keep playing") { confirmResign = false } },
        )
    }

    confirming?.let { type ->
        val theirName = s?.seat(them)?.name ?: "your friend"
        val (title, words, yes) = when (type) {
            "report_name" -> Triple("Report $theirName's name?", "Their name is hidden from now on, and we'll take a look.", "Report name")
            "report_cheating" -> Triple("Report $theirName for cheating?", "We'll take a look at this game.", "Report cheating")
            "report_chat" -> Triple("Report $theirName's chat?", "The recent messages in this game are sent to us to read.", "Report chat")
            else -> Triple(
                "Block $theirName?",
                "Their messages are hidden. They can't challenge you, find you, or be matched with you online. You can unblock them from this menu.",
                "Block",
            )
        }
        AlertDialog(
            onDismissRequest = { confirming = null },
            containerColor = Palette.card,
            title = { Text(title, style = Type.heading) },
            text = { Text(words, style = Type.body) },
            confirmButton = { QuietButton(yes, modifier = Modifier.testTag("friend-safety-confirm")) { confirming = null; safety(type) } },
            dismissButton = { QuietButton("Cancel") { confirming = null } },
        )
    }

    if (chatOpen && s != null && !blocked) {
        ChatSheet(s, seat, lines = visibleChat(s.chat, seat, blocked), onSend = { act("chat", it) }, onClose = { chatOpen = false; lastSeenChat = System.currentTimeMillis() })
    }
}

private fun statusLine(s: GameState?, seat: String, sending: Boolean, ended: String?): String = when {
    ended == "elsewhere" -> "Open on another phone"
    ended == "refused" -> "This game isn't yours"
    s == null -> "Loading…"
    s.waiting -> "Waiting for your friend"
    s.over -> resultWords(s, seat) ?: "Game over"
    sending -> "Sending…"
    s.turn == seat -> "Your move"
    else -> "Their move"
}

/** A player's line by the board: name, rating in online games, here or not, and the clock. */
/** Blitz and Bullet go without the Play bar: there is no time to press twice (iPhone, 2026-11-28). */
fun isQuickGame(clock: Clock?): Boolean = clock != null && clock.initial + 40 * clock.increment < 480

/**
 * The gold bar over your plate while a move is in your hand, as on the iPhone (PlayMoveBar):
 * ✕ takes it back, "Play Nf3" ✓ sends it.
 */
@Composable
private fun PlayMoveBar(san: String, onPlay: () -> Unit, onTakeBack: () -> Unit, modifier: Modifier = Modifier) {
    val shape = RoundedCornerShape(50)
    Row(
        modifier.background(Palette.night).padding(horizontal = 16.dp, vertical = 6.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Box(
            Modifier.size(46.dp).clip(CircleShape).border(1.dp, Palette.gold.copy(alpha = 0.55f), CircleShape).clickable(onClickLabel = "Take it back", onClick = onTakeBack).testTag("confirm-cancel"),
            contentAlignment = Alignment.Center,
        ) { Icon(Icons.Filled.Close, contentDescription = "Take it back", tint = Palette.ink, modifier = Modifier.size(20.dp)) }
        Row(
            Modifier.weight(1f).height(46.dp).clip(shape)
                .background(Brush.verticalGradient(listOf(Palette.goldTop, Palette.goldFoot)))
                .border(1.dp, Brush.verticalGradient(listOf(Color.White.copy(alpha = 0.6f), Palette.goldRim)), shape)
                .clickable(onClick = onPlay)
                .testTag("confirm-play"),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.Center,
        ) {
            Text("Play $san", style = Type.button.copy(color = Palette.onMetal))
            Spacer(Modifier.width(8.dp))
            Icon(Icons.Filled.Check, contentDescription = null, tint = Palette.onMetal, modifier = Modifier.size(20.dp))
        }
    }
}

/** The pane of smoked glass every part of this screen sits on. */
private fun Modifier.glass(shape: Shape, edge: Edge = Edge.GLASS): Modifier =
    this
        .shadow(10.dp, shape, ambientColor = Color.Black.copy(alpha = if (Palette.dark) 0.5f else 0.12f), spotColor = Color.Black.copy(alpha = if (Palette.dark) 0.5f else 0.12f))
        .clip(shape)
        .background(Palette.glass)
        .polishedEdge(shape, edge)

/** One side of the Tilted / Flat switch. */
@Composable
private fun Segment(text: String, on: Boolean, tag: String, onClick: () -> Unit) {
    val shape = RoundedCornerShape(50)
    Box(
        Modifier.fillMaxHeight().clip(shape)
            .background(if (on) Palette.gold.copy(alpha = 0.2f) else Color.Transparent)
            .border(0.6.dp, if (on) Palette.gold.copy(alpha = 0.55f) else Color.Transparent, shape)
            .clickable(onClick = onClick).padding(horizontal = 12.dp).testTag(tag),
        contentAlignment = Alignment.Center,
    ) {
        Text(text, style = Type.small.copy(fontSize = 12.5.sp, fontWeight = if (on) FontWeight.Bold else FontWeight.Medium, color = if (on) Palette.ink else Palette.inkFaint))
    }
}

/** A button in the glass bar at the foot: a line drawing over one word. */
@Composable
private fun BarItem(title: String, icon: ImageVector, tag: String, modifier: Modifier = Modifier, enabled: Boolean = true, dot: Boolean = false, onClick: () -> Unit) {
    val ink = if (enabled) Palette.ink else Palette.ink.copy(alpha = 0.3f)
    Column(
        modifier.clip(RoundedCornerShape(16.dp)).clickable(enabled = enabled, onClick = onClick).padding(vertical = 8.dp).testTag(tag),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Box {
            Icon(icon, contentDescription = null, tint = ink, modifier = Modifier.size(22.dp))
            if (dot) Box(Modifier.align(Alignment.TopEnd).size(8.dp).clip(CircleShape).background(Palette.gold))
        }
        Text(title, style = Type.small.copy(fontSize = 11.5.sp, fontWeight = FontWeight.Medium, color = ink), maxLines = 1, modifier = Modifier.padding(top = 3.dp))
    }
}

/** A player's glass card by the board: a seal, the name, a gold "To move" chip on the side to move, and the clock. */
@Composable
private fun Plate(s: GameState?, side: String, tick: Long, seat: String) {
    val you = side == seat
    val info = s?.seat(side)
    val toMove = s != null && s.status == "active" && s.turn == side
    val shape = RoundedCornerShape(20.dp)
    Row(
        Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 6.dp).glass(shape).padding(horizontal = 12.dp, vertical = 9.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        // A portrait when there is one: your own (photo or Vault), or the Vault picture your friend's phone named.
        val theirs = if (you) null else com.chessgamekiller.app.you.VaultPortrait.named(info?.portrait)
        val mine = you && com.chessgamekiller.app.you.Portraits.isSet
        if (mine) com.chessgamekiller.app.you.MyPortraitCoin(40.dp, Modifier.testTag("plate-portrait-you")) {}
        else if (theirs != null) com.chessgamekiller.app.you.PortraitCoin(theirs, 40.dp, Modifier.testTag("plate-portrait-friend"))
        // The seal: dark wax in a double gold ring, with the player's letter pressed in.
        else Box(
            Modifier.size(40.dp).clip(CircleShape)
                .background(Brush.radialGradient(listOf(Color(0xFF2B2219), Color(0xFF0D0B09))))
                .border(1.3.dp, Brush.verticalGradient(listOf(Palette.goldTop, Palette.goldFoot)), CircleShape)
                .padding(3.5.dp)
                .border(0.6.dp, Color(0xFFE8C27A).copy(alpha = 0.5f), CircleShape),
            contentAlignment = Alignment.Center,
        ) {
            if (you && info?.name == null) KnightGlyph(Modifier.size(14.dp, 18.dp), ink = Color(0xFFE8C27A), detail = Color(0xFF2B2219))
            else Text((info?.name ?: "?").take(1).uppercase(), style = Type.heading.copy(fontSize = 16.sp, color = Color(0xFFE8C27A)))
        }
        Spacer(Modifier.width(11.dp))
        Column(Modifier.weight(1f)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(if (you) "You" else info?.name ?: "Your friend", style = Type.heading.copy(fontSize = 17.sp), maxLines = 1)
                if (!you && info?.seated == true) {
                    Spacer(Modifier.width(6.dp))
                    Box(Modifier.size(7.dp).clip(CircleShape).background(if (info.online) Palette.good else Palette.inkFaint))
                }
            }
            val rating = s?.ratings?.get(side)
            val ratingWords = rating?.let { r -> "Rating ${r.after ?: r.rating}" + (r.change?.let { c -> if (c >= 0) " (+$c)" else " ($c)" } ?: "") }
            Row(Modifier.padding(top = 2.dp), verticalAlignment = Alignment.CenterVertically) {
                if (toMove) {
                    Text(
                        "To move",
                        style = Type.small.copy(fontSize = 11.sp, fontWeight = FontWeight.Bold, color = Palette.onMetal),
                        modifier = Modifier.clip(RoundedCornerShape(50))
                            .background(Brush.verticalGradient(listOf(Palette.goldTop, Palette.goldFoot)))
                            .padding(horizontal = 9.dp, vertical = 2.5.dp),
                    )
                    if (ratingWords != null) Spacer(Modifier.width(8.dp))
                }
                Text(
                    listOfNotNull(if (toMove) null else side.replaceFirstChar { it.uppercase() }, ratingWords).joinToString(" · "),
                    style = Type.small.copy(fontSize = 12.sp), maxLines = 1,
                )
            }
        }
        val left = s?.timeLeft(side, tick)
        if (left != null) {
            val running = s.running == side && !s.over
            Text(
                clockText(left),
                style = Type.button.copy(fontSize = 20.sp, color = if (running) Palette.onMetal else Palette.ink),
                modifier = Modifier.clip(RoundedCornerShape(12.dp))
                    .background(if (running) Brush.verticalGradient(listOf(Palette.goldTop, Palette.goldFoot)) else Brush.verticalGradient(listOf(Palette.ink.copy(alpha = 0.08f), Palette.ink.copy(alpha = 0.08f))))
                    .padding(horizontal = 12.dp, vertical = 6.dp)
                    .testTag(if (you) "clock-you" else "clock-them"),
            )
        } else if (s?.deadline != null && s.turn == side && !s.over) {
            val hours = ((s.deadline - (tick + (s.now - s.receivedAt))) / 3_600_000).coerceAtLeast(0)
            Text(if (hours >= 24) "${hours / 24}d left" else "${hours}h left", style = Type.small.copy(color = Palette.gold))
        }
    }
}

fun clockText(ms: Long): String {
    val total = (ms + 999) / 1000
    return if (total < 20 && ms < 20_000) "%d.%d".format(ms / 1000, (ms % 1000) / 100) else "%d:%02d".format(total / 60, total % 60)
}

@Composable
private fun WaitingCard(s: GameState, onShare: () -> Unit, onCancel: () -> Unit) {
    Column(Modifier.padding(16.dp).fillMaxWidth().card(padding = 18.dp, glow = Palette.gold).testTag("friend-waiting"), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Text("YOUR CHALLENGE", style = Type.label)
        Text(s.code, style = Type.title.copy(fontSize = 34.sp, letterSpacing = 4.sp), modifier = Modifier.testTag("friend-code"))
        Text("Your friend types this code in Beauty of Chess, or opens your link on an iPhone, an Android or a computer.", style = Type.small)
        GoldButton("Send the link", modifier = Modifier.fillMaxWidth().testTag("friend-share"), onClick = onShare)
        QuietButton("Take it back", modifier = Modifier.fillMaxWidth().testTag("friend-cancel"), onClick = onCancel)
    }
}

@Composable
private fun ChatSheet(s: GameState, seat: String, lines: List<ChatLine>, onSend: (String) -> Unit, onClose: () -> Unit) {
    var text by remember { mutableStateOf("") }
    AlertDialog(
        onDismissRequest = onClose,
        containerColor = Palette.card,
        title = { Text("Chat", style = Type.heading) },
        text = {
            Column(Modifier.imePadding(), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                if (lines.isEmpty()) Text("Say hello. Keep it friendly.", style = Type.small)
                for (line in lines.takeLast(12)) {
                    val mine = line.seat == seat
                    Text(
                        (if (mine) "You: " else "${s.seat(line.seat).name ?: "Friend"}: ") + line.text,
                        style = Type.body.copy(color = if (mine) Palette.gold else Palette.ink),
                    )
                }
                OutlinedTextField(
                    value = text, onValueChange = { text = it.take(200) },
                    placeholder = { Text("Message", style = Type.small) },
                    singleLine = true,
                    keyboardOptions = KeyboardOptions(imeAction = ImeAction.Send),
                    keyboardActions = KeyboardActions(onSend = { if (text.isNotBlank()) { onSend(text); text = "" } }),
                    colors = OutlinedTextFieldDefaults.colors(focusedBorderColor = Palette.gold, unfocusedBorderColor = Palette.line, focusedTextColor = Palette.ink, unfocusedTextColor = Palette.ink),
                    modifier = Modifier.fillMaxWidth().testTag("chat-input"),
                )
            }
        },
        confirmButton = { GoldButton("Send", enabled = text.isNotBlank(), modifier = Modifier.testTag("chat-send")) { onSend(text); text = "" } },
        dismissButton = { QuietButton("Close") { onClose() } },
    )
}

