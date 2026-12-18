package com.chessgamekiller.app.online

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.ExperimentalLayoutApi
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
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.chessgamekiller.app.ui.GoldButton
import com.chessgamekiller.app.ui.Palette
import com.chessgamekiller.app.ui.Pill
import com.chessgamekiller.app.ui.QuietButton
import com.chessgamekiller.app.ui.SectionTitle
import com.chessgamekiller.app.ui.Type
import com.chessgamekiller.app.ui.card
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/** How long each move may take: a clock, no clock, or days a move. */
data class Pace(val label: String, val clock: Clock?, val days: Int?) {
    companion object {
        val all = Clock.choices.map { Pace(it.label, it, null) } +
            listOf(Pace("No clock", null, null), Pace("1 day", null, 1), Pace("3 days", null, 3))
    }
}

/**
 * Play people: your @username, challenges sent to you, your games, a challenge for a friend
 * (by @username or a link), and Play online. The same server and friends as the iPhone.
 */
@Composable
fun PeopleHost(start: String, onExit: () -> Unit, onOpenGame: (String) -> Unit) {
    var route by rememberSaveable(start) { mutableStateOf(start) }
    val back = { if (route == "hub" || route == start && start != "hub") onExit() else route = "hub" }
    BackHandler { back() }
    Box(Modifier.fillMaxSize().background(Palette.night)) {
        when (route) {
            "challenge" -> ChallengePage(onBack = back, onOpenGame = onOpenGame)
            "lobby" -> LobbyPage(onBack = back, onOpenGame = onOpenGame)
            else -> HubPage(onBack = onExit, open = { route = it }, onOpenGame = onOpenGame)
        }
    }
}

@Composable
private fun Screen(eyebrow: String, title: String, onBack: () -> Unit, tag: String, content: @Composable ColumnScope.() -> Unit) {
    Column(Modifier.fillMaxSize().statusBarsPadding().imePadding().verticalScroll(rememberScrollState()).testTag(tag)) {
        Row(Modifier.fillMaxWidth().padding(horizontal = 8.dp, vertical = 6.dp), verticalAlignment = Alignment.CenterVertically) {
            IconButton(onClick = onBack, modifier = Modifier.testTag("people-back")) {
                Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "Back", tint = Palette.ink)
            }
            Column {
                Text(eyebrow.uppercase(), style = Type.small.copy(fontSize = 10.sp, fontWeight = FontWeight.Bold, letterSpacing = 1.2.sp, color = Palette.gold))
                Text(title, style = Type.title.copy(fontSize = 26.sp))
            }
        }
        content()
        Spacer(Modifier.navigationBarsPadding().height(40.dp))
    }
}

@Composable
private fun Field(value: String, onChange: (String) -> Unit, hint: String, tag: String, caps: Boolean = false) {
    OutlinedTextField(
        value = value, onValueChange = onChange, singleLine = true,
        placeholder = { Text(hint, style = Type.small) },
        keyboardOptions = KeyboardOptions(capitalization = if (caps) KeyboardCapitalization.Characters else KeyboardCapitalization.None),
        colors = OutlinedTextFieldDefaults.colors(focusedBorderColor = Palette.gold, unfocusedBorderColor = Palette.line, focusedTextColor = Palette.ink, unfocusedTextColor = Palette.ink),
        modifier = Modifier.fillMaxWidth().testTag(tag),
    )
}

// MARK: - The hub

