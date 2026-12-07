// The Flutter surfaces: GlassCardDecoration, the button gloss painters and
// BoxShadow, drawn on the Compose canvas.
package com.forgottenthings.forgotten_things.ui

import androidx.compose.ui.draw.clip
import dev.chrisbanes.haze.HazeInput
import dev.chrisbanes.haze.blur.HazeBlurStyle
import dev.chrisbanes.haze.blur.HazeBlurStyleScope
import dev.chrisbanes.haze.blur.HazeColorEffect
import dev.chrisbanes.haze.blur.hazeBlur
import dev.chrisbanes.haze.HazeState
import android.graphics.BlurMaskFilter
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.DpOffset
import androidx.compose.ui.graphics.shadow.Shadow
import androidx.compose.ui.draw.innerShadow
import androidx.compose.ui.draw.dropShadow
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.border
import androidx.compose.foundation.background
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.RoundRect
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Paint
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PaintingStyle
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp

/** A Flutter `BoxShadow`. Values are logical pixels, as in Dart. */
data class BoxShadow(val color: Color, val blur: Float, val spread: Float = 0f, val dx: Float = 0f, val dy: Float = 0f)

object Shadows {
    /** `BoxShadow(0x0A000000, blur 2, spread 1)`, the hairline lift on every button. */
    val hairline = BoxShadow(Color(0x0A000000), 2f, 1f)
    /** The search bar's second shadow. */
    val search = BoxShadow(Color(0x0A000000), 12f, 2f, dy = 4f)
}

/** Rounded rect for a radius; `radius` ≥ half the height is a capsule. */
fun DrawScope.roundRect(radius: Dp, inset: Float = 0f): RoundRect {
    val r = minOf(radius.toPx(), size.minDimension / 2)
    return RoundRect(inset, inset, size.width - inset, size.height - inset, CornerRadius(maxOf(0f, r - inset)))
}

private fun RoundRect.path() = Path().apply { addRoundRect(this@path) }

/**
 * Draws Flutter box shadows behind the content. Blur is converted the way
 * Flutter does (sigma = blur × 0.57735 + 0.5) by the platform's mask blur.
 */
fun Modifier.boxShadows(radius: Dp, vararg shadows: BoxShadow) = drawBehind {
    drawIntoCanvas { canvas ->
        for (shadow in shadows) {
            val spread = shadow.spread.dp.toPx()
            val r = minOf(radius.toPx(), size.minDimension / 2) + spread
            val paint = Paint().apply {
                color = shadow.color
                val sigma = shadow.blur.dp.toPx() * 0.57735f + 0.5f
                if (shadow.blur > 0) asFrameworkPaint().maskFilter = BlurMaskFilter(sigma, BlurMaskFilter.Blur.NORMAL)
            }
            canvas.drawRoundRect(
                -spread + shadow.dx.dp.toPx(), -spread + shadow.dy.dp.toPx(),
                size.width + spread + shadow.dx.dp.toPx(), size.height + spread + shadow.dy.dp.toPx(),
                r, r, paint,
            )
        }
    }
}

/**
 * `GlassCardDecoration`: a frosted fill with a 1 px edge drawn 0.6 px
 * inside, plus an optional `Border.all`.
 */
fun Modifier.glassCard(
    dark: Boolean,
    radius: Dp = 16.dp,
    color: Color? = null,
    edgeColor: Color? = null,
    border: Color? = null,
) = drawBehind {
    val shape = roundRect(radius)
    drawPath(shape.path(), color ?: white(if (dark) 0.08f else 0.72f))
    if (size.minDimension > 1.2.dp.toPx()) {
        drawPath(roundRect(radius, 0.6.dp.toPx()).path(), edgeColor ?: white(if (dark) 0.16f else 0.9f), style = Stroke(1.dp.toPx()))
    }
    if (border != null) drawPath(roundRect(radius, 0.5.dp.toPx()).path(), border, style = Stroke(1.dp.toPx()))
}

