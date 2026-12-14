package com.chessgamekiller.app.home

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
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
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.chessgamekiller.app.Progress
import com.chessgamekiller.app.game.Rival
import com.chessgamekiller.app.ui.ChessBoard
import com.chessgamekiller.app.ui.Fonts
import com.chessgamekiller.app.ui.GoldButton
import com.chessgamekiller.app.ui.Palette
import com.chessgamekiller.app.ui.RoomLight
import com.chessgamekiller.app.ui.Type
import com.chessgamekiller.app.ui.card
import kotlinx.coroutines.launch

private val HallGold = Color(0xFFE8C27A)

/** A round glass button with a cross, at the top left of a room. */
@Composable
private fun CloseButton(tag: String, onDark: Boolean, onClick: () -> Unit) {
    val ink = if (onDark) Color.White else Palette.ink
    Box(
        Modifier.size(40.dp).clip(CircleShape).background(ink.copy(alpha = 0.08f))
            .border(0.75.dp, ink.copy(alpha = 0.22f), CircleShape).clickable(onClick = onClick).testTag(tag),
        contentAlignment = Alignment.Center,
    ) { Text("✕", style = Type.button.copy(fontSize = 14.sp, color = ink.copy(alpha = 0.9f))) }
}

/**
 * The rivals' hall, as on the iPhone (RivalsView): the six rivals as tall posters you swipe, each
 * the still of its film with its rank, its name carved under it, one line on how it plays, and a
 * gold Face button. The numerals under the posters say where you are, and a tap on one goes there.
 * Always night in here, whatever the rest of the app wears.
 */
@OptIn(ExperimentalFoundationApi::class)
@Composable
fun RivalsHall(onBack: () -> Unit, onFace: (Rival) -> Unit) {
    BackHandler(onBack = onBack)
    val pager = rememberPagerState(initialPage = Progress.upNext.ordinal) { Rival.entries.size }
    val scope = rememberCoroutineScope()
    Box(Modifier.fillMaxSize().background(Color(0xFF0B0C0F)).testTag("rivals-hall")) {
        Column(
            Modifier.fillMaxSize().statusBarsPadding().navigationBarsPadding(),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Box(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 10.dp)) {
                CloseButton("hall-close", onDark = true, onClick = onBack)
                Column(Modifier.align(Alignment.Center), horizontalAlignment = Alignment.CenterHorizontally) {
                    Text("RIVALS", style = Type.label.copy(fontSize = 17.sp, letterSpacing = 6.sp, color = HallGold))
                    Text(
                        "Beat each one to climb",
                        style = TextStyle(fontFamily = Fonts.display, fontStyle = FontStyle.Italic, fontSize = 12.5.sp, color = Color.White.copy(alpha = 0.6f)),
                    )
                }
            }
            HorizontalPager(
                state = pager,
                pageSpacing = 14.dp,
                contentPadding = PaddingValues(horizontal = 30.dp),
                modifier = Modifier.weight(1f).testTag("hall-pager"),
            ) { page -> Poster(Rival.entries[page], onFace) }
            Row(Modifier.padding(top = 8.dp, bottom = 16.dp), horizontalArrangement = Arrangement.spacedBy(18.dp)) {
                Rival.entries.forEachIndexed { i, rival ->
                    val on = pager.currentPage == i
                    Column(
                        Modifier.clip(RoundedCornerShape(10.dp))
                            .clickable {
                                scope.launch {
                                    // Under the tap tests it jumps, so nothing waits on the slide.
                                    if (com.chessgamekiller.app.show.UnderTest.on) pager.scrollToPage(i) else pager.animateScrollToPage(i)
                                }
                            }
                            .padding(horizontal = 8.dp, vertical = 6.dp)
                            .testTag("hall-tick-${rival.name.lowercase()}"),
                        horizontalAlignment = Alignment.CenterHorizontally,
                    ) {
                        Text(rival.numeral, style = Type.label.copy(fontSize = 11.sp, letterSpacing = 1.sp, color = if (on) HallGold else Color.White.copy(alpha = 0.45f)))
                        Box(Modifier.padding(top = 5.dp).size(4.dp).clip(CircleShape).background(if (on) HallGold else Color.White.copy(alpha = 0.22f)))
                    }
                }
            }
        }
    }
}

