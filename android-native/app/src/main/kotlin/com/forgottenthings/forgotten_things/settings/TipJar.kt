// Optional tips: three Google Play Billing consumables, set up in Play
// Console. Clue stays free; a tip unlocks nothing. When Play can't serve the
// products (sideloaded build, no Play Store, products not yet active), the
// Support sheet still shows the tip buttons, at placeholder prices, and a
// tap says why tips can't be paid yet.
package com.forgottenthings.forgotten_things.settings

import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.runtime.State
import androidx.compose.animation.core.LinearEasing
import android.app.Activity
import android.content.Context
import android.content.Intent
import androidx.compose.animation.animateContentSize
import androidx.compose.animation.core.tween
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.padding
import com.forgottenthings.forgotten_things.items.sheetSurface
import com.forgottenthings.forgotten_things.ui.tap
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import com.forgottenthings.forgotten_things.ui.noteCardShadow
import com.forgottenthings.forgotten_things.ui.noteCard
import androidx.compose.ui.unit.DpOffset
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.graphics.shadow.Shadow
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.draw.dropShadow
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.clip
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.border
import androidx.compose.foundation.background
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.StartOffset
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.FastOutSlowInEasing
import com.forgottenthings.forgotten_things.ui.Palette
import androidx.compose.ui.unit.sp
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.res.painterResource
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.Image
import com.android.billingclient.api.BillingClient
import com.android.billingclient.api.BillingClientStateListener
import com.android.billingclient.api.BillingFlowParams
import com.android.billingclient.api.BillingResult
import com.android.billingclient.api.ConsumeParams
import com.android.billingclient.api.PendingPurchasesParams
import com.android.billingclient.api.ProductDetails
import com.android.billingclient.api.Purchase
import com.android.billingclient.api.QueryProductDetailsParams
import com.android.billingclient.api.QueryPurchasesParams
import com.forgottenthings.forgotten_things.R
import com.forgottenthings.forgotten_things.ui.Clue
import com.forgottenthings.forgotten_things.ui.ClueUi
import com.forgottenthings.forgotten_things.ui.Icon
import com.forgottenthings.forgotten_things.ui.SecondaryButton
import com.forgottenthings.forgotten_things.ui.nunito
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlin.coroutines.resume

/** One tip on offer: the Play product and its local price ("$0.99"). */
class Tip(val details: ProductDetails, val price: String, val micros: Long)

/**
 * The Play Billing connection for tips. Every tip is consumed as soon as it
 * goes through, so the same tip can be given again.
 */
/** [onResult]: true when a tip went through, false when it failed, null when cancelled or pending. */
class TipJar(context: Context, private val onResult: (Boolean?) -> Unit) {
    companion object {
        val productIds = listOf(
            "com.forgottenthings.clue.tip.small",
            "com.forgottenthings.clue.tip.medium",
            "com.forgottenthings.clue.tip.large",
        )
    }

    private val client: BillingClient = BillingClient.newBuilder(context.applicationContext)
        .setListener { result, purchases ->
            when (result.responseCode) {
                BillingClient.BillingResponseCode.OK -> purchases.orEmpty().forEach(::consume)
                BillingClient.BillingResponseCode.USER_CANCELED -> onResult(null)
                else -> onResult(false)
            }
        }
        .enablePendingPurchases(PendingPurchasesParams.newBuilder().enableOneTimeProducts().build())
        .build()

    private suspend fun connect(): Boolean {
        if (client.isReady) return true
        return suspendCancellableCoroutine { cont ->
            client.startConnection(object : BillingClientStateListener {
                override fun onBillingSetupFinished(result: BillingResult) {
                    if (cont.isActive) cont.resume(result.responseCode == BillingClient.BillingResponseCode.OK)
                }
                override fun onBillingServiceDisconnected() {
                    if (cont.isActive) cont.resume(false)
                }
            })
        }
    }

