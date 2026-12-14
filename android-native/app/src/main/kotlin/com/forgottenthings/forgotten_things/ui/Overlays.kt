// Sheets and menus pushed over the current screen, which stays visible
// underneath.
package com.forgottenthings.forgotten_things.ui

import kotlinx.coroutines.launch
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.spring
import androidx.compose.foundation.gestures.rememberDraggableState
import androidx.compose.foundation.gestures.draggable
import androidx.compose.foundation.gestures.Orientation
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.CompositingStrategy
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import com.forgottenthings.forgotten_things.Navigator

val EaseOutCubic = CubicBezierEasing(0.33f, 1f, 0.68f, 1f)
val EaseInCubic = CubicBezierEasing(0.32f, 0f, 0.67f, 0f)

/** A bottom sheet over everything. `content` gets a `dismiss` to call. */
class SheetRequest(
    val scrim: Color,
    val enterMs: Int = 280,
    val exitMs: Int = 220,
    val onClosed: () -> Unit = {},
    val content: @Composable (dismiss: () -> Unit) -> Unit,
) {
    var closing by mutableStateOf(false)
}

/**
 * A popup menu; [content] places itself in the root and grows in with
 * [menuMotion], reading [LocalMenuProgress]. [scrim] dims the screen behind it.
 */
class MenuRequest(
    val onClosed: () -> Unit = {},
    /** What opened the menu, in root px: it stays sharp over the blurred page. */
    val focus: Rect? = null,
    val focusRadius: Dp = 16.dp,
    val content: @Composable (dismiss: () -> Unit) -> Unit,
) {
    var closing by mutableStateOf(false)
}

/** Navigation, toasts and the overlay stack, shared by every screen. */
@Stable
class ClueUi(val navigator: Navigator, val toasts: ToastCenter) {
    var sheet by mutableStateOf<SheetRequest?>(null)
    var menu by mutableStateOf<MenuRequest?>(null)
    /** The one note card whose swipe actions are showing. */
    var openSwipeId by mutableStateOf<String?>(null)
    /** A new note screen's clue once it has text; home rises its card in on return. */
    var newNoteId by mutableStateOf<String?>(null)
    /**
     * Home's list as it last showed, kept while another page covers it (home
     * is rebuilt on return): it comes back as it was, without a stagger, and
     * cards removed meanwhile fade out from where they were.
     */
    var homeSnapshot: HomeSnapshot? = null

    val hasOverlay: Boolean get() = sheet != null || (menu != null && menu?.closing != true)

    fun showSheet(request: SheetRequest) { sheet = request }
    fun showMenu(request: MenuRequest) { menu = request }

    /** Plays the closing animation; [MenuHost] removes the menu when it ends. */
    fun closeMenu() {
        val current = menu ?: return
        if (current.closing) return
        current.closing = true
        current.onClosed()
    }

    /** Back: closes the top overlay first. */
    fun back(): Boolean {
        sheet?.let { it.closing = true; return true }
        if (menu != null && menu?.closing != true) { closeMenu(); return true }
        if (navigator.canPop) { navigator.pop(); return true }
        return false
    }
}

@Composable
fun MenuHost(ui: ClueUi) {
    val request = ui.menu ?: return
    val progress = remember(request) { Animatable(0f) }
    LaunchedEffect(request, request.closing) {
        if (!request.closing) {
            progress.animateTo(1f, MenuMotion.spec())
        } else {
            // Closing doesn't bounce: it settles straight to 0.
            progress.animateTo(0f, tween((MenuMotion.duration * FluidMotion.slowMotion * 600).toInt().coerceAtLeast(60), easing = EaseInCubic))
            if (ui.menu === request) ui.menu = null
        }
    }
    // The barrier: a tap the menu itself doesn't consume closes it. While
    // closing it lets taps through.
    Box(
        Modifier.fillMaxSize().then(
            if (request.closing) Modifier
            else Modifier.pointerInput(request) { detectTapGestures { ui.closeMenu() } },
        ),
    ) {
        FocusBackdrop(request, progress.value)
        val density = androidx.compose.ui.platform.LocalDensity.current
        val source = request.focus?.let { MenuSource(it, with(density) { request.focusRadius.toPx() }) }
        CompositionLocalProvider(LocalMenuProgress provides progress.asState(), LocalMenuSource provides source) {
            request.content { ui.closeMenu() }
        }
    }
}

