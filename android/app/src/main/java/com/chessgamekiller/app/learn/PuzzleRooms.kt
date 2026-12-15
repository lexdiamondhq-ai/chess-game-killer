package com.chessgamekiller.app.learn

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
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableLongStateOf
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
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.chessgamekiller.app.Sounds
import com.chessgamekiller.app.premium.Premium
import com.chessgamekiller.app.premium.PremiumFeature
import com.chessgamekiller.app.ui.Edge
import com.chessgamekiller.app.ui.GoldButton
import com.chessgamekiller.app.ui.Palette
import com.chessgamekiller.app.ui.QuietButton
import com.chessgamekiller.app.ui.Type
import com.chessgamekiller.app.ui.card
import com.chessgamekiller.app.ui.polishedEdge
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/** The knight and a line while the puzzle pack is read (about a second, once). */
@Composable
fun PuzzlesLoading(modifier: Modifier = Modifier) {
    Column(modifier.fillMaxWidth().padding(40.dp).testTag("puzzles-loading"), horizontalAlignment = Alignment.CenterHorizontally) {
        Text("♞", fontSize = 44.sp, color = Palette.gold)
        Spacer(Modifier.height(10.dp))
        Text("Loading puzzles…", style = Type.small.copy(fontSize = 14.sp))
    }
}

/** A small rimmed label: when a puzzle comes back, a streak, a count. */
@Composable
fun RoomChip(text: String, modifier: Modifier = Modifier, tag: String? = null) {
    val shape = RoundedCornerShape(50)
    Text(
        text, maxLines = 1,
        style = Type.small.copy(fontSize = 12.sp, fontWeight = FontWeight.SemiBold, color = Palette.gold),
        modifier = modifier.clip(shape).background(Palette.gold.copy(alpha = 0.10f)).polishedEdge(shape, Edge.PILL)
            .padding(horizontal = 10.dp, vertical = 5.dp).then(if (tag != null) Modifier.testTag(tag) else Modifier),
    )
}

/** One number over its name, on a small card. */
@Composable
fun RoomStat(value: String, label: String, modifier: Modifier = Modifier, tag: String? = null) {
    Column(modifier.card(padding = 12.dp, radius = 18.dp), horizontalAlignment = Alignment.CenterHorizontally) {
        Text(value, style = Type.heading.copy(fontSize = 19.sp), maxLines = 1, modifier = if (tag != null) Modifier.testTag(tag) else Modifier)
        Text(label, style = Type.small.copy(fontSize = 11.5.sp), maxLines = 1)
    }
}

/** One Puzzle Rush run. */
private data class RushRound(
    val endsAt: Long,
    val score: Int = 0,
    val strikes: Int = 0,
    val played: Set<String> = emptySet(),
    val isOver: Boolean = false,
    val newBest: Boolean = false,
) {
    companion object {
        const val DURATION_MS = 180_000L
        const val LIVES = 3
    }
}

/**
 * Puzzles from real games, from the Lichess database (the iPhone's PuzzlesView). Rated: endless puzzles at the
 * player's level in any theme, with a puzzle rating. Rush: three minutes, puzzles that keep getting harder,
 * three mistakes and you're out.
 */