@Composable
private fun HubPage(onBack: () -> Unit, open: (String) -> Unit, onOpenGame: (String) -> Unit) {
    val scope = rememberCoroutineScope()
    var editing by remember { mutableStateOf(Online.username == null) }
    var joining by remember { mutableStateOf(false) }
    var problem by remember { mutableStateOf<String?>(null) }

    // Alerts: asked for the first time you open Play people, as the iPhone asks at your first challenge.
    val context = androidx.compose.ui.platform.LocalContext.current
    val ask = androidx.activity.compose.rememberLauncherForActivityResult(androidx.activity.result.contract.ActivityResultContracts.RequestPermission()) { yes ->
        if (yes) Alerts.register(context)
    }
    LaunchedEffect(Unit) {
        // Playing people again after Delete my account: alerts may be signed up again.
        Online.resumeAlerts()
        if (Alerts.ready) {
            if (Alerts.allowed(context)) Alerts.register(context)
            else if (android.os.Build.VERSION.SDK_INT >= 33 && !Online.askedForAlerts) {
                Online.markAskedForAlerts()
                ask.launch(android.Manifest.permission.POST_NOTIFICATIONS)
            }
        }
    }
    LaunchedEffect(Unit) {
        runCatching { Online.checkIn() }
        Online.refresh()
        while (true) {
            runCatching { Online.loadInbox() }
            delay(15_000)
        }
    }

    fun accept(invite: Invite) {
        scope.launch {
            runCatching { PlayServer.join(invite.code, Online.shownName, Online.player) }
                .onSuccess { t -> Online.remember(t); runCatching { Online.dismiss(invite.id) }; onOpenGame(t.code) }
                .onFailure { e -> problem = e.message; runCatching { Online.dismiss(invite.id) } }
        }
    }

    Screen("Play people", "Friends and online", onBack, "people-hub") {
        if (editing) {
            NameCard(onDone = { editing = false })
        } else {
            Row(
                Modifier.padding(horizontal = 16.dp, vertical = 8.dp).fillMaxWidth().card(padding = 16.dp, glow = Palette.gold).testTag("people-you"),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Column(Modifier.weight(1f)) {
                    Text("YOU", style = Type.label)
                    Text("@${Online.username}", style = Type.title.copy(fontSize = 24.sp), modifier = Modifier.testTag("people-username"))
                    Text("Friends find you by this name, on iPhone or Android.", style = Type.small.copy(fontSize = 12.sp))
                }
                Pill("Edit") { editing = true }
            }
        }

        Column(Modifier.padding(horizontal = 16.dp, vertical = 8.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            GoldButton("Challenge a friend", modifier = Modifier.fillMaxWidth().testTag("people-challenge")) { open("challenge") }
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                QuietButton("Play online", modifier = Modifier.weight(1f).testTag("people-online")) { open("lobby") }
                QuietButton("Join with a code", modifier = Modifier.weight(1f).testTag("people-join")) { joining = true }
            }
        }
        problem?.let { Text(it, style = Type.small.copy(color = Palette.bad), modifier = Modifier.padding(horizontal = 20.dp)) }

        if (Online.invites.isNotEmpty()) {
            SectionTitle("Challenges for you", note = "${Online.invites.size}")
            Column(Modifier.padding(horizontal = 16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                for (invite in Online.invites) {
                    Row(Modifier.fillMaxWidth().card(padding = 14.dp, glow = Palette.rose).testTag("invite-${invite.code}"), verticalAlignment = Alignment.CenterVertically) {
                        Column(Modifier.weight(1f)) {
                            Text(invite.from.name.ifBlank { "@${invite.from.username}" }, style = Type.heading.copy(fontSize = 18.sp))
                            Text("@${invite.from.username} · ${invite.clock?.label ?: "No clock"} · you play ${invite.seat}", style = Type.small.copy(fontSize = 12.sp))
                        }
                        Pill("Play", main = true, modifier = Modifier.testTag("invite-accept")) { accept(invite) }
                        Spacer(Modifier.width(6.dp))
                        Pill("No") { scope.launch { runCatching { Online.dismiss(invite.id) } } }
                    }
                }
            }
        }

        SectionTitle("Your games", note = if (Online.games.isEmpty()) null else "${Online.games.count { it.yourTurn }} your move")
        if (Online.games.isEmpty()) {
            Text("No games yet. Challenge a friend, or find someone online.", style = Type.small, modifier = Modifier.padding(horizontal = 20.dp))
        }
        Column(Modifier.padding(horizontal = 16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            for (g in Online.games) {
                Row(
                    Modifier.fillMaxWidth().card(padding = 14.dp, glow = if (g.yourTurn) Palette.gold else null).clickable { onOpenGame(g.code) }.testTag("my-game-${g.code}"),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Box(Modifier.size(10.dp).clip(CircleShape).background(if (g.yourTurn) Palette.gold else if (g.status == "over") Palette.inkFaint else Palette.line))
                    Spacer(Modifier.width(12.dp))
                    Column(Modifier.weight(1f)) {
                        Text(g.opponent ?: "Waiting for your friend", style = Type.heading.copy(fontSize = 17.sp), maxLines = 1)
                        Text(
                            listOf(
                                when { g.status == "waiting" -> "Code ${g.code}"; g.status == "over" -> g.result ?: "Over"; g.yourTurn -> "Your move"; else -> "Their move" },
                                g.clock,
                                "you play ${g.seat}",
                            ).filter { it.isNotBlank() }.joinToString(" · "),
                            style = Type.small.copy(fontSize = 12.sp, color = if (g.yourTurn) Palette.gold else Palette.inkSoft),
                        )
                    }
                    if (g.status == "over") Pill("Remove") { Online.forget(g.code) }
                }
            }
        }
    }

    if (joining) {
        var code by remember { mutableStateOf("") }
        var busy by remember { mutableStateOf(false) }
        var why by remember { mutableStateOf<String?>(null) }
        AlertDialog(
            onDismissRequest = { joining = false },
            containerColor = Palette.card,
            title = { Text("Join with a code", style = Type.heading) },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text("Six letters and numbers from your friend's challenge, or their link.", style = Type.small)
                    Field(code, { code = it.take(80) }, "7KQ2XM", "join-code", caps = true)
                    why?.let { Text(it, style = Type.small.copy(color = Palette.bad)) }
                }
            },
            confirmButton = {
                GoldButton("Join", enabled = !busy && code.isNotBlank(), modifier = Modifier.testTag("join-go")) {
                    val clean = code.trim().substringAfterLast("/").uppercase()
                    busy = true
                    scope.launch {
                        runCatching { PlayServer.join(clean, Online.shownName, Online.player, Online.ticket(clean)?.token) }
                            .onSuccess { t -> Online.remember(t); joining = false; onOpenGame(t.code) }
                            .onFailure { why = it.message }
                        busy = false
                    }
                }
            },
            dismissButton = { QuietButton("Close") { joining = false } },
        )
    }
}

