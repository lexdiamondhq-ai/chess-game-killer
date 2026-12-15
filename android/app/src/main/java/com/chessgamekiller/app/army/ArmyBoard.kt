package com.chessgamekiller.app.army

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.chessgamekiller.app.R
import com.chessgamekiller.app.ui.Fonts
import com.chessgamekiller.app.ui.Palette
import com.chessgamekiller.app.ui.PieceArt
import com.chessgamekiller.app.ui.Type

/** How the army lines up for a game: the pawns in front, the back rank behind, files a to h. */
object ArmyRanks {
    val pawns: List<ArmySlot> = ArmySlot.entries.filter { it.isPawn }.sortedBy { it.file }
    val backRank: List<ArmySlot> = ArmySlot.entries.filter { !it.isPawn }.sortedBy { it.file }
    val rows: List<List<ArmySlot>> = listOf(pawns, backRank)

    /** The piece that shines when the page opens: the tapped one, else the most decorated, else the King. */
    fun shown(tapped: ArmySlot?, xp: (ArmySlot) -> Int): ArmySlot =
        tapped ?: ArmySlot.entries.filter { xp(it) > 0 }.maxByOrNull { xp(it) } ?: ArmySlot.KING

    /** "Veteran · Queen · 9 wins" */
    fun line(slot: ArmySlot, record: PieceRecord): String =
        "${record.rank.title} · ${slot.title} · ${if (record.wins == 1) "1 win" else "${record.wins} wins"}"
}

private val PlateGold = Color(0xFFF2CF7A)
private val Champagne = Color(0xFFE9CF8F)

/**
 * The army on two ranks of the Noir board, as on the iPhone (ArmyNoirBoard.swift, Alex's pick of
 * 2026-12-14): Noir's own marble, its two nearest ranks, in the dark frame with its fine champagne
 * line. Always Noir, whatever board Settings picks. The piece in [focused] shines gold.
 */
@Composable
internal fun ArmyNoirBoard(focused: ArmySlot, modifier: Modifier = Modifier, onTap: (ArmySlot) -> Unit) {
    val frame = RoundedCornerShape(9.dp)
    val inner = RoundedCornerShape(3.dp)
    Box(
        modifier
            .fillMaxWidth()
            .shadow(14.dp, frame, ambientColor = Color.Black, spotColor = Color.Black)
            .clip(frame)
            .background(Brush.verticalGradient(listOf(Color(0xFF1C1C1F), Color(0xFF0E0E10))))
            .border(0.75.dp, Color.White.copy(alpha = 0.07f), frame)
            .padding(8.dp)
            .border(0.75.dp, Champagne.copy(alpha = 0.55f), inner)
            .padding(4.dp)
            .testTag("army-board"),
    ) {
        Box(Modifier.fillMaxWidth().aspectRatio(8f / ArmyRanks.rows.size)) {
            Image(painterResource(R.drawable.army_noir_strip), contentDescription = null, contentScale = ContentScale.FillBounds, modifier = Modifier.fillMaxSize())
            Column(Modifier.fillMaxSize()) {
                for (row in ArmyRanks.rows) {
                    Row(Modifier.weight(1f).fillMaxWidth()) {
                        for (slot in row) ArmySquare(slot, lit = slot == focused, modifier = Modifier.weight(1f).fillMaxSize()) { onTap(slot) }
                    }
                }
            }
        }
    }
}

@Composable
private fun ArmySquare(slot: ArmySlot, lit: Boolean, modifier: Modifier, onTap: () -> Unit) {
    val record = Army.record(slot)
    Box(
        modifier
            .then(
                if (lit) Modifier.background(Brush.radialGradient(listOf(PlateGold.copy(alpha = 0.32f), PlateGold.copy(alpha = 0.06f)))).border(2.dp, PlateGold)
                else Modifier,
            )
            .clickable(onClick = onTap)
            .semantics {
                contentDescription = "${record.name ?: slot.title}, ${ArmyRanks.line(slot, record)}"
                selected = lit
            }
            .testTag(slot.tag),
        contentAlignment = Alignment.Center,
    ) {
        PieceArt(
            slot.piece(true),
            Modifier.fillMaxSize(0.88f).graphicsLayer { val s = if (lit) 1.06f else 1f; scaleX = s; scaleY = s },
        )
    }
}

/** The shining piece's gold plate under the board: its name in carved capitals, its rank, place and wins. It opens the piece's story. */
@Composable
internal fun ArmyNameplate(slot: ArmySlot, modifier: Modifier = Modifier, onOpen: () -> Unit) {
    val record = Army.record(slot)
    val gold = Palette.gold
    val shape = RoundedCornerShape(16.dp)
    Row(
        modifier
            .fillMaxWidth()
            .clip(shape)
            .background(Brush.horizontalGradient(listOf(gold.copy(alpha = 0.16f), gold.copy(alpha = 0.04f))))
            .border(1.dp, gold.copy(alpha = 0.45f), shape)
            .clickable(onClick = onOpen)
            .padding(horizontal = 14.dp, vertical = 12.dp)
            .testTag("army-nameplate"),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        PieceArt(slot.piece(true), Modifier.size(44.dp))
        Spacer(Modifier.width(12.dp))
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
            Text(
                (record.name ?: slot.title).uppercase(),
                style = TextStyle(fontFamily = Fonts.carved, fontWeight = FontWeight.Bold, fontSize = 19.sp, letterSpacing = 1.sp, color = gold),
                maxLines = 1, overflow = TextOverflow.Ellipsis,
                modifier = Modifier.testTag("army-nameplate-name"),
            )
            Text(ArmyRanks.line(slot, record), style = Type.small.copy(fontSize = 13.sp), modifier = Modifier.testTag("army-nameplate-line"))
            RankDots(record.rank, Modifier.padding(top = 2.dp))
        }
        Text("›", style = Type.body.copy(color = gold, fontSize = 20.sp, fontWeight = FontWeight.SemiBold))
    }
}
