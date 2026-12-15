package com.chessgamekiller.app.rooms

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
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
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.sp
import com.chessgamekiller.app.show.Show
import com.chessgamekiller.app.ui.Fonts
import com.chessgamekiller.app.ui.Type

/** The castle's own colors (iOS CastleStyle): its rooms are always night, as the rivals' hall is. */
object Castle {
    val stone = Color(0xFF0B0C0F)
    val ink = Color(0xFFF5F0E6)
    val ink2 = Color(0xFFF5F0E6).copy(alpha = 0.68f)
    val gold = Color(0xFFE8C27A)
    val panel = Color(0xFF16171C).copy(alpha = 0.86f)
    val edge = Color.White.copy(alpha = 0.16f)
}

/** A carved heading inside a room: "BEST WINS". */
@Composable
fun CastleTitle(text: String, modifier: Modifier = Modifier) {
    Text(
        text.uppercase(),
        style = TextStyle(fontFamily = Fonts.carved, fontWeight = FontWeight.Bold, fontSize = 13.sp, letterSpacing = 2.5.sp, color = Castle.gold),
        modifier = modifier.padding(top = 22.dp, bottom = 10.dp),
    )
}

/** A smoked panel on the room's stone. */
fun Modifier.castleCard(padding: Dp = 16.dp, radius: Dp = 20.dp): Modifier {
    val shape = RoundedCornerShape(radius)
    return this.clip(shape).background(Castle.panel).border(0.75.dp, Castle.edge, shape).padding(padding)
}

/**
 * One room of the castle, full screen, as on the iPhone (CastleRoom): its short film the first
 * time you walk in, then the room over its own picture, darkened toward the floor. The bar has a
 * cross, the room's name carved in gold, and a round play button to watch the film again.
 */
@Composable
fun CastleRoom(
    title: String, film: String, backdrop: Int, tag: String, closeTag: String,
    onBack: () -> Unit, content: @Composable ColumnScope.() -> Unit,
) {
    BackHandler(onBack = onBack)
    val context = LocalContext.current
    LaunchedEffect(Unit) { Show.once(context, film) }
    Box(Modifier.fillMaxSize().background(Castle.stone)) {
        Image(
            painterResource(backdrop), contentDescription = null,
            contentScale = ContentScale.Crop, alignment = Alignment.TopCenter, modifier = Modifier.fillMaxWidth().height(430.dp),
        )
        Box(
            Modifier.fillMaxWidth().height(430.dp).background(
                Brush.verticalGradient(0f to Castle.stone.copy(alpha = 0.55f), 0.45f to Castle.stone.copy(alpha = 0.72f), 1f to Castle.stone),
            ),
        )
        Column(Modifier.fillMaxSize().statusBarsPadding().testTag(tag)) {
            Box(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 10.dp)) {
                Box(
                    Modifier.align(Alignment.CenterStart).size(40.dp).clip(CircleShape).background(Color.White.copy(alpha = 0.08f))
                        .border(0.75.dp, Color.White.copy(alpha = 0.22f), CircleShape).clickable(onClick = onBack).testTag(closeTag),
                    contentAlignment = Alignment.Center,
                ) { Text("✕", style = Type.button.copy(fontSize = 14.sp, color = Color.White.copy(alpha = 0.9f))) }
                // The room's name keeps clear of both round buttons, as on the iPhone (52 either side).
                Text(
                    title.uppercase(),
                    style = TextStyle(fontFamily = Fonts.carved, fontWeight = FontWeight.Bold, fontSize = 16.sp, letterSpacing = 4.sp, color = Castle.gold),
                    maxLines = 1, softWrap = false, overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis,
                    textAlign = androidx.compose.ui.text.style.TextAlign.Center,
                    modifier = Modifier.align(Alignment.Center).padding(horizontal = 52.dp).testTag("$tag-title"),
                )
                // Watch again: a round play button, the twin of the cross.
                Box(
                    Modifier.align(Alignment.CenterEnd).size(40.dp).clip(CircleShape).background(Color.White.copy(alpha = 0.08f))
                        .border(0.75.dp, Castle.gold.copy(alpha = 0.55f), CircleShape)
                        .clickable(onClickLabel = "Watch again") { Show.again(context, film) }
                        .semantics { contentDescription = "Watch again" }
                        .testTag("$tag-film"),
                    contentAlignment = Alignment.Center,
                ) { Text("▶", style = Type.button.copy(fontSize = 13.sp, color = Castle.gold)) }
            }
            Column(Modifier.weight(1f).fillMaxWidth().verticalScroll(rememberScrollState()).padding(horizontal = 16.dp)) {
                content()
                Spacer(Modifier.navigationBarsPadding().height(28.dp))
            }
        }
    }
}
