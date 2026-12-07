// The fluid "separate and reveal" transition for menus and the color filter
// (docs/native-migration/fluid-transitions.md). A blob of the menu's surface
// buds out of what opened it, stretches away on a neck that pinches off, and
// settles into the menu, whose contents then fade in. Drawn by an AGSL
// shader, so it needs Android 13; older phones keep the scale + blur
// transition. iPhone and Mac use Apple's own menus instead.
package com.forgottenthings.forgotten_things.ui

import android.content.Context
import android.content.SharedPreferences
import android.graphics.RenderEffect
import android.graphics.RuntimeShader
import android.os.Build
import androidx.annotation.RequiresApi
import androidx.compose.runtime.Composable
import androidx.compose.runtime.State
import androidx.compose.runtime.Stable
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asComposeRenderEffect
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.boundsInRoot
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInRoot
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.Dp
import androidx.core.content.edit

/** Which kind of popup is opening, so each can be turned off on its own. */
enum class FluidSurface { Menus, ColorFilter }

/** The fluid transition's settings, tuned in Settings › Developer Tools. */
object FluidMotion {
    const val DEFAULT_GOO = 24f
    const val DEFAULT_NECK = 0.45f
    const val DEFAULT_SQUISH = 0.08f
    const val DEFAULT_STRETCH = 0.2f
    const val DEFAULT_REVEAL_START = 0.7f
    const val DEFAULT_REVEAL_BLUR = 6f

    /** Runtime shaders arrived in Android 13. */
    val supported: Boolean get() = Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU

    private var prefs: SharedPreferences? = null

    var enabled by mutableStateOf(true)
        private set
    /** How far shapes reach toward each other before merging, in dp. */
    var goo by mutableFloatStateOf(DEFAULT_GOO)
    /** When the neck snaps, as a fraction of the journey. */
    var neck by mutableFloatStateOf(DEFAULT_NECK)
    /** How much the source's outline pulls in toward the blob. */
    var squish by mutableFloatStateOf(DEFAULT_SQUISH)
    /** How much wider than tall the blob gets while travelling. */
    var stretch by mutableFloatStateOf(DEFAULT_STRETCH)
    /** When the contents start to appear, as a fraction of the journey. */
    var revealStart by mutableFloatStateOf(DEFAULT_REVEAL_START)
    /** How blurred the contents are as they start to appear, in dp. */
    var revealBlur by mutableFloatStateOf(DEFAULT_REVEAL_BLUR)
    /** Plays every menu transition this many times slower: 1, 3 or 10. */
    var slowMotion by mutableFloatStateOf(1f)
        private set
    var menus by mutableStateOf(true)
        private set
    var colorFilter by mutableStateOf(true)
        private set

    fun isOn(surface: FluidSurface): Boolean = supported && enabled && when (surface) {
        FluidSurface.Menus -> menus
        FluidSurface.ColorFilter -> colorFilter
    }

    fun load(context: Context) {
        val p = context.getSharedPreferences("clue_dev", Context.MODE_PRIVATE)
        prefs = p
        enabled = p.getBoolean("fluid.enabled", true)
        goo = p.getFloat("fluid.goo", DEFAULT_GOO)
        neck = p.getFloat("fluid.neck", DEFAULT_NECK)
        squish = p.getFloat("fluid.squish", DEFAULT_SQUISH)
        stretch = p.getFloat("fluid.stretch", DEFAULT_STRETCH)
        revealStart = p.getFloat("fluid.revealStart", DEFAULT_REVEAL_START)
        revealBlur = p.getFloat("fluid.revealBlur", DEFAULT_REVEAL_BLUR)
        slowMotion = p.getFloat("fluid.slowMotion", 1f)
        menus = p.getBoolean("fluid.menus", true)
        colorFilter = p.getBoolean("fluid.colorFilter", true)
    }

    fun update(
        goo: Float = this.goo,
        neck: Float = this.neck,
        squish: Float = this.squish,
        stretch: Float = this.stretch,
        revealStart: Float = this.revealStart,
        revealBlur: Float = this.revealBlur,
    ) {
        this.goo = goo
        this.neck = neck
        this.squish = squish
        this.stretch = stretch
        this.revealStart = revealStart
        this.revealBlur = revealBlur
        prefs?.edit {
            putFloat("fluid.goo", goo)
            putFloat("fluid.neck", neck)
            putFloat("fluid.squish", squish)
            putFloat("fluid.stretch", stretch)
            putFloat("fluid.revealStart", revealStart)
            putFloat("fluid.revealBlur", revealBlur)
        }
    }