/** `_PrimaryButtonEffectPainter`: gloss on top, darker base, a lift at the bottom and a soft double rim. */
fun DrawScope.primaryGloss(radius: Dp) {
    val shape = roundRect(radius)
    val path = shape.path()
    clipPath(path) {
        val h = size.height
        drawPath(path, Brush.verticalGradient(listOf(Color(0x33FFFFFF), Color(0x00FFFFFF)), 0f, h / 2))
        drawPath(path, Brush.verticalGradient(0f to Color(0x14000000), 0.5f to Color(0x00000000), startY = h, endY = h / 2))
        drawPath(path, Brush.verticalGradient(0f to Color(0x20FFFFFF), 0.42f to Color(0x00FFFFFF), startY = h, endY = 0f))
        softRim(shape, Color(0x66FFFFFF), 0.8f)
    }
}

/** Two blurred 1 px rims shifted ±1 px, as the Flutter painters draw them. */
fun DrawScope.softRim(shape: RoundRect, color: Color, blur: Float) {
    drawIntoCanvas { canvas ->
        val paint = Paint().apply {
            this.color = color
            style = PaintingStyle.Stroke
            strokeWidth = 1.dp.toPx()
            asFrameworkPaint().maskFilter = BlurMaskFilter(blur.dp.toPx() * 0.57735f + 0.5f, BlurMaskFilter.Blur.NORMAL)
        }
        for (d in listOf(-1f, 1f)) {
            val o = d.dp.toPx()
            canvas.drawRoundRect(shape.left + o, shape.top + o, shape.right + o, shape.bottom + o,
                shape.topLeftCornerRadius.x, shape.topLeftCornerRadius.y, paint)
        }
    }
}

/** `PrimaryButtonSurface`: the hairline shadow, a solid fill and the gloss. */
fun Modifier.primarySurface(color: Color = Palette.ocean300, radius: Dp = 200.dp) =
    boxShadows(radius, Shadows.hairline).drawBehind {
        drawPath(roundRect(radius).path(), color)
        primaryGloss(radius)
    }

/** `SecondaryButton`'s surface: a bright top fading out by 30% and a white rim. */
fun Modifier.secondarySurface(dark: Boolean, radius: Dp = 200.dp) =
    boxShadows(radius, Shadows.hairline).drawBehind {
        val base = if (dark) Palette.darkCard else Color(0xCCF5F5F7)
        val top = lerp(base, Color.White, if (dark) 0.08f else 0.6f)
        drawPath(roundRect(radius).path(), Brush.verticalGradient(0f to top, 0.3f to base))
        drawPath(roundRect(radius, 0.5.dp.toPx()).path(), white(if (dark) 0.08f else 0.96f), style = Stroke(1.dp.toPx()))
    }

/** Flutter's `Color.lerp`, alpha included. */
fun lerp(a: Color, b: Color, t: Float) = Color(
    red = a.red + (b.red - a.red) * t,
    green = a.green + (b.green - a.green) * t,
    blue = a.blue + (b.blue - a.blue) * t,
    alpha = a.alpha + (b.alpha - a.alpha) * t,
)

/** Draws `draw` over the content, for the toast's foreground painter. */
fun Modifier.drawOver(draw: DrawScope.() -> Unit) = drawWithContent { drawContent(); draw() }


/**
 * A Flutter `BoxShadow(blurStyle: BlurStyle.inner)`: the shadow of
 * everything outside the shape, offset, drawn only inside it.
 */
fun DrawScope.innerShadow(shape: RoundRect, shadow: BoxShadow) {
    val outline = Path().apply { addRoundRect(shape) }
    clipPath(outline) {
        drawIntoCanvas { canvas ->
            val paint = Paint().apply {
                color = shadow.color
                if (shadow.blur > 0) asFrameworkPaint().maskFilter =
                    BlurMaskFilter(shadow.blur.dp.toPx() * 0.57735f + 0.5f, BlurMaskFilter.Blur.NORMAL)
            }
            val dx = shadow.dx.dp.toPx()
            val dy = shadow.dy.dp.toPx()
            val pad = shadow.blur.dp.toPx() * 3 + 40f
            val hole = Path().apply {
                fillType = androidx.compose.ui.graphics.PathFillType.EvenOdd
                addRect(androidx.compose.ui.geometry.Rect(-pad, -pad, size.width + pad, size.height + pad))
                addRoundRect(shape.copy(left = shape.left + dx, top = shape.top + dy, right = shape.right + dx, bottom = shape.bottom + dy))
            }
            canvas.drawPath(hole, paint)
        }
    }
}