@Composable
fun SheetHost(ui: ClueUi) {
    val request = ui.sheet ?: return
    val progress = remember(request) { Animatable(0f) }
    LaunchedEffect(request, request.closing) {
        if (!request.closing) {
            progress.animateTo(1f, tween(request.enterMs, easing = EaseOutCubic))
        } else {
            progress.animateTo(0f, tween(request.exitMs, easing = EaseInCubic))
            if (ui.sheet === request) ui.sheet = null
            request.onClosed()
        }
    }
    val p = progress.value
    // Swipe down to close: the sheet follows the finger; let go past a third
    // of its height (or 120 dp), or flick it, and it closes.
    val drag = remember(request) { Animatable(0f) }
    var sheetHeight by remember(request) { mutableFloatStateOf(1f) }
    val scope = rememberCoroutineScope()
    val density = androidx.compose.ui.platform.LocalDensity.current
    val dragState = rememberDraggableState { delta ->
        scope.launch { drag.snapTo((drag.value + delta).coerceAtLeast(0f)) }
    }
    Box(Modifier.fillMaxSize()) {
        Box(
            Modifier.fillMaxSize()
                .graphicsLayer { alpha = p * (1 - (drag.value / sheetHeight).coerceIn(0f, 1f)) }
                .background(request.scrim)
                .pointerInput(request) { detectTapGestures { request.closing = true } },
        )
        Box(
            Modifier.align(Alignment.BottomCenter)
                .onSizeChanged { sheetHeight = it.height.toFloat().coerceAtLeast(1f) }
                .graphicsLayer { translationY = drag.value + (size.height - drag.value) * (1 - p) }
                .draggable(
                    dragState, Orientation.Vertical, enabled = !request.closing,
                    onDragStopped = { velocity ->
                        val far = drag.value > minOf(sheetHeight / 3, with(density) { 120.dp.toPx() })
                        val flung = velocity > with(density) { 800.dp.toPx() }
                        if (far || flung) request.closing = true
                        else drag.animateTo(0f, spring(dampingRatio = 0.85f, stiffness = Spring.StiffnessMediumLow))
                    },
                )
                // The sheet keeps its own taps from reaching the scrim.
                .pointerInput(Unit) { detectTapGestures { } },
        ) { request.content { request.closing = true } }
    }
}

/** The page blurred and slightly dimmed, with a hole where [MenuRequest.focus] is. */
@Composable
private fun FocusBackdrop(request: MenuRequest, progress: Float) {
    val haze = LocalRootHaze.current
    val dark = Clue.dark
    Box(
        Modifier.fillMaxSize()
            .graphicsLayer {
                alpha = progress.coerceIn(0f, 1f)
                compositingStrategy = CompositingStrategy.Offscreen
            }
            .drawWithContent {
                drawContent()
                request.focus?.let { r ->
                    val radius = minOf(request.focusRadius.toPx(), r.height / 2)
                    drawRoundRect(Color.Black, r.topLeft, r.size, CornerRadius(radius), blendMode = BlendMode.Clear)
                }
            },
    ) {
        if (haze != null && MenuMotion.pageBlur > 0.5f) {
            Box(
                Modifier.fillMaxSize().glassBlur(haze) {
                    blurRadius(MenuMotion.pageBlur.dp)
                    noiseFactor(0f)
                    backgroundColor(if (dark) Palette.darkSurface else Palette.charcoal50)
                },
            )
        }
        Box(Modifier.fillMaxSize().background(Color.Black.copy(alpha = MenuMotion.pageDim)))
    }
}

/** See [ClueUi.homeSnapshot]: the tab, color and sort shown, and its cards. */
class HomeSnapshot(val key: List<Any?>, val items: List<com.forgottenthings.clue.core.Item>)