    /** The tips Play offers, cheapest first; empty when Play isn't available. */
    suspend fun load(): List<Tip> {
        if (!connect()) return emptyList()
        finishLeftovers()
        val params = QueryProductDetailsParams.newBuilder().setProductList(
            productIds.map {
                QueryProductDetailsParams.Product.newBuilder().setProductId(it)
                    .setProductType(BillingClient.ProductType.INAPP).build()
            },
        ).build()
        val details: List<ProductDetails> = suspendCancellableCoroutine { cont ->
            client.queryProductDetailsAsync(params) { result, found ->
                val list = if (result.responseCode == BillingClient.BillingResponseCode.OK) found.productDetailsList else emptyList()
                if (cont.isActive) cont.resume(list)
            }
        }
        return details.mapNotNull { d ->
            d.oneTimePurchaseOfferDetailsList?.firstOrNull()?.let { Tip(d, it.formattedPrice, it.priceAmountMicros) }
        }.sortedBy { it.micros }
    }

    fun buy(activity: Activity, tip: Tip) {
        val product = BillingFlowParams.ProductDetailsParams.newBuilder().setProductDetails(tip.details)
        tip.details.oneTimePurchaseOfferDetailsList?.firstOrNull()?.offerToken?.let { product.setOfferToken(it) }
        val params = BillingFlowParams.newBuilder().setProductDetailsParamsList(listOf(product.build())).build()
        val result = client.launchBillingFlow(activity, params)
        when (result.responseCode) {
            BillingClient.BillingResponseCode.OK -> Unit
            BillingClient.BillingResponseCode.USER_CANCELED -> onResult(null)
            else -> onResult(false)
        }
    }

    /** Tips that finished while Clue was closed (pending payments) still get consumed. */
    private fun finishLeftovers() {
        val params = QueryPurchasesParams.newBuilder().setProductType(BillingClient.ProductType.INAPP).build()
        client.queryPurchasesAsync(params) { result, purchases ->
            if (result.responseCode == BillingClient.BillingResponseCode.OK) {
                purchases.filter { p -> p.products.any { it in productIds } }.forEach { consume(it, quiet = true) }
            }
        }
    }

    private fun consume(purchase: Purchase, quiet: Boolean = false) {
        // Pending payments (cash, bank) come back through finishLeftovers once paid.
        if (purchase.purchaseState != Purchase.PurchaseState.PURCHASED) {
            if (!quiet) onResult(null)
            return
        }
        val params = ConsumeParams.newBuilder().setPurchaseToken(purchase.purchaseToken).build()
        client.consumeAsync(params) { result, _ ->
            if (!quiet) onResult(result.responseCode == BillingClient.BillingResponseCode.OK)
        }
    }

    fun close() = client.endConnection()
}

/**
 * The Support Clue sheet, from the menu: share Clue, or leave a tip. When
 * Play can't offer the tips, their buttons still show and say why.
 */