@Composable
private fun Poster(rival: Rival, onFace: (Rival) -> Unit) {
    val shape = RoundedCornerShape(28.dp)
    val beaten = rival.name in Progress.beaten
    Box(
        Modifier.fillMaxSize().padding(vertical = 8.dp)
            .shadow(18.dp, shape, ambientColor = Color.Black, spotColor = Color.Black)
            .clip(shape)
            .background(Color.Black)
            .border(0.9.dp, Brush.verticalGradient(listOf(Color.White.copy(alpha = 0.32f), Color.White.copy(alpha = 0.07f))), shape)
            .testTag("hall-${rival.name.lowercase()}"),
    ) {
        Image(
            painterResource(rival.still), contentDescription = null,
            contentScale = ContentScale.Crop, alignment = Alignment.TopCenter, modifier = Modifier.fillMaxSize(),
        )
        Box(
            Modifier.fillMaxSize().background(
                Brush.verticalGradient(0f to Color.Transparent, 0.42f to Color.Transparent, 0.78f to Color.Black.copy(alpha = 0.9f), 1f to Color.Black),
            ),
        )
        Column(
            Modifier.align(Alignment.BottomCenter).fillMaxWidth().padding(horizontal = 20.dp, vertical = 22.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Text(
                "RANK ${rival.numeral}  ·  ${rival.elo.uppercase()}" + when {
                    beaten -> "  ·  BEATEN"
                    !com.chessgamekiller.app.premium.Premium.rivalOpen(rival) -> "  ·  LOCKED"
                    else -> ""
                },
                style = Type.small.copy(fontSize = 10.sp, fontWeight = FontWeight.Bold, letterSpacing = 2.sp, color = HallGold), maxLines = 1,
            )
            Text(
                rival.title.uppercase(),
                style = Type.label.copy(fontSize = 25.sp, letterSpacing = 2.sp, color = Color.White), maxLines = 1,
                modifier = Modifier.padding(top = 8.dp),
            )
            Text(
                rival.lore,
                style = TextStyle(fontFamily = Fonts.display, fontStyle = FontStyle.Italic, fontSize = 14.sp, lineHeight = 19.sp, color = Color.White.copy(alpha = 0.78f), textAlign = TextAlign.Center),
                modifier = Modifier.padding(top = 6.dp),
            )
            Spacer(Modifier.height(16.dp))
            val open = com.chessgamekiller.app.premium.Premium.rivalOpen(rival)
            GoldButton(if (open) rival.faceLabel else "🔒  ${Rival.lockWords(rival)}", modifier = Modifier.fillMaxWidth().testTag("face-${rival.name.lowercase()}")) { onFace(rival) }
        }
    }
}

/** Famous Games: the classics, each with its last position and its story. A tap replays one. */
@Composable
fun FamousGames(onBack: () -> Unit, onOpen: (ClassicGame) -> Unit) {
    BackHandler(onBack = onBack)
    val context = LocalContext.current
    val games = remember { Classics.all(context) }
    Box(Modifier.fillMaxSize().background(Palette.night)) {
        RoomLight(Modifier.fillMaxWidth().height(300.dp))
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).statusBarsPadding().navigationBarsPadding().testTag("famous-page")) {
            Row(Modifier.padding(horizontal = 16.dp, vertical = 10.dp), verticalAlignment = Alignment.CenterVertically) {
                CloseButton("famous-close", onDark = Palette.dark, onClick = onBack)
                Spacer(Modifier.width(14.dp))
                Column {
                    Text("Famous Games", style = Type.title.copy(fontSize = 27.sp))
                    Text("${games.size} games worth knowing by heart", style = Type.small)
                }
            }
            Column(Modifier.padding(horizontal = 16.dp, vertical = 8.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                for (game in games) {
                    Row(
                        Modifier.fillMaxWidth().card(padding = 12.dp).clickable { onOpen(game) }.testTag("famous-${game.id}"),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Box(Modifier.size(64.dp).clip(RoundedCornerShape(5.dp))) {
                            ChessBoard(position = game.frames.last(), flipped = game.flipped, interactive = false, coordinates = false, tagged = false)
                        }
                        Spacer(Modifier.width(12.dp))
                        Column(Modifier.weight(1f)) {
                            Text(game.title, style = Type.heading.copy(fontSize = 17.sp), maxLines = 1)
                            Text(game.players, style = Type.small.copy(fontSize = 12.sp), maxLines = 1)
                            Text(game.story, style = Type.small.copy(fontSize = 12.sp, color = Palette.inkFaint), maxLines = 2)
                        }
                    }
                }
            }
            Spacer(Modifier.height(24.dp))
        }
    }
}