@Composable
fun PuzzleRoom(startRush: Boolean, library: Library, onExit: () -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val sounds = remember { Sounds(context) }
    val pack = Puzzles.library

    var rushMode by rememberSaveable { mutableStateOf(startRush) }
    var puzzle by remember { mutableStateOf<LichessPuzzle?>(null) }
    var runner by remember { mutableStateOf<DrillState?>(null) }
    var change by remember { mutableStateOf<Int?>(null) }
    var rush by remember { mutableStateOf<RushRound?>(null) }
    var limit by remember { mutableStateOf(false) }
    var pickingTheme by remember { mutableStateOf(false) }
    /** 0 nothing, 1 End was pressed, 2 the room is being closed. */
    var confirming by remember { mutableIntStateOf(0) }
    var advancing by remember { mutableStateOf<Job?>(null) }
    var began by remember { mutableStateOf(false) }

    val rushUnderWay = rushMode && rush?.isOver == false

    fun endRush() {
        advancing?.cancel()
        val round = rush ?: return
        if (round.isOver) return
        rush = round.copy(isOver = true, newBest = Puzzles.finishRush(round.score))
        if (round.score > 0) Training.recordPractice(2 * round.score)
        runner = null
        puzzle = null
    }

    fun finished(done: LichessPuzzle, outcome: Outcome) {
        if (!rushMode) {
            Premium.use(PremiumFeature.PUZZLE, key = done.id)
            change = Puzzles.record(done, outcome)
            Training.recordPractice(if (outcome == Outcome.FIRST_TRY) 6 else 2)
            return
        }
        val before = rush ?: return
        if (before.isOver) return
        Puzzles.seen(done)
        val round = before.copy(
            score = before.score + if (outcome == Outcome.FIRST_TRY) 1 else 0,
            strikes = before.strikes + if (outcome == Outcome.FIRST_TRY) 0 else 1,
            played = before.played + done.id,
        )
        rush = round
        if (round.strikes >= RushRound.LIVES || round.endsAt <= System.currentTimeMillis()) { endRush(); return }
        advancing?.cancel()
        advancing = scope.launch {
            delay(if (outcome == Outcome.FIRST_TRY) 350 else 550)
            val current = rush
            if (!rushMode || current == null || current.isOver || current.endsAt != round.endsAt) return@launch
            if (current.endsAt <= System.currentTimeMillis()) { endRush(); return@launch }
            val next = Puzzles.nextRush(current.score, current.played)
            puzzle = next
            runner = next?.let { p ->
                DrillState(p.drill, scope, null, library.course.lines, null, sounds, strict = true, hurried = true, onFinished = { finished(p, it) }).also { it.begin() }
            }
        }
    }

    fun show(next: LichessPuzzle?, strict: Boolean) {
        puzzle = next
        runner = next?.let { p ->
            DrillState(p.drill, scope, null, library.course.lines, null, sounds, strict = strict, hurried = strict, onFinished = { finished(p, it) }).also { it.begin() }
        }
    }

    fun nextRated() {
        change = null
        // Free players get 15 rated puzzles a day; each counts once it's played.
        if (!Premium.canUse(PremiumFeature.PUZZLE)) {
            runner = null
            puzzle = null
            limit = true
            return
        }
        limit = false
        show(Puzzles.nextRated(), strict = false)
    }

    fun startRush() {
        // One free Rush a day.
        if (!Premium.use(PremiumFeature.PUZZLE_RUSH)) { Premium.offer(PremiumFeature.PUZZLE_RUSH); return }
        rush = RushRound(endsAt = System.currentTimeMillis() + RushRound.DURATION_MS)
        show(Puzzles.nextRush(0, emptySet()), strict = true)
    }

    fun setMode(toRush: Boolean) {
        if (toRush == rushMode) return
        if (!toRush && rush?.isOver == false) endRush()
        advancing?.cancel()
        rushMode = toRush
        runner = null
        puzzle = null
        change = null
        limit = false
        if (!toRush) { rush = null; nextRated() }
    }

    LaunchedEffect(Unit) {
        Puzzles.ready(context)
        if (!began) {
            began = true
            if (!rushMode) nextRated()
        }
    }
    // Premium bought from the limit card: the card gives way to the next puzzle at once.
    LaunchedEffect(Premium.isPremium) { if (Premium.isPremium && limit && !rushMode) nextRated() }
    // The Rush clock: three minutes on the wall, whatever the board is doing.
    var now by remember { mutableLongStateOf(System.currentTimeMillis()) }
    LaunchedEffect(rush?.endsAt, rush?.isOver) {
        val round = rush ?: return@LaunchedEffect
        if (round.isOver) return@LaunchedEffect
        while (true) {
            now = System.currentTimeMillis()
            if (now >= round.endsAt) { endRush(); break }
            delay(250)
        }
    }
    DisposableEffect(Unit) { onDispose { advancing?.cancel() } }
    BackHandler(enabled = rushUnderWay || pickingTheme) { if (pickingTheme) pickingTheme = false else confirming = 2 }

    if (pickingTheme) {
        ThemePicker(pack, Puzzles.theme, onClose = { pickingTheme = false }) { picked ->
            Puzzles.pickTheme(picked)
            pickingTheme = false
            nextRated()
        }
        return
    }

    Column(Modifier.fillMaxSize().testTag("puzzle-room")) {
        // The way out, Rated or Rush, and the rating.
        Row(Modifier.fillMaxWidth().statusBarsPadding().padding(horizontal = 16.dp, vertical = 10.dp), verticalAlignment = Alignment.CenterVertically) {
            Box(
                Modifier.size(40.dp).clip(CircleShape).background(Palette.ink.copy(alpha = 0.08f))
                    .border(0.75.dp, Palette.ink.copy(alpha = 0.22f), CircleShape)
                    .clickable { if (rushUnderWay) confirming = 2 else onExit() }.testTag("puzzles-close"),
                contentAlignment = Alignment.Center,
            ) { Text("✕", style = Type.button.copy(fontSize = 14.sp, color = Palette.ink.copy(alpha = 0.9f))) }
            Spacer(Modifier.width(12.dp))
            Segments(listOf(false to "Rated", true to "Puzzle Rush"), rushMode, "puzzle-mode", Modifier.weight(1f), key = { if (it) "rush" else "rated" }) { setMode(it) }
            Spacer(Modifier.width(12.dp))
            Column(horizontalAlignment = Alignment.End) {
                Text("${Puzzles.rating}", style = Type.heading.copy(fontSize = 17.sp, color = Palette.gold), modifier = Modifier.testTag("puzzle-rating"))
                Text("rating", style = Type.small.copy(fontSize = 10.5.sp))
            }
        }
        val round = rush
        val state = runner
        when {
            pack == null -> PuzzlesLoading(Modifier.weight(1f))
            limit -> Box(Modifier.weight(1f).padding(16.dp), contentAlignment = Alignment.Center) {
                LimitCard(Premium.limitLine(PremiumFeature.PUZZLE), "puzzle-limit") { Premium.offer(PremiumFeature.PUZZLE) }
            }
            rushMode && (round == null || round.isOver) -> Column(Modifier.weight(1f).verticalScroll(rememberScrollState())) {
                RushCard(Puzzles.rushBest, round) { startRush() }
            }
            state != null -> Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).navigationBarsPadding(), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                if (!rushMode) ThemeRow { pickingTheme = true }
                if (rushMode && round != null) RushBar(round, now) { confirming = 1 }
                DrillPanel(state, hints = !rushMode, shows = !rushMode) {
                    val done = puzzle
                    if (!rushMode && done != null) Column(Modifier.padding(horizontal = 16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                        // Anything short of a clean solve joins the review queue.
                        if (state.outcome != null && state.outcome != Outcome.FIRST_TRY) RoomChip("Back for review tomorrow", tag = "puzzle-review-chip")
                        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            change?.let {
                                Text(if (it >= 0) "+$it" else "$it", modifier = Modifier.testTag("puzzle-change"),
                                    style = Type.body.copy(fontSize = 14.sp, fontWeight = FontWeight.Bold, color = if (it >= 0) Palette.good else Palette.bad))
                            }
                            Text("Puzzle ${done.rating}", style = Type.small.copy(fontSize = 12.sp, fontWeight = FontWeight.SemiBold))
                            Text(done.themeNames.take(3).joinToString(" · "), style = Type.small.copy(fontSize = 12.sp), maxLines = 1,
                                overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f))
                        }
                        GoldButton("Next puzzle", modifier = Modifier.fillMaxWidth().testTag("puzzle-next")) { nextRated() }
                    }
                }
                Spacer(Modifier.height(8.dp))
            }
            else -> Column(Modifier.weight(1f).padding(horizontal = 24.dp), verticalArrangement = Arrangement.Center, horizontalAlignment = Alignment.CenterHorizontally) {
                if (!rushMode && began) {
                    Text("No puzzles in this theme at your level yet.", style = Type.small.copy(fontSize = 14.sp), textAlign = TextAlign.Center)
                    Spacer(Modifier.height(12.dp))
                    QuietButton("Pick another theme", modifier = Modifier.testTag("puzzle-pick-theme")) { pickingTheme = true }
                }
            }
        }
    }

    if (confirming != 0) {
        val closing = confirming == 2
        AlertDialog(
            onDismissRequest = { confirming = 0 },
            containerColor = Palette.card,
            title = { Text("End this Rush?", style = Type.heading) },
            text = { Text("Your score so far counts toward your best.", style = Type.body) },
            confirmButton = {
                GoldButton(if (closing) "End and close" else "End the Rush", modifier = Modifier.testTag("rush-end-confirm")) {
                    confirming = 0
                    endRush()
                    if (closing) onExit()
                }
            },
            dismissButton = { QuietButton("Keep going") { confirming = 0 } },
        )
    }
}