    fun updateEnabled(on: Boolean) { enabled = on; prefs?.edit { putBoolean("fluid.enabled", on) } }
    fun updateMenus(on: Boolean) { menus = on; prefs?.edit { putBoolean("fluid.menus", on) } }
    fun updateColorFilter(on: Boolean) { colorFilter = on; prefs?.edit { putBoolean("fluid.colorFilter", on) } }
    fun updateSlowMotion(factor: Float) { slowMotion = factor; prefs?.edit { putFloat("fluid.slowMotion", factor) } }

    fun reset() {
        update(DEFAULT_GOO, DEFAULT_NECK, DEFAULT_SQUISH, DEFAULT_STRETCH, DEFAULT_REVEAL_START, DEFAULT_REVEAL_BLUR)
        updateEnabled(true)
        updateMenus(true)
        updateColorFilter(true)
        updateSlowMotion(1f)
    }
}

/** What opened the menu, in root px, and its corner radius in px. */
data class MenuSource(val rect: Rect, val radius: Float)

/** Provided by [MenuHost] from [MenuRequest.focus]. */
val LocalMenuSource = compositionLocalOf<MenuSource?> { null }

/** The menu's own panel, measured by [menuPanel]. */
@Stable
class MenuPanel {
    var bounds by mutableStateOf(Rect.Zero)
    var radius by mutableFloatStateOf(0f)
}

val LocalMenuPanel = compositionLocalOf<MenuPanel?> { null }

/** Marks the menu's panel (after its offset), so the blob knows where it ends up. */
@Composable
fun Modifier.menuPanel(radius: Dp): Modifier {
    val panel = LocalMenuPanel.current ?: return this
    val px = with(LocalDensity.current) { radius.toPx() }
    return onGloballyPositioned {
        panel.bounds = it.boundsInRoot()
        panel.radius = px
    }
}

/**
 * Draws the layer (a full-screen menu layer in root px) through the fluid
 * shader while [progress] moves. Once settled open it draws normally, so
 * shadows and glass are untouched.
 */
@RequiresApi(Build.VERSION_CODES.TIRAMISU)
@Composable
fun Modifier.fluidMotion(progress: State<Float>?, pivot: Offset, panel: MenuPanel, dark: Boolean): Modifier {
    // A shader the GPU driver rejects falls back to the plain transition.
    val shader = remember { runCatching { RuntimeShader(FLUID_SHADER) }.getOrNull() }
        ?: return menuMotion(progress?.value ?: 1f, pivot)
    val source = LocalMenuSource.current
    val density = LocalDensity.current.density
    val fill = if (dark) Palette.darkSurface else Color(0xFFF4F5F7)
    // Where this layer sits in the root, so root rects become layer px.
    val origin = remember { arrayOf(Offset.Zero) }
    return onGloballyPositioned { origin[0] = it.positionInRoot() }.graphicsLayer {
        val p = progress?.value ?: 1f
        val o = origin[0]
        val dst = panel.bounds.translate(-o)
        if (dst.isEmpty) {
            // Not measured yet: stay hidden for this first frame.
            alpha = 0f
            renderEffect = null
            return@graphicsLayer
        }
        alpha = 1f
        if (p >= 0.999f && p <= 1.001f) {
            renderEffect = null
            return@graphicsLayer
        }
        val src = source?.rect?.translate(-o) ?: Rect(pivot, pivot)
        shader.setFloatUniform("srcRect", src.left, src.top, src.right, src.bottom)
        shader.setFloatUniform("srcRadius", source?.radius?.coerceAtMost(src.minDimension / 2) ?: 0f)
        shader.setFloatUniform("hasSource", if (source != null) 1f else 0f)
        shader.setFloatUniform("dstRect", dst.left, dst.top, dst.right, dst.bottom)
        shader.setFloatUniform("dstRadius", panel.radius)
        shader.setFloatUniform("p", p)
        shader.setFloatUniform("goo", FluidMotion.goo * density)
        shader.setFloatUniform("neck", FluidMotion.neck.coerceIn(0.05f, 0.95f))
        shader.setFloatUniform("squish", FluidMotion.squish)
        shader.setFloatUniform("stretch", FluidMotion.stretch)
        shader.setFloatUniform("revealStart", FluidMotion.revealStart.coerceIn(0f, 0.99f))
        shader.setFloatUniform("revealBlur", FluidMotion.revealBlur * density)
        shader.setFloatUniform("fill", fill.red * fill.alpha, fill.green * fill.alpha, fill.blue * fill.alpha, fill.alpha)
        renderEffect = RenderEffect.createRuntimeShaderEffect(shader, "content").asComposeRenderEffect()
    }
}

