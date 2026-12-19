package com.chessgamekiller.app.home

import android.media.MediaPlayer
import androidx.compose.animation.core.animate
import androidx.compose.animation.core.spring
import androidx.compose.foundation.layout.wrapContentHeight
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithContent
import kotlin.math.pow
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.CompositingStrategy
import androidx.compose.ui.graphics.Paint
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.nestedscroll.NestedScrollConnection
import androidx.compose.ui.input.nestedscroll.NestedScrollSource
import androidx.compose.ui.input.nestedscroll.nestedScroll
import com.chessgamekiller.app.ui.capped
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.unit.Velocity
import androidx.compose.animation.core.animateDpAsState
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.offset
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
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import com.chessgamekiller.app.Progress
import com.chessgamekiller.app.R
import com.chessgamekiller.app.game.Rival
import com.chessgamekiller.app.ui.ChessBoard
import com.chessgamekiller.app.ui.Fonts
import com.chessgamekiller.app.ui.KnightGlyph
import com.chessgamekiller.app.ui.Palette
import com.chessgamekiller.app.ui.Pill
import com.chessgamekiller.app.ui.RivalFrame
import com.chessgamekiller.app.ui.ScanGlyph
import com.chessgamekiller.app.ui.SectionTitle
import com.chessgamekiller.app.ui.TabIcon
import com.chessgamekiller.app.ui.TabKind
import com.chessgamekiller.app.ui.Type
import com.chessgamekiller.app.ui.card

/** What Home can open. */
class HomeActions(
    val play: (Rival) -> Unit,
    val options: (Rival) -> Unit,
    val analyze: () -> Unit,
    val scanPhoto: () -> Unit,
    val takePhoto: () -> Unit,
    val askLeo: () -> Unit,
    val replay: (ClassicGame) -> Unit,
    /** Opens a Learn page: today, daily, vine, lessons, puzzles, dna, lesson:<id>... */
    val learn: (String) -> Unit = {},
    /** Opens Play people: hub, challenge or lobby. */
    val people: (String) -> Unit = {},
    /** Opens a game against a person by its code. */
    val openGame: (String) -> Unit = {},
    /** Opens the rivals' hall: the six rivals as tall posters. */
    val hall: () -> Unit = {},
    /** Opens the famous games. */
    val famous: () -> Unit = {},
    /** Opens a rival's own page: how he plays, then Play. */
    val rival: (Rival) -> Unit = {},
    /** Opens the Trophy Hall, the Dungeon and Your army. */
    val trophy: () -> Unit = {},
    val dungeon: () -> Unit = {},
    val army: () -> Unit = {},
    /** Opens Your games: every finished game, to rewind. */
    val games: () -> Unit = {},
)

/**
 * Home, as on the iPhone: Today (the board of the day on marble and the page over it) under one
 * glass bar. Learn opens as a page with Done; Rooms rises as a sheet of four doors; You is a small
 * panel over the bar; and the gold Play knight grows its four doors on vines.
 */