@Composable
internal fun SupportSheet(ui: ClueUi, onClose: () -> Unit) {
    val context = LocalContext.current
    val activity = context as Activity
    val dark = Clue.dark
    val c = Colors(dark)
    val thanks = stringResource(R.string.tip_thanks)
    val failed = stringResource(R.string.tip_failed)
    val shareMessage = stringResource(R.string.share_clue_message, AppLinks.share)
    var tips by remember { mutableStateOf(emptyList<Tip>()) }
    // Play has answered, with tips or without.
    var loaded by remember { mutableStateOf(false) }
    val unavailable = stringResource(R.string.tip_unavailable)
    var busy by remember { mutableStateOf(false) }
    val jar = remember {
        TipJar(context) { ok ->
            // Billing callbacks can arrive off the main thread.
            activity.runOnUiThread {
                busy = false
                if (ok == true) onClose()
                if (ok != null) ui.toasts.show(if (ok) thanks else failed, isSuccess = ok)
            }
        }
    }
    DisposableEffect(jar) { onDispose { jar.close() } }
    LaunchedEffect(jar) { tips = jar.load(); loaded = true }

    val inset = WindowInsets.navigationBars.asPaddingValues().calculateBottomPadding()
    Column(
        Modifier.fillMaxWidth().sheetSurface(backdrop = Modifier.supportSky(dark, rememberSupportClock())).animateContentSize(tween(200))
            .padding(start = 20.dp, top = 20.dp, end = 20.dp, bottom = maxOf(48.dp, 20.dp + inset)),
        verticalArrangement = Arrangement.spacedBy(16.dp),
    ) {
        SupportHeader()
        Row(
            Modifier.fillMaxWidth().supportCard(dark, 16.dp)
                .tap {
                    val send = Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, shareMessage)
                    context.startActivity(Intent.createChooser(send, null))
                }
                .padding(12.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Icon(R.drawable.ic_line_share_network, 24.dp, c.muted)
            Spacer(Modifier.width(12.dp))
            Column(Modifier.weight(1f)) {
                BasicText(stringResource(R.string.share_clue_title), style = nunito(16f, 600, c.text))
                BasicText(stringResource(R.string.share_clue_detail), style = nunito(14f, 400, c.secondary))
            }
        }
        // Shown with the sheet; Play's prices fill in when it answers.
        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            BasicText(stringResource(R.string.tip_or_leave), style = nunito(16f, 700, c.muted))
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                // Until Play answers: the usual prices, quiet on tap. With no
                // tips from it: the same buttons, explaining why on tap.
                if (tips.isEmpty()) PLACEHOLDER_TIP_PRICES.forEach { price ->
                    val label = stringResource(R.string.tip_button_description, price)
                    TipButton(price, label, Modifier.weight(1f)) {
                        if (loaded) ui.toasts.show(unavailable, isSuccess = false, durationMs = 4000)
                    }
                }
                tips.forEach { tip ->
                    val label = stringResource(R.string.tip_button_description, tip.price)
                    TipButton(tip.price, label, Modifier.weight(1f).graphicsLayer { alpha = if (busy) 0.5f else 1f }) {
                        if (!busy) { busy = true; jar.buy(activity, tip) }
                    }
                }
            }
            BasicText(
                stringResource(R.string.tip_fine_print), Modifier.fillMaxWidth(),
                style = nunito(13f, 400, c.secondary).copy(textAlign = TextAlign.Center),
            )
        }
    }
}

/** Shown until Play serves the real tips. */
private val PLACEHOLDER_TIP_PRICES = listOf("$0.99", "$2.99", "$4.99")

/**
 * A big centered illustration (the Clue logo mark with a heart; the note
 * drawing, `support_illustration`, is the other option) over a
 * centered title and message, with the close button in its corner.
 */
@Composable
private fun SupportHeader() {
    val dark = Clue.dark
    val text = if (dark) androidx.compose.ui.graphics.Color.White else Palette.ocean900
    Box(Modifier.fillMaxWidth()) {
        Column(Modifier.fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally) {
            FloatingIllustration(Modifier.padding(top = 8.dp))
            Spacer(Modifier.height(16.dp))
            BasicText(
                stringResource(R.string.tip_section),
                style = nunito(26f, 800, text, letterSpacing = (-0.25).sp).copy(textAlign = TextAlign.Center),
            )
            Spacer(Modifier.height(6.dp))
            BasicText(
                stringResource(R.string.support_sheet_message),
                style = nunito(17f, 500, text.copy(alpha = 0.7f), height = 24f / 17f).copy(textAlign = TextAlign.Center),
            )
        }
    }
}

/** A tip: a white pill that stands out on the sheet. */
@Composable
private fun TipButton(price: String, label: String, modifier: Modifier, onTap: () -> Unit) {
    val c = Colors(Clue.dark)
    Box(
        modifier.height(48.dp).supportCard(Clue.dark, 200.dp).tap(onTap = onTap)
            .semantics { contentDescription = label },
        contentAlignment = Alignment.Center,
    ) { BasicText(price, style = nunito(16f, 700, c.text), maxLines = 1) }
}