/** Your name and @username: what friends see and search for. */
@Composable
private fun NameCard(onDone: () -> Unit) {
    val scope = rememberCoroutineScope()
    var name by remember { mutableStateOf(Online.name) }
    var username by remember { mutableStateOf(Online.username ?: "") }
    var busy by remember { mutableStateOf(false) }
    var why by remember { mutableStateOf<String?>(null) }
    Column(Modifier.padding(horizontal = 16.dp, vertical = 8.dp).fillMaxWidth().card(padding = 16.dp, glow = Palette.gold).testTag("people-name-card"),
        verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Text("WHO YOU ARE", style = Type.label)
        Text("Pick a name and a @username. Friends on iPhone or Android find you by it.", style = Type.small)
        Field(name, { name = it.take(24) }, "Your name", "people-name")
        Field(username, { username = it.take(21).lowercase().replace(" ", "") }, "@username", "people-handle")
        why?.let { Text(it, style = Type.small.copy(color = Palette.bad), modifier = Modifier.testTag("people-name-error")) }
        GoldButton("Save", enabled = !busy && name.isNotBlank() && username.trim().removePrefix("@").length >= 3, modifier = Modifier.fillMaxWidth().testTag("people-save")) {
            busy = true; why = null
            Online.chooseName(name)
            scope.launch {
                runCatching { if (username.trim().removePrefix("@") != Online.username) Online.claim(username) else Online.checkIn() }
                    .onSuccess { onDone() }
                    .onFailure { why = if ((it as? PlayError)?.code == "username_taken") "That @username is taken. Try another." else it.message }
                busy = false
            }
        }
    }
}