@Composable
fun HomeScreen(tab: TabKind, onTab: (TabKind) -> Unit, actions: HomeActions) {
    var knightOpen by androidx.compose.runtime.saveable.rememberSaveable { androidx.compose.runtime.mutableStateOf(false) }
    var settingsOpen by androidx.compose.runtime.saveable.rememberSaveable { androidx.compose.runtime.mutableStateOf(false) }
    var guideOpen by androidx.compose.runtime.saveable.rememberSaveable { androidx.compose.runtime.mutableStateOf(false) }
    var welcomeAgain by androidx.compose.runtime.saveable.rememberSaveable { androidx.compose.runtime.mutableStateOf(false) }
    var portraitOpen by androidx.compose.runtime.saveable.rememberSaveable { androidx.compose.runtime.mutableStateOf(false) }
    val home = { settingsOpen = false; guideOpen = false; portraitOpen = false; onTab(TabKind.TODAY) }
    Box(Modifier.fillMaxSize().background(Palette.night)) {
        if (tab == TabKind.LEARN) LearnPage(actions, onDone = home) else TodayPage(actions)
        BottomBar(
            tab = tab,
            onTab = onTab,
            analyze = actions.analyze,
            play = { knightOpen = true },
            modifier = Modifier.align(Alignment.BottomCenter),
        )
        if (tab == TabKind.ROOMS) RoomsSheet(actions, onClose = home)
        if (tab == TabKind.YOU && !settingsOpen) YouPanel(actions, onSettings = { settingsOpen = true }, onClose = home, onPortrait = { portraitOpen = true })
        if (tab == TabKind.YOU && !settingsOpen && portraitOpen) com.chessgamekiller.app.you.PortraitPicker(onDone = { portraitOpen = false })
        if (tab == TabKind.YOU && settingsOpen) SettingsPage(onDone = home, onGuide = { guideOpen = true })
        // How it works, over Settings; and the welcome's four pages again, over that.
        if (tab == TabKind.YOU && settingsOpen && guideOpen) {
            com.chessgamekiller.app.first.GuidePage(onDone = { guideOpen = false }, onReplayWelcome = { welcomeAgain = true })
        }
        if (welcomeAgain) com.chessgamekiller.app.first.WelcomeFlow(canStartGame = false) { _, _ -> welcomeAgain = false }
        if (knightOpen) KnightMenu(actions, onClose = { knightOpen = false })
        // Once a game has been played: what the bar's two gold buttons do, told once.
        if (tab == TabKind.TODAY && !knightOpen) com.chessgamekiller.app.first.HomeTip(
            Progress.games, Modifier.align(Alignment.BottomCenter).navigationBarsPadding().padding(bottom = 92.dp),
        )
    }
}

// MARK: - Today

@Composable
private fun TodayPage(actions: HomeActions) {
    val context = LocalContext.current
    val day = remember { Classics.today(context) }
    HomeMusic()
    // Pulled down past the top, the page slides off the slab and "Beauty of Chess" shows, cut
    // into the marble under the board, as on the iPhone.
    val pull = remember { PullToCarving() }
    val density = LocalDensity.current
    val reveal = with(density) { (pull.pulled / 70.dp.toPx()).coerceIn(0f, 1f) }
    val dark = Palette.dark
    Box(Modifier.fillMaxSize()) {
        Column(Modifier.fillMaxSize().nestedScroll(pull).verticalScroll(rememberScrollState())) {
            // The board of the day on marble, under the header.
            Box(Modifier.fillMaxWidth().height(400.dp)) {
                Box(
                    Modifier
                        .fillMaxWidth()
                        .wrapContentHeight(Alignment.Top, unbounded = true)
                        .height(540.dp)
                        // The slab fades out at its foot, under the page.
                        .graphicsLayer { compositingStrategy = CompositingStrategy.Offscreen }
                        .drawWithContent {
                            drawContent()
                            // The obsidian room darkens the slab a little by night, so the board is what shines.
                            if (dark) drawRect(Color(0xFF0D0E11).copy(alpha = 0.3f))
                            drawRect(
                                Brush.verticalGradient(0f to Color.Black, 0.84f to Color.Black, 1f to Color.Transparent),
                                blendMode = BlendMode.DstIn,
                            )
                        },
                ) {
                    Image(
                        painterResource(if (Palette.dark) R.drawable.marble_dark else R.drawable.marble_light),
                        contentDescription = null,
                        contentScale = ContentScale.Crop,
                        modifier = Modifier.fillMaxSize(),
                    )
                    if (reveal > 0f) Carving(reveal, Modifier.align(Alignment.TopCenter).padding(top = 386.dp))
                }
                DayBoard(day, Modifier.fillMaxWidth().height(330.dp).align(Alignment.BottomCenter).offset(y = 8.dp).testTag("day-board"))
            }
            TodaySheet(day, actions, Modifier.offset(y = (-26).dp).graphicsLayer { translationY = pull.pulled })
        }
        // The header, over the top of the board: the room's light behind it.
        Header(Modifier.align(Alignment.TopCenter))
    }
}

/**
 * Takes the pull past the top of Home's page: the page follows the finger at half speed, then
 * springs back on release. Scrolling up while pulled gives the pull back first.
 */
private class PullToCarving : NestedScrollConnection {
    var pulled by mutableFloatStateOf(0f)
        private set

