// lib/features/auth/views/auth_screen.dart on Android: the logo on ocean,
// then a sheet with Google, email and guest. Email slides in sideways.
// Apple Sign-In is iOS and macOS only, as in the Flutter app.
package com.forgottenthings.forgotten_things.auth

import android.app.Activity
import android.util.Log
import androidx.activity.compose.BackHandler
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.animation.core.animateDpAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.ime
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.requiredHeight
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBars
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.wrapContentHeight
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.credentials.CredentialManager
import androidx.credentials.CustomCredential
import androidx.credentials.GetCredentialRequest
import androidx.credentials.exceptions.GetCredentialCancellationException
import com.forgottenthings.forgotten_things.AppConfig
import com.forgottenthings.forgotten_things.ClueApp
import com.forgottenthings.forgotten_things.R
import com.forgottenthings.forgotten_things.ui.BoxShadow
import com.forgottenthings.forgotten_things.ui.Icon
import com.forgottenthings.forgotten_things.ui.Palette
import com.forgottenthings.forgotten_things.ui.PrimaryButton
import com.forgottenthings.forgotten_things.ui.SecondaryButton
import com.forgottenthings.forgotten_things.ui.Shadows
import com.forgottenthings.forgotten_things.ui.ToastCenter
import com.forgottenthings.forgotten_things.ui.boxDecoration
import com.forgottenthings.forgotten_things.ui.nunito
import com.forgottenthings.forgotten_things.ui.primarySurface
import com.forgottenthings.forgotten_things.ui.tap
import com.forgottenthings.forgotten_things.ui.white
import com.google.android.libraries.identity.googleid.GetSignInWithGoogleOption
import com.google.android.libraries.identity.googleid.GoogleIdTokenCredential
import io.github.jan.supabase.exceptions.RestException
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlin.math.roundToInt

private const val TAG = "Clue"
private val signInCoral = Color(0xFF992929)
private val buttonHeight = 56.dp
private val authCurve = CubicBezierEasing(0.33f, 1f, 0.68f, 1f)
private val authCurveFlipped = CubicBezierEasing(1f - 0.68f, 0f, 1f - 0.33f, 0f)

