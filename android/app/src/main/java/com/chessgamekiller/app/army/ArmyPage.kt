package com.chessgamekiller.app.army

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.chessgamekiller.app.home.Page
import com.chessgamekiller.app.show.Show
import com.chessgamekiller.app.ui.Edge
import com.chessgamekiller.app.ui.Fonts
import com.chessgamekiller.app.ui.GoldButton
import com.chessgamekiller.app.ui.Palette
import com.chessgamekiller.app.ui.PieceArt
import com.chessgamekiller.app.ui.QuietButton
import com.chessgamekiller.app.ui.SectionTitle
import com.chessgamekiller.app.ui.Type
import com.chessgamekiller.app.ui.card
import com.chessgamekiller.app.ui.polishedEdge

/** The tag a piece's cell carries: "army-e-pawn", "army-queenside-knight". */
val ArmySlot.tag: String get() = "army-" + title.lowercase().replace(' ', '-')

/** What stands under a piece that has no name yet: "e-Pawn", "Knight". */
private val ArmySlot.shortTitle: String get() = if (isPawn) title else title.substringAfter(' ')

/** Three dots: one lit for each rank earned past Recruit. */
@Composable
private fun RankDots(rank: ArmyRank, modifier: Modifier = Modifier) {
    Row(modifier, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
        repeat(3) { i ->
            val on = i < rank.ordinal
            Box(
                Modifier.size(5.dp).clip(CircleShape).background(if (on) Palette.gold else Palette.ink.copy(alpha = 0.16f)),
            )
        }
    }
}

@Composable
private fun PieceCell(slot: ArmySlot, modifier: Modifier = Modifier, onOpen: () -> Unit) {
    val record = Army.record(slot)
    val shape = RoundedCornerShape(16.dp)
    Column(
        modifier.clip(shape).background(Palette.ink.copy(alpha = 0.045f)).polishedEdge(shape, Edge.GLASS)
            .clickable(onClick = onOpen).padding(vertical = 10.dp, horizontal = 4.dp).testTag(slot.tag),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        PieceArt(slot.piece(true), Modifier.size(46.dp))
        Text(
            record.name ?: slot.shortTitle,
            style = Type.small.copy(
                fontSize = 12.sp, fontWeight = FontWeight.SemiBold,
                // A Legend's name is written in gold.
                color = if (record.rank == ArmyRank.LEGEND) Palette.gold else if (record.name != null) Palette.ink else Palette.inkSoft,
            ),
            maxLines = 1, overflow = TextOverflow.Ellipsis, textAlign = TextAlign.Center,
            modifier = Modifier.padding(top = 4.dp),
        )
        RankDots(record.rank, Modifier.padding(top = 5.dp))
    }
}

@Composable
private fun StatLine(label: String, value: Int) {
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Text(label, style = Type.body.copy(fontSize = 14.sp, color = Palette.inkSoft), modifier = Modifier.weight(1f))
        Text("$value", style = Type.body.copy(fontSize = 14.sp, fontWeight = FontWeight.SemiBold))
    }
}

/**
 * Your army, as on the iPhone (ArmyViews): every piece remembers its games. The sixteen stand
 * four to a row, pawns first; tap one for its record. The ••• offers the army's film and
 * retiring the lot.
 */