    override fun onPreScroll(available: Offset, source: NestedScrollSource): Offset {
        if (pulled <= 0f || available.y >= 0f) return Offset.Zero
        val take = maxOf(available.y, -pulled * 2f)
        pulled = (pulled + take / 2f).coerceAtLeast(0f)
        return Offset(0f, take)
    }

    override fun onPostScroll(consumed: Offset, available: Offset, source: NestedScrollSource): Offset {
        if (available.y <= 0f || source != NestedScrollSource.UserInput) return Offset.Zero
        pulled = (pulled + available.y / 2f).coerceAtMost(400f)
        return Offset(0f, available.y)
    }

    override suspend fun onPreFling(available: Velocity): Velocity {
        if (pulled <= 0f) return Velocity.Zero
        animate(pulled, 0f, animationSpec = spring(dampingRatio = 0.85f, stiffness = 260f)) { value, _ -> pulled = value }
        return available
    }
}

/**
 * "Beauty of Chess" cut into the marble under the board in Cinzel Decorative Bold (iPhone:
 * HomeAuroraCarving). Each groove darkens the stone under it (multiply) on light marble, or is
 * filled with pale limestone (screen) on dark marble, so the slab's veins run on through the
 * letters; a lit lower lip and a shadowed upper wall give the cut its depth. "of" is gold leaf;
 * the H is plain Cinzel's, as Cinzel Decorative's swash h read as broken.
 */
@Composable
private fun Carving(reveal: Float, modifier: Modifier = Modifier) {
    val dark = Palette.dark
    val stone = if (dark) Color(0xFFC9C0B2) else Color(0xFFDCD2C2)
    val gold = if (dark) Color(0xFFD9A856) else Color(0xFFD9A24A)
    fun words(body: Color, of: Color = body) = buildAnnotatedString {
        withStyle(SpanStyle(color = body)) { append("Beauty ") }
        withStyle(SpanStyle(color = of)) { append("of") }
        withStyle(SpanStyle(color = body)) { append(" C") }
        withStyle(SpanStyle(color = body, fontFamily = Fonts.carved)) { append("H") }
        withStyle(SpanStyle(color = body)) { append("ess") }
    }
    val style = TextStyle(fontFamily = Fonts.decorative, fontWeight = FontWeight.Bold, fontSize = 31.sp, letterSpacing = 1.5.sp)
    @Composable
    fun layer(text: androidx.compose.ui.text.AnnotatedString, dy: Float, blend: BlendMode?, alpha: Float) {
        Text(
            text, style = style, maxLines = 1, softWrap = false,
            modifier = Modifier
                .offset(y = dy.dp)
                .drawWithContent {
                    if (blend == null) { drawContent(); return@drawWithContent }
                    drawIntoCanvas { it.saveLayer(androidx.compose.ui.geometry.Rect(Offset.Zero, size), Paint().apply { blendMode = blend; this.alpha = alpha }) }
                    drawContent()
                    drawIntoCanvas { it.restore() }
                }
                .alpha(if (blend == null) alpha else 1f),
        )
    }
    Box(modifier.padding(horizontal = 20.dp), contentAlignment = Alignment.Center) {
        // The lit lower lip of each cut.
        layer(words(Color.White.copy(alpha = if (dark) 0.16f else 0.9f)), 1.2f, null, reveal)
        // The shadowed upper wall, just above.
        layer(words(Color(0xFF3C2D19).copy(alpha = if (dark) 0.35f else 0.18f)), -0.7f, BlendMode.Multiply, reveal)
        // The floor of the cut: it tints the marble, veins and all.
        layer(words(stone, gold), 0f, if (dark) BlendMode.Screen else BlendMode.Multiply, reveal)
    }
}

/**
 * Home's header on its strip of sky, as on the iPhone: the sky keeps time (peach at dawn, gold at
 * noon, violet and rose at dusk, deep blue at night), and at night a few still stars show.
 */
