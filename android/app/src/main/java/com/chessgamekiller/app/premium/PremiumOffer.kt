package com.chessgamekiller.app.premium

import android.app.Activity
import android.content.Context
import android.content.ContextWrapper
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.ui.input.pointer.pointerInput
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
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.Close
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.chessgamekiller.app.ui.Fonts
import com.chessgamekiller.app.ui.GoldButton
import com.chessgamekiller.app.ui.Palette
import com.chessgamekiller.app.ui.Type
import com.chessgamekiller.app.ui.card
import java.text.NumberFormat
import java.util.Currency

private tailrec fun Context.activity(): Activity? = when (this) {
    is Activity -> this
    is ContextWrapper -> baseContext.activity()
    else -> null
}

/** What Premium opens on Android, said the way the iPhone's offer says it. Only what this app really has. */
private val benefits = listOf(
    "Every rival, from day one" to "Face any of the six without beating the ones before.",
    "Every lesson" to "All 15 lessons with Coach Leo, and every new pack.",
    "Unlimited puzzles" to "As many rated puzzles a day as you like.",
    "Talk It Through every day" to "Up to 50 talks with Leo and 30 photo scans a day.",
)

/**
 * The Premium page (the iPhone's PremiumOfferView): what brought you here, what Premium opens,
 * the two plans with Google Play's own prices, one gold button, and the small print the store
 * asks for beside a subscription. Shown over everything while [Premium.offering].
 */
