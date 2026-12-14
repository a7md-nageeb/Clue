// How menus and popovers (the more menu, the color filter) open and close:
// they grow from where they were opened while coming into focus. The values
// are tuned in Settings › Developer Tools. Same values and defaults as
// MenuMotion.swift.
package com.forgottenthings.forgotten_things.ui

import android.content.Context
import android.content.SharedPreferences
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.SpringSpec
import androidx.compose.animation.core.spring
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.remember
import androidx.compose.runtime.State
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.blur
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.unit.dp
import androidx.core.content.edit
import kotlin.math.PI

object MenuMotion {
    const val DEFAULT_SCALE = 0.66f
    const val DEFAULT_BLUR = 14f
    const val DEFAULT_DURATION = 0.4f
    const val DEFAULT_BOUNCE = 0.2f
    const val DEFAULT_LONG_PRESS = 0.24f
    const val DEFAULT_PAGE_BLUR = 5f
    const val DEFAULT_PAGE_DIM = 0.06f
    const val DEFAULT_JIGGLE_ANGLE = 1.6f
    const val DEFAULT_JIGGLE_ROCK = 0.14f
    const val DEFAULT_JIGGLE_BOB = 0.6f
    const val DEFAULT_JIGGLE_BOUNCE = 0.18f
    const val DEFAULT_JIGGLE_VARIANCE = 0.025f
    const val DEFAULT_JIGGLE_HOLD = 0.15f

    private var prefs: SharedPreferences? = null

    /** The size a menu starts at, from 0.5 (half) to 1 (no scaling). */
    var scale by mutableFloatStateOf(DEFAULT_SCALE)
    /** The blur a menu starts with, in dp. */
    var blur by mutableFloatStateOf(DEFAULT_BLUR)
    /** The spring's length in seconds. */
    var duration by mutableFloatStateOf(DEFAULT_DURATION)
    /** 0 settles without overshoot; higher values overshoot more. */
    var bounce by mutableFloatStateOf(DEFAULT_BOUNCE)
    /** How long a press must be held to open a menu (cards and chips), in seconds. */
    var longPress by mutableFloatStateOf(DEFAULT_LONG_PRESS)
    /** How much the page behind an open menu is blurred, in dp (0 to 24). */
    var pageBlur by mutableFloatStateOf(DEFAULT_PAGE_BLUR)
    /** How dark the page behind an open menu gets, 0 to 0.4 (black's opacity). */
    var pageDim by mutableFloatStateOf(DEFAULT_PAGE_DIM)
    /** The tabs' jiggle while arranging: how far each tab rocks either way, in degrees. */
    var jiggleAngle by mutableFloatStateOf(DEFAULT_JIGGLE_ANGLE)
        private set
    /** Seconds for one rock from one side to the other. */
    var jiggleRock by mutableFloatStateOf(DEFAULT_JIGGLE_ROCK)
        private set
    /** How far each tab bobs up and down, in dp. */
    var jiggleBob by mutableFloatStateOf(DEFAULT_JIGGLE_BOB)
        private set
    /** Seconds for one bob from top to bottom. */
    var jiggleBounce by mutableFloatStateOf(DEFAULT_JIGGLE_BOUNCE)
        private set
    /** How much each tab's timing differs from the others, ± seconds. */
    var jiggleVariance by mutableFloatStateOf(DEFAULT_JIGGLE_VARIANCE)
        private set
    /** While arranging, how long a tab is held before it can be dragged; a quicker swipe scrolls. Seconds. */
    var jiggleHold by mutableFloatStateOf(DEFAULT_JIGGLE_HOLD)
        private set

    fun updateJiggle(
        angle: Float = jiggleAngle,
        rock: Float = jiggleRock,
        bob: Float = jiggleBob,
        bounce: Float = jiggleBounce,
        variance: Float = jiggleVariance,
        hold: Float = jiggleHold,
    ) {
        jiggleAngle = angle
        jiggleRock = rock
        jiggleBob = bob
        jiggleBounce = bounce
        jiggleVariance = variance
        jiggleHold = hold
        prefs?.edit {
            putFloat("menu.jiggleAngle", angle)
            putFloat("menu.jiggleRock", rock)
            putFloat("menu.jiggleBob", bob)
            putFloat("menu.jiggleBounce", bounce)
            putFloat("menu.jiggleVariance", variance)
            putFloat("menu.jiggleHold", hold)
        }
    }

    fun resetJiggle() = updateJiggle(DEFAULT_JIGGLE_ANGLE, DEFAULT_JIGGLE_ROCK, DEFAULT_JIGGLE_BOB, DEFAULT_JIGGLE_BOUNCE, DEFAULT_JIGGLE_VARIANCE, DEFAULT_JIGGLE_HOLD)

    /** Swiping down on a filter chip opens its color filter, like a long press. */
    var swipeForColorFilter by androidx.compose.runtime.mutableStateOf(true)
        private set

    fun updateSwipeForColorFilter(on: Boolean) {
        swipeForColorFilter = on
        prefs?.edit { putBoolean("menu.swipeForColorFilter", on) }
    }