@Composable
private fun Header(modifier: Modifier = Modifier) {
    val sky = remember { SkyLight.now() }
    val dark = Palette.dark
    Box(
        modifier
            .fillMaxWidth()
            .background(sky.strip())
            .drawBehind {
                if (!dark || sky.stars <= 0f) return@drawBehind
                // Scattered the same way every time, never twinkling.
                val random = kotlin.random.Random(0x5EED57A2)
                repeat(16) {
                    val x = random.nextFloat() * size.width
                    val y = 10.dp.toPx() + random.nextFloat().pow(1.3f) * (size.height - 16.dp.toPx())
                    val r = (0.6f + random.nextFloat() * 0.9f).dp.toPx()
                    val glow = 0.35f + random.nextFloat() * 0.5f
                    drawCircle(Color.White.copy(alpha = glow * sky.stars), r, Offset(x, y))
                }
            },
    ) {
        Row(
            Modifier.fillMaxWidth().statusBarsPadding().padding(start = 20.dp, end = 12.dp, top = 12.dp, bottom = 16.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(
                buildAnnotatedString {
                    append("Beauty ")
                    withStyle(SpanStyle(fontStyle = FontStyle.Italic, color = Palette.gold)) { append("of") }
                    append(" Chess")
                },
                // Bar chrome, as on the iPhone: it follows the phone's font size a little and no
                // further, or the title is cut off beside the three numbers.
                style = Type.title.copy(fontSize = 22.sp, fontWeight = FontWeight.Medium).capped(),
                maxLines = 1,
                modifier = Modifier.weight(1f).testTag("home-title"),
            )
            // As on the iPhone: Rating, your training rank (Pawn 1 to King 6), and Streak.
            val context = LocalContext.current
            val library = remember { com.chessgamekiller.app.learn.Library.get(context) }
            val rank = library.course.ranks.indexOf(library.rank(com.chessgamekiller.app.learn.Training.xp)) + 1
            HeaderNumber(Progress.rating?.let { "%,d".format(it) } ?: "New", "Rating")
            Hairline()
            HeaderNumber("${rank.coerceAtLeast(1)}", "Rank")
            Hairline()
            HeaderNumber("${Progress.streak}", "Streak")
        }
    }
}

@Composable
private fun HeaderNumber(value: String, label: String) {
    Column(Modifier.width(52.dp), horizontalAlignment = Alignment.CenterHorizontally) {
        Text(value, style = Type.title.copy(fontSize = 17.sp, fontWeight = FontWeight.Normal, fontFeatureSettings = "tnum").capped(), maxLines = 1)
        Text(label.uppercase(), style = Type.small.copy(fontSize = 7.5.sp, fontWeight = FontWeight.Bold, letterSpacing = 1.2.sp, color = Palette.gold).capped(), maxLines = 1)
    }
}

@Composable
private fun Hairline() {
    Box(
        Modifier.size(1.dp, 26.dp)
            .background(Brush.verticalGradient(listOf(Palette.gold.copy(alpha = 0f), Palette.gold.copy(alpha = 0.55f), Palette.gold.copy(alpha = 0f)))),
    )
}

/**
 * The page that sits over the board, in the iPhone's order: your games against people (or Play a
 * friend), Next game, the gold Training and Your army ribbon, Meet your army until its film is
 * watched, your Chess DNA in its gold frame, and the game of the day.
 */
@Composable
private fun TodaySheet(day: ClassicGame?, actions: HomeActions, modifier: Modifier = Modifier) {
    val shape = RoundedCornerShape(topStart = 34.dp, topEnd = 34.dp)
    Column(
        modifier
            .fillMaxWidth()
            .shadow(if (Palette.dark) 0.dp else 20.dp, shape)
            .clip(shape)
            .background(Palette.sheet)
            .border(1.dp, Brush.verticalGradient(listOf(Palette.gold.copy(alpha = 0.75f), Palette.gold.copy(alpha = 0f)), endY = 150f), shape),
    ) {
        Box(
            Modifier.align(Alignment.CenterHorizontally).padding(top = 10.dp).size(38.dp, 4.dp)
                .clip(CircleShape).background(Palette.inkFaint),
        )
        PeopleOnHome(actions)
        SectionTitle("Rivals") // once "Next game" (Alex, 2026-12-18)
        RivalPager(actions)
        HomeRibbon(actions, Modifier.padding(start = 16.dp, end = 16.dp, top = 14.dp))
        if (!com.chessgamekiller.app.army.Army.filmSeen) ArmyIntroCard(Modifier.padding(start = 16.dp, end = 16.dp, top = 12.dp), onArmy = actions.army)
        val graded = com.chessgamekiller.app.learn.Dna.graded.size
        SectionTitle("Your Chess DNA", note = if (graded > 0) "$graded ${if (graded == 1) "game" else "games"}" else null)
        DnaHomeCard(actions, Modifier.padding(horizontal = 16.dp))
        // No For today box any more, as on the iPhone: Today's Move lives on the knight's vine,
        // with a glowing dot on its coin until it has been played.
        if (day != null) {
            Spacer(Modifier.height(16.dp))
            Row(
                Modifier.padding(horizontal = 16.dp).fillMaxWidth().card(padding = 12.dp).clickable { actions.replay(day) }.testTag("game-of-the-day"),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Box(Modifier.size(54.dp).clip(RoundedCornerShape(5.dp)).border(0.75.dp, JewelGold.copy(alpha = 0.6f), RoundedCornerShape(5.dp))) {
                    ChessBoard(position = day.frames.last(), flipped = day.flipped, interactive = false, coordinates = false, tagged = false)
                }
                Spacer(Modifier.width(12.dp))
                Column(Modifier.weight(1f)) {
                    Text("GAME OF THE DAY", style = Type.small.copy(fontSize = 9.5.sp, fontWeight = FontWeight.Bold, letterSpacing = 1.2.sp, color = Palette.gold), maxLines = 1)
                    Text(day.title, style = Type.title.copy(fontSize = 18.sp, fontWeight = FontWeight.Normal), maxLines = 1, overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis)
                    Text(day.players, style = Type.small.copy(fontSize = 11.5.sp), maxLines = 1, overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis)
                }
                Text("›", style = Type.body.copy(color = Palette.gold, fontSize = 18.sp))
            }
        }
        Spacer(Modifier.navigationBarsPadding().height(120.dp))
    }
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun RivalPager(actions: HomeActions) {
    val next = Progress.upNext
    // A game under way comes first: the card opens on its rival, and its Play reads Resume.
    val underWay = com.chessgamekiller.app.game.KeptGames.latest?.theRival
    val pager = rememberPagerState(initialPage = (underWay ?: next).ordinal) { Rival.entries.size }
    Column {
        HorizontalPager(
            state = pager,
            pageSpacing = 16.dp,
            contentPadding = androidx.compose.foundation.layout.PaddingValues(horizontal = 16.dp),
            modifier = Modifier.testTag("rival-pager"),
        ) { page ->
            val rival = Rival.entries[page]
            val open = com.chessgamekiller.app.premium.Premium.rivalOpen(rival)
            val status = when {
                rival == next -> "Up next"
                rival.name in Progress.beaten -> "${rival.place} · Beaten"
                !open -> "Locked"
                else -> rival.place
            }
            NextRivalCard(rival, status, open, actions)
        }
        Row(
            Modifier.fillMaxWidth().padding(top = 12.dp),
            horizontalArrangement = Arrangement.spacedBy(6.dp, Alignment.CenterHorizontally),
        ) {
            Rival.entries.forEachIndexed { i, _ ->
                val on = i == pager.currentPage
                val w by animateDpAsState(if (on) 16.dp else 5.dp, label = "dash")
                Box(Modifier.size(w, 5.dp).clip(CircleShape).background(if (on) Palette.gold else Palette.gold.copy(alpha = 0.3f)))
            }
        }
    }
}

@Composable
private fun NextRivalCard(rival: Rival, status: String, open: Boolean, actions: HomeActions) {
    val side = when (Progress.side) {
        com.chessgamekiller.app.SideChoice.WHITE -> "You're White"
        com.chessgamekiller.app.SideChoice.BLACK -> "You're Black"
        com.chessgamekiller.app.SideChoice.RANDOM -> "Either side"
    }
    Row(
        Modifier.fillMaxWidth().card(padding = 14.dp, glow = Palette.gold).testTag("rival-${rival.name.lowercase()}"),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        // His picture opens his own page: how he plays, then Play.
        RivalFrame(rival, 112.dp, Modifier.clickable { actions.rival(rival) }.testTag("rival-page-${rival.name.lowercase()}"), dimmed = !open)
        Spacer(Modifier.width(14.dp))
        Column(Modifier.weight(1f)) {
            Text(status.uppercase(), style = Type.small.copy(fontSize = 10.sp, fontWeight = FontWeight.Bold, letterSpacing = 1.2.sp, color = Palette.gold), maxLines = 1)
            Text(rival.title, style = Type.title.copy(fontSize = 26.sp, fontWeight = FontWeight.Normal), maxLines = 1)
            // The game under way against him, kept move by move (game/KeptGame.kt): Resume, as on the iPhone.
            val kept = com.chessgamekiller.app.game.KeptGames.of(rival)
            Text(
                when {
                    !open -> "${rival.eloPlain} · ${Rival.lockWords(rival)}"
                    kept != null -> "${rival.eloPlain} · ${kept.moveText} · You're ${if (kept.playWhite) "White" else "Black"}"
                    else -> "${rival.eloPlain} · No clock · $side"
                },
                style = Type.small.copy(fontSize = 12.5.sp), maxLines = 2,
            )
            Row(Modifier.padding(top = 10.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                if (open) {
                    Pill(if (kept != null) "Resume" else "Play", main = true, icon = "▶", modifier = Modifier.testTag("play-${rival.name.lowercase()}")) { actions.play(rival) }
                    Pill("Options", icon = "☰", modifier = Modifier.testTag("options-${rival.name.lowercase()}")) { actions.options(rival) }
                } else {
                    Pill("Locked", icon = "🔒", modifier = Modifier.testTag("locked-${rival.name.lowercase()}")) { actions.rival(rival) }
                }
            }
        }
    }
}

val JewelGold = Color(0xFFE8C27A)

enum class Jewel(val colors: List<Color>) {
    JADE(listOf(Color(0xFF1F7A5C), Color(0xFF0C3B2E))),
    AMETHYST(listOf(Color(0xFF6A47C9), Color(0xFF2D1A66))),
    RUBY(listOf(Color(0xFFB3263E), Color(0xFF5A0F1F))),
    SAPPHIRE(listOf(Color(0xFF2B5BC0), Color(0xFF102A63))),
    AMBER(listOf(Color(0xFFC98A2E), Color(0xFF6B3F0E))),
    VIOLET(listOf(Color(0xFF8F3A93), Color(0xFF47134C))),
}

/** A door's own stone: a fine gold drawing on a deep jewel tile. */
@Composable
fun JewelTile(stone: Jewel, size: Dp = 44.dp, content: @Composable BoxScope.() -> Unit) {
    val shape = RoundedCornerShape(size * 0.3f)
    Box(
        Modifier.size(size)
            .shadow(6.dp, shape, ambientColor = stone.colors[1], spotColor = stone.colors[1])
            .clip(shape)
            .background(Brush.linearGradient(stone.colors))
            .background(Brush.radialGradient(listOf(Color.White.copy(alpha = 0.24f), Color.Transparent), center = Offset(size.value * 0.9f, size.value * 0.6f), radius = size.value * 2f))
            .padding(size * 0.06f)
            .border(0.7.dp, JewelGold.copy(alpha = 0.7f), RoundedCornerShape(size * 0.24f)),
        contentAlignment = Alignment.Center,
        content = content,
    )
}

/** "The Long Winter", softly, while Today is open and Home music is on (You > Sound). */
@Composable
private fun HomeMusic() {
    val context = LocalContext.current
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    // It waits while the opening or a film covers the app.
    val on = Progress.musicOn && !com.chessgamekiller.app.show.Show.covering
    DisposableEffect(on) {
        if (!on) return@DisposableEffect onDispose { }
        val player = runCatching { MediaPlayer.create(context, R.raw.music_home) }.getOrNull()
        player?.isLooping = true
        player?.setVolume(0.35f, 0.35f)
        if (lifecycle.currentState.isAtLeast(Lifecycle.State.STARTED)) player?.start()
        val observer = LifecycleEventObserver { _, event ->
            when (event) {
                Lifecycle.Event.ON_START -> player?.start()
                Lifecycle.Event.ON_STOP -> player?.pause()
                else -> {}
            }
        }
        lifecycle.addObserver(observer)
        onDispose {
            lifecycle.removeObserver(observer)
            player?.release()
        }
    }
}

// MARK: - The bottom bar

@Composable
private fun BottomBar(tab: TabKind, onTab: (TabKind) -> Unit, analyze: () -> Unit, play: () -> Unit, modifier: Modifier = Modifier) {
    val bar = RoundedCornerShape(50)
    Row(
        modifier.fillMaxWidth().navigationBarsPadding().padding(horizontal = 12.dp, vertical = 10.dp),
        horizontalArrangement = Arrangement.spacedBy(8.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Row(
            Modifier.weight(1f).height(64.dp)
                .shadow(16.dp, bar, ambientColor = Color.Black.copy(alpha = 0.4f), spotColor = Color.Black.copy(alpha = 0.4f))
                .clip(bar)
                .background(Palette.bar)
                .border(com.chessgamekiller.app.ui.Polish.width(com.chessgamekiller.app.ui.Edge.GLASS), com.chessgamekiller.app.ui.Polish.edge(com.chessgamekiller.app.ui.Edge.GLASS), bar)
                .padding(horizontal = 4.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            for ((kind, title) in listOf(TabKind.TODAY to "Today", TabKind.LEARN to "Learn", TabKind.ROOMS to "Rooms", TabKind.YOU to "You")) {
                val on = kind == tab
                Column(
                    Modifier.weight(1f).height(54.dp).clip(bar)
                        .background(if (on) Palette.glassHi else Color.Transparent)
                        .then(if (on) Modifier.border(0.8.dp, Palette.gold.copy(alpha = 0.6f), bar) else Modifier)
                        .clickable { onTab(kind) }
                        .testTag("tab-${title.lowercase()}"),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.Center,
                ) {
                    TabIcon(kind, if (on) Palette.tabGold else Palette.ink.copy(alpha = 0.82f), Modifier.size(26.dp))
                    Text(title, style = Type.small.copy(fontSize = 11.sp, fontWeight = FontWeight.SemiBold, color = if (on) Palette.ink else Palette.inkSoft).capped(), maxLines = 1)
                }
            }
        }
        // Analyze: a little board inside camera corners.
        Column(
            Modifier.size(58.dp)
                .shadow(12.dp, CircleShape, ambientColor = Color.Black.copy(alpha = 0.4f), spotColor = Color.Black.copy(alpha = 0.4f))
                .clip(CircleShape)
                .background(Palette.bar)
                .border(com.chessgamekiller.app.ui.Polish.width(com.chessgamekiller.app.ui.Edge.GLASS), com.chessgamekiller.app.ui.Polish.edge(com.chessgamekiller.app.ui.Edge.GLASS), CircleShape)
                .clickable(onClick = analyze)
                .testTag("bar-analyze"),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.Center,
        ) {
            val tint = if (Palette.dark) Color(0xFFE8C27A) else Color(0xFF8A5F1E)
            ScanGlyph(tint, Modifier.size(26.dp, 25.dp))
            Text("Analyze", style = Type.small.copy(fontSize = 9.5.sp, fontWeight = FontWeight.SemiBold, color = tint).capped(), maxLines = 1)
        }
        // The gold Play coin: the Gilded knight over the word Play.
        Column(
            Modifier.size(58.dp)
                .shadow(14.dp, CircleShape, ambientColor = Color(0xFFE8C27A), spotColor = Color(0xFFA66F25))
                .clip(CircleShape)
                .background(Brush.radialGradient(0f to Color(0xFFFFF1CC), 0.45f to Color(0xFFE8C27A), 1f to Color(0xFFA66F25), center = Offset(55f, 45f), radius = 190f))
                .border(1.dp, Color.White.copy(alpha = 0.35f), CircleShape)
                .clickable(onClick = play)
                .testTag("bar-play"),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.Center,
        ) {
            KnightGlyph(Modifier.size(23.dp, 28.dp))
            Text("Play", style = Type.small.copy(fontSize = 10.sp, fontWeight = FontWeight.SemiBold, color = Color(0xFF2A1C08)).capped(), maxLines = 1)
        }
    }
}