/**
 * Per pixel: the distance to the travelling blob and to the source, joined
 * by a smooth minimum whose reach (`k`) shrinks to nothing at the neck's
 * snap. Inside the blob the menu itself is drawn, squeezed to the blob's
 * size, and cross-fades from the plain surface color as it reveals.
 */
private const val FLUID_SHADER = """
uniform shader content;
uniform float4 srcRect;
uniform float srcRadius;
uniform float hasSource;
uniform float4 dstRect;
uniform float dstRadius;
uniform float p;
uniform float goo;
uniform float neck;
uniform float squish;
uniform float stretch;
uniform float revealStart;
uniform float revealBlur;
uniform float4 fill;

float sdRoundRect(float2 pt, float2 c, float2 h, float r) {
    float2 q = abs(pt - c) - h + r;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

float smin(float a, float b, float k) {
    if (k <= 0.001) return min(a, b);
    float h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
    return mix(b, a, h) - k * h * (1.0 - h);
}

half4 main(float2 xy) {
    float t = clamp(p, 0.0, 1.0);
    // Sideways first, then down: each axis has its own easing.
    float tx = 1.0 - pow(1.0 - t, 3.0);
    float ty = t * t * (3.0 - 2.0 * t);

    float2 sc = (srcRect.xy + srcRect.zw) * 0.5;
    float2 sh = max((srcRect.zw - srcRect.xy) * 0.5, float2(0.5));
    float2 dc = (dstRect.xy + dstRect.zw) * 0.5;
    float2 dh = max((dstRect.zw - dstRect.xy) * 0.5, float2(0.5));

    // Starts as a small bud at the source's edge nearest the menu.
    float2 budC = clamp(dc, srcRect.xy, srcRect.zw);
    float budR = min(min(sh.x, sh.y), 12.0);
    float2 bc = float2(mix(budC.x, dc.x, tx), mix(budC.y, dc.y, ty));
    float2 bh = float2(mix(budR, dh.x, tx), mix(budR, dh.y, ty));
    // Wider than tall while travelling, and breathing with the spring's overshoot.
    float travel = sin(3.14159 * t);
    bh *= float2(1.0 + stretch * travel * 0.5, 1.0 - stretch * travel * 0.5);
    bh *= 1.0 + (p - t) * 0.6;
    float br = min(mix(budR, dstRadius, t), min(bh.x, bh.y));
    float dBlob = sdRoundRect(xy, bc, bh, br);

    float d = dBlob;
    float outsideSource = 1.0;
    if (hasSource > 0.5) {
        // The source pulls in toward the blob as the neck snaps.
        float n = (t - neck) / 0.15;
        float bump = exp(-n * n);
        float2 ssh = sh * (1.0 - squish * bump);
        float dSrc = sdRoundRect(xy, sc, ssh, min(srcRadius, min(ssh.x, ssh.y)));
        float k = goo * (1.0 - smoothstep(0.0, neck, t));
        d = smin(dBlob, dSrc, k);
        // The source itself stays the real, sharp view underneath.
        outsideSource = clamp(sdRoundRect(xy, sc, sh, min(srcRadius, min(sh.x, sh.y))) + 0.5, 0.0, 1.0);
    }
    float shape = clamp(0.5 - d, 0.0, 1.0) * outsideSource;
    if (shape <= 0.0) return half4(0.0);

    // The menu, squeezed into the blob, revealed late and slightly blurred at first.
    float reveal = smoothstep(revealStart, 1.0, t);
    half4 surface = half4(fill);
    half4 menu = surface;
    if (dBlob < 1.0 && reveal > 0.0) {
        float2 uv = dc + (xy - bc) * (dh / bh);
        float b = revealBlur * (1.0 - reveal);
        half4 c = content.eval(uv) * 0.4
            + content.eval(uv + float2(b, b)) * 0.15
            + content.eval(uv + float2(-b, b)) * 0.15
            + content.eval(uv + float2(b, -b)) * 0.15
            + content.eval(uv + float2(-b, -b)) * 0.15;
        menu = mix(surface, c, reveal);
    }
    return menu * shape;
}
"""