@Composable
fun AuthScreen(app: ClueApp, toasts: ToastCenter) {
    val density = LocalDensity.current
    val scope = rememberCoroutineScope()
    val context = LocalContext.current
    val reveal = remember { Animatable(0f) }
    val email = remember { Animatable(0f) }
    var showingEmail by remember { mutableStateOf(false) }
    var googleLoading by remember { mutableStateOf(false) }

    LaunchedEffect(Unit) {
        delay(700)
        reveal.animateTo(1f, tween(1000, easing = authCurve))
    }
    LaunchedEffect(showingEmail) {
        if (showingEmail) email.animateTo(1f, tween(1000, easing = authCurve))
        else email.animateTo(0f, tween(1000, easing = authCurveFlipped))
    }
    BackHandler(showingEmail) { showingEmail = false }

    fun signInWithGoogle() {
        if (googleLoading) return
        googleLoading = true
        scope.launch {
            try {
                val option = GetSignInWithGoogleOption.Builder(AppConfig.GOOGLE_WEB_CLIENT_ID).build()
                val request = GetCredentialRequest.Builder().addCredentialOption(option).build()
                val credential = CredentialManager.create(context).getCredential(context as Activity, request).credential
                if (credential !is CustomCredential || credential.type != GoogleIdTokenCredential.TYPE_GOOGLE_ID_TOKEN_CREDENTIAL) {
                    error("Unexpected credential")
                }
                app.auth.signInWithGoogle(GoogleIdTokenCredential.createFrom(credential.data).idToken)
                app.didSignIn()
                toasts.show("Signed in with Google!")
            } catch (error: CancellationException) {
                throw error
            } catch (error: GetCredentialCancellationException) {
                toasts.show("Google Sign-In didn’t complete. Please try again.", isSuccess = false)
            } catch (error: Exception) {
                Log.e(TAG, "Google Sign-In failed", error)
                toasts.show("Google Sign-In failed. Please try again.", isSuccess = false)
            } finally {
                googleLoading = false
            }
        }
    }

    val top = WindowInsets.statusBars.asPaddingValues().calculateTopPadding()
    val bottom = WindowInsets.navigationBars.asPaddingValues().calculateBottomPadding()
    val keyboard = WindowInsets.ime.asPaddingValues().calculateBottomPadding()

    BoxWithConstraints(Modifier.fillMaxSize().background(Palette.primaryOcean)) {
        val body = maxHeight - top
        val width = maxWidth
        val signInHeight = minOf(268.dp, body * 0.7f)
        val emailHeight = minOf(400.dp, body * 0.7f)
        val t = email.value
        val visible = signInHeight + (emailHeight - signInHeight) * t
        val carousel = maxOf(signInHeight, emailHeight)
        val keyboardInset = if (t > 0f) keyboard else 0.dp
        val sheetHeight = visible + 32.dp + bottom + keyboardInset

        // Branding, centred in the space above the sheet.
        Box(
            Modifier.fillMaxWidth().padding(top = top).height(maxHeight - top - sheetHeight * reveal.value).padding(horizontal = 48.dp),
            contentAlignment = Alignment.Center,
        ) {
            Column(horizontalAlignment = Alignment.CenterHorizontally) {
                Image(painterResource(R.drawable.clue_logo), "Clue", Modifier.height(96.dp))
                Spacer(Modifier.height(12.dp))
                BasicText(
                    "Fast access to every clue you need",
                    style = nunito(18f, 500, Palette.charcoal50, letterSpacing = (-0.25).sp).copy(textAlign = TextAlign.Center),
                    maxLines = 1,
                    autoSize = androidx.compose.foundation.text.TextAutoSize.StepBased(maxFontSize = 18.sp, minFontSize = 9.sp),
                )
            }
        }

        // The sheet.
        Box(
            Modifier
                .align(Alignment.BottomCenter)
                .fillMaxWidth()
                .height(sheetHeight)
                .offset { IntOffset(0, (sheetHeight.toPx() * (1 - reveal.value)).roundToInt()) }
                .boxDecoration(
                    radius = 32.dp, topOnly = true,
                    color = white(0.8f),
                    border = Palette.charcoal900.copy(alpha = 0.12f),
                    shadows = listOf(Shadows.hairline),
                )
                .padding(start = 16.dp, top = 16.dp, end = 16.dp, bottom = bottom + 16.dp + keyboardInset),
        ) {
            Box(Modifier.fillMaxWidth().height(visible).clipToBounds()) {
                val inner = width - 32.dp
                val shift = with(density) { inner.toPx() }
                Box(
                    Modifier.align(Alignment.TopStart).wrapContentHeight(Alignment.Top, unbounded = true).width(inner).requiredHeight(carousel)
                        .graphicsLayer { translationX = -t * shift },
                ) {
                    if (t < 1f) SignInContent(
                        googleLoading = googleLoading,
                        onGoogle = ::signInWithGoogle,
                        onEmail = { if (reveal.value >= 1f) showingEmail = true },
                        onGuest = { app.settings.setGuestMode(true) },
                    )
                }
                Box(
                    Modifier.align(Alignment.TopStart).wrapContentHeight(Alignment.Top, unbounded = true).width(inner).requiredHeight(carousel)
                        .graphicsLayer { translationX = (1 - t) * shift },
                ) {
                    if (t > 0f) EmailContent(app, toasts, onBack = { showingEmail = false })
                }
            }
        }
    }
}

