// Swipe a note card to reveal delete and an optional second action.
package com.forgottenthings.forgotten_things.items

import androidx.annotation.DrawableRes
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.spring
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.horizontalDrag
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.input.pointer.positionChange
import kotlin.math.abs
import androidx.compose.ui.input.pointer.util.VelocityTracker
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.unit.dp
import com.forgottenthings.forgotten_things.R
import com.forgottenthings.forgotten_things.ui.Clue
import com.forgottenthings.forgotten_things.ui.ClueUi
import com.forgottenthings.forgotten_things.ui.Haptics
import com.forgottenthings.forgotten_things.ui.Icon
import com.forgottenthings.forgotten_things.ui.Palette
import com.forgottenthings.forgotten_things.ui.Shadows
import com.forgottenthings.forgotten_things.ui.boxShadows
import com.forgottenthings.forgotten_things.ui.roundRect
import com.forgottenthings.forgotten_things.ui.secondarySurface
import com.forgottenthings.forgotten_things.ui.softRim
import com.forgottenthings.forgotten_things.ui.tap
import kotlinx.coroutines.launch

private const val GAP = 8
private const val ACTION_WIDTH = 72

/** The swipe spring: mass 0.72, stiffness 210, damping 16. */
private val swipeSpring = spring<Float>(dampingRatio = 16f / (2f * kotlin.math.sqrt(210f * 0.72f)), stiffness = 210f / 0.72f)

/** A secondary swipe action shown to the left of delete. */
class SwipeAction(@DrawableRes val icon: Int, val onTap: () -> Unit)

@Composable
fun SwipeToDelete(
    id: String,
    ui: ClueUi,
    onDelete: () -> Unit,
    modifier: Modifier = Modifier,
    secondary: SwipeAction? = null,
    content: @Composable () -> Unit,
) {
    val density = LocalDensity.current
    val view = LocalView.current
    val scope = rememberCoroutineScope()
    val extent = with(density) { ((GAP + ACTION_WIDTH) * if (secondary != null) 2 else 1).dp.toPx() }
    val progress = remember { Animatable(0f) }
    var buzzed by remember { mutableStateOf(false) }
    val isOpen = ui.openSwipeId == id
    // Arabic: the actions sit on the left and the card slides right to show
    // them. Finger movement is measured left to right; this flips it.
    val rtl = androidx.compose.ui.platform.LocalLayoutDirection.current == androidx.compose.ui.unit.LayoutDirection.Rtl
    val sign = if (rtl) -1f else 1f

    fun settle(open: Boolean) {
        if (open) ui.openSwipeId = id else if (ui.openSwipeId == id) ui.openSwipeId = null
        scope.launch { progress.animateTo(if (open) 1f else 0f, swipeSpring) }
    }
    // Another card opening closes this one.
    LaunchedEffect(isOpen) { if (!isOpen && progress.targetValue != 0f) progress.animateTo(0f, swipeSpring) }

    Box(modifier) {
        val p = progress.value
        val appear = p.coerceIn(0f, 1f)
        Row(
            Modifier.matchParentSize().graphicsLayer { alpha = appear },
            horizontalArrangement = androidx.compose.foundation.layout.Arrangement.End,
        ) {
            fun act(action: () -> Unit) { if (appear >= 0.85f) { settle(false); action() } }
            val actionModifier = Modifier.width(ACTION_WIDTH.dp).fillMaxHeight().graphicsLayer {
                val s = 0.5f + 0.5f * appear
                scaleX = s; scaleY = s
                transformOrigin = TransformOrigin(if (rtl) 0f else 1f, 0.5f)
            }
            if (secondary != null) {
                Box(actionModifier.secondarySurface(Clue.dark, 16.dp).tap { act(secondary.onTap) }, contentAlignment = Alignment.Center) {
                    Icon(secondary.icon, 24.dp, if (Clue.dark) Color.White else Palette.ocean900)
                }
                Spacer(Modifier.width(GAP.dp))
            }
            Box(actionModifier.deleteSurface().tap { act(onDelete) }, contentAlignment = Alignment.Center) {
                Icon(R.drawable.ic_line_swipe_delete_bin, 24.dp, Color.White)
            }
        }
        Box(
            Modifier
                .graphicsLayer { translationX = -sign * progress.value * extent }
                .pointerInput(extent, sign) {
                    val tracker = VelocityTracker()
                    // Like iOS's HorizontalPan: the swipe starts only once a drag
                    // is clearly sideways (twice as far across as down), so a
                    // light or slightly slanted scroll moves the list, not the card.
                    awaitEachGesture {
                        val down = awaitFirstDown(requireUnconsumed = false)
                        var total = Offset.Zero
                        while (true) {
                            val change = awaitPointerEvent().changes.firstOrNull { it.id == down.id } ?: return@awaitEachGesture
                            if (!change.pressed || change.isConsumed) return@awaitEachGesture
                            total += change.positionChange()
                            if (total.getDistance() < viewConfiguration.touchSlop) continue
                            if (abs(total.x) < abs(total.y) * 2f) return@awaitEachGesture
                            change.consume()
                            break
                        }
                        tracker.resetTracking()
                        buzzed = progress.value >= 0.92f
                        val finished = horizontalDrag(down.id) { change ->
                            tracker.addPosition(change.uptimeMillis, change.position)
                            val dx = change.positionChange().x * sign
                            change.consume()
                            val next = (progress.value - dx / extent).coerceIn(0f, 1.22f)
                            if (next >= 0.92f && !buzzed) { buzzed = true; Haptics.threshold(view) }
                            if (next < 0.92f && buzzed) { buzzed = false; Haptics.thresholdRelease(view) }
                            scope.launch { progress.snapTo(next) }
                        }
                        if (finished) {
                            val velocity = -sign * tracker.calculateVelocity().x / extent
                            settle(progress.value > 0.38f || velocity > 1.6f)
                        } else {
                            settle(progress.value > 0.38f)
                        }
                    }
                },
        ) {
            content()
            // An open card closes on tap instead of opening the note.
            if (isOpen || p > 0.01f) Box(Modifier.matchParentSize().pointerInput(Unit) { detectTapGestures { settle(false) } })
        }
    }
}

/** The coral delete button with its gloss. */
private fun Modifier.deleteSurface() = boxShadows(16.dp, Shadows.hairline).drawBehind {
    val shape = roundRect(16.dp)
    val path = Path().apply { addRoundRect(shape) }
    drawPath(path, Palette.coral)
    clipPath(path) {
        drawPath(path, Brush.verticalGradient(listOf(Color(0x40FFFFFF), Color(0x00FFFFFF)), 0f, size.height / 2))
        drawPath(path, Brush.verticalGradient(0f to Color(0x14000000), 0.45f to Color(0x00000000), startY = size.height, endY = 0f))
        softRim(shape, Color(0x99FFFFFF), 0.8f)
    }
}