/** The theme in use, one tap from the picker. */
@Composable
private fun ThemeRow(onClick: () -> Unit) {
    Row(
        Modifier.padding(horizontal = 16.dp).fillMaxWidth().card(padding = 12.dp, radius = 14.dp).clickable(onClick = onClick).testTag("puzzle-theme"),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(Puzzles.theme.group.glyph, fontSize = 16.sp, color = Palette.gold)
        Spacer(Modifier.width(10.dp))
        Text(Puzzles.theme.name, style = Type.body.copy(fontSize = 14.sp, fontWeight = FontWeight.SemiBold), modifier = Modifier.weight(1f), maxLines = 1)
        if (Puzzles.streak > 1) Text("${Puzzles.streak} in a row", style = Type.small.copy(fontSize = 12.sp, fontWeight = FontWeight.Bold, color = Palette.gold),
            modifier = Modifier.padding(end = 10.dp))
        Text("Theme  ›", style = Type.small.copy(fontSize = 12.sp))
    }
}

/** The clock, the score and the lives left, above the board during a Rush. */
@Composable
private fun RushBar(round: RushRound, now: Long, onStop: () -> Unit) {
    val left = ((round.endsAt - now) / 1000).coerceAtLeast(0)
    Row(
        Modifier.padding(horizontal = 16.dp).fillMaxWidth().card(padding = 10.dp, radius = 14.dp).testTag("rush-bar"),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text("%d:%02d".format(left / 60, left % 60), modifier = Modifier.testTag("rush-clock"),
            style = Type.heading.copy(fontSize = 17.sp, color = if (left < 20) Palette.bad else Palette.ink))
        Spacer(Modifier.weight(1f))
        Text("${round.score}", style = Type.title.copy(fontSize = 24.sp, color = Palette.gold), modifier = Modifier.testTag("rush-score"))
        Spacer(Modifier.weight(1f))
        Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) {
            for (i in 0 until RushRound.LIVES) Text(if (i < round.strikes) "✕" else "○", fontSize = 14.sp, color = if (i < round.strikes) Palette.bad else Palette.inkSoft)
        }
        Spacer(Modifier.width(12.dp))
        val pill = RoundedCornerShape(50)
        Text("End", style = Type.small.copy(fontSize = 13.sp, fontWeight = FontWeight.SemiBold, color = Palette.ink),
            modifier = Modifier.clip(pill).border(1.dp, Palette.inkSoft.copy(alpha = 0.5f), pill).clickable(onClick = onStop).padding(horizontal = 12.dp, vertical = 6.dp).testTag("rush-end"))
    }
}

