// Sheets and menus pushed over the current screen, like Flutter's
// non-opaque PageRoutes and showModalBottomSheet.
package com.forgottenthings.forgotten_things.ui

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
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

/** A popup menu; [content] places itself in the root. */
class MenuRequest(val onClosed: () -> Unit = {}, val content: @Composable (dismiss: () -> Unit) -> Unit)

/** Navigation, toasts and the overlay stack, shared by every screen. */
@Stable
class ClueUi(val navigator: Navigator, val toasts: ToastCenter) {
    var sheet by mutableStateOf<SheetRequest?>(null)
    var menu by mutableStateOf<MenuRequest?>(null)
    /** The one note card whose swipe actions are showing. */
    var openSwipeId by mutableStateOf<String?>(null)

    val hasOverlay: Boolean get() = sheet != null || menu != null

    fun showSheet(request: SheetRequest) { sheet = request }
    fun showMenu(request: MenuRequest) { menu = request }

    fun closeMenu() {
        val current = menu ?: return
        menu = null
        current.onClosed()
    }

    /** Back: closes the top overlay first. */
    fun back(): Boolean {
        sheet?.let { it.closing = true; return true }
        if (menu != null) { closeMenu(); return true }
        if (navigator.canPop) { navigator.pop(); return true }
        return false
    }
}

@Composable
fun MenuHost(ui: ClueUi) {
    val request = ui.menu ?: return
    // The transparent barrier: a tap the menu itself doesn't consume closes it.
    Box(Modifier.fillMaxSize().pointerInput(request) { detectTapGestures { ui.closeMenu() } }) {
        request.content { ui.closeMenu() }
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
    Box(Modifier.fillMaxSize()) {
        Box(
            Modifier.fillMaxSize()
                .graphicsLayer { alpha = p }
                .background(request.scrim)
                .pointerInput(request) { detectTapGestures { request.closing = true } },
        )
        Box(
            Modifier.align(Alignment.BottomCenter)
                .graphicsLayer { translationY = size.height * (1 - p) }
                // The sheet keeps its own taps from reaching the scrim.
                .pointerInput(Unit) { detectTapGestures { } },
        ) { request.content { request.closing = true } }
    }
}