// MARK: - Challenge a friend

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun ChallengePage(onBack: () -> Unit, onOpenGame: (String) -> Unit) {
    val scope = rememberCoroutineScope()
    var query by remember { mutableStateOf("") }
    var found by remember { mutableStateOf<List<Person>>(emptyList()) }
    var friend by remember { mutableStateOf<Person?>(null) }
    var pace by remember { mutableStateOf(Pace.all[2]) }
    var side by remember { mutableStateOf("random") }
    var busy by remember { mutableStateOf(false) }
    var why by remember { mutableStateOf<String?>(null) }

    LaunchedEffect(Unit) { runCatching { Online.loadPeople() } }
    LaunchedEffect(query) {
        val q = query.trim().removePrefix("@")
        if (q.length < 2) { found = emptyList(); return@LaunchedEffect }
        delay(300)
        found = runCatching { Online.search(q) }.getOrDefault(emptyList())
    }

    fun send(byName: Boolean) {
        busy = true; why = null
        scope.launch {
            runCatching {
                val ticket = PlayServer.create(Online.shownName, side, pace.clock, pace.days, Online.player)
                Online.remember(ticket)
                val to = friend
                if (byName && to != null) Online.invite(to.username, ticket.code)
                ticket
            }.onSuccess { onOpenGame(it.code) }
                .onFailure { why = it.message }
            busy = false
        }
    }

    Screen("Challenge a friend", "Who do you want to play?", onBack, "people-challenge-page") {
        Column(Modifier.padding(horizontal = 16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            if (Online.username == null) {
                Text("Pick your @username first (back on Play people) to send a challenge by name. You can still send a link.", style = Type.small.copy(color = Palette.gold))
            }
            Field(query, { query = it.take(24) }, "Find by @username or name", "friend-search")
            val list = if (query.trim().length >= 2) found else Online.people
            if (query.trim().length < 2 && list.isNotEmpty()) Text("PLAYED BEFORE", style = Type.label)
            for (p in list) {
                val picked = friend?.username == p.username
                Row(
                    Modifier.fillMaxWidth().card(padding = 12.dp, glow = if (picked) Palette.gold else null).clickable { friend = if (picked) null else p }.testTag("person-${p.username}"),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Box(Modifier.size(8.dp).clip(CircleShape).background(if (p.online) Palette.good else Palette.inkFaint))
                    Spacer(Modifier.width(10.dp))
                    Column(Modifier.weight(1f)) {
                        Text(p.name.ifBlank { "@${p.username}" }, style = Type.heading.copy(fontSize = 17.sp))
                        Text("@${p.username}" + if (p.online) " · here now" else "", style = Type.small.copy(fontSize = 12.sp))
                    }
                    if (picked) Text("✓", style = Type.heading.copy(color = Palette.gold))
                }
            }
            if (query.trim().length >= 2 && found.isEmpty()) Text("Nobody by that name yet.", style = Type.small)

            Text("CLOCK", style = Type.label, modifier = Modifier.padding(top = 10.dp))
            FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                for (p in Pace.all) Pill(p.label, main = p == pace, modifier = Modifier.testTag("pace-${p.label.replace(" ", "").replace("+", "-")}")) { pace = p }
            }
            Text("YOU PLAY", style = Type.label, modifier = Modifier.padding(top = 6.dp))
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                for ((value, label) in listOf("white" to "White", "black" to "Black", "random" to "Either")) {
                    Pill(label, main = side == value, modifier = Modifier.testTag("side-$value")) { side = value }
                }
            }
            why?.let { Text(it, style = Type.small.copy(color = Palette.bad), modifier = Modifier.testTag("challenge-error")) }
            Spacer(Modifier.height(6.dp))
            val to = friend
            if (to != null && Online.username != null) {
                GoldButton("Challenge @${to.username}", enabled = !busy, modifier = Modifier.fillMaxWidth().testTag("challenge-send")) { send(true) }
                QuietButton("Make a link instead", enabled = !busy, modifier = Modifier.fillMaxWidth().testTag("challenge-link")) { send(false) }
            } else {
                GoldButton("Make a challenge link", enabled = !busy, modifier = Modifier.fillMaxWidth().testTag("challenge-link")) { send(false) }
            }
        }
    }
}