/** Before a Rush and after one: the rules, the best score and the start button. */
@Composable
private fun RushCard(best: Int, last: RushRound?, onStart: () -> Unit) {
    Column(
        Modifier.padding(start = 16.dp, end = 16.dp, top = 24.dp).fillMaxWidth().card(padding = 24.dp).testTag("rush-card"),
        horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        Text("⚡", fontSize = 40.sp, color = Palette.gold)
        if (last != null && last.isOver) {
            Text(if (last.newBest) "New best!" else if (last.strikes >= RushRound.LIVES) "Three strikes" else "Time!",
                style = Type.title.copy(fontSize = 26.sp), modifier = Modifier.testTag("rush-over"))
            Text("${last.score} solved", style = Type.heading.copy(color = Palette.gold), modifier = Modifier.testTag("rush-result"))
        } else {
            Text("Puzzle Rush", style = Type.title.copy(fontSize = 26.sp))
            Text("Three minutes. The puzzles start easy and get harder with every one you solve. Three mistakes and you're out.",
                style = Type.small.copy(fontSize = 14.sp, lineHeight = 20.sp), textAlign = TextAlign.Center)
        }
        Text("Best: $best", style = Type.heading.copy(fontSize = 16.sp, color = Palette.inkSoft), modifier = Modifier.testTag("rush-best"))
        GoldButton(if (last?.isOver == true) "Play again" else "Start", modifier = Modifier.fillMaxWidth().testTag("rush-start")) { onStart() }
    }
}

/** Every theme, grouped, with how many puzzles each has. */
@Composable
private fun ThemePicker(pack: PuzzleLibrary?, selected: PuzzleTheme, onClose: () -> Unit, onPick: (PuzzleTheme) -> Unit) {
    val counts = remember(pack) {
        if (pack == null) emptyMap() else (listOf(PuzzleTheme.ALL) + PuzzleTheme.choices).associate { it.id to pack.count(it) }
    }
    @Composable
    fun Tile(option: PuzzleTheme, modifier: Modifier) {
        val on = option.id == selected.id
        val count = counts[option.id]
        Row(
            modifier.card(padding = 12.dp, radius = 18.dp, glow = if (on) Palette.gold else null)
                .clickable(enabled = count != 0) { onPick(option) }.testTag("theme-${option.id.ifEmpty { "all" }}"),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Column(Modifier.weight(1f)) {
                Text(option.name, style = Type.body.copy(fontSize = 14.sp, fontWeight = FontWeight.SemiBold), maxLines = 1, overflow = TextOverflow.Ellipsis)
                if (count != null) Text("%,d puzzles".format(count), style = Type.small.copy(fontSize = 11.sp))
            }
            if (on) Text("✓", style = Type.heading.copy(color = Palette.gold))
        }
    }
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).navigationBarsPadding().testTag("theme-picker")) {
        LearnTopBar("Puzzles", "Puzzle themes", onClose, trailing = null)
        Tile(PuzzleTheme.ALL, Modifier.padding(horizontal = 16.dp, vertical = 6.dp).fillMaxWidth())
        for (group in PuzzleTheme.Group.entries) {
            RoomSection(group.title)
            for (pair in PuzzleTheme.choices.filter { it.group == group }.chunked(2)) {
                Row(Modifier.padding(horizontal = 16.dp, vertical = 5.dp), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    for (option in pair) Tile(option, Modifier.weight(1f))
                    if (pair.size == 1) Spacer(Modifier.weight(1f))
                }
            }
        }
        Spacer(Modifier.height(24.dp))
    }
}