/** A filled rounded surface with a 1 px `Border.all` and optional outer and inner shadows, as a Flutter `BoxDecoration`. `topOnly` rounds just the top corners, for sheets. */
fun Modifier.boxDecoration(
    radius: Dp,
    color: Color,
    border: Color? = null,
    shadows: List<BoxShadow> = emptyList(),
    innerShadows: List<BoxShadow> = emptyList(),
    topOnly: Boolean = false,
) = (if (shadows.isEmpty()) this else boxShadows(radius, *shadows.toTypedArray())).drawBehind {
    fun shape(inset: Float): RoundRect {
        val full = roundRect(radius, inset)
        if (!topOnly) return full
        val r = full.topLeftCornerRadius
        return RoundRect(full.left, full.top, full.right, size.height + r.y + 1f, r)
    }
    val outer = shape(0f)
    clipRect(0f, 0f, size.width, size.height) {
        drawPath(Path().apply { addRoundRect(outer) }, color)
        for (inner in innerShadows) innerShadow(outer, inner)
        if (border != null) drawPath(Path().apply { addRoundRect(shape(0.5.dp.toPx())) }, border, style = Stroke(1.dp.toPx()))
    }
}

/**
 * Note cards, styled like the note screen's icon and title cards: a
 * near-white fill (the dark card color in dark mode), a soft rim, a faint
 * top highlight in dark mode, and a wide, faint shadow. Put [noteCardShadow]
 * before any clip so the shadow isn't cut off. Uses Compose's shadow
 * modifiers, which the GPU renders and caches, so long lists scroll smoothly.
 */
fun Modifier.noteCardShadow(dark: Boolean, radius: Dp = 16.dp): Modifier {
    val shape = RoundedCornerShape(radius)
    return this
        // One wide, faint shadow with no spread, so there's no hard edge
        // around the card; the rim gives the card its outline.
        .dropShadow(shape, Shadow(16.dp, Color(if (dark) 0x29000000 else 0x0C000000), offset = DpOffset(0.dp, 4.dp)))
}

/**
 * Any other container (search bar, settings cards, text fields) in the home
 * cards' style: in dark mode the same shadow, fill, highlight and rim as
 * [noteCard]; in light mode, [light]. Children are clipped to the shape.
 */
fun Modifier.cardSurface(dark: Boolean, radius: Dp = 16.dp, light: Modifier.() -> Modifier): Modifier =
    if (dark) noteCardShadow(true, radius).clip(RoundedCornerShape(radius)).noteCard(true, radius) else light()

fun Modifier.noteCard(dark: Boolean, radius: Dp = 16.dp): Modifier {
    val shape = RoundedCornerShape(radius)
    return this
        .background(if (dark) Palette.darkCard else white(0.8f), shape)
        .then(if (dark) Modifier.innerShadow(shape, Shadow(4.dp, white(0.08f), offset = DpOffset(0.dp, 2.dp))) else Modifier)
        .border(1.dp, if (dark) white(0.08f) else white(0.96f), shape)
}


/**
 * PageHeaderGlass: clear over the page until it scrolls (`progress` 0 → 1
 * over the first 40dp), then a blurred, page-tinted bar with a hairline at
 * the bottom, like the home header. `haze` must be the scrolling content's source.
 */
fun Modifier.pageHeaderGlass(haze: HazeState, dark: Boolean, progress: Float): Modifier {
    val page = if (dark) Palette.darkSurface else Palette.charcoal50
    val glass = if (progress > 0f) glassBlur(haze) {
        blurRadius(32.dp * progress)
        noiseFactor(0f)
        backgroundColor(page)
        colorEffects(listOf(HazeColorEffect.tint(page.copy(alpha = 0.6f * progress))))
    } else this
    val line = if (progress < 0.08f) 0f else progress
    return glass.drawWithContent {
        drawContent()
        if (line > 0f) drawRect(
            Palette.charcoal200.copy(alpha = (if (dark) 0.2f else 1f) * line),
            androidx.compose.ui.geometry.Offset(0f, size.height - 1.dp.toPx()),
            androidx.compose.ui.geometry.Size(size.width, 1.dp.toPx()),
        )
    }
}

/** Blurs what the sources of [state] draw behind this element (Haze 2's blur). */
fun Modifier.glassBlur(state: HazeState, style: HazeBlurStyleScope.() -> Unit): Modifier =
    hazeBlur(HazeInput.Sources(state), HazeBlurStyle(style))
