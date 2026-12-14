package com.chessgamekiller.app.home

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.chessgamekiller.app.Progress
import com.chessgamekiller.app.game.Rival
import com.chessgamekiller.app.ui.Fonts
import com.chessgamekiller.app.ui.GoldButton
import com.chessgamekiller.app.ui.Type

private val PageGold = Color(0xFFE8C27A)

/**
 * A rival's own page, as on the iPhone (RivalPage): his picture from edge to edge, his rank and
 * rating, his name carved in gold, one line of who he is, "How he plays" on four lines
 * (Aggression, Risk, Patience, Endgames), three things he does on the board, and one gold Play.
 * A rival you can't face yet shows what opens him. Always night in here.
 */
@Composable
fun RivalPage(rival: Rival, onBack: () -> Unit, onPlay: (Rival) -> Unit) {
    BackHandler(onBack = onBack)
    val open = com.chessgamekiller.app.premium.Premium.rivalOpen(rival)
    val beaten = rival.name in Progress.beaten
    Box(Modifier.fillMaxSize().background(Color(0xFF0B0C0F)).testTag("rival-page")) {
        Image(
            painterResource(rival.still), contentDescription = null,
            contentScale = ContentScale.Crop, alignment = Alignment.TopCenter, modifier = Modifier.fillMaxSize(),
        )
        Box(
            Modifier.fillMaxSize().background(
                Brush.verticalGradient(0f to Color.Black.copy(alpha = 0.25f), 0.3f to Color.Transparent, 0.52f to Color.Black.copy(alpha = 0.82f), 0.7f to Color(0xFF0B0C0F)),
            ),
        )
        Column(
            Modifier.fillMaxSize().verticalScroll(rememberScrollState()).statusBarsPadding().navigationBarsPadding()
                .padding(horizontal = 22.dp).padding(bottom = 18.dp),
        ) {
            // His picture keeps the top of the page to itself.
            Spacer(Modifier.height(330.dp))
            Text(
                "RANK ${rival.numeral}  ·  ${rival.elo.uppercase()}" + if (beaten) "  ·  BEATEN" else "",
                style = Type.small.copy(fontSize = 10.5.sp, fontWeight = FontWeight.Bold, letterSpacing = 2.sp, color = PageGold), maxLines = 1,
            )
            Text(
                rival.title.uppercase(),
                style = TextStyle(fontFamily = Fonts.carved, fontWeight = FontWeight.Bold, fontSize = 29.sp, letterSpacing = 2.sp, color = PageGold),
                maxLines = 1, modifier = Modifier.padding(top = 6.dp).testTag("rival-page-name"),
            )
            Text(
                rival.blurb,
                style = TextStyle(fontFamily = Fonts.display, fontStyle = FontStyle.Italic, fontSize = 15.sp, lineHeight = 21.sp, color = Color.White.copy(alpha = 0.8f)),
                modifier = Modifier.padding(top = 8.dp),
            )
            Text(
                "HOW HE PLAYS",
                style = Type.small.copy(fontSize = 10.sp, fontWeight = FontWeight.Bold, letterSpacing = 2.sp, color = Color.White.copy(alpha = 0.55f)),
                modifier = Modifier.padding(top = 20.dp, bottom = 10.dp),
            )
            Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                for (pair in rival.dials.chunked(2)) {
                    Row(horizontalArrangement = Arrangement.spacedBy(20.dp)) {
                        for (dial in pair) DialLine(dial.name, dial.word, dial.amount, Modifier.weight(1f), onDark = true)
                    }
                }
            }
            Column(Modifier.padding(top = 18.dp), verticalArrangement = Arrangement.spacedBy(7.dp)) {
                for (habit in rival.habits) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text("◆", style = Type.small.copy(fontSize = 8.sp, color = PageGold))
                        Spacer(Modifier.size(10.dp))
                        Text(habit, style = Type.body.copy(fontSize = 14.sp, color = Color.White.copy(alpha = 0.86f)))
                    }
                }
            }
            Spacer(Modifier.height(22.dp))
            if (open) {
                GoldButton("▶  ${rival.playLabel}", modifier = Modifier.fillMaxWidth().testTag("rival-page-play")) { onPlay(rival) }
            } else {
                // A locked rival: what opens him, on a dark plate. A tap shows what Premium opens.
                val shape = RoundedCornerShape(50)
                Box(
                    Modifier.fillMaxWidth().defaultMinSize(minHeight = 48.dp).clip(shape).background(Color.White.copy(alpha = 0.07f))
                        .border(0.9.dp, Color.White.copy(alpha = 0.22f), shape).clickable { onPlay(rival) }.testTag("rival-page-locked"),
                    contentAlignment = Alignment.Center,
                ) {
                    Text("🔒  ${Rival.lockWords(rival)}", style = Type.button.copy(fontSize = 15.sp, color = Color.White.copy(alpha = 0.85f)))
                }
            }
        }
        Box(
            Modifier.statusBarsPadding().padding(start = 16.dp, top = 10.dp).size(40.dp).clip(CircleShape).background(Color.Black.copy(alpha = 0.35f))
                .border(0.75.dp, Color.White.copy(alpha = 0.25f), CircleShape).clickable(onClick = onBack).testTag("rival-page-close"),
            contentAlignment = Alignment.Center,
        ) { Text("✕", style = Type.button.copy(fontSize = 14.sp, color = Color.White.copy(alpha = 0.9f))) }
    }
}