@Composable
fun ArmyPage(onDone: () -> Unit) {
    // The army is loaded when the app starts (MainActivity); loading again here would undo a posed army in the tests.
    val context = LocalContext.current
    var menu by remember { mutableStateOf(false) }
    var retiring by remember { mutableStateOf(false) }
    var openName by rememberSaveable { mutableStateOf<String?>(null) }
    var renaming by remember { mutableStateOf<String?>(null) }

    Page("Your army", "page-army", onDone = onDone, doneTag = "army-done", more = { menu = true }, moreTag = "army-more") {
        Column(Modifier.padding(horizontal = 20.dp).padding(top = 6.dp)) {
            Text("Every piece remembers.", style = Type.heading.copy(fontSize = 18.sp))
            Text(
                "Win with them and they earn a name, then a battle scar, then a gold name.",
                style = Type.small.copy(fontSize = 14.sp, lineHeight = 20.sp), modifier = Modifier.padding(top = 4.dp),
            )
        }
        Army.quest()?.let { (slot, words) ->
            Row(
                Modifier.padding(horizontal = 16.dp).padding(top = 16.dp).fillMaxWidth().card(padding = 14.dp, radius = 20.dp)
                    .clickable { openName = slot.name }.testTag("army-quest"),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                PieceArt(slot.piece(true), Modifier.size(44.dp))
                Spacer(Modifier.width(12.dp))
                Column(Modifier.weight(1f)) {
                    Text("TODAY'S QUEST", style = Type.small.copy(fontSize = 10.5.sp, fontWeight = FontWeight.Bold, letterSpacing = 1.4.sp, color = Palette.gold))
                    Text(words, style = Type.body.copy(fontSize = 14.sp, lineHeight = 19.sp), modifier = Modifier.padding(top = 2.dp))
                }
            }
        }
        Column(Modifier.padding(horizontal = 16.dp).padding(top = 18.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            val pawns = ArmySlot.entries.filter { it.isPawn }
            val pieces = ArmySlot.entries.filter { !it.isPawn }
            for (row in (pawns + pieces).chunked(4)) {
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    for (slot in row) PieceCell(slot, Modifier.weight(1f)) { openName = slot.name }
                }
            }
        }

        val decorated = ArmySlot.entries.filter { Army.record(it).xp > 0 }.sortedByDescending { Army.record(it).xp }.take(3)
        if (decorated.isNotEmpty()) {
            SectionTitle("Most decorated")
            Column(Modifier.padding(horizontal = 16.dp).fillMaxWidth().card(padding = 6.dp, radius = 20.dp)) {
                for (slot in decorated) {
                    val r = Army.record(slot)
                    Row(
                        Modifier.fillMaxWidth().clickable { openName = slot.name }.padding(horizontal = 10.dp, vertical = 9.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        PieceArt(slot.piece(true), Modifier.size(38.dp))
                        Spacer(Modifier.width(10.dp))
                        Column(Modifier.weight(1f)) {
                            Text(r.name ?: slot.title, style = Type.body.copy(fontWeight = FontWeight.SemiBold, color = if (r.rank == ArmyRank.LEGEND) Palette.gold else Palette.ink), maxLines = 1)
                            Text("${r.rank.title} · ${slot.title}", style = Type.small.copy(fontSize = 12.5.sp), maxLines = 1)
                        }
                        Column(horizontalAlignment = Alignment.End) {
                            Text(if (r.wins == 1) "1 win" else "${r.wins} wins", style = Type.small.copy(fontSize = 12.5.sp, fontWeight = FontWeight.SemiBold, color = Palette.ink))
                            Text("${r.captures} taken", style = Type.small.copy(fontSize = 12.sp))
                        }
                    }
                }
            }
        }

        SectionTitle("Ranks")
        Column(Modifier.padding(horizontal = 16.dp).fillMaxWidth().card(padding = 14.dp, radius = 20.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            for (rank in ArmyRank.entries) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    RankDots(rank, Modifier.width(30.dp))
                    Column(Modifier.weight(1f)) {
                        Text(rank.title, style = Type.body.copy(fontSize = 15.sp, fontWeight = FontWeight.SemiBold, color = if (rank == ArmyRank.LEGEND) Palette.gold else Palette.ink))
                        Text(rank.reward, style = Type.small.copy(fontSize = 12.5.sp))
                    }
                    Text("${rank.threshold} XP", style = Type.small.copy(fontSize = 12.5.sp, fontWeight = FontWeight.SemiBold))
                }
            }
        }
        Text(
            "Games against the computer from the usual starting position count.",
            style = Type.small.copy(fontSize = 12.5.sp, lineHeight = 17.sp), textAlign = TextAlign.Center,
            modifier = Modifier.fillMaxWidth().padding(horizontal = 28.dp).padding(top = 18.dp),
        )
    }

    // One piece's record.
    openName?.let { name ->
        val slot = ArmySlot.valueOf(name)
        val r = Army.record(slot)
        AlertDialog(
            onDismissRequest = { openName = null },
            containerColor = Palette.card,
            modifier = Modifier.testTag("army-piece"),
            title = {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    PieceArt(slot.piece(true), Modifier.size(56.dp))
                    Spacer(Modifier.width(12.dp))
                    Column {
                        Text(r.name ?: slot.title, style = Type.heading.copy(color = if (r.rank == ArmyRank.LEGEND) Palette.gold else Palette.ink), modifier = Modifier.testTag("army-piece-name"))
                        Text("${r.rank.title} · ${slot.title}", style = Type.small.copy(fontSize = 13.sp))
                    }
                }
            },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Row(verticalAlignment = Alignment.Bottom) {
                        Text("${r.xp} XP", style = Type.title.copy(fontSize = 24.sp, fontFamily = Fonts.geist, fontWeight = FontWeight.SemiBold), modifier = Modifier.weight(1f))
                        r.rank.next?.let { Text("${(it.threshold - r.xp).coerceAtLeast(0)} to ${it.title}", style = Type.small.copy(fontSize = 13.sp)) }
                    }
                    val bar = RoundedCornerShape(50)
                    Box(Modifier.fillMaxWidth().height(6.dp).clip(bar).background(Palette.ink.copy(alpha = 0.1f))) {
                        Box(Modifier.fillMaxWidth(Army.rankProgress(slot).coerceAtLeast(0.02f)).height(6.dp).clip(bar).background(Palette.gold))
                    }
                    Spacer(Modifier.height(4.dp))
                    StatLine("Games", r.games)
                    StatLine("Wins", r.wins)
                    StatLine("Captures", r.captures)
                    StatLine("Material taken", r.captureValue)
                    StatLine("Checkmates", r.mates)
                    if (slot.isPawn) StatLine("Promotions", r.promotions)
                    StatLine("Times fallen", r.falls)
                    StatLine("Piece of the Match", r.honors)
                    if (r.name == null) Text("It earns a name at ${ArmyRank.VETERAN.threshold} XP.", style = Type.small.copy(fontSize = 12.5.sp))
                }
            },
            confirmButton = { GoldButton("Done", modifier = Modifier.testTag("army-piece-done")) { openName = null } },
            dismissButton = { if (r.name != null) QuietButton("Rename", modifier = Modifier.testTag("army-piece-rename")) { renaming = r.name } },
        )
    }

    // A new name for a piece that has earned one.
    val slotRenamed = openName?.let { ArmySlot.valueOf(it) }
    if (renaming != null && slotRenamed != null) {
        AlertDialog(
            onDismissRequest = { renaming = null },
            containerColor = Palette.card,
            title = { Text("Rename", style = Type.heading) },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    OutlinedTextField(
                        value = renaming ?: "", onValueChange = { renaming = it.take(20) }, singleLine = true,
                        modifier = Modifier.fillMaxWidth().testTag("army-name-field"),
                        colors = OutlinedTextFieldDefaults.colors(focusedBorderColor = Palette.gold, unfocusedBorderColor = Palette.line, focusedTextColor = Palette.ink, unfocusedTextColor = Palette.ink),
                    )
                    Text("Up to 20 characters.", style = Type.small.copy(fontSize = 12.5.sp))
                }
            },
            confirmButton = {
                GoldButton("Save", modifier = Modifier.testTag("army-name-save"), enabled = !renaming.isNullOrBlank()) {
                    Army.rename(slotRenamed, renaming ?: ""); renaming = null
                }
            },
            dismissButton = { QuietButton("Cancel") { renaming = null } },
        )
    }

    // The ••• menu.
    if (menu) {
        AlertDialog(
            onDismissRequest = { menu = false },
            containerColor = Palette.card,
            title = { Text("Your army", style = Type.heading) },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    QuietButton("How the army works", modifier = Modifier.fillMaxWidth().testTag("army-how")) {
                        menu = false; Army.markFilmSeen(); Show.again(context, "army-film")
                    }
                    QuietButton("Retire the whole army", modifier = Modifier.fillMaxWidth().testTag("army-retire")) { menu = false; retiring = true }
                }
            },
            confirmButton = { QuietButton("Close", modifier = Modifier.testTag("army-menu-close")) { menu = false } },
        )
    }
    if (retiring) {
        AlertDialog(
            onDismissRequest = { retiring = false },
            containerColor = Palette.card,
            title = { Text("Retire the whole army?", style = Type.heading) },
            text = { Text("Every name, rank and record is cleared, and sixteen recruits take their places. This can't be undone.", style = Type.body) },
            confirmButton = { QuietButton("Retire", modifier = Modifier.testTag("army-retire-yes")) { Army.retireAll(); retiring = false } },
            dismissButton = { GoldButton("Keep them") { retiring = false } },
        )
    }
}
