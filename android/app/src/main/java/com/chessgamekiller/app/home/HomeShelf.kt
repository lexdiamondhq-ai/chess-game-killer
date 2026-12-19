package com.chessgamekiller.app.home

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
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.chessgamekiller.app.R
import com.chessgamekiller.app.army.Army
import com.chessgamekiller.app.online.MyGame
import com.chessgamekiller.app.online.Online
import com.chessgamekiller.app.ui.Edge
import com.chessgamekiller.app.ui.Fonts
import com.chessgamekiller.app.ui.Palette
import com.chessgamekiller.app.ui.PieceArt
import com.chessgamekiller.app.ui.Polish
import com.chessgamekiller.app.ui.SectionTitle
import com.chessgamekiller.app.ui.TabIcon
import com.chessgamekiller.app.ui.TabKind
import com.chessgamekiller.app.ui.Type
import com.chessgamekiller.app.ui.card
import com.chessgamekiller.app.ui.polishedEdge
import androidx.lifecycle.repeatOnLifecycle
import kotlinx.coroutines.delay
import kotlin.math.abs

private val eyebrow get() = Type.small.copy(fontSize = 9.5.sp, fontWeight = FontWeight.Bold, letterSpacing = 1.2.sp, color = Palette.gold)

/** The games against people that are still going: yours to move first, then the newest. */
internal fun liveGames(): List<MyGame> =
    Online.games.filter { it.status != "over" }.sortedWith(compareByDescending<MyGame> { it.yourTurn }.thenByDescending { it.updatedAt })

/**
 * Keeps the games against people and the challenges for you fresh while the page that shows them
 * is in sight: at once, every 15 s, and again the moment the app comes back from the background
 * (the iPhone's Home does the same). It stops while the app is away.
 */
@Composable
internal fun PeopleWatch() {
    val owner = androidx.lifecycle.compose.LocalLifecycleOwner.current
    LaunchedEffect(owner) {
        if (!Online.loaded) return@LaunchedEffect
        owner.lifecycle.repeatOnLifecycle(androidx.lifecycle.Lifecycle.State.STARTED) {
            while (true) {
                runCatching { Online.sync() }
                runCatching { Online.loadInbox() }
                delay(15_000)
            }
        }
    }
}

/**
 * The top of Home's page, as on the iPhone: your games against people as a shelf of glass
 * pedestals, three in a row with an Invite case at the end (Alex's picks F Glass Pedestals and
 * "three in a row", 2026-12-13); or, with no game going, the slim Play a friend row.
 */
@Composable
internal fun PeopleOnHome(actions: HomeActions) {
    PeopleWatch()
    val games = liveGames()
    if (games.isEmpty()) {
        FriendRows(actions, Modifier.padding(start = 16.dp, end = 16.dp, top = 16.dp))
        return
    }
    val waiting = games.count { it.yourTurn }
    SectionTitle(
        "Your games",
        note = (if (waiting > 0) "$waiting waiting on you · " else "") + "${games.size} active",
    )
    GamesShelf(games, actions)
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun GamesShelf(games: List<MyGame>, actions: HomeActions) {
    // Each game is a case; the last case on the shelf is the dashed Invite one.
    val cases: List<MyGame?> = games + listOf(null)
    val rows = cases.chunked(3)
    val pager = rememberPagerState { rows.size }
    Column(Modifier.testTag("home-shelf")) {
        HorizontalPager(state = pager, pageSpacing = 10.dp, contentPadding = PaddingValues(horizontal = 16.dp)) { page ->
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                for (game in rows[page]) {
                    if (game != null) Pedestal(game, Modifier.weight(1f)) { actions.openGame(game.code) }
                    else InviteCase(Modifier.weight(1f)) { actions.people("hub") }
                }
                repeat(3 - rows[page].size) { Spacer(Modifier.weight(1f)) }
            }
        }
        if (rows.size > 1) Row(
            Modifier.fillMaxWidth().padding(top = 10.dp),
            horizontalArrangement = Arrangement.spacedBy(6.dp, Alignment.CenterHorizontally),
        ) {
            rows.indices.forEach { i ->
                val on = i == pager.currentPage
                Box(Modifier.size(if (on) 14.dp else 5.dp, 5.dp).clip(CircleShape).background(if (on) Palette.gold else Palette.gold.copy(alpha = 0.3f)))
            }
        }
    }
}

