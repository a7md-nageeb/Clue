// A page that grows out of the button that opened it (the + for a new note),
// gliding in and settling softly. Going back slides it out like any page.
package com.forgottenthings.forgotten_things.ui

import androidx.compose.animation.EnterExitState
import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.animation.core.Transition
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.tween
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.RoundRect
import androidx.compose.ui.geometry.lerp
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInRoot
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue

/**
 * Eases in and out evenly (Material's standard curve), so the growth is seen
 * the whole way instead of jumping most of the distance in the first frames.
 */
val ExpandEasing = CubicBezierEasing(0.4f, 0f, 0.2f, 1f)
/** Growing out of the button; shrinking back in is a little quicker. */
const val EXPAND_MS = 750
const val COLLAPSE_MS = 600

/**
 * Clips the page to a rounded rect that grows from [origin] (root
 * coordinates) to the full page as the page enters, and back as it leaves.
 * The button's own blue covers the start, so the button itself seems to grow.
 */
@Composable
fun Modifier.expandFromOrigin(origin: Rect, transition: Transition<EnterExitState>): Modifier {
    val progress by transition.animateFloat(
        transitionSpec = {
            tween(if (targetState == EnterExitState.Visible) EXPAND_MS else COLLAPSE_MS, easing = ExpandEasing)
        },
        label = "expand",
    ) { if (it == EnterExitState.Visible) 1f else 0f }
    var topLeft by remember { mutableStateOf(Offset.Zero) }
    val blue = Palette.ocean300
    return this
        .onGloballyPositioned { topLeft = it.positionInRoot() }
        .drawWithContent {
            if (progress >= 1f) {
                drawContent()
                return@drawWithContent
            }
            val start = origin.translate(-topLeft)
            val bounds = lerp(start, Rect(Offset.Zero, size), progress)
            val radius = (minOf(start.width, start.height) / 2f) * (1f - progress)
            val shape = Path().apply { addRoundRect(RoundRect(bounds, CornerRadius(radius))) }
            clipPath(shape) {
                this@drawWithContent.drawContent()
                // The button's color fades out over the first part of the growth.
                val cover = 1f - (progress / 0.5f).coerceIn(0f, 1f)
                if (cover > 0f) drawRect(blue.copy(alpha = cover))
            }
        }
}
