// The launch splash and the app lock: lib/core/widgets/brand_splash.dart
// and _AppLockGate in lib/main.dart.
package com.forgottenthings.forgotten_things

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.unit.dp
import androidx.fragment.app.FragmentActivity
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import com.forgottenthings.forgotten_things.ui.Icon
import com.forgottenthings.forgotten_things.ui.Palette
import com.forgottenthings.forgotten_things.ui.PrimaryButton
import com.forgottenthings.forgotten_things.ui.nunito
import kotlinx.coroutines.delay

/** The ocean splash with the logo, held 900 ms and faded over 420 ms. Cold launches only. */
@Composable
fun BrandSplash() {
    var visible by rememberSaveable { mutableStateOf(true) }
    if (!visible) return
    val opacity = remember { Animatable(1f) }
    LaunchedEffect(Unit) {
        delay(900)
        opacity.animateTo(0f, tween(420, easing = FastOutSlowInEasing))
        visible = false
    }
    Box(
        Modifier.fillMaxSize().graphicsLayer { alpha = opacity.value }.background(Palette.primaryOcean),
        contentAlignment = Alignment.Center,
    ) {
        Image(painterResource(R.drawable.clue_logo), null, Modifier.padding(horizontal = 48.dp).height(72.dp))
    }
}

/**
 * Hides the app behind a lock screen while biometric lock is on and the app
 * hasn't been unlocked since it last went to the background.
 */
@Composable
fun AppLockGate(app: ClueApp, content: @Composable () -> Unit) {
    val enabled by app.settings.biometricsEnabled.collectAsState()
    val activity = LocalContext.current as FragmentActivity
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    var unlocked by remember { mutableStateOf(false) }
    var authenticating by remember { mutableStateOf(false) }
    var foreground by remember { mutableStateOf(lifecycle.currentState.isAtLeast(Lifecycle.State.RESUMED)) }
    // Bumped on every trip to the background, so a late result can't unlock a newer session.
    var generation by remember { mutableIntStateOf(0) }

    fun authenticate() {
        if (authenticating) return
        authenticating = true
        val started = generation
        Biometrics.authenticate(activity, "Unlock Clue to access your saved items.") { success ->
            authenticating = false
            unlocked = success && started == generation
        }
    }

    DisposableEffect(lifecycle) {
        var wasStopped = false
        val observer = LifecycleEventObserver { _, event ->
            when (event) {
                Lifecycle.Event.ON_RESUME -> foreground = true
                Lifecycle.Event.ON_PAUSE -> foreground = false
                Lifecycle.Event.ON_STOP -> {
                    if (!authenticating) {
                        wasStopped = true
                        generation += 1
                        unlocked = false
                    }
                }
                Lifecycle.Event.ON_START -> if (wasStopped) {
                    wasStopped = false
                    if (app.settings.biometricsEnabled.value && !unlocked) authenticate()
                }
                else -> {}
            }
        }
        lifecycle.addObserver(observer)
        onDispose { lifecycle.removeObserver(observer) }
    }
    // Turning the lock on in Settings already checked the user.
    var firstValue by remember { mutableStateOf(true) }
    LaunchedEffect(enabled) {
        if (firstValue) {
            firstValue = false
            if (enabled) authenticate()
        } else unlocked = enabled && foreground
    }

    val blocked = enabled && (!unlocked || !foreground)
    Box(Modifier.fillMaxSize()) {
        Box(Modifier.fillMaxSize().graphicsLayer { alpha = if (blocked) 0f else 1f }) { content() }
        if (blocked) {
            Box(
                Modifier.fillMaxSize().background(Palette.lightBackground).pointerInput(Unit) { detectTapGestures { } },
                contentAlignment = Alignment.Center,
            ) {
                if (foreground && !authenticating) {
                    Column(Modifier.padding(24.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                        Icon(R.drawable.ic_lock_rounded, 64.dp, Palette.charcoal900)
                        Spacer(Modifier.height(16.dp))
                        BasicText("Clue is locked", style = nunito(22f, 500, Palette.charcoal900))
                        Spacer(Modifier.height(24.dp))
                        PrimaryButton(::authenticate, padding = PaddingValues(horizontal = 24.dp, vertical = 14.dp)) {
                            BasicText("Unlock Clue", style = nunito(16f, 700, Palette.charcoal50))
                        }
                    }
                }
            }
        }
    }
}