    fun load(context: Context) {
        val p = context.getSharedPreferences("clue_dev", Context.MODE_PRIVATE)
        prefs = p
        scale = p.getFloat("menu.scale", DEFAULT_SCALE)
        blur = p.getFloat("menu.blur", DEFAULT_BLUR)
        duration = p.getFloat("menu.duration", DEFAULT_DURATION)
        bounce = p.getFloat("menu.bounce", DEFAULT_BOUNCE)
        longPress = p.getFloat("menu.longPress", DEFAULT_LONG_PRESS)
        pageBlur = p.getFloat("menu.backdropBlur", DEFAULT_PAGE_BLUR)
        pageDim = p.getFloat("menu.pageDim", DEFAULT_PAGE_DIM)
        swipeForColorFilter = p.getBoolean("menu.swipeForColorFilter", true)
        jiggleAngle = p.getFloat("menu.jiggleAngle", DEFAULT_JIGGLE_ANGLE)
        jiggleRock = p.getFloat("menu.jiggleRock", DEFAULT_JIGGLE_ROCK)
        jiggleBob = p.getFloat("menu.jiggleBob", DEFAULT_JIGGLE_BOB)
        jiggleBounce = p.getFloat("menu.jiggleBounce", DEFAULT_JIGGLE_BOUNCE)
        jiggleVariance = p.getFloat("menu.jiggleVariance", DEFAULT_JIGGLE_VARIANCE)
        jiggleHold = p.getFloat("menu.jiggleHold", DEFAULT_JIGGLE_HOLD)
    }

    fun update(
        scale: Float = this.scale,
        blur: Float = this.blur,
        duration: Float = this.duration,
        bounce: Float = this.bounce,
        longPress: Float = this.longPress,
        pageBlur: Float = this.pageBlur,
        pageDim: Float = this.pageDim,
    ) {
        this.pageDim = pageDim
        this.pageBlur = pageBlur
        this.scale = scale
        this.blur = blur
        this.duration = duration
        this.bounce = bounce
        this.longPress = longPress
        prefs?.edit {
            putFloat("menu.longPress", longPress)
            putFloat("menu.backdropBlur", pageBlur)
            putFloat("menu.pageDim", pageDim)
            putFloat("menu.scale", scale)
            putFloat("menu.blur", blur)
            putFloat("menu.duration", duration)
            putFloat("menu.bounce", bounce)
        }
    }

    fun reset() = update(DEFAULT_SCALE, DEFAULT_BLUR, DEFAULT_DURATION, DEFAULT_BOUNCE, DEFAULT_LONG_PRESS, DEFAULT_PAGE_BLUR, DEFAULT_PAGE_DIM)

    /** SwiftUI's `.spring(duration:bounce:)`: the same feel on both platforms. */
    fun <T> spec(): SpringSpec<T> {
        val omega = 2 * PI / (duration.coerceAtLeast(0.05f) * FluidMotion.slowMotion)
        return spring(dampingRatio = (1 - bounce).coerceAtLeast(0.05f), stiffness = (omega * omega).toFloat().coerceAtLeast(Spring.StiffnessVeryLow))
    }
}

/** How open the current menu is, 0 closed to 1 open (springs past 1 when it bounces). */
val LocalMenuProgress = compositionLocalOf<State<Float>?> { null }

/**
 * Scale, blur and fade by [progress], growing from [pivot] (px in this
 * element's own coordinates). Put it on a full-size layer so the pivot is a
 * point on screen.
 */
fun Modifier.menuMotion(progress: Float, pivot: Offset): Modifier {
    val hidden = (1 - progress).coerceIn(0f, 1f)
    return this
        .graphicsLayer {
            val s = MenuMotion.scale + (1 - MenuMotion.scale) * progress
            scaleX = s
            scaleY = s
            alpha = progress.coerceIn(0f, 1f)
            transformOrigin = if (size.width > 0 && size.height > 0) {
                TransformOrigin(pivot.x / size.width, pivot.y / size.height)
            } else TransformOrigin.Center
        }
        .then(if (hidden > 0.01f && MenuMotion.blur > 0) Modifier.blur((MenuMotion.blur * hidden).dp) else Modifier)
}

/**
 * A full-screen layer for a menu. On Android 13+ it plays the fluid
 * transition out of what opened it (the panel marks itself with
 * [menuPanel]); otherwise it grows in from [pivot] (root px).
 */
@Composable
fun MenuLayer(pivot: Offset, surface: FluidSurface = FluidSurface.Menus, content: @Composable BoxScope.() -> Unit) {
    val progress = LocalMenuProgress.current
    if (FluidMotion.isOn(surface) && android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.TIRAMISU) {
        val panel = remember { MenuPanel() }
        CompositionLocalProvider(LocalMenuPanel provides panel) {
            Box(Modifier.fillMaxSize().fluidMotion(progress, pivot, panel, Clue.dark), content = content)
        }
    } else {
        Box(Modifier.fillMaxSize().menuMotion(progress?.value ?: 1f, pivot), content = content)
    }
}

/** The system's touch settings with [MenuMotion.longPress] as the long press time, for every long press in the app. */
class ClueViewConfiguration(private val base: androidx.compose.ui.platform.ViewConfiguration) :
    androidx.compose.ui.platform.ViewConfiguration by base {
    override val longPressTimeoutMillis: Long get() = (MenuMotion.longPress * 1000).toLong()
}
