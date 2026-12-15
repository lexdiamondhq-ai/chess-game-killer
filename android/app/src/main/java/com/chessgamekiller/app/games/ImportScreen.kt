package com.chessgamekiller.app.games

import androidx.compose.foundation.background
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
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.chessgamekiller.app.engine.Engines
import com.chessgamekiller.app.learn.RoomPage
import com.chessgamekiller.app.learn.RoomRow
import com.chessgamekiller.app.learn.Segments
import com.chessgamekiller.app.ui.GoldButton
import com.chessgamekiller.app.ui.Palette
import com.chessgamekiller.app.ui.QuietButton
import com.chessgamekiller.app.ui.Type
import com.chessgamekiller.app.ui.card

/**
 * Your online games (Rewind/Import/ImportGamesView.swift): pick the site, type the username, and
 * Leo reads each of your last ten games. They land in Your games with the ones played here.
 */
@Composable
fun ImportGamesScreen(onBack: () -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val focus = LocalFocusManager.current
    remember { Vault.load(context); GameImporter.load(context); true }
    var site by remember { mutableStateOf(GameImporter.account?.site ?: OnlineSite.CHESS_COM) }
    var username by remember { mutableStateOf(GameImporter.account?.username ?: "") }
    val phase = GameImporter.phase
    val working = phase.isWorking
    val account = GameImporter.account
    val sameAccount = account != null && account.site == site && account.username.equals(username.trim(), ignoreCase = true)
    // Leaving stops the reading; every game already read stays.
    DisposableEffect(Unit) { onDispose { GameImporter.cancel() } }

    fun begin() {
        if (OnlineGames.cleaned(username) == null || GameImporter.phase.isWorking) return
        focus.clearFocus()
        GameImporter.start(site, username, Engines.get(context), scope, context)
    }

    RoomPage(
        "Chess DNA", "Your online games", "import-page", onBack,
        intro = "Bring in your last ${OnlineGames.IMPORT_COUNT} games from Chess.com or Lichess. Leo reads every move, and each game lands in Your games to rewind.",
    ) {
        Column(Modifier.padding(horizontal = 16.dp).padding(top = 8.dp).fillMaxWidth().card(padding = 18.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
            Segments(OnlineSite.entries.map { it to it.title }, site, "import-site", key = { it.name.lowercase() }) { if (!working) site = it }
            OutlinedTextField(
                value = username, onValueChange = { if (!working) username = it.take(30) }, singleLine = true, enabled = !working,
                placeholder = { Text("${site.title} username", style = Type.small) },
                keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.None, autoCorrectEnabled = false, imeAction = ImeAction.Go),
                keyboardActions = KeyboardActions(onGo = { begin() }),
                colors = OutlinedTextFieldDefaults.colors(
                    focusedBorderColor = Palette.gold, unfocusedBorderColor = Palette.line, focusedTextColor = Palette.ink, unfocusedTextColor = Palette.ink,
                    disabledTextColor = Palette.inkSoft, disabledBorderColor = Palette.line,
                ),
                modifier = Modifier.fillMaxWidth().testTag("import-username"),
            )
            if (working) QuietButton("■ Stop", modifier = Modifier.fillMaxWidth().testTag("import-stop")) { GameImporter.cancel() }
            else GoldButton(
                if (sameAccount) "Check for new games" else "Bring in my games",
                modifier = Modifier.fillMaxWidth().testTag("import-go"), enabled = OnlineGames.cleaned(username) != null,
            ) { begin() }
        }

        when (phase) {
            GameImporter.Phase.Idle -> Unit
            is GameImporter.Phase.Fetching -> StatusCard("Asking ${phase.site.title}…", "Finding your most recent finished games.", null, waiting = true)
            is GameImporter.Phase.Reading -> StatusCard(
                "Reading game ${phase.done + 1} of ${phase.total}",
                "Leo checks each of your moves with Stockfish. Games read so far are kept if you leave.",
                if (phase.total == 0) null else phase.done.toFloat() / phase.total, waiting = true,
            )
            is GameImporter.Phase.Finished -> StatusCard(
                when (phase.added) { 0 -> "You're up to date"; 1 -> "1 game brought in"; else -> "${phase.added} games brought in" },
                if (phase.added == 0) "Every recent game is already here. Play a few more and check again."
                else "They're in Your games with your other games, ready to rewind.",
                null, waiting = false, tag = "import-finished",
            )
            is GameImporter.Phase.Failed -> StatusCard("Couldn't bring them in", phase.message, null, waiting = false, tag = "import-failed")
        }
        Spacer(Modifier.height(24.dp))
    }
}

@Composable
private fun StatusCard(title: String, detail: String, progress: Float?, waiting: Boolean, tag: String = "import-status") {
    Column(Modifier.padding(horizontal = 16.dp).padding(top = 12.dp).fillMaxWidth().card(padding = 18.dp).testTag(tag), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            if (waiting) CircularProgressIndicator(color = Palette.gold, strokeWidth = 2.dp, modifier = Modifier.padding(end = 10.dp).size(18.dp))
            Text(title, style = Type.heading.copy(fontSize = 17.sp), modifier = Modifier.testTag("$tag-title"))
        }
        Text(detail, style = Type.body.copy(fontSize = 14.5.sp, lineHeight = 20.sp, color = Palette.inkSoft))
        if (progress != null) {
            val bar = RoundedCornerShape(50)
            Box(Modifier.fillMaxWidth().height(5.dp).clip(bar).background(Palette.ink.copy(alpha = 0.12f))) {
                Box(Modifier.fillMaxWidth(progress.coerceIn(0.02f, 1f)).height(5.dp).clip(bar).background(Palette.gold))
            }
        }
    }
}

/** The way into the import from the Chess DNA page. */
@Composable
fun ImportGamesRow(onOpen: () -> Unit) {
    val context = LocalContext.current
    remember { GameImporter.load(context); true }
    val account = GameImporter.account
    RoomRow(
        "⇩",
        account?.let { "Your ${it.site.title} games" } ?: "Bring in your online games",
        account?.let { "Check ${it.username}'s newest games for Leo to read." } ?: "Chess.com or Lichess: Leo reads them like the games you play here.",
        "dna-import", onClick = onOpen,
    )
}
