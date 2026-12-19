package com.chessgamekiller.app.premium

import android.app.Activity
import android.content.Context
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.android.billingclient.api.AcknowledgePurchaseParams
import com.android.billingclient.api.BillingClient
import com.android.billingclient.api.BillingClientStateListener
import com.android.billingclient.api.BillingFlowParams
import com.android.billingclient.api.BillingResult
import com.android.billingclient.api.PendingPurchasesParams
import com.android.billingclient.api.ProductDetails
import com.android.billingclient.api.Purchase
import com.android.billingclient.api.QueryProductDetailsParams
import com.android.billingclient.api.QueryPurchasesParams

/** The plans on sale. The ids must match the base plans of the "premium" subscription in Google Play. */
enum class PremiumPlan(val basePlan: String, val title: String, val per: String, val fallbackPrice: String) {
    YEARLY("yearly", "Yearly", "a year", "$59.99"),
    MONTHLY("monthly", "Monthly", "a month", "$9.99"),
    ;

    companion object {
        /** The line under the yearly plan before Google Play's prices arrive, for the planned prices. */
        const val FALLBACK_YEARLY_NOTE = "Just $5 a month. Save 50%"

        /**
         * The line under the yearly plan, worked out from the store's own prices so it is true in
         * every country's money: what a year comes to a month, and what that saves against monthly.
         */
        fun yearlyNote(yearlyMicros: Long, monthlyMicros: Long, format: (Double) -> String): String {
            val aMonth = format(yearlyMicros / 12.0 / 1_000_000.0)
            if (monthlyMicros <= 0) return "Just $aMonth a month"
            val saved = Math.round((1 - yearlyMicros.toDouble() / (monthlyMicros * 12.0)) * 100).toInt()
            return if (saved >= 5) "Just $aMonth a month. Save $saved%" else "Just $aMonth a month"
        }
    }
}

/** One plan as Google Play sells it: its price, and the free trial when this player can have one. */
data class PlanOffer(
    val plan: PremiumPlan,
    /** "$59.99", in the player's own money. */
    val price: String,
    val priceMicros: Long,
    val currency: String,
    /** Days free before the first charge; 0 when there is no trial (or it was used). */
    val trialDays: Int,
    internal val details: ProductDetails? = null,
    internal val token: String? = null,
)

/**
 * Google Play Billing for Premium: one subscription ("premium") with a monthly and a yearly base
 * plan, the yearly one with a week free. Loads the plans, buys, restores, and tells [Premium]
 * whether the subscription is on. Nothing here is trusted from the app's own files: the
 * subscription is asked from Google Play each time the app opens.
 */
object PlayStore {
    const val PRODUCT = "premium"

    var offers by mutableStateOf<Map<PremiumPlan, PlanOffer>>(emptyMap())
        private set
    /** The plan being bought, while Google Play's sheet is up. */
    var purchasing by mutableStateOf<PremiumPlan?>(null)
        private set
    var restoring by mutableStateOf(false)
        private set
    /** Why the last purchase or restore didn't work, in plain words. */
    var problem by mutableStateOf<String?>(null)
    /** A purchase just went through here: the page says thank you. */
    var justBought by mutableStateOf(false)

    private var client: BillingClient? = null
    private var connecting = false

    fun start(context: Context) {
        if (client != null) { refresh(); return }
        val made = BillingClient.newBuilder(context.applicationContext)
            .setListener { result, purchases -> bought(result, purchases) }
            .enablePendingPurchases(PendingPurchasesParams.newBuilder().enableOneTimeProducts().build())
            .enableAutoServiceReconnection()
            .build()
        client = made
        connect { loadPlans(); refresh() }
    }

    private fun connect(then: () -> Unit) {
        val c = client ?: return
        if (c.isReady) { then(); return }
        if (connecting) return
        connecting = true
        c.startConnection(object : BillingClientStateListener {
            override fun onBillingSetupFinished(result: BillingResult) {
                connecting = false
                if (result.responseCode == BillingClient.BillingResponseCode.OK) then()
            }
            override fun onBillingServiceDisconnected() { connecting = false }
        })
    }

    /** ISO 8601 like "P1W" or "P7D" as days. */
    internal fun days(period: String): Int {
        val m = Regex("P(?:(\\d+)Y)?(?:(\\d+)M)?(?:(\\d+)W)?(?:(\\d+)D)?").matchEntire(period) ?: return 0
        val (y, mo, w, d) = m.destructured
        return (y.toIntOrNull() ?: 0) * 365 + (mo.toIntOrNull() ?: 0) * 30 + (w.toIntOrNull() ?: 0) * 7 + (d.toIntOrNull() ?: 0)
    }