@Composable
private fun SignInContent(googleLoading: Boolean, onGoogle: () -> Unit, onEmail: () -> Unit, onGuest: () -> Unit) {
    Column(Modifier.fillMaxWidth()) {
        PrimaryButton(onGoogle, Modifier.fillMaxWidth().height(buttonHeight), padding = PaddingValues(horizontal = 12.dp)) {
            if (googleLoading) {
                CircularProgressIndicator(Modifier.size(24.dp), color = Palette.charcoal50, strokeWidth = 2.5.dp)
            } else Row(verticalAlignment = Alignment.CenterVertically) {
                Icon(R.drawable.ic_google_logo, 24.dp, Palette.charcoal50)
                Spacer(Modifier.width(8.dp))
                BasicText("Continue with Google", style = nunito(16f, 700, Palette.charcoal50))
            }
        }
        Spacer(Modifier.height(16.dp))
        SecondaryButton(onEmail, Modifier.fillMaxWidth().height(buttonHeight), padding = PaddingValues(horizontal = 16.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Icon(R.drawable.ic_item_envelope_simple, 24.dp, signInCoral)
                Spacer(Modifier.width(12.dp))
                BasicText("Continue with email", style = nunito(16f, 700, signInCoral))
            }
        }
        Spacer(Modifier.height(16.dp))
        Row(verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.weight(1f).height(2.dp).background(Palette.ocean100))
            BasicText("OR", Modifier.padding(horizontal = 8.dp), style = nunito(16f, 700, Palette.primaryOcean))
            Box(Modifier.weight(1f).height(2.dp).background(Palette.ocean100))
        }
        Spacer(Modifier.height(16.dp))
        SecondaryButton(onGuest, Modifier.fillMaxWidth().height(buttonHeight), padding = PaddingValues(horizontal = 16.dp)) {
            BasicText("Continue as Guest", style = nunito(16f, 700, signInCoral))
        }
    }
}

private val emailPattern = Regex("""[\w\-.]+@([\w-]+\.)+[\w-]{2,4}""")

@Composable
private fun EmailContent(app: ClueApp, toasts: ToastCenter, onBack: () -> Unit) {
    val scope = rememberCoroutineScope()
    val focusManager = LocalFocusManager.current
    val passwordFocus = remember { FocusRequester() }
    var isSignUp by remember { mutableStateOf(false) }
    var address by remember { mutableStateOf("") }
    var password by remember { mutableStateOf("") }
    var emailError by remember { mutableStateOf<String?>(null) }
    var passwordError by remember { mutableStateOf<String?>(null) }
    var loading by remember { mutableStateOf(false) }

    fun submit() {
        if (loading) return
        val trimmed = address.trim()
        emailError = when {
            trimmed.isEmpty() -> "Please enter your email"
            !emailPattern.matches(trimmed) -> "Please enter a valid email address"
            else -> null
        }
        passwordError = when {
            password.isEmpty() -> "Please enter your password"
            password.length < 6 -> "Password must be at least 6 characters"
            else -> null
        }
        if (emailError != null || passwordError != null) return
        loading = true
        scope.launch {
            try {
                if (isSignUp) {
                    app.auth.signUp(trimmed, password)
                    app.didSignIn()
                    toasts.show("Account created! Check your email for verification.")
                    isSignUp = false
                } else {
                    app.auth.signIn(trimmed, password)
                    app.didSignIn()
                    toasts.show("Welcome back!")
                }
            } catch (error: CancellationException) {
                throw error
            } catch (error: RestException) {
                toasts.show(error.description ?: error.error, isSuccess = false)
            } catch (error: Exception) {
                Log.e(TAG, "Email sign-in failed", error)
                toasts.show(error.message ?: "Sign-in failed. Please try again.", isSuccess = false)
            } finally {
                loading = false
            }
        }
    }

    Column(Modifier.fillMaxWidth()) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            SecondaryButton({ focusManager.clearFocus(); onBack() }, Modifier.size(48.dp), padding = PaddingValues(0.dp)) {
                Icon(R.drawable.ic_line_arrow_left, 24.dp, Palette.charcoal900)
            }
            BasicText(
                "Sign in with email", Modifier.weight(1f),
                style = nunito(24f, 700, Palette.charcoal900, letterSpacing = (-0.06).sp).copy(textAlign = TextAlign.Center),
            )
            Spacer(Modifier.width(48.dp))
        }
        Spacer(Modifier.height(16.dp))
        ModeToggle(isSignUp) { isSignUp = it }
        Spacer(Modifier.height(32.dp))
        AuthField(
            R.drawable.ic_item_envelope_simple, "Email", address, { address = it }, emailError,
            keyboard = KeyboardOptions(keyboardType = KeyboardType.Email, imeAction = ImeAction.Next, autoCorrectEnabled = false),
            actions = KeyboardActions(onNext = { passwordFocus.requestFocus() }),
        )
        Spacer(Modifier.height(16.dp))
        AuthField(
            R.drawable.ic_item_lock_locked, "Password", password, { password = it }, passwordError,
            secure = true,
            modifier = Modifier.focusRequester(passwordFocus),
            keyboard = KeyboardOptions(keyboardType = KeyboardType.Password, imeAction = ImeAction.Done),
            actions = KeyboardActions(onDone = { submit() }),
        )
        Spacer(Modifier.height(32.dp))
        PrimaryButton(::submit, Modifier.fillMaxWidth().height(buttonHeight), padding = PaddingValues(horizontal = 12.dp)) {
            if (loading) CircularProgressIndicator(Modifier.size(24.dp), color = Palette.charcoal50, strokeWidth = 2.5.dp)
            else BasicText(if (isSignUp) "Create Account" else "Sign in", style = nunito(16f, 700, Palette.charcoal50))
        }
    }
}