// MARK: - Play online

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun LobbyPage(onBack: () -> Unit, onOpenGame: (String) -> Unit) {
    val scope = rememberCoroutineScope()
    var pace by remember { mutableStateOf(Pace.all[1]) }
    var waiting by remember { mutableStateOf<Pair<String, String>?>(null) }
    var players by remember { mutableStateOf<List<Seek>>(emptyList()) }
    var rating by remember { mutableStateOf<Int?>(null) }
    var why by remember { mutableStateOf<String?>(null) }

    fun matched(t: Ticket) { Online.remember(t); waiting = null; onOpenGame(t.code) }

    LaunchedEffect(Unit) {
        rating = runCatching { PlayServer.rating(Online.player) }.getOrNull()
        while (true) {
            players = runCatching { PlayServer.lobby() }.getOrDefault(players)
            delay(5000)
        }
    }
    // While waiting, check in every 2 s (the lobby drops a seek after 20 s without one).
    LaunchedEffect(waiting) {
        val (id, token) = waiting ?: return@LaunchedEffect
        if (pace.days != null) return@LaunchedEffect
        while (true) {
            delay(2000)
            val reply = runCatching { PlayServer.checkSeek(id, token) }.getOrNull() ?: continue
            reply.match?.let { matched(it); return@LaunchedEffect }
        }
    }

    Screen("Play online", "Find a game", {
        waiting?.let { (id, token) -> scope.launch { runCatching { PlayServer.cancelSeek(id, token) }.getOrNull()?.match?.let { Online.remember(it) } } }
        onBack()
    }, "people-lobby") {
        Column(Modifier.padding(horizontal = 16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Text("Play someone new, on iPhone or Android. Games with a clock or days are rated." + (rating?.let { " Your online rating: $it." } ?: ""),
                style = Type.small, modifier = Modifier.testTag("lobby-rating"))
            Text("CLOCK", style = Type.label)
            FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                for (p in Pace.all) Pill(p.label, main = p == pace, modifier = Modifier.testTag("lobby-pace-${p.label.replace(" ", "").replace("+", "-")}")) { if (waiting == null) pace = p }
            }
            if (waiting == null) {
                GoldButton("Find a game", modifier = Modifier.fillMaxWidth().testTag("lobby-seek")) {
                    why = null
                    scope.launch {
                        runCatching { PlayServer.seek(Online.shownName, pace.clock, pace.days, Online.player) }
                            .onSuccess { r ->
                                val match = r.match
                                if (match != null) matched(match)
                                else if (r.seekId != null && r.token != null) waiting = r.seekId to r.token
                            }
                            .onFailure { why = it.message }
                    }
                }
            } else {
                Column(Modifier.fillMaxWidth().card(padding = 16.dp, glow = Palette.gold).testTag("lobby-waiting"), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text("Looking for someone at ${pace.label}…", style = Type.heading.copy(fontSize = 18.sp))
                    Text(if (pace.days != null) "You can close the app: we'll keep your seat for a week." else "Keep this open. It usually takes under a minute.", style = Type.small)
                    QuietButton("Stop looking", modifier = Modifier.fillMaxWidth().testTag("lobby-cancel")) {
                        val (id, token) = waiting ?: return@QuietButton
                        scope.launch {
                            val reply = runCatching { PlayServer.cancelSeek(id, token) }.getOrNull()
                            reply?.match?.let { matched(it) } ?: run { waiting = null }
                        }
                    }
                }
            }
            why?.let { Text(it, style = Type.small.copy(color = Palette.bad)) }

            Text("WAITING NOW", style = Type.label, modifier = Modifier.padding(top = 10.dp))
            if (players.isEmpty()) Text("Nobody is waiting right now. Find a game and you'll be first in line.", style = Type.small)
            for (p in players) {
                Row(Modifier.fillMaxWidth().card(padding = 12.dp).testTag("seek-${p.id}"), verticalAlignment = Alignment.CenterVertically) {
                    Column(Modifier.weight(1f)) {
                        Text(p.name, style = Type.heading.copy(fontSize = 17.sp))
                        Text("${p.rating}${if (p.provisional) "?" else ""} · " + (p.days?.let { "$it days a move" } ?: p.clock?.label ?: "No clock"), style = Type.small.copy(fontSize = 12.sp))
                    }
                    Pill("Play", main = true) {
                        scope.launch {
                            runCatching { PlayServer.takeSeek(p.id, Online.shownName, Online.player) }
                                .onSuccess { r -> r.match?.let(::matched) }
                                .onFailure { why = it.message }
                        }
                    }
                }
            }
        }
    }
}