// MARK: - Review

/**
 * Missed puzzles, back on schedule (the iPhone's PuzzleReviewView). Plays what is due, never touches the
 * rating, and ends with "All caught up".
 */
@Composable
fun PuzzleReviewScreen(library: Library, onExit: () -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val sounds = remember { Sounds(context) }
    var queue by remember { mutableStateOf<List<String>>(emptyList()) }
    var index by remember { mutableIntStateOf(0) }
    var results by remember { mutableStateOf<List<Boolean>>(emptyList()) }
    var puzzle by remember { mutableStateOf<LichessPuzzle?>(null) }
    var runner by remember { mutableStateOf<DrillState?>(null) }
    var result by remember { mutableStateOf<PuzzleReviewQueue.Result?>(null) }
    var began by remember { mutableStateOf(false) }

    /** Puts the puzzle at [index] on the board, skipping any the pack no longer has. */
    fun showCurrent() {
        result = null
        while (index < queue.size) {
            val id = queue[index]
            val next = Puzzles.library?.puzzle(id)
            if (next != null) {
                puzzle = next
                runner = DrillState(next.drill, scope, null, library.course.lines, null, sounds, onFinished = { outcome ->
                    result = Puzzles.recordReview(next.id, outcome)
                    results = results + (outcome == Outcome.FIRST_TRY)
                }).also { it.begin() }
                return
            }
            Puzzles.dropReview(id)
            index += 1
        }
        puzzle = null
        runner = null
    }

    LaunchedEffect(Unit) {
        Puzzles.ready(context)
        if (!began) {
            queue = Puzzles.reviews.due(Puzzles.today).map { it.id }
            index = 0
            began = true
            showCurrent()
        }
    }

    Column(Modifier.fillMaxSize().testTag("review-room")) {
        RoomHeader("Review", "Missed puzzles, back on schedule", "review-close", onClose = onExit)
        val state = runner
        val shown = puzzle
        when {
            Puzzles.library == null || !began -> PuzzlesLoading(Modifier.weight(1f))
            state != null && shown != null -> Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).navigationBarsPadding(), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                val left = queue.size - index - 1
                Row(Modifier.padding(horizontal = 16.dp).fillMaxWidth().card(padding = 12.dp, radius = 16.dp), verticalAlignment = Alignment.CenterVertically) {
                    Text("${minOf(index + 1, queue.size)} of ${queue.size}", style = Type.heading.copy(fontSize = 16.sp), modifier = Modifier.testTag("review-count"))
                    Spacer(Modifier.width(10.dp))
                    Row(Modifier.weight(1f), horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                        for (clean in results.takeLast(12)) Box(Modifier.size(8.dp).clip(CircleShape).background(if (clean) Palette.good else Palette.bad))
                    }
                    Text(if (left == 0) "Last one" else "$left left", style = Type.small.copy(fontSize = 12.sp))
                }
                DrillPanel(state) {
                    Column(Modifier.padding(horizontal = 16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            result?.let { r ->
                                RoomChip(
                                    when (r.days) { null -> "Learned. It won't come back."; 1 -> "Back tomorrow"; else -> "Back in ${r.days} days" },
                                    tag = "review-result",
                                )
                            }
                            Spacer(Modifier.weight(1f))
                            Text(shown.themeNames.take(2).joinToString(" · "), style = Type.small.copy(fontSize = 12.sp), maxLines = 1)
                        }
                        GoldButton(if (index + 1 < queue.size) "Next puzzle" else "Finish", modifier = Modifier.fillMaxWidth().testTag("review-next")) {
                            index += 1
                            showCurrent()
                        }
                    }
                }
                Spacer(Modifier.height(8.dp))
            }
            else -> {
                val reviews = Puzzles.reviews
                val reviewed = results.size
                val clean = results.count { it }
                Column(
                    Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(horizontal = 20.dp).testTag("review-done"),
                    horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(14.dp),
                ) {
                    Text("✓", fontSize = 44.sp, color = Palette.gold, modifier = Modifier.padding(top = 28.dp))
                    Text("All caught up", style = Type.title.copy(fontSize = 26.sp))
                    if (reviewed > 0) Text("$reviewed reviewed · $clean clean", style = Type.small.copy(fontSize = 14.sp), modifier = Modifier.testTag("review-tally"))
                    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                        RoomStat("${reviews.items.size}", "in review", Modifier.weight(1f))
                        RoomStat(
                            when (val days = reviews.nextDue(Puzzles.today)?.let { (it - Puzzles.today).toInt() }) {
                                null -> "–"
                                1 -> "Tomorrow"
                                else -> if (days < 1) "Today" else "In $days days"
                            },
                            "next one", Modifier.weight(1f),
                        )
                        RoomStat("${reviews.learned}", "learned", Modifier.weight(1f))
                    }
                    RoomMessage(
                        when {
                            reviews.items.isEmpty() && reviews.learned == 0 && reviewed == 0 ->
                                "Nothing to review yet. A puzzle you miss in rated play comes back here the next day, then after 3, 7 and 16 days."
                            reviewed > 0 && clean == reviewed -> "Clean sweep. Each one comes back later, just before you'd forget it."
                            else -> "Missed puzzles come back here: tomorrow, then after 3, 7 and 16 days. Solve one cleanly each time and it's learned for good."
                        },
                        RoomTone.COACH,
                    )
                }
                GoldButton("Done", modifier = Modifier.fillMaxWidth().navigationBarsPadding().padding(horizontal = 20.dp, vertical = 8.dp).testTag("review-finish")) { onExit() }
            }
        }
    }
}