/** The sheet's cards and buttons: solid white with a soft shadow, so they read on the sky and the white below it. */
private fun Modifier.supportCard(dark: Boolean, radius: Dp): Modifier =
    if (dark) noteCardShadow(true, radius).clip(RoundedCornerShape(radius)).noteCard(true, radius)
    else noteCardShadow(false, radius).dropShadow(RoundedCornerShape(radius), Shadow(10.dp, Color(0x140F2343), offset = DpOffset(0.dp, 2.dp)))
        .clip(RoundedCornerShape(radius))
        .background(Color.White, RoundedCornerShape(radius))
        .border(1.dp, Color(0x1A0F2343), RoundedCornerShape(radius))

/**
 * The sky behind the sheet: bright cyan at the top, deepening to sky blue
 * behind the drawing, fading to white by about 60% down, with white
 * sparkles near the top.
 */
private fun Modifier.supportSky(dark: Boolean, clock: State<Float>): Modifier = drawBehind {
    val stops = if (dark) arrayOf(
        0f to Color(0xFF3FA2F0), 0.2f to Color(0xFF2A7FDB), 0.38f to Color(0xFF1D5DB0),
        0.52f to Color(0xFF173B6E), 0.66f to Palette.darkSurface,
    ) else arrayOf(
        0f to Color(0xFF6FC6FF), 0.16f to Color(0xFF86D2FF), 0.32f to Color(0xFFA6DEFF),
        0.46f to Color(0xFFCDEDFF), 0.58f to Color(0xFFEEF8FF), 0.68f to Color.White,
    )
    drawRect(Brush.verticalGradient(*stops))
    val px = density
    val t = clock.value
    SKY_SPOTS.forEach { s ->
        val lit = twinkle(t, s.twinkles, if (s.star) 1.6f else 1.2f)
        val c = Offset(s.x * size.width + s.dx * px, s.y * px)
        val r = s.r * px * (1 + lit * (if (s.star) 0.35f else 0.6f))
        val alpha = s.alpha * ((if (s.star) 0.8f else 0.55f) + lit * (if (s.star) 0.2f else 0.45f))
        // The glow: a soft white haze around it.
        val g = r * (if (s.star) 1.8f else 3.5f)
        drawCircle(Brush.radialGradient(listOf(Color.White.copy(alpha = alpha * 0.55f), Color.White.copy(alpha = 0f)), c, g), g, c)
        if (s.star) drawPath(sparkle(c, r), Color.White.copy(alpha = alpha)) else drawCircle(Color.White.copy(alpha = alpha), r, c)
    }
}

/** Seconds into the Support sheet's 6 s loop; every motion in it repeats on this. */
@Composable
private fun rememberSupportClock(): State<Float> =
    rememberInfiniteTransition(label = "support").animateFloat(
        0f, SUPPORT_LOOP, infiniteRepeatable(tween((SUPPORT_LOOP * 1000).toInt(), easing = LinearEasing)), label = "clock",
    )

private const val SUPPORT_LOOP = 6f

/** A slow, smooth wave: rests at 0 and reaches [amp] half a [period] after [phase]. Periods divide the loop. */
private fun wave(t: Float, amp: Float, period: Float, phase: Float): Float =
    amp * (1 - kotlin.math.cos(2 * Math.PI * (t - phase) / period).toFloat()) / 2

/** 0 at rest, rising to 1 at 40% of a twinkle and back by its end. */
private fun twinkle(t: Float, starts: FloatArray, length: Float): Float {
    for (start in starts) if (t >= start && t <= start + length) {
        val u = (t - start) / length
        val x = if (u < 0.4f) u / 0.4f else (1 - u) / 0.6f
        return x * x * (3 - 2 * x)
    }
    return 0f
}

/**
 * The Support drawing in layers that each float on their own: the drawing
 * slowest, the big heart twice as quick and out of step, and the small
 * hearts at their own pace, drifting a little sideways. Each layer is drawn
 * on the full 160×140 canvas, so they stack in place.
 */