    private fun loadPlans() {
        val c = client ?: return
        val params = QueryProductDetailsParams.newBuilder().setProductList(listOf(
            QueryProductDetailsParams.Product.newBuilder().setProductId(PRODUCT).setProductType(BillingClient.ProductType.SUBS).build(),
        )).build()
        c.queryProductDetailsAsync(params) { result, answer ->
            if (result.responseCode != BillingClient.BillingResponseCode.OK) return@queryProductDetailsAsync
            val details = answer.productDetailsList.firstOrNull { it.productId == PRODUCT } ?: return@queryProductDetailsAsync
            val found = HashMap<PremiumPlan, PlanOffer>()
            for (plan in PremiumPlan.entries) {
                val mine = details.subscriptionOfferDetails?.filter { it.basePlanId == plan.basePlan } ?: continue
                // The offer with a free first phase when this player may have it, else the plain plan.
                val pick = mine.firstOrNull { o -> o.pricingPhases.pricingPhaseList.any { it.priceAmountMicros == 0L } } ?: mine.firstOrNull { it.offerId == null } ?: mine.firstOrNull() ?: continue
                val phases = pick.pricingPhases.pricingPhaseList
                val paid = phases.lastOrNull { it.priceAmountMicros > 0 } ?: continue
                val trial = phases.firstOrNull { it.priceAmountMicros == 0L }?.let { days(it.billingPeriod) } ?: 0
                found[plan] = PlanOffer(plan, paid.formattedPrice, paid.priceAmountMicros, paid.priceCurrencyCode, trial, details, pick.offerToken)
            }
            offers = found
        }
    }

    /** Asks Google Play whether the subscription is on, and finishes any purchase still waiting. */
    fun refresh(done: (Boolean) -> Unit = {}) {
        connect {
            val c = client ?: return@connect
            c.queryPurchasesAsync(QueryPurchasesParams.newBuilder().setProductType(BillingClient.ProductType.SUBS).build()) { result, purchases ->
                if (result.responseCode != BillingClient.BillingResponseCode.OK) { done(false); return@queryPurchasesAsync }
                val mine = purchases.filter { PRODUCT in it.products && it.purchaseState == Purchase.PurchaseState.PURCHASED }
                mine.forEach(::acknowledge)
                Premium.setActive(mine.isNotEmpty())
                // The proof the coach and the scanner check with Google (coach/src/guard.js).
                com.chessgamekiller.app.AppCheck.premiumToken = mine.firstOrNull()?.purchaseToken
                done(mine.isNotEmpty())
            }
        }
    }

    private fun acknowledge(purchase: Purchase) {
        if (purchase.isAcknowledged) return
        client?.acknowledgePurchase(AcknowledgePurchaseParams.newBuilder().setPurchaseToken(purchase.purchaseToken).build()) { }
    }

    private fun bought(result: BillingResult, purchases: List<Purchase>?) {
        purchasing = null
        when (result.responseCode) {
            BillingClient.BillingResponseCode.OK -> {
                val mine = purchases.orEmpty().filter { PRODUCT in it.products }
                if (mine.any { it.purchaseState == Purchase.PurchaseState.PURCHASED }) {
                    mine.forEach(::acknowledge)
                    Premium.setActive(true)
                    com.chessgamekiller.app.AppCheck.premiumToken = mine.firstOrNull { it.purchaseState == Purchase.PurchaseState.PURCHASED }?.purchaseToken
                    justBought = true
                } else if (mine.any { it.purchaseState == Purchase.PurchaseState.PENDING }) {
                    problem = "Google Play is waiting for the payment. Premium turns on the moment it goes through."
                }
            }
            BillingClient.BillingResponseCode.USER_CANCELED -> Unit
            BillingClient.BillingResponseCode.ITEM_ALREADY_OWNED -> refresh()
            else -> problem = "Google Play couldn't finish that. Nothing was charged. Try again in a moment."
        }
    }

    fun buy(activity: Activity, plan: PremiumPlan) {
        problem = null
        val offer = offers[plan]
        val details = offer?.details
        val token = offer?.token
        val c = client
        if (c == null || details == null || token == null) {
            problem = "Google Play isn't answering right now. Check your connection and try again."
            start(activity)
            return
        }
        purchasing = plan
        val params = BillingFlowParams.newBuilder().setProductDetailsParamsList(listOf(
            BillingFlowParams.ProductDetailsParams.newBuilder().setProductDetails(details).setOfferToken(token).build(),
        )).build()
        val result = c.launchBillingFlow(activity, params)
        if (result.responseCode != BillingClient.BillingResponseCode.OK) {
            purchasing = null
            problem = "Google Play couldn't open the purchase. Try again in a moment."
        }
    }

    fun restore() {
        problem = null
        restoring = true
        if (client == null) { restoring = false; problem = "Google Play isn't answering right now. Check your connection and try again."; return }
        refresh { found ->
            restoring = false
            if (!found) problem = "No Premium subscription was found on this Google account."
        }
    }
}