private val fieldInner = listOf(
    BoxShadow(white(0.96f), 2f, dx = -1f, dy = -1f),
    BoxShadow(white(0.96f), 2f, dx = 1f, dy = 1f),
    BoxShadow(Color.Black.copy(alpha = 0.06f), 16f, dy = -4f),
    BoxShadow(white(0.75f), 16f, dy = 16f),
)

@Composable
private fun AuthField(
    icon: Int,
    hint: String,
    value: String,
    onChange: (String) -> Unit,
    error: String?,
    modifier: Modifier = Modifier,
    secure: Boolean = false,
    keyboard: KeyboardOptions,
    actions: KeyboardActions,
) {
    Column {
        Row(
            Modifier.fillMaxWidth().height(56.dp)
                .boxDecoration(200.dp, Palette.charcoal50.copy(alpha = 0.8f), white(0.96f), listOf(Shadows.hairline), fieldInner)
                .padding(horizontal = 16.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Icon(icon, 24.dp, signInCoral)
            Spacer(Modifier.width(8.dp))
            Box(Modifier.weight(1f)) {
                if (value.isEmpty()) BasicText(hint, style = nunito(16f, 500, Palette.charcoal500))
                BasicTextField(
                    value, onChange, modifier.fillMaxWidth(),
                    singleLine = true,
                    textStyle = nunito(16f, 500, Palette.charcoal900),
                    cursorBrush = SolidColor(Palette.charcoal900),
                    keyboardOptions = keyboard,
                    keyboardActions = actions,
                    visualTransformation = if (secure) PasswordVisualTransformation() else VisualTransformation.None,
                )
            }
        }
        if (error != null) {
            Spacer(Modifier.height(6.dp))
            BasicText(error, Modifier.padding(start = 16.dp), style = nunito(12f, 400, Palette.coral600))
        }
    }
}

private val toggleInner = listOf(
    BoxShadow(white(0.96f), 2f, dx = -1f, dy = -1f),
    BoxShadow(white(0.96f), 2f, dx = 1f, dy = 1f),
    BoxShadow(white(0.75f), 8f, dy = 4f),
)

@Composable
private fun ModeToggle(isSignUp: Boolean, onChange: (Boolean) -> Unit) {
    BoxWithConstraints(
        Modifier.fillMaxWidth().height(buttonHeight)
            .boxDecoration(200.dp, Palette.charcoal50.copy(alpha = 0.8f), null, listOf(BoxShadow(Color(0x0A000000), 2f)), toggleInner)
            .padding(4.dp),
    ) {
        val gap = 12.dp
        val segment = (maxWidth - gap) / 2
        val left by animateDpAsState(if (isSignUp) segment + gap else 0.dp, tween(250, easing = authCurve), label = "mode")
        Box(Modifier.offset(x = left).width(segment).fillMaxHeight().primarySurface())
        Row(Modifier.fillMaxSize()) {
            ModeLabel("Sign in", !isSignUp, Modifier.weight(1f)) { onChange(false) }
            Spacer(Modifier.width(gap))
            ModeLabel("Create Account", isSignUp, Modifier.weight(1f)) { onChange(true) }
        }
    }
}

@Composable
private fun ModeLabel(text: String, active: Boolean, modifier: Modifier, onTap: () -> Unit) {
    Box(modifier.fillMaxHeight().tap(onTap = onTap), contentAlignment = Alignment.Center) {
        BasicText(text, style = nunito(16f, 700, if (active) Palette.charcoal50 else Palette.ocean900, height = 24f / 16f), maxLines = 1)
    }
}