@Composable
private fun FloatingIllustration(modifier: Modifier) {
    val clock = rememberSupportClock()
    Box(modifier.size(width = 160.dp, height = 140.dp)) {
        @Composable
        fun layer(res: Int, x: (Float) -> Float, y: (Float) -> Float, rot: (Float) -> Float = { 0f }, pivot: TransformOrigin = TransformOrigin.Center) =
            Image(
                painterResource(res), contentDescription = null,
                modifier = Modifier.matchParentSize().graphicsLayer {
                    val t = clock.value
                    translationX = x(t) * density; translationY = y(t) * density
                    rotationZ = rot(t); transformOrigin = pivot
                },
            )
        layer(R.drawable.support_heart_small_2, { wave(it, -3f, 6f, 4f) }, { wave(it, -6f, 3f, 2.1f) })
        layer(R.drawable.support_heart_small_1, { wave(it, 3f, 6f, 1f) }, { wave(it, -5f, 2f, 0.3f) })
        layer(R.drawable.support_drawing, { 0f }, { wave(it, -8f, 6f, 0f) }, { wave(it, 2.4f, 6f, 1.5f) - 1.2f }, TransformOrigin(80.5f / 160f, 65f / 140f))
        layer(R.drawable.support_heart, { 0f }, { wave(it, -6f, 3f, 0.8f) }, { wave(it, 10f, 6f, 2.5f) - 5f }, TransformOrigin(115f / 160f, 102f / 140f))
    }
}

/** x is a fraction of the width plus [dx] dp; y and r are dp. [twinkles] are the moments (s) in each loop it brightens. */
private class SkySpot(val x: Float, val y: Float, val r: Float, val alpha: Float, vararg val twinkles: Float, val star: Boolean = true, val dx: Float = 0f)

private val SKY_SPOTS = listOf(
    SkySpot(0.12f, 44f, 6f, 0.9f, 0.27f, 3.1f), SkySpot(0.24f, 100f, 4f, 0.7f, 0.79f, 3.47f),
    SkySpot(0.84f, 30f, 5f, 0.8f, 1.59f), SkySpot(0.91f, 82f, 3.5f, 0.6f, 0.51f, 3.91f),
    SkySpot(0.8f, 158f, 4.5f, 0.75f, 2.65f), SkySpot(0.09f, 160f, 3.5f, 0.6f, 1.44f),
    SkySpot(0.32f, 24f, 2.5f, 0.5f, 0.42f, 3.5f),
    // Beside the drawing (it sits centered, 40 dp down).
    SkySpot(0.5f, 97f, 7f, 0.9f, 1.1f, dx = 60f), SkySpot(0.5f, 137f, 5f, 0.8f, 3.8f, dx = -58f),
    SkySpot(0.18f, 72f, 1.5f, 0.6f, 3.26f, star = false), SkySpot(0.7f, 58f, 1.2f, 0.5f, 0.25f, star = false),
    SkySpot(0.94f, 124f, 1.5f, 0.5f, 2.6f, star = false), SkySpot(0.05f, 112f, 1.2f, 0.5f, 1.89f, star = false),
    SkySpot(0.62f, 18f, 1f, 0.5f, 4.26f, star = false), SkySpot(0.42f, 42f, 1f, 0.4f, 1.74f, star = false),
    SkySpot(0.87f, 196f, 1.2f, 0.5f, 3.05f, star = false), SkySpot(0.16f, 204f, 1.2f, 0.4f, 2.19f, star = false),
)

/** A four-point sparkle with gently pinched sides. */
private fun sparkle(c: Offset, r: Float) = Path().apply {
    val k = r * 0.18f
    moveTo(c.x, c.y - r)
    quadraticTo(c.x + k, c.y - k, c.x + r, c.y)
    quadraticTo(c.x + k, c.y + k, c.x, c.y + r)
    quadraticTo(c.x - k, c.y + k, c.x - r, c.y)
    quadraticTo(c.x - k, c.y - k, c.x, c.y - r)
    close()
}
