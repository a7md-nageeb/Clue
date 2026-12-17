// Toasts.
package com.forgottenthings.forgotten_things.ui

import android.os.Build
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.animation.core.tween
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.ime
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.statusBars
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.BlurredEdgeTreatment
import androidx.compose.ui.draw.blur
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.forgottenthings.forgotten_things.R
import dev.chrisbanes.haze.HazeState
import dev.chrisbanes.haze.blur.HazeColorEffect
import kotlinx.coroutines.delay

@Stable
class ToastCenter {
    data class Toast(val message: String, val isSuccess: Boolean, val actionLabel: String?, val durationMs: Long, val action: (() -> Unit)?) {
        val id = System.nanoTime()
    }

    var current by mutableStateOf<Toast?>(null)
        private set

    fun show(message: String, isSuccess: Boolean = true, actionLabel: String? = null, durationMs: Long = 2000, action: (() -> Unit)? = null) {
        current = Toast(message, isSuccess, actionLabel, durationMs, action)
    }

    fun dismiss() { current = null }
    internal fun finished(toast: Toast) { if (current?.id == toast.id) current = null }
}

private val toastCurve = CubicBezierEasing(0.22f, 1f, 0.36f, 1f)
/** `Cubic.flipped`, so the exit also starts fast and eases out. */
private val toastCurveFlipped = CubicBezierEasing(1f - 0.36f, 0f, 1f - 0.22f, 1f - 1f)

/** Search bar gap 20 + height 64 + gap 12. */
private const val BOTTOM_CLEARANCE = 96

@Composable
fun ToastHost(center: ToastCenter, fromBottom: Boolean, haze: HazeState) {
    val toast = center.current ?: return
    val view = androidx.compose.ui.platform.LocalView.current
    val progress = remember(toast.id) { Animatable(0f) }
    var leaving by remember(toast.id) { mutableStateOf(false) }
    LaunchedEffect(toast.id) {
        if (!toast.isSuccess) Haptics.error(view)
        progress.animateTo(1f, tween(350, easing = toastCurve))
        delay(toast.durationMs)
        leaving = true
        progress.animateTo(0f, tween(250, easing = toastCurveFlipped))
        center.finished(toast)
    }

    val density = LocalDensity.current
    val ime = WindowInsets.ime.asPaddingValues().calculateBottomPadding()
    val nav = WindowInsets.navigationBars.asPaddingValues().calculateBottomPadding()
    val top = WindowInsets.statusBars.asPaddingValues().calculateTopPadding()
    val bottom = if (ime > 0.dp) ime + 12.dp else nav + BOTTOM_CLEARANCE.dp
    val p = progress.value
    val dark = Clue.dark
    val shape = RoundedCornerShape(200.dp)

    Box(
        // No wider than the home search bar and + button: the bar's 28dp inset on each side.
        Modifier.fillMaxSize().padding(start = 28.dp, end = 28.dp, top = if (fromBottom) 0.dp else top + 16.dp, bottom = if (fromBottom) bottom else 0.dp),
        contentAlignment = if (fromBottom) Alignment.BottomCenter else Alignment.TopCenter,
    ) {
        Row(
            Modifier
                .graphicsLayer {
                    alpha = p
                    translationY = with(density) { ((if (fromBottom) 16f else -16f) * (1 - p)).dp.toPx() }
                    scaleX = 0.97f + 0.03f * p
                    scaleY = scaleX
                }
                .then(if (Build.VERSION.SDK_INT >= 31 && p < 0.97f) Modifier.blur((2f * (1 - p)).dp, BlurredEdgeTreatment.Unbounded) else Modifier)
                .boxShadows(200.dp, BoxShadow(black(0.04f), 2f, 1f), BoxShadow(black(0.04f), 4f, 2f, dy = 4f))
                .clip(shape)
                .glassBlur(haze) {
                    blurRadius(16.dp)
                    noiseFactor(0f)
                    backgroundColor(if (dark) Palette.darkSurface else Palette.lightBackground)
                    colorEffects(listOf(HazeColorEffect.tint(if (dark) Palette.darkCard.copy(alpha = 0.78f) else white(0.4f))))
                }
                .drawOver {
                    val h = size.height
                    val shapeRect = roundRect(200.dp)
                    drawRect(Brush.verticalGradient(listOf(if (dark) white(0.10f) else Color(0xBFFFFFFF), Color(0x00FFFFFF)), 0f, h / 2))
                    drawRect(Brush.verticalGradient(listOf(Color(if (dark) 0x33000000 else 0x14000000), Color(0x00000000)), h, h / 2))
                    softRim(shapeRect, if (dark) white(0.14f) else Color(0xF5FFFFFF), 1f)
                }
                .padding(horizontal = 16.dp, vertical = 8.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.Start,
        ) {
            Icon(if (toast.isSuccess) R.drawable.ic_toast_success else R.drawable.ic_toast_error, 20.dp,
                if (toast.isSuccess) Palette.green else Palette.deleteRed)
            Spacer(Modifier.width(8.dp))
            BasicText(
                toast.message,
                Modifier.weight(1f, fill = false),
                style = nunito(16f, 400, if (toast.isSuccess) (if (dark) Color.White else Palette.ocean900) else Palette.deleteRed, height = 1.5f),
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
            toast.actionLabel?.let { label ->
                Spacer(Modifier.width(12.dp))
                BasicText(label, Modifier.tap(enabled = !leaving) { toast.action?.invoke(); center.dismiss() },
                    style = nunito(16f, 700, Palette.primaryOcean, height = 1.5f))
            }
        }
    }
}
