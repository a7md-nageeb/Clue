// The note text size sheet.
package com.forgottenthings.forgotten_things.items

import androidx.compose.ui.res.stringResource
import com.forgottenthings.forgotten_things.R
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.detectDragGestures
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.unit.dp
import com.forgottenthings.forgotten_things.ui.cardSurface
import com.forgottenthings.forgotten_things.ui.BoxShadow
import com.forgottenthings.forgotten_things.ui.Clue
import com.forgottenthings.forgotten_things.ui.Haptics
import com.forgottenthings.forgotten_things.ui.NoteTextSizes
import com.forgottenthings.forgotten_things.ui.Palette
import com.forgottenthings.forgotten_things.ui.Shadows
import com.forgottenthings.forgotten_things.ui.boxShadows
import com.forgottenthings.forgotten_things.ui.glassCard
import com.forgottenthings.forgotten_things.ui.nunito
import com.forgottenthings.forgotten_things.ui.white
import kotlin.math.roundToInt

val TextSizeScrim = Color.Black.copy(alpha = 0.18f)

@Composable
fun TextSizeSheet(initial: Int, onChange: (Int) -> Unit) {
    val dark = Clue.dark
    val inset = WindowInsets.navigationBars.asPaddingValues().calculateBottomPadding()
    var index by remember { mutableIntStateOf(NoteTextSizes.clamp(initial)) }
    Column(
        Modifier.fillMaxWidth().sheetSurface().padding(start = 16.dp, top = 12.dp, end = 16.dp, bottom = 28.dp + inset),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Spacer(Modifier.height(16.dp))
        BasicText(stringResource(R.string.text_size), Modifier.fillMaxWidth(), style = nunito(16f, 700, if (dark) white(0.5f) else Palette.charcoal400))
        Spacer(Modifier.height(12.dp))
        NoteTextSizeControl(index, showBackground = true) {
            index = it
            onChange(it)
        }
    }
}

/** The "A ── A" slider, used by the sheet and by Settings. */
@Composable
fun NoteTextSizeControl(index: Int, showBackground: Boolean, onChange: (Int) -> Unit) {
    val dark = Clue.dark
    val letters = if (dark) white(0.45f) else Palette.charcoal400
    Row(
        Modifier.fillMaxWidth().height(if (showBackground) 72.dp else 52.dp)
            .then(if (showBackground) Modifier.cardSurface(dark) { glassCard(false) } else Modifier)
            .padding(horizontal = if (showBackground) 16.dp else 4.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        BasicText(stringResource(R.string.text_size_sample), style = nunito(14f, 700, letters))
        Spacer(Modifier.width(16.dp))
        StepSlider(index, Modifier.weight(1f), onChange)
        Spacer(Modifier.width(16.dp))
        BasicText(stringResource(R.string.text_size_sample), style = nunito(22f, 700, letters))
    }
}

@Composable
private fun StepSlider(value: Int, modifier: Modifier, onChange: (Int) -> Unit) {
    val dark = Clue.dark
    val view = LocalView.current
    val steps = NoteTextSizes.sizes.size
    val position by animateFloatAsState(value.toFloat(), tween(180), label = "thumb")
    val active = if (dark) Color.White else Palette.ocean900
    val inactive = if (dark) white(0.16f) else Palette.charcoal200
    val thumb = if (dark) Palette.charcoal50 else Color.White

    fun pick(x: Float, width: Float) {
        val thumbW = 32 * view.resources.displayMetrics.density
        val step = ((x - thumbW / 2) / (width - thumbW) * (steps - 1)).roundToInt().coerceIn(0, steps - 1)
        if (step != value) { Haptics.selection(view); onChange(step) }
    }

    var constraintsWidth by remember { mutableFloatStateOf(0f) }
    // Drawn and touched in screen positions, so it stays left to right in Arabic.
    androidx.compose.runtime.CompositionLocalProvider(
        androidx.compose.ui.platform.LocalLayoutDirection provides androidx.compose.ui.unit.LayoutDirection.Ltr,
    ) {
    Box(
        modifier
            .height(52.dp)
            .onSizeChanged { constraintsWidth = it.width.toFloat() }
            .pointerInput(value) { detectTapGestures { pick(it.x, size.width.toFloat()) } }
            .pointerInput(value) { detectDragGestures { change, _ -> pick(change.position.x, size.width.toFloat()) } }
            .drawBehind {
                val thumbW = 32.dp.toPx()
                val left = thumbW / 2
                val right = size.width - thumbW / 2
                val cy = size.height / 2
                val track = 4.dp.toPx()
                val at = left + (right - left) * position / (steps - 1)
                drawRoundRect(inactive, Offset(left, cy - track / 2), Size(right - left, track), CornerRadius(track / 2))
                drawRoundRect(active, Offset(left, cy - track / 2), Size(at - left, track), CornerRadius(track / 2))
                for (i in 0 until steps) {
                    val x = left + (right - left) * i / (steps - 1)
                    if (kotlin.math.abs(x - at) < thumbW / 2 + 6.dp.toPx()) continue
                    val middle = i == NoteTextSizes.DEFAULT_INDEX
                    drawCircle(if (middle) Palette.ocean300 else if (x < at) active else inactive,
                        radius = (if (middle) 6 else 4).dp.toPx() / 2, center = Offset(x, cy))
                }
            },
    ) {
        val fraction = position / (steps - 1)
        Box(
            Modifier
                .align(Alignment.CenterStart)
                .offset { IntOffset(((constraintsWidth - 32.dp.toPx()) * fraction).roundToInt(), 0) }
                .size(32.dp, 20.dp)
                .boxShadows(200.dp, Shadows.hairline, BoxShadow(Color(0x1A141414), 4f, dy = 1f))
                .background(thumb, RoundedCornerShape(200.dp)),
        )
    }
    }
}
