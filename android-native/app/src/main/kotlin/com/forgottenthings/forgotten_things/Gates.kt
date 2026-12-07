// The launch splash and the app lock: lib/core/widgets/brand_splash.dart
// and _AppLockGate in lib/main.dart.
package com.forgottenthings.forgotten_things

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.snap
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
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
import com.forgottenthings.forgotten_things.ui.Clue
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
 *
 * Like other apps with a lock: the cover is the plain page background and
 * stays still while the system's fingerprint or face prompt is up (the prompt
 * can pause the activity, which is not leaving the app). The lock text and
 * button only appear once a prompt was cancelled or failed, and the app fades
 * in when the unlock succeeds. AppLockGate in Views.swift works the same way.
 */
@Composable
fun AppLockGate(app: ClueApp, content: @Composable () -> Unit) {
    val enabled by app.settings.biometricsEnabled.collectAsState()
    val activity = LocalContext.current as FragmentActivity
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    val dark = Clue.dark
    var unlocked by remember { mutableStateOf(false) }
    var authenticating by remember { mutableStateOf(false) }
    // From the start of a prompt until the app is resumed after it, so the
    // prompt coming and going doesn't flash the privacy cover.
    var prompting by remember { mutableStateOf(false) }
    // A prompt was cancelled or failed: show the lock text and button.
    var failed by remember { mutableStateOf(false) }
    var foreground by remember { mutableStateOf(lifecycle.currentState.isAtLeast(Lifecycle.State.RESUMED)) }
    // Bumped on every trip to the background, so a late result can't unlock a newer session.
    var generation by remember { mutableIntStateOf(0) }

    fun authenticate() {
        if (authenticating) return
        authenticating = true
        prompting = true
        val started = generation
        Biometrics.authenticate(activity, "Unlock Clue to access your saved items.") { success ->
            authenticating = false
            if (lifecycle.currentState.isAtLeast(Lifecycle.State.RESUMED)) prompting = false
            unlocked = success && started == generation
            failed = !unlocked
        }
    }

    DisposableEffect(lifecycle) {
        var wasStopped = false
        val observer = LifecycleEventObserver { _, event ->
            when (event) {
                Lifecycle.Event.ON_RESUME -> {
                    foreground = true
                    if (!authenticating) prompting = false
                }
                Lifecycle.Event.ON_PAUSE -> foreground = false
                Lifecycle.Event.ON_STOP -> {
                    if (!authenticating) {
                        wasStopped = true
                        generation += 1
                        unlocked = false
                        failed = false
                        prompting = false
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

    val blocked = enabled && (!unlocked || (!foreground && !prompting))
    // Hiding is instant (nothing may show in the app switcher); unlocking fades in.
    val shown by animateFloatAsState(
        if (blocked) 0f else 1f,
        if (blocked) snap() else tween(250, easing = FastOutSlowInEasing),
        label = "unlock",
    )
    Box(Modifier.fillMaxSize()) {
        Box(Modifier.fillMaxSize().graphicsLayer { alpha = shown }) { content() }
        if (shown < 1f) {
            val ink = if (dark) Palette.charcoal50 else Palette.charcoal900
            Box(
                Modifier.fillMaxSize()
                    .graphicsLayer { alpha = 1f - shown }
                    .background(Palette.background(dark))
                    .pointerInput(Unit) { detectTapGestures { } },
                contentAlignment = Alignment.Center,
            ) {
                AnimatedVisibility(failed && !authenticating && blocked, enter = fadeIn(), exit = fadeOut()) {
                    Column(Modifier.padding(24.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                        Icon(R.drawable.ic_lock_rounded, 64.dp, ink)
                        Spacer(Modifier.height(16.dp))
                        BasicText("Clue is locked", style = nunito(22f, 500, ink))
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
