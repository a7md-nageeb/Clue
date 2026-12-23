// The glow along the top of Home: a lighter colour at the top edge deepening
// into the main colour, then fading out a little below the logo row, with the
// bottom edge curving down towards the middle. Light and dark each have their own look,
// tuned in Settings › Developer Tools. Same values and defaults as
// TopGlow.swift.
package com.forgottenthings.forgotten_things.ui

import android.content.Context
import android.content.SharedPreferences
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Paint
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.core.content.edit
import kotlin.math.roundToInt

data class GlowStyle(
    /** The colour at the very top: 0 is ocean50, 9 is ocean900. */
    val topShade: Float,
    /** The main colour, strongest at [fade]: 0 is ocean50, 9 is ocean900. */
    val shade: Float,
    /** Opacity of the top colour at the top edge. */
    val top: Float,
    /** Opacity of the main colour at its strongest. */
    val middle: Float,
    /** Where the main colour is strongest, 0 (top) to 1 (bottom of the glow). */
    val fade: Float,
    /** How far below the status bar the glow reaches in the middle, in dp. */
    val depth: Float,
    /** How wide the deeper middle is, as a share of the width. The sides end sooner. */
    val width: Float,
) {
    val topColor: Color get() = SHADES[topShade.roundToInt().coerceIn(0, 9)]
    val topShadeName: String get() = SHADE_NAMES[topShade.roundToInt().coerceIn(0, 9)]
    val color: Color get() = SHADES[shade.roundToInt().coerceIn(0, 9)]
    val shadeName: String get() = SHADE_NAMES[shade.roundToInt().coerceIn(0, 9)]

    companion object {
        val LIGHT = GlowStyle(topShade = 2f, shade = 1f, top = 0.4f, middle = 0.4f, fade = 0.45f, depth = 130f, width = 0.9f)
        val DARK = GlowStyle(topShade = 6f, shade = 5f, top = 0.32f, middle = 0.32f, fade = 0.35f, depth = 128f, width = 0.9f)
        val SHADES = listOf(
            Palette.ocean50, Palette.ocean100, Palette.ocean200, Palette.ocean300, Palette.ocean400,
            Palette.ocean500, Palette.ocean600, Palette.ocean700, Palette.ocean800, Palette.ocean900,
        )
        val SHADE_NAMES = listOf("50", "100", "200", "300", "400", "500", "600", "700", "800", "900")
    }
}

object TopGlowTuning {
    private var prefs: SharedPreferences? = null

    var light by mutableStateOf(GlowStyle.LIGHT)
        private set
    var dark by mutableStateOf(GlowStyle.DARK)
        private set

    fun style(dark: Boolean): GlowStyle = if (dark) this.dark else light

    fun update(dark: Boolean, style: GlowStyle) {
        if (dark) this.dark = style else light = style
        val mode = if (dark) "dark" else "light"
        prefs?.edit {
            putFloat("topGlow.$mode.topShade", style.topShade)
            putFloat("topGlow.$mode.shade", style.shade)
            putFloat("topGlow.$mode.top", style.top)
            putFloat("topGlow.$mode.middle", style.middle)
            putFloat("topGlow.$mode.fade", style.fade)
            putFloat("topGlow.$mode.depth", style.depth)
            putFloat("topGlow.$mode.width", style.width)
        }
    }

    fun reset(dark: Boolean) = update(dark, if (dark) GlowStyle.DARK else GlowStyle.LIGHT)

    fun load(context: Context) {
        val p = context.getSharedPreferences("clue_dev", Context.MODE_PRIVATE)
        prefs = p
        fun read(mode: String, d: GlowStyle) = GlowStyle(
            topShade = p.getFloat("topGlow.$mode.topShade", d.topShade),
            shade = p.getFloat("topGlow.$mode.shade", d.shade),
            top = p.getFloat("topGlow.$mode.top", d.top),
            middle = p.getFloat("topGlow.$mode.middle", d.middle),
            fade = p.getFloat("topGlow.$mode.fade", d.fade),
            depth = p.getFloat("topGlow.$mode.depth", d.depth),
            width = p.getFloat("topGlow.$mode.width", d.width),
        )
        light = read("light", GlowStyle.LIGHT)
        dark = read("dark", GlowStyle.DARK)
    }
}

/**
 * Draws the glow behind this element's content, `reach` tall in the middle
 * from its top edge.
 */
fun Modifier.topGlow(style: GlowStyle, reach: Dp): Modifier = drawBehind {
    val r = reach.toPx().coerceAtLeast(1f)
    val fade = style.fade.coerceIn(0.02f, 0.9f)
    val across = (size.width * style.width).coerceAtLeast(1f)
    val center = Offset(size.width / 2, 0f)
    val band = r * 0.7f
    // The main colour as one shape, so the middle isn't drawn twice: an
    // ellipse from the top centre reaching the full depth, plus a band across
    // the whole width that ends sooner at the sides.
    drawIntoCanvas { canvas ->
        canvas.saveLayer(Rect(0f, 0f, size.width, r), Paint())
        scale(scaleX = across / r, scaleY = 1f, pivot = center) {
            drawRect(
                Brush.radialGradient(0f to Color.Black, fade to Color.Black, 1f to Color.Transparent, center = center, radius = r),
                topLeft = Offset(center.x - r, 0f), size = Size(2 * r, r),
            )
        }
        drawRect(
            Brush.verticalGradient(fade to Color.Black, 1f to Color.Transparent, startY = 0f, endY = band),
            size = Size(size.width, band),
        )
        drawRect(style.color.copy(alpha = style.middle), size = Size(size.width, r), blendMode = BlendMode.SrcIn)
        canvas.restore()
    }
    // The lighter top colour, fading into the main one.
    drawRect(
        Brush.verticalGradient(
            0f to style.topColor.copy(alpha = style.top), fade to style.topColor.copy(alpha = 0f),
            startY = 0f, endY = band,
        ),
        size = Size(size.width, band),
    )
}

/** Home's glow below a status bar `top` tall. */
fun Modifier.homeTopGlow(dark: Boolean, top: Dp): Modifier {
    val style = TopGlowTuning.style(dark)
    return topGlow(style, top + style.depth.dp)
}