// MARK: - Cycles

private val cycleSizes = listOf(Triple(20, "Short", "about 15 min"), Triple(40, "Standard", "about 30 min"), Triple(80, "Long", "about an hour"))

/**
 * Cycles: the Woodpecker Method (the iPhone's PuzzleCyclesView). Solve a fixed set of puzzles, rest, then solve the
 * same set again in half the time, and again, until the patterns are instant.
 */
@Composable
fun PuzzleCyclesScreen(library: Library, onExit: () -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val sounds = remember { Sounds(context) }
    var puzzle by remember { mutableStateOf<LichessPuzzle?>(null) }
    var runner by remember { mutableStateOf<DrillState?>(null) }
    var choosing by remember { mutableStateOf(false) }
    var size by rememberSaveable { mutableIntStateOf(20) }
    var confirmingNew by remember { mutableStateOf(false) }
    var advancing by remember { mutableStateOf<Job?>(null) }
    var began by remember { mutableStateOf(false) }
    // The stopwatch: it runs only while it's the player's move, before any slip.
    var banked by remember { mutableStateOf(0.0) }
    var runningSince by remember { mutableStateOf<Long?>(null) }
    var now by remember { mutableLongStateOf(System.currentTimeMillis()) }

    fun elapsed(at: Long = System.currentTimeMillis()): Double = banked + (runningSince?.let { maxOf(0L, at - it) / 1000.0 } ?: 0.0)
    fun takeTime(): Double {
        val time = elapsed()
        banked = 0.0
        runningSince = null
        return time
    }

    fun showNext() {
        advancing?.cancel()
        banked = 0.0
        runningSince = null
        val pack = Puzzles.library
        while (true) {
            val id = Puzzles.cycleSet?.currentRun?.nextPuzzleId
            if (pack == null || id == null) { runner = null; puzzle = null; return }
            val next = pack.puzzle(id)
            if (next == null) {
                // The pack no longer has it, after an update: take it out and carry on.
                Puzzles.dropFromCycles(id)
                continue
            }
            puzzle = next
            runner = DrillState(next.drill, scope, null, library.course.lines, null, sounds, strict = true, onFinished = { outcome ->
                Puzzles.recordCycle(next.id, outcome == Outcome.FIRST_TRY, takeTime())
                // A clean solve moves straight on; a miss waits so the answer can be studied.
                if (outcome == Outcome.FIRST_TRY) advancing = scope.launch { delay(700); showNext() }
            }).also { it.begin() }
            return
        }
    }

    /** Stops the clock and keeps the time spent on an unfinished puzzle for the next visit. */
    fun pause() {
        val seconds = takeTime()
        if (runner?.done == false) Puzzles.pauseCycle(seconds)
    }

    fun close() {
        pause()
        advancing?.cancel()
        onExit()
    }

    fun startSet() {
        if (!Puzzles.startCycleSet(size)) return
        choosing = false
        showNext()
    }

    LaunchedEffect(Unit) {
        Puzzles.ready(context)
        if (!began) {
            began = true
            if (Puzzles.cycleSet?.stage is CycleSet.Stage.Playing) showNext()
        }
    }
    // The clock follows the board.
    val state = runner
    LaunchedEffect(state, state?.canMove, state?.slips, state?.done) {
        if (state != null && state.canMove && state.slips == 0) {
            if (runningSince == null) runningSince = System.currentTimeMillis()
            while (true) { now = System.currentTimeMillis(); delay(250) }
        } else {
            runningSince?.let { banked += maxOf(0L, System.currentTimeMillis() - it) / 1000.0 }
            runningSince = null
        }
    }
    BackHandler { close() }

    val set = Puzzles.cycleSet
    Column(Modifier.fillMaxSize().testTag("cycles-room")) {
        RoomHeader("Cycles", "The Woodpecker Method", "cycles-close", trailing = {
            if (set != null && !choosing && state != null) Text("New set", style = Type.small.copy(fontSize = 13.sp, fontWeight = FontWeight.SemiBold, color = Palette.gold),
                modifier = Modifier.clickable { pause(); advancing?.cancel(); runner = null; puzzle = null; choosing = true }.padding(8.dp).testTag("cycles-new-set"))
        }, onClose = { close() })
        val shown = puzzle
        when {
            Puzzles.library == null || !began -> PuzzlesLoading(Modifier.weight(1f))
            set == null || choosing -> {
                // Choosing a set.
                Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(horizontal = 20.dp).testTag("cycles-start"), verticalArrangement = Arrangement.spacedBy(14.dp)) {
                    Text("The same puzzles, faster each round", style = Type.title.copy(fontSize = 24.sp), modifier = Modifier.padding(top = 12.dp))
                    Text("Solve a set at your own pace. Rest a day, then solve it again in half the time. Repeat until you see the answers at a glance.",
                        style = Type.small.copy(fontSize = 14.sp, lineHeight = 20.sp))
                    if (Puzzles.setsFinished > 0) RoomChip(if (Puzzles.setsFinished == 1) "1 set finished" else "${Puzzles.setsFinished} sets finished")
                    Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                        for ((count, name, time) in cycleSizes) {
                            val on = count == size
                            Column(
                                Modifier.weight(1f).card(padding = 12.dp, radius = 18.dp, glow = if (on) Palette.gold else null).clickable { size = count }.testTag("cycles-size-$count"),
                                horizontalAlignment = Alignment.CenterHorizontally,
                            ) {
                                Text("$count", style = Type.title.copy(fontSize = 26.sp, color = if (on) Palette.gold else Palette.ink))
                                Text(name, style = Type.body.copy(fontSize = 13.sp, fontWeight = FontWeight.SemiBold))
                                Text(time, style = Type.small.copy(fontSize = 11.sp))
                            }
                        }
                    }
                    val level = CycleSet.level(Puzzles.rating)
                    val relation = if (level < Puzzles.rating) "a step below your %,d".format(Puzzles.rating) else "gentle for your %,d".format(Puzzles.rating)
                    RoomMessage("Puzzles around %,d, %s, so you learn to recognize the ideas instead of working them out.".format(level, relation), RoomTone.COACH)
                    if (set != null && Puzzles.cycleSetInProgress) Text(
                        when (val s = set.stage) {
                            is CycleSet.Stage.Playing -> "You're on cycle ${s.cycle} of your current set. A new set replaces it."
                            else -> "A new set replaces the one you're on."
                        },
                        style = Type.small.copy(fontSize = 12.5.sp),
                    )
                }
                Column(Modifier.navigationBarsPadding().padding(horizontal = 20.dp, vertical = 8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    GoldButton("Start cycle 1", modifier = Modifier.fillMaxWidth().testTag("cycles-begin")) {
                        if (Puzzles.cycleSetInProgress) confirmingNew = true else startSet()
                    }
                    if (set != null) QuietButton("Back to my set", modifier = Modifier.fillMaxWidth().testTag("cycles-back")) {
                        choosing = false
                        if (Puzzles.cycleSet?.stage is CycleSet.Stage.Playing) showNext()
                    }
                }
            }
            state != null && shown != null && set != null -> {
                val run = set.currentRun
                Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).navigationBarsPadding(), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    if (run != null) Row(
                        Modifier.padding(horizontal = 16.dp).fillMaxWidth().card(padding = 12.dp, radius = 16.dp).testTag("cycles-status"),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Column(Modifier.weight(1f)) {
                            Text("Cycle ${set.cycles.size}", style = Type.small.copy(fontSize = 11.sp, fontWeight = FontWeight.Bold, letterSpacing = 1.2.sp, color = Palette.gold))
                            Text("${minOf(run.attempts.size + 1, set.count)} of ${set.count}", style = Type.heading.copy(fontSize = 16.sp), modifier = Modifier.testTag("cycles-count"))
                        }
                        Column(horizontalAlignment = Alignment.End) {
                            Text(clockText(run.elapsed + elapsed(now)), style = Type.heading.copy(fontSize = 17.sp), modifier = Modifier.testTag("cycles-clock"))
                            Text(run.target?.let { "target ${clockText(it)}" } ?: "your pace", style = Type.small.copy(fontSize = 11.5.sp))
                        }
                    }
                    DrillPanel(state, hints = false, shows = true) {
                        // After a miss, the way on. A clean solve moves on by itself.
                        if (state.outcome != Outcome.FIRST_TRY) GoldButton(
                            if (Puzzles.cycleSet?.currentRun?.isFinished == true) "See how it went" else "Next puzzle",
                            modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp).testTag("cycles-next"),
                        ) { showNext() }
                    }
                    Spacer(Modifier.height(8.dp))
                }
            }
            set != null -> CycleResults(set, Modifier.weight(1f), onDone = { close() }, onNext = { if (Puzzles.startNextCycle()) showNext() }, onNewSet = { choosing = true })
            else -> PuzzlesLoading(Modifier.weight(1f))
        }
    }

    if (confirmingNew) AlertDialog(
        onDismissRequest = { confirmingNew = false },
        containerColor = Palette.card,
        title = { Text("Start a new set?", style = Type.heading) },
        text = { Text("A new set replaces the one you're on.", style = Type.body) },
        confirmButton = { GoldButton("Start a new set", modifier = Modifier.testTag("cycles-new-confirm")) { confirmingNew = false; startSet() } },
        dismissButton = { QuietButton("Keep my set") { confirmingNew = false } },
    )
}

