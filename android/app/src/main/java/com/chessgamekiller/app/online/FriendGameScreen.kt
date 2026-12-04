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
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.Close
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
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
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import com.chessgamekiller.app.Sounds
import com.chessgamekiller.app.ui.ChessBoard
import com.chessgamekiller.app.ui.GoldButton
import com.chessgamekiller.app.ui.KnightGlyph
import com.chessgamekiller.app.ui.Palette
import com.chessgamekiller.app.ui.QuietButton
import com.chessgamekiller.app.ui.Type
import com.chessgamekiller.app.ui.card
import com.chessgamekiller.chess.Move
import com.chessgamekiller.chess.Position
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/**
 * A game against a person, on the same server as the iPhone: live moves both ways, clocks, a draw
 * offer, resign, chat and a rematch. Fair play as on the iPhone: no hints or analysis until it's over.
 */
@Composable
fun FriendGameScreen(code: String, onExit: () -> Unit, onOpen: (String) -> Unit, onAnalyze: (String) -> Unit) {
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
    var lastSeenChat by remember(code) { mutableLongStateOf(0L) }
    var tick by remember { mutableLongStateOf(System.currentTimeMillis()) }

    fun take(next: GameState) {
        val before = state
        if (before != null && next.moves.size < before.moves.size && next.code == before.code) return
        // Their move: the sound of it.
        if (before != null && next.moves.size > before.moves.size && next.moves.size % 2 == (if (them == "white") 1 else 0)) {
            next.san.lastOrNull()?.let { sounds.playMove(it) }
        }
        if (before != null && !before.over && next.over) {
            sounds.playEnd(if (next.winner == null) null else next.winner == seat)
        }
        // The game moved on under a move still in the hand: put it back.
        if (before == null || next.moves.size != before.moves.size || next.over) held = null
        state = next
        pending = null
        Online.update(next)
        // Both asked for a rematch: the server made the new game, and this seat's token works there.
        next.rematchCode?.let { newCode ->
            if (Online.ticket(newCode) == null) {
                Online.remember(Ticket(newCode, them, ticket.token, null))
                onOpen(newCode)
            }
        }
    }

    suspend fun reload() {
        runCatching { PlayServer.join(code, Online.shownName, Online.player, ticket.token) }
            .onSuccess { t -> t.game?.let(::take) }
            .onFailure { e ->
                if ((e as? PlayError)?.status == 401 || (e as? PlayError)?.status == 404) ended = "refused"
                else runCatching { PlayServer.game(code) }.onSuccess(::take).onFailure { error = it.message }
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
            if (!connected && ended == null) runCatching { PlayServer.game(code) }.onSuccess(::take)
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

    Box(Modifier.fillMaxSize().background(Palette.night).testTag("friend-game")) {
        Column(Modifier.fillMaxSize().statusBarsPadding().navigationBarsPadding().verticalScroll(rememberScrollState())) {
            Row(Modifier.fillMaxWidth().padding(horizontal = 8.dp, vertical = 4.dp), verticalAlignment = Alignment.CenterVertically) {
                IconButton(onClick = onExit, modifier = Modifier.testTag("friend-back")) {
                    Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "Back", tint = Palette.ink)
                }
                Column(Modifier.weight(1f)) {
                    Text((if (s?.online == true) "ONLINE GAME" else "FRIEND GAME") + (s?.let { " · " + describeClock(it).uppercase() } ?: ""),
                        style = Type.small.copy(fontSize = 10.sp, fontWeight = FontWeight.Bold, letterSpacing = 1.2.sp, color = Palette.gold))
                    Text(statusLine(s, seat, pending != null, ended), style = Type.heading.copy(fontSize = 19.sp), modifier = Modifier.testTag("friend-status"))
                }
                if (!connected && s?.over == false) Text("Reconnecting", style = Type.small.copy(fontSize = 11.sp, color = Palette.inkFaint))
            }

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
                com.chessgamekiller.app.ui.GameBoard(
                    position = position,
                    flipped = seat == "black",
                    lastMove = lastMove,
                    interactive = myTurn && held == null,
                    onMove = ::play,
                    modifier = Modifier.padding(horizontal = 6.dp),
                )
                // A tap on the board takes the move in your hand back.
                if (held != null) Box(Modifier.matchParentSize().clickable(remember { MutableInteractionSource() }, null) { held = null }.testTag("confirm-board"))
            }
            Box {
                Plate(s, seat, tick, seat = seat)
                if (held != null) PlayMoveBar(heldSan ?: "this move", onPlay = { held?.let(::send) }, onTakeBack = { held = null }, modifier = Modifier.matchParentSize())
            }

            Text(
                s?.san?.chunked(2)?.mapIndexed { i, pair -> "${i + 1}. ${pair.joinToString(" ")}" }?.joinToString("  ")?.ifEmpty { null }
                    ?: if (seat == "white") "You have White. Tap a piece, then its square." else "You have Black.",
                style = Type.small, maxLines = 1,
                modifier = Modifier.fillMaxWidth().horizontalScroll(rememberScrollState(), reverseScrolling = true)
                    .padding(horizontal = 16.dp, vertical = 8.dp).testTag("friend-moves"),
            )

            (error ?: note)?.let {
                Text(it, style = Type.small.copy(color = if (error != null) Palette.bad else Palette.gold),
                    modifier = Modifier.padding(horizontal = 16.dp, vertical = 4.dp).testTag("friend-note"))
            }

            // The claim, once they've been gone long enough in a timed friend game.
            val claimAt = s?.seat(them)?.claimableAt
            if (s != null && !s.over && claimAt != null) {
                val serverNow = tick + (s.now - s.receivedAt)
                val left = ((claimAt - serverNow) / 1000).coerceAtLeast(0)
                Column(Modifier.padding(16.dp).fillMaxWidth().card(padding = 14.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text("Your friend left the game.", style = Type.body)
                    if (left > 0) Text("You can take the win in ${left}s, or keep waiting.", style = Type.small)
                    else GoldButton("Take the win", modifier = Modifier.fillMaxWidth().testTag("friend-claim")) { act("claim_win") }
                }
            }

            val unread = s?.chat?.count { it.seat == them && it.at > lastSeenChat } ?: 0
            if (s != null && s.over) {
                Column(Modifier.padding(horizontal = 16.dp, vertical = 8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    val asked = s.rematchBy
                    GoldButton(
                        when (asked) { null -> "Rematch"; seat -> "Waiting for them…"; else -> "Accept the rematch" },
                        enabled = asked != seat && s.reason != "cancelled",
                        modifier = Modifier.fillMaxWidth().testTag("friend-rematch"),
                    ) { act("rematch") }
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        QuietButton("Look it over", modifier = Modifier.weight(1f).testTag("friend-analyze")) { onAnalyze(s.fen) }
                        QuietButton(if (unread > 0) "Chat ($unread)" else "Chat", enabled = s.reason != "cancelled", modifier = Modifier.weight(1f).testTag("friend-chat")) {
                            chatOpen = true; lastSeenChat = System.currentTimeMillis()
                        }
                    }
                }
            } else if (s != null && !s.waiting) {
                val offered = s.drawOffer
                Row(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 8.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    if (offered == them) {
                        GoldButton("Accept draw", modifier = Modifier.weight(1f).testTag("friend-accept-draw")) { act("accept_draw") }
                        QuietButton("No", modifier = Modifier.weight(0.6f).testTag("friend-decline-draw")) { act("decline_draw") }
                    } else {
                        QuietButton(if (offered == seat) "Draw offered" else "Offer draw", enabled = offered == null && s.moves.size >= 2,
                            modifier = Modifier.weight(1f).testTag("friend-draw")) { act("offer_draw") }
                    }
                    QuietButton(if (unread > 0) "Chat ($unread)" else "Chat", modifier = Modifier.weight(1f).testTag("friend-chat")) {
                        chatOpen = true; lastSeenChat = System.currentTimeMillis()
                    }
                    QuietButton(if (s.moves.size < 2) "Abort" else "Resign", modifier = Modifier.weight(1f).testTag("friend-resign")) {
                        if (s.moves.size < 2) act("abort") else confirmResign = true
                    }
                }
            }
            Spacer(Modifier.height(24.dp))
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

    if (chatOpen && s != null) {
        ChatSheet(s, seat, onSend = { act("chat", it) }, onClose = { chatOpen = false; lastSeenChat = System.currentTimeMillis() })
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

@Composable
private fun Plate(s: GameState?, side: String, tick: Long, seat: String) {
    val you = side == seat
    val info = s?.seat(side)
    Row(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
        Box(
            Modifier.size(34.dp).clip(CircleShape)
                .background(if (you) Brush.radialGradient(listOf(Palette.goldTop, Palette.goldFoot)) else Brush.radialGradient(listOf(Palette.cardHigh, Palette.card)))
                .border(1.dp, Palette.gold.copy(alpha = 0.5f), CircleShape),
            contentAlignment = Alignment.Center,
        ) {
            if (you) KnightGlyph(Modifier.size(16.dp, 20.dp))
            else Text((info?.name ?: "?").take(1).uppercase(), style = Type.heading.copy(fontSize = 16.sp))
        }
        Spacer(Modifier.width(10.dp))
        Column(Modifier.weight(1f)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(if (you) "You" else info?.name ?: "Your friend", style = Type.heading.copy(fontSize = 17.sp), maxLines = 1)
                if (!you && info?.seated == true) {
                    Spacer(Modifier.width(6.dp))
                    Box(Modifier.size(7.dp).clip(CircleShape).background(if (info.online) Palette.good else Palette.inkFaint))
                }
            }
            val rating = s?.ratings?.get(side)
            Text(
                listOfNotNull(
                    side.replaceFirstChar { it.uppercase() },
                    rating?.let { r -> "Rating ${r.after ?: r.rating}" + (r.change?.let { c -> if (c >= 0) " (+$c)" else " ($c)" } ?: "") },
                ).joinToString(" · "),
                style = Type.small.copy(fontSize = 12.sp),
            )
        }
        val left = s?.timeLeft(side, tick)
        if (left != null) {
            val running = s.running == side && !s.over
            Text(
                clockText(left),
                style = Type.button.copy(fontSize = 20.sp, color = if (running) Palette.onMetal else Palette.ink),
                modifier = Modifier.clip(RoundedCornerShape(10.dp))
                    .background(if (running) Brush.verticalGradient(listOf(Palette.goldTop, Palette.goldFoot)) else Brush.verticalGradient(listOf(Palette.card, Palette.card)))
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
private fun ChatSheet(s: GameState, seat: String, onSend: (String) -> Unit, onClose: () -> Unit) {
    var text by remember { mutableStateOf("") }
    AlertDialog(
        onDismissRequest = onClose,
        containerColor = Palette.card,
        title = { Text("Chat", style = Type.heading) },
        text = {
            Column(Modifier.imePadding(), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                if (s.chat.isEmpty()) Text("Say hello. Keep it friendly.", style = Type.small)
                for (line in s.chat.takeLast(12)) {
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