/** The glass of a pedestal's case: smoke by night, milk by day, lit from under by its plinth. */
private fun caseGlass(dark: Boolean): Brush =
    if (dark) Brush.verticalGradient(listOf(Color.White.copy(alpha = 0.1f), Color.White.copy(alpha = 0.03f)))
    else Brush.verticalGradient(listOf(Color.White, Color(0xFFF1EBE0)))

/** One game on the shelf: the other side's piece under glass on a stone plinth, and three short lines. */
@Composable
private fun Pedestal(game: MyGame, modifier: Modifier = Modifier, onClick: () -> Unit) {
    val dark = Palette.dark
    val shape = RoundedCornerShape(18.dp)
    val name = game.opponent ?: if (game.status == "waiting") "Waiting" else "Your friend"
    // The other side's piece, the same one for the same name every time.
    val kinds = "QRBNK"
    val kind = kinds[abs((game.opponent ?: game.code).hashCode()) % kinds.length]
    val piece = if (game.seat == "white") kind.lowercaseChar() else kind
    Column(
        modifier.clip(shape).clickable(onClick = onClick).testTag("home-game-${game.code}"),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Box(
            Modifier.fillMaxWidth().aspectRatio(0.92f)
                .clip(shape)
                .background(caseGlass(dark))
                .drawBehind {
                    // The plinth's light, coming up through the glass.
                    drawCircle(
                        Brush.radialGradient(
                            listOf(Color(0xFFE8C27A).copy(alpha = if (game.yourTurn) 0.34f else 0.14f), Color.Transparent),
                            center = Offset(size.width / 2, size.height * 0.92f), radius = size.width * 0.62f,
                        ),
                        radius = size.width * 0.62f, center = Offset(size.width / 2, size.height * 0.92f),
                    )
                }
                .then(if (game.yourTurn) Modifier.border(1.2.dp, Polish.edge(Edge.LIT), shape) else Modifier.border(Polish.width(Edge.GLASS), Polish.edge(Edge.GLASS), shape)),
        ) {
            // The stone plinth.
            Box(
                Modifier.align(Alignment.BottomCenter).padding(bottom = 9.dp).fillMaxWidth(0.62f).height(9.dp)
                    .clip(RoundedCornerShape(3.dp))
                    .background(Brush.verticalGradient(if (dark) listOf(Color(0xFF4A453D), Color(0xFF211F1B)) else listOf(Color(0xFFE2D9C9), Color(0xFFB9AE9B)))),
            )
            PieceArt(piece, Modifier.align(Alignment.BottomCenter).padding(bottom = 14.dp).fillMaxWidth(0.74f).fillMaxHeight(0.78f))
        }
        Text(
            name, style = Type.small.copy(fontSize = 12.5.sp, fontWeight = FontWeight.SemiBold, color = Palette.ink),
            maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.padding(top = 7.dp),
        )
        Text(
            if (game.status == "waiting") "Code ${game.code}" else game.clock.ifBlank { "No clock" },
            style = Type.small.copy(fontSize = 10.5.sp, color = Palette.inkFaint), maxLines = 1, overflow = TextOverflow.Ellipsis,
        )
        Text(
            when { game.status == "waiting" -> "NOT JOINED YET"; game.yourTurn -> "YOUR MOVE"; else -> "THEIR MOVE" },
            style = eyebrow.copy(fontSize = 8.5.sp, color = if (game.yourTurn) Palette.gold else Palette.inkFaint),
            maxLines = 1, modifier = Modifier.padding(top = 2.dp, bottom = 2.dp),
        )
    }
}