/** Between cycles and at the end of a set: how each cycle went, what the coach makes of it, and what's next. */
@Composable
private fun CycleResults(set: CycleSet, modifier: Modifier, onDone: () -> Unit, onNext: () -> Unit, onNewSet: () -> Unit) {
    val runs = set.finishedRuns
    val last = runs.lastOrNull()
    val stage = set.stage
    val rest = set.restSuggested(Puzzles.today)
    Column(modifier.verticalScroll(rememberScrollState()).padding(horizontal = 20.dp).testTag("cycles-results"), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Text(if (stage is CycleSet.Stage.Between) "Cycle ${stage.next - 1} done" else "Set complete", style = Type.title.copy(fontSize = 26.sp),
            modifier = Modifier.padding(top = 16.dp).testTag("cycles-title"))
        if (last != null) Text(
            if (set.isComplete && runs.size > 1) "${runs.size} cycles · from ${clockText(runs.first().elapsed)} to ${clockText(last.elapsed)}"
            else "${set.count} puzzles in ${clockText(last.elapsed)} · ${last.cleanCount} clean",
            style = Type.small.copy(fontSize = 14.sp),
        )
        // A row for each cycle: its time, its target and how many were solved cleanly.
        for ((i, run) in runs.withIndex()) {
            Row(Modifier.fillMaxWidth().card(padding = 12.dp, radius = 16.dp), verticalAlignment = Alignment.CenterVertically) {
                Text("${i + 1}", style = Type.heading.copy(fontSize = 16.sp, color = Palette.gold), modifier = Modifier.width(26.dp))
                Column(Modifier.weight(1f)) {
                    Text(clockText(run.elapsed), style = Type.heading.copy(fontSize = 16.sp))
                    run.target?.let { Text("target ${clockText(it)}", style = Type.small.copy(fontSize = 11.5.sp, color = if (run.elapsed <= it) Palette.good else Palette.inkSoft)) }
                }
                Column(horizontalAlignment = Alignment.End) {
                    Text("${(run.accuracy * 100).toInt()}%", style = Type.heading.copy(fontSize = 16.sp))
                    Text("Solved cleanly", style = Type.small.copy(fontSize = 11.5.sp))
                }
            }
        }
        RoomMessage(
            if (stage is CycleSet.Stage.Between && last != null) {
                val opener = when {
                    runs.size == 1 && last.accuracy < 0.7 -> "Every answer seen once. The misses are fine: the first time through is for learning them."
                    runs.size == 1 -> "Every answer seen once, and most of them found on your own."
                    last.beatTarget == true -> "Under target. The answers are starting to come before you think."
                    else -> "Close. Speed comes as the answers feel familiar."
                }
                val plan = if (rest) "Sleep on it: patterns settle overnight. Cycle ${stage.next} tomorrow, target ${clockText(stage.target)}."
                else "Rested and ready. Cycle ${stage.next}: target ${clockText(stage.target)}. Trust your first look."
                "$opener $plan"
            } else "These ${set.count} patterns are yours now. Watch for them in your games.",
            RoomTone.COACH,
        )
    }
    Column(Modifier.navigationBarsPadding().padding(horizontal = 20.dp, vertical = 8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        if (stage is CycleSet.Stage.Between) {
            if (rest) {
                GoldButton("Done for today", modifier = Modifier.fillMaxWidth().testTag("cycles-done")) { onDone() }
                QuietButton("Start cycle ${stage.next} now", modifier = Modifier.fillMaxWidth().testTag("cycles-start-next")) { onNext() }
            } else {
                GoldButton("Start cycle ${stage.next}", modifier = Modifier.fillMaxWidth().testTag("cycles-start-next")) { onNext() }
                QuietButton("New set", modifier = Modifier.fillMaxWidth().testTag("cycles-new")) { onNewSet() }
            }
        } else {
            GoldButton("New set", modifier = Modifier.fillMaxWidth().testTag("cycles-new")) { onNewSet() }
            QuietButton("Done", modifier = Modifier.fillMaxWidth().testTag("cycles-done")) { onDone() }
        }
    }
}