@Composable
fun PremiumOffer() {
    if (!Premium.offering) return
    val context = LocalContext.current
    val links = LocalUriHandler.current
    var plan by remember { mutableStateOf(PremiumPlan.YEARLY) }
    LaunchedEffect(Unit) { PlayStore.problem = null; PlayStore.justBought = false; PlayStore.start(context) }
    BackHandler { Premium.closeOffer() }

    Column(
        Modifier.fillMaxSize().background(Palette.night).pointerInput(Unit) { detectTapGestures { } }.statusBarsPadding().navigationBarsPadding().testTag("premium-offer"),
    ) {
        Row(Modifier.fillMaxWidth().padding(horizontal = 10.dp, vertical = 4.dp), horizontalArrangement = Arrangement.End) {
            Box(
                Modifier.size(44.dp).clip(CircleShape).clickable(onClickLabel = "Close") { Premium.closeOffer() }.testTag("premium-close"),
                contentAlignment = Alignment.Center,
            ) { Icon(Icons.Filled.Close, contentDescription = "Close", tint = Palette.inkSoft, modifier = Modifier.size(22.dp)) }
        }
        Column(
            Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(horizontal = 20.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(14.dp),
        ) {
            Text("♛", style = TextStyle(fontSize = 44.sp, color = Palette.gold))
            Text("Premium", style = TextStyle(fontFamily = Fonts.carved, fontWeight = FontWeight.Bold, fontSize = 34.sp, color = Palette.gold), modifier = Modifier.testTag("premium-title"))
            Text(
                if (Premium.isPremium) "It's on. Everything is open." else "Everything, with no limits.",
                style = Type.body.copy(color = Palette.inkSoft), textAlign = TextAlign.Center,
            )

            // What brought you here: where the free part stops, or Premium's own cap for the day.
            Premium.offeredFor?.let { feature ->
                Text(
                    Premium.limitLine(feature),
                    style = Type.body.copy(fontWeight = FontWeight.SemiBold), textAlign = TextAlign.Center,
                    modifier = Modifier.fillMaxWidth().card(padding = 14.dp, radius = 18.dp, glow = Palette.gold).testTag("premium-why"),
                )
            }

            Column(Modifier.fillMaxWidth().card(padding = 16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                for ((title, detail) in benefits) {
                    Row(verticalAlignment = Alignment.Top) {
                        Icon(Icons.Filled.Check, contentDescription = null, tint = Palette.gold, modifier = Modifier.padding(top = 2.dp).size(18.dp))
                        Spacer(Modifier.width(10.dp))
                        Column {
                            Text(title, style = Type.body.copy(fontWeight = FontWeight.SemiBold))
                            Text(detail, style = Type.small.copy(fontSize = 12.5.sp))
                        }
                    }
                }
            }

            if (Premium.isPremium) {
                Column(Modifier.fillMaxWidth().card(padding = 16.dp, glow = Palette.gold).testTag("premium-owned"), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    Text("You have Premium", style = Type.heading.copy(fontSize = 19.sp, color = Palette.gold))
                    Text("Thank you. Everything is open.", style = Type.small, textAlign = TextAlign.Center)
                    Text(
                        "Manage your plan",
                        style = Type.button.copy(fontSize = 14.sp, color = Palette.gold),
                        modifier = Modifier.clip(RoundedCornerShape(12.dp))
                            .clickable { runCatching { links.openUri("https://play.google.com/store/account/subscriptions?sku=${PlayStore.PRODUCT}&package=${context.packageName}") } }
                            .padding(horizontal = 12.dp, vertical = 10.dp).testTag("premium-manage"),
                    )
                }
            } else {
                val yearly = PlayStore.offers[PremiumPlan.YEARLY]
                val monthly = PlayStore.offers[PremiumPlan.MONTHLY]
                val yearlyNote = if (yearly != null && monthly != null) {
                    val money = runCatching { NumberFormat.getCurrencyInstance().apply { currency = Currency.getInstance(yearly.currency); maximumFractionDigits = 2; minimumFractionDigits = 0 } }.getOrNull()
                    PremiumPlan.yearlyNote(yearly.priceMicros, monthly.priceMicros) { money?.format(it) ?: String.format(java.util.Locale.US, "%.2f", it) }
                } else PremiumPlan.FALLBACK_YEARLY_NOTE
                // Before Google Play answers, the yearly plan is shown with its week free, as planned.
                val trialDays = { p: PremiumPlan -> PlayStore.offers[p]?.trialDays ?: if (p == PremiumPlan.YEARLY && PlayStore.offers.isEmpty()) 7 else 0 }
                Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    PlanCard(PremiumPlan.YEARLY, yearly?.price ?: PremiumPlan.YEARLY.fallbackPrice, yearlyNote, if (trialDays(PremiumPlan.YEARLY) > 0) "${trialSpan(trialDays(PremiumPlan.YEARLY))} free" else null, plan == PremiumPlan.YEARLY) { plan = PremiumPlan.YEARLY }
                    PlanCard(PremiumPlan.MONTHLY, monthly?.price ?: PremiumPlan.MONTHLY.fallbackPrice, null, null, plan == PremiumPlan.MONTHLY) { plan = PremiumPlan.MONTHLY }
                }
                val price = PlayStore.offers[plan]?.price ?: plan.fallbackPrice
                val days = trialDays(plan)
                val renewal = "Renews at $price ${plan.per} until you cancel. Cancel any time in Google Play, under Subscriptions."
                Text(
                    if (days > 0) "${trialSpan(days)} free, then $price ${plan.per}. $renewal" else renewal,
                    style = Type.small.copy(fontSize = 12.sp), textAlign = TextAlign.Center, modifier = Modifier.testTag("premium-terms"),
                )
            }
            Spacer(Modifier.height(4.dp))
        }

        Column(Modifier.fillMaxWidth().padding(horizontal = 20.dp).padding(top = 8.dp, bottom = 10.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(8.dp)) {
            if (!Premium.isPremium) {
                val days = PlayStore.offers[plan]?.trialDays ?: if (plan == PremiumPlan.YEARLY && PlayStore.offers.isEmpty()) 7 else 0
                GoldButton(
                    if (PlayStore.purchasing != null) "Opening Google Play…" else if (days > 0) "Start ${trialAdjective(days)} free trial" else "Subscribe",
                    modifier = Modifier.fillMaxWidth().testTag("premium-buy"),
                    enabled = PlayStore.purchasing == null,
                ) {
                    val activity = context.activity()
                    if (activity != null) PlayStore.buy(activity, plan)
                }
            } else if (PlayStore.justBought) {
                GoldButton("Done", modifier = Modifier.fillMaxWidth().testTag("premium-done")) { Premium.closeOffer() }
            }
            PlayStore.problem?.let {
                Text(it, style = Type.small.copy(fontSize = 12.5.sp), textAlign = TextAlign.Center, modifier = Modifier.testTag("premium-problem"))
            }
            Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
                FootLink(if (PlayStore.restoring) "Restoring…" else "Restore purchases", "premium-restore") { if (!PlayStore.restoring) PlayStore.restore() }
                FootLink("Terms of use", "premium-terms-link") { runCatching { links.openUri("https://play.chess-game-killer.workers.dev/terms/") } }
                FootLink("Privacy", "premium-privacy") { runCatching { links.openUri("https://play.chess-game-killer.workers.dev/privacy/") } }
            }
        }
    }
}

@Composable
private fun PlanCard(plan: PremiumPlan, price: String, note: String?, badge: String?, selected: Boolean, onPick: () -> Unit) {
    val shape = RoundedCornerShape(20.dp)
    Row(
        Modifier.fillMaxWidth().clip(shape).background(Palette.card)
            .border(if (selected) 2.dp else 1.dp, if (selected) Palette.gold else Palette.line, shape)
            .clickable(onClick = onPick)
            .defaultMinSize(minHeight = 68.dp)
            .padding(horizontal = 16.dp, vertical = 12.dp)
            .testTag("premium-plan-${plan.basePlan}"),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(Modifier.size(22.dp).clip(CircleShape).border(1.5.dp, Palette.gold, CircleShape), contentAlignment = Alignment.Center) {
            if (selected) Box(Modifier.size(12.dp).clip(CircleShape).background(Palette.gold))
        }
        Spacer(Modifier.width(12.dp))
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(plan.title, style = Type.body.copy(fontWeight = FontWeight.SemiBold))
                if (badge != null) {
                    Spacer(Modifier.width(8.dp))
                    Text(badge, style = Type.small.copy(fontSize = 11.sp, fontWeight = FontWeight.Bold, color = Palette.onMetal),
                        modifier = Modifier.clip(RoundedCornerShape(50)).background(Palette.gold).padding(horizontal = 8.dp, vertical = 2.dp))
                }
            }
            if (note != null) Text(note, style = Type.small.copy(fontSize = 12.sp, color = Palette.gold))
        }
        Column(horizontalAlignment = Alignment.End) {
            Text(price, style = Type.heading.copy(fontSize = 19.sp, fontFeatureSettings = "tnum"))
            Text(plan.per, style = Type.small.copy(fontSize = 11.sp))
        }
    }
}

@Composable
private fun FootLink(text: String, tag: String, onClick: () -> Unit) {
    Text(
        text,
        style = Type.small.copy(fontSize = 12.5.sp, fontWeight = FontWeight.SemiBold),
        modifier = Modifier.clip(RoundedCornerShape(10.dp)).clickable(onClick = onClick).defaultMinSize(minHeight = 44.dp).padding(horizontal = 8.dp, vertical = 13.dp).testTag(tag),
    )
}