/** The empty case at the end of the shelf: a dashed outline, a gold plus, "Invite". */
@Composable
private fun InviteCase(modifier: Modifier = Modifier, onClick: () -> Unit) {
    val shape = RoundedCornerShape(18.dp)
    val gold = Palette.gold
    val invites = Online.invites.size
    Column(
        modifier.clip(shape).clickable(onClick = onClick).testTag("home-friends"),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Box(
            Modifier.fillMaxWidth().aspectRatio(0.92f)
                .drawBehind {
                    drawRoundRect(
                        gold.copy(alpha = 0.55f),
                        topLeft = Offset(1.dp.toPx(), 1.dp.toPx()),
                        size = Size(size.width - 2.dp.toPx(), size.height - 2.dp.toPx()),
                        cornerRadius = CornerRadius(18.dp.toPx()),
                        style = Stroke(1.1.dp.toPx(), pathEffect = PathEffect.dashPathEffect(floatArrayOf(6.dp.toPx(), 5.dp.toPx()))),
                    )
                },
            contentAlignment = Alignment.Center,
        ) {
            Text("+", style = Type.title.copy(fontSize = 34.sp, fontWeight = FontWeight.Normal, color = gold))
        }
        Text(
            if (invites > 0) (if (invites == 1) "1 challenge" else "$invites challenges") else "Invite",
            style = Type.small.copy(fontSize = 12.5.sp, fontWeight = FontWeight.SemiBold, color = Palette.ink), maxLines = 1,
            modifier = Modifier.padding(top = 7.dp),
        )
        Text(
            if (invites > 0) "Waiting for you" else "Play a friend",
            style = Type.small.copy(fontSize = 10.5.sp, color = Palette.inkFaint), maxLines = 1,
        )
        Text(" ", style = eyebrow.copy(fontSize = 8.5.sp), modifier = Modifier.padding(top = 2.dp, bottom = 2.dp))
    }
}

/**
 * The gold ribbon under Next game (Alex's pick C, 2026-12-13): Training on the left, and, once
 * the army's film has been watched, Your army on the right with a gold "?" that plays the film
 * again.
 */
@Composable
internal fun HomeRibbon(actions: HomeActions, modifier: Modifier = Modifier) {
    val context = LocalContext.current
    val shape = RoundedCornerShape(20.dp)
    val library = androidx.compose.runtime.remember { com.chessgamekiller.app.learn.Library.get(context) }
    val training = com.chessgamekiller.app.learn.Training
    val key = training.xp + training.lessonsDone.size
    val plan = androidx.compose.runtime.remember(key) { runCatching { com.chessgamekiller.app.learn.Planner.today(library) }.getOrNull() }
    Row(
        modifier.fillMaxWidth()
            .shadow(8.dp, shape, ambientColor = Polish.base(), spotColor = Polish.base())
            .clip(shape)
            .background(Polish.hero())
            .background(Brush.horizontalGradient(listOf(Palette.gold.copy(alpha = 0.16f), Palette.gold.copy(alpha = 0.04f), Palette.gold.copy(alpha = 0.16f))))
            .border(1.dp, Polish.edge(Edge.LIT), shape)
            .height(72.dp)
            .testTag("home-ribbon"),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Row(
            Modifier.weight(1f).fillMaxHeight().clickable { actions.learn("today") }.padding(horizontal = 12.dp).testTag("tile-train"),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            JewelTile(Jewel.JADE, 40.dp) { TabIcon(TabKind.LEARN, JewelGold, Modifier.size(23.dp)) }
            Spacer(Modifier.width(10.dp))
            Column {
                Text("TRAINING", style = eyebrow)
                Text(
                    when {
                        training.trainedToday -> "Done for today"
                        plan != null -> "${plan.minutes} min with Leo"
                        else -> "Keep learning"
                    },
                    style = Type.title.copy(fontSize = 16.sp, fontWeight = FontWeight.Normal), maxLines = 1, overflow = TextOverflow.Ellipsis,
                )
            }
        }
        if (Army.filmSeen) {
            Box(Modifier.width(1.dp).fillMaxHeight(0.6f).background(Brush.verticalGradient(listOf(Palette.gold.copy(alpha = 0f), Palette.gold.copy(alpha = 0.6f), Palette.gold.copy(alpha = 0f)))))
            Row(
                Modifier.weight(1f).fillMaxHeight().clickable { actions.army() }.padding(start = 10.dp, end = 8.dp).testTag("ribbon-army"),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                val champion = Army.champion
                Box(Modifier.size(40.dp), contentAlignment = Alignment.BottomCenter) {
                    Box(
                        Modifier.fillMaxWidth(0.8f).height(6.dp).clip(RoundedCornerShape(2.dp))
                            .background(Brush.verticalGradient(listOf(Color(0xFF6A6257), Color(0xFF2A2722)))),
                    )
                    PieceArt(champion?.piece(true) ?: 'N', Modifier.padding(bottom = 3.dp).size(38.dp))
                }
                Spacer(Modifier.width(8.dp))
                Column(Modifier.weight(1f)) {
                    Text("YOUR ARMY", style = eyebrow)
                    val name = champion?.let { Army.record(it).name }
                    Text(
                        name ?: "Sixteen pieces",
                        style = if (name != null) TextStyle(fontFamily = Fonts.carved, fontWeight = FontWeight.Bold, fontSize = 14.sp, letterSpacing = 1.sp, color = Palette.ink)
                        else Type.title.copy(fontSize = 16.sp, fontWeight = FontWeight.Normal),
                        maxLines = 1, overflow = TextOverflow.Ellipsis,
                    )
                }
                // The gold "?": the army's film, any time.
                Box(
                    Modifier.size(30.dp).clip(CircleShape).border(1.dp, Palette.gold.copy(alpha = 0.8f), CircleShape)
                        .clickable { com.chessgamekiller.app.show.Show.again(context, "army-film", then = actions.army) }.testTag("ribbon-army-film"),
                    contentAlignment = Alignment.Center,
                ) { Text("?", style = Type.button.copy(fontSize = 14.sp, color = Palette.gold)) }
            }
        }
    }
}

