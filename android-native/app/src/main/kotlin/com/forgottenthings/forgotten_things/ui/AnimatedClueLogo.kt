// In Arabic the wordmark reads دليل and the icon is mirrored; the Row runs
// right to left, so the wordmark slides out leftward from the icon.
// The logo's intro, from the "text only" frame in the Clue icon colours Figma
// mockup: the icon springs up from 30% out of a blur, then the wordmark slides
// out from behind it, fading in and sharpening. Tapping the logo replays it,
// on the intro screen and in Home's header. Home's pull to refresh scrubs it:
// pulling winds it back toward the first frame and holds wherever the pull
// stops. On release it plays up to the loading pose (icon up, wordmark not yet
// out) and the icon breathes while the refresh loads; when it's done, the
// rest plays and the wordmark slides out.
// Same as AnimatedClueLogo.swift.
package com.forgottenthings.forgotten_things.ui

import android.provider.Settings
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.animation.core.LinearEasing
import kotlinx.coroutines.launch
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Image
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.requiredSize
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.BlurredEdgeTreatment
import androidx.compose.ui.draw.blur
import androidx.compose.ui.graphics.GraphicsLayerScope
import androidx.compose.ui.layout.layout
import androidx.compose.ui.unit.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.forgottenthings.forgotten_things.R
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.exp
import kotlin.math.sin
import kotlin.math.sqrt

/** The whole intro in milliseconds, so callers can wait for it. */
const val CLUE_LOGO_INTRO_MS = 1500L
private const val END = 1.5f
/** The loading pose: the icon is up and the wordmark hasn't started. */
private const val LOADING_POSE = 0.35f

/** The logo's artwork is 125×45, with 11 units between icon and wordmark. */
private const val LOGO_W = 125f
private const val LOGO_H = 45f
/** With the دليل wordmark: icon 40.5 + gap 11 + 312×180 drawn 45 high. */
private const val LOGO_W_AR = 40.5f + 11f + 312f / 4f

/**
 * [intro]: plays on its own (true) or starts finished and waits.
 * [ready]: holds the intro until true, e.g. while the launch splash covers it.
 * [loading]: a refresh is loading; the logo holds its loading pose and breathes.
 * [pull]: how far a pull to refresh has gone, 0 at rest and 1 at the first frame.
 */
@Composable
fun AnimatedClueLogo(
    height: Dp = 96.dp,
    modifier: Modifier = Modifier,
    intro: Boolean = true,
    ready: Boolean = true,
    loading: Boolean = false,
    pull: () -> Float = { 0f },
) {
    val context = LocalContext.current
    val view = androidx.compose.ui.platform.LocalView.current
    // Reduce Motion: Android's "Remove animations" sets the animator scale to 0.
    val reduceMotion = remember {
        Settings.Global.getFloat(context.contentResolver, Settings.Global.ANIMATOR_DURATION_SCALE, 1f) == 0f
    }
    // Where the logo is on its timeline, in seconds.
    val time = remember { Animatable(if (intro && !reduceMotion) 0f else END) }
    // 0 = not played yet; plays count up from 1.
    var run by remember { mutableIntStateOf(0) }
    // The loading breath, 0 to 1 and back: the icon swells a little and softens.
    val breath = remember { Animatable(0f) }
    var loadingShown by remember { mutableStateOf(false) }
    // After a refresh plays it, pulling is ignored until the list is at rest.
    var pullLocked by remember { mutableStateOf(false) }

    LaunchedEffect(ready) { if (intro && !reduceMotion && ready && run == 0) run = 1 }
    LaunchedEffect(loading) {
        if (reduceMotion) return@LaunchedEffect
        if (loading) {
            loadingShown = true
            pullLocked = true
            if (time.value < LOADING_POSE) {
                time.animateTo(LOADING_POSE, tween(((LOADING_POSE - time.value) * 1000).toInt().coerceAtLeast(10), easing = LinearEasing))
            }
            breath.animateTo(1f, infiniteRepeatable(tween(600, easing = FastOutSlowInEasing), RepeatMode.Reverse))
        } else if (loadingShown) {
            // Done: the breathing settles and the rest plays.
            loadingShown = false
            launch { breath.animateTo(0f, tween(300, easing = FastOutSlowInEasing)) }
            time.animateTo(END, tween(((END - time.value) * 1000).toInt().coerceAtLeast(10), easing = LinearEasing))
        }
    }

    LaunchedEffect(run) {
        if (reduceMotion || run == 0) return@LaunchedEffect
        // From the start when finished, else from where a pull left it.
        if (time.value >= END - 0.001f) time.snapTo(0f)
        val left = ((END - time.value) * 1000).toInt().coerceAtLeast(10)
        time.animateTo(END, tween(left, easing = LinearEasing))
    }

    val currentPull by rememberUpdatedState(pull)
    LaunchedEffect(Unit) {
        if (reduceMotion) return@LaunchedEffect
        var last = 0f
        snapshotFlow { currentPull() }.collect { p ->
            if (p <= 0f) pullLocked = false
            // Only while pulling or settling back, never the resting first reading.
            if ((p > 0f || last > 0f) && !pullLocked && !time.isRunning) {
                time.snapTo(END * (1f - p.coerceIn(0f, 1f)))
            }
            last = p
        }
    }

    // Arabic: the mirrored icon and the دليل wordmark. The Row runs right to
    // left, but translationX doesn't, so the slide's direction flips here.
    val arabic = AppLanguage.isArabic
    val slideSign = if (androidx.compose.ui.platform.LocalLayoutDirection.current == androidx.compose.ui.unit.LayoutDirection.Rtl) -1f else 1f
    val appName = androidx.compose.ui.res.stringResource(R.string.app_name)
    BoxWithConstraints(
        modifier
            .heightIn(max = height)
            .aspectRatio((if (arabic) LOGO_W_AR else LOGO_W) / LOGO_H)
            .semantics { contentDescription = appName }
            .clickable(remember { MutableInteractionSource() }, indication = null, role = Role.Image) {
                if (!reduceMotion && !loading) {
                    Haptics.logo(view)
                    run = maxOf(run, 1) + 1
                }
            },
    ) {
        val h = maxHeight
        val unit = h / LOGO_H
        // The Figma offsets and blurs are drawn at a 96dp logo; scale them to this one.
        val k = h / 96.dp
        val f = logoFrame(time.value)
        Row(Modifier.fillMaxSize(), verticalAlignment = Alignment.CenterVertically) {
            LogoPart(R.drawable.clue_logo_icon, h * (162f / 180f), h, blur = (f.iconBlur + 2.5f * breath.value) * k, room = h / 4) {
                val s = f.iconScale * (1f + 0.12f * breath.value)
                scaleX = if (arabic) -s else s; scaleY = s
            }
            Spacer(Modifier.width(unit * 11))
            val word = if (arabic) R.drawable.clue_logo_wordmark_ar else R.drawable.clue_logo_wordmark
            val wordW = if (arabic) 312f / 180f else 294f / 180f
            LogoPart(word, h * wordW, h, blur = f.wordBlur * k, room = h / 4) {
                translationX = slideSign * (f.wordOffset * k).dp.toPx()
                alpha = f.wordAlpha
            }
        }
    }
}