/**
 * "Meet your army", on Home until its film has been watched: a still of the film, one line on
 * what the army is, and Watch. The film plays over the app and ends on Your army; afterwards Your
 * army joins the ribbon.
 */
@Composable
internal fun ArmyIntroCard(modifier: Modifier = Modifier, onArmy: () -> Unit = {}) {
    val context = LocalContext.current
    val shape = RoundedCornerShape(24.dp)
    Row(
        modifier.fillMaxWidth().card(padding = 0.dp, hero = true)
            .clickable {
                // After the film, or its Skip, you land on Your army, as on the iPhone.
                com.chessgamekiller.app.show.Show.again(context, "army-film", then = onArmy)
                Army.markFilmSeen()
            }
            .height(132.dp)
            .testTag("home-army-intro"),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(Modifier.width(104.dp).fillMaxHeight().clip(RoundedCornerShape(topStart = 24.dp, bottomStart = 24.dp))) {
            Image(painterResource(R.drawable.army_film_still), contentDescription = null, contentScale = ContentScale.Crop, modifier = Modifier.fillMaxSize())
            Box(Modifier.fillMaxSize().background(Brush.horizontalGradient(0.6f to Color.Transparent, 1f to Color(0xFF131316).copy(alpha = if (Palette.dark) 0.9f else 0f))))
            Box(
                Modifier.align(Alignment.Center).size(38.dp).clip(CircleShape).background(Color.Black.copy(alpha = 0.45f))
                    .border(1.dp, Color(0xFFE8C27A).copy(alpha = 0.9f), CircleShape),
                contentAlignment = Alignment.Center,
            ) { Text("▶", style = Type.button.copy(fontSize = 13.sp, color = Color(0xFFE8C27A)), textAlign = TextAlign.Center) }
        }
        Column(Modifier.weight(1f).padding(horizontal = 14.dp), verticalArrangement = Arrangement.spacedBy(3.dp)) {
            Text("MEET YOUR ARMY", style = eyebrow)
            Text("Your 16 pieces remember every game.", style = Type.title.copy(fontSize = 19.sp, fontWeight = FontWeight.Normal, lineHeight = 23.sp), maxLines = 2)
            Text("Watch · 27 seconds", style = Type.small.copy(fontSize = 12.sp), maxLines = 1)
        }
    }
}