/**
 * One part of the logo in its slot. Its layer is [room] larger on every side,
 * because Android draws a blur only inside the layer's bounds (and Image clips
 * to its own), which would crop the blur at the image's edges.
 */
@Composable
private fun LogoPart(res: Int, width: Dp, height: Dp, blur: Float, room: Dp, layer: GraphicsLayerScope.() -> Unit) {
    Box(Modifier.size(width, height), contentAlignment = Alignment.Center) {
        Box(
            Modifier.requiredSize(width + room * 2, height + room * 2).graphicsLayer(layer).softBlur(blur),
            contentAlignment = Alignment.Center,
        ) {
            Image(painterResource(res), null, Modifier.size(width, height), contentScale = ContentScale.Fit)
        }
    }
}

private class LogoFrame(
    val iconScale: Float, val iconBlur: Float,
    val wordOffset: Float, val wordAlpha: Float, val wordBlur: Float,
)

private val easeOut = CubicBezierEasing(0f, 0f, 0.58f, 1f)
private val slide = CubicBezierEasing(0.16f, 1f, 0.3f, 1f)

/** The Figma keyframes as curves over time, matching LogoFrame in the Swift file. */
private fun logoFrame(t: Float): LogoFrame {
    if (t >= END) return LogoFrame(1f, 0f, 0f, 1f, 0f)
    fun ease(curve: CubicBezierEasing, x: Float) = curve.transform(x.coerceIn(0f, 1f))
    val w = t - 0.35f
    return LogoFrame(
        // Icon: a spring from 30% (bounce 0.35 over 1.2s), sharpening over 0.9s.
        iconScale = 0.3f + 0.7f * spring(t.coerceAtLeast(0f)),
        iconBlur = 8f * (1f - ease(easeOut, t / 0.9f)),
        // Wordmark, from 0.35s: slides 36dp over 1.15s, fades in over 0.7s,
        // sharpens over 0.9s.
        wordOffset = -36f * (1f - ease(slide, w / 1.15f)),
        wordAlpha = ease(easeOut, w / 0.7f),
        wordBlur = 7f * (1f - ease(easeOut, w / 0.9f)),
    )
}

/** An underdamped spring from 0 to 1: damping 1 − bounce, period 1.2s. */
private fun spring(t: Float): Float {
    val zeta = 0.65f
    val omega = (2 * PI / 1.2).toFloat()
    val damped = omega * sqrt(1 - zeta * zeta)
    return 1f - exp(-zeta * omega * t) * (cos(damped * t) + zeta * omega / damped * sin(damped * t))
}

/** A blur that draws past the content's edges; a no-op below Android 12. */
internal fun Modifier.softBlur(radius: Float): Modifier =
    if (radius > 0.01f) blur(radius.dp, BlurredEdgeTreatment.Unbounded) else this

/**
 * A layer with [blur] and [layer]'s settings that has [room] more space on
 * every side, without changing the layout: Android draws a blur only inside
 * its layer, so without the room it's cropped at the content's edges.
 */
fun Modifier.roomyBlurLayer(room: Dp, blur: Float, layer: GraphicsLayerScope.() -> Unit = {}): Modifier =
    layout { measurable, constraints ->
        val p = room.roundToPx()
        val placeable = measurable.measure(constraints.offset(2 * p, 2 * p))
        layout(placeable.width - 2 * p, placeable.height - 2 * p) { placeable.place(-p, -p) }
    }.graphicsLayer(layer).softBlur(blur).padding(room)
