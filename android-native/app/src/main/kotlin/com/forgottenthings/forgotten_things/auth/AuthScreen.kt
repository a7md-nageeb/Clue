// Sign-in on Android: the logo on ocean,
// then a sheet with Google, email and guest. Email slides in sideways.
// Apple Sign-In is iOS and macOS only.
package com.forgottenthings.forgotten_things.auth

import com.forgottenthings.forgotten_things.ui.mirrorInRtl
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.res.stringResource
import com.forgottenthings.forgotten_things.ui.Clue
import com.forgottenthings.forgotten_things.items.ClueSheetHeader
import com.forgottenthings.forgotten_things.items.ClueSheet
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.animateContentSize
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.slideOutHorizontally
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.runtime.collectAsState
import androidx.compose.ui.input.pointer.pointerInput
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
import androidx.compose.foundation.layout.Arrangement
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
import com.forgottenthings.forgotten_things.SplashState
import com.forgottenthings.forgotten_things.ui.AnimatedClueLogo
import androidx.compose.animation.core.EaseOut
import com.forgottenthings.forgotten_things.ui.roomyBlurLayer
import com.forgottenthings.forgotten_things.ui.BoxShadow
import com.forgottenthings.forgotten_things.ui.CLUE_LOGO_INTRO_MS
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

// The sign-in colors, light or dark. The first-run screen is always light;
// Settings' sign-in sheet follows the app.
private val inkCoral @Composable get() = if (Clue.dark) Palette.coral else signInCoral
private val inkBlue @Composable get() = if (Clue.dark) Palette.ocean300 else Palette.primaryOcean
private val inkText @Composable get() = if (Clue.dark) Color.White else Palette.charcoal900
private val inkMuted @Composable get() = if (Clue.dark) white(0.58f) else Palette.charcoal500
private val inkRule @Composable get() = if (Clue.dark) white(0.12f) else Palette.ocean100
private val inkOr @Composable get() = if (Clue.dark) Palette.ocean300 else Palette.primaryOcean
private val inkToggle @Composable get() = if (Clue.dark) Color.White else Palette.ocean900
private val buttonHeight = 56.dp
private val authCurve = CubicBezierEasing(0.33f, 1f, 0.68f, 1f)
private val authCurveFlipped = CubicBezierEasing(1f - 0.68f, 0f, 1f - 0.33f, 0f)

@Composable
fun AuthScreen(app: ClueApp, toasts: ToastCenter) {
    val density = LocalDensity.current
    val reveal = remember { Animatable(0f) }
    val email = remember { Animatable(0f) }
    var showingEmail by remember { mutableStateOf(false) }

    val splashLifted = SplashState.lifted
    // Plays the logo's intro here only without a splash (e.g. after signing
    // out); at launch the splash has just played it.
    val logoIntro = remember { SplashState.lifted }
    // The tagline waits for the logo, then fades in out of a blur like the wordmark.
    val tagline = remember { Animatable(0f) }
    LaunchedEffect(splashLifted) {
        // Once the launch splash lifts, the sheet rises: straight away when
        // the splash played the logo, else as the logo settles.
        if (!splashLifted) return@LaunchedEffect
        if (logoIntro) delay(CLUE_LOGO_INTRO_MS - 200)
        launch { reveal.animateTo(1f, tween(1000, easing = authCurve)) }
        // The tagline once the logo has finished.
        if (logoIntro) delay(200)
        tagline.animateTo(1f, tween(900, easing = EaseOut))
    }
    LaunchedEffect(showingEmail) {
        if (showingEmail) email.animateTo(1f, tween(1000, easing = authCurve))
        else email.animateTo(0f, tween(1000, easing = authCurveFlipped))
    }
    BackHandler(showingEmail) { showingEmail = false }

    val google = rememberGoogleSignIn(app, toasts)

    val top = WindowInsets.statusBars.asPaddingValues().calculateTopPadding()
    val bottom = WindowInsets.navigationBars.asPaddingValues().calculateBottomPadding()
    val keyboard = WindowInsets.ime.asPaddingValues().calculateBottomPadding()

    BoxWithConstraints(Modifier.fillMaxSize().background(Palette.primaryOcean)) {
        val body = maxHeight - top
        val width = maxWidth
        // Tall enough for the guest note's two lines.
        val signInHeight = minOf(300.dp, body * 0.7f)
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
                AnimatedClueLogo(height = 96.dp, intro = logoIntro, ready = splashLifted)
                Spacer(Modifier.height(12.dp))
                BasicText(
                    stringResource(R.string.auth_tagline),
                    Modifier.roomyBlurLayer(16.dp, blur = 7f * (1f - tagline.value)) { alpha = tagline.value },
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
                        googleLoading = google.loading,
                        onGoogle = google.start,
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
private fun SignInContent(googleLoading: Boolean, onGoogle: () -> Unit, onEmail: () -> Unit, onGuest: (() -> Unit)?) {
    Column(Modifier.fillMaxWidth()) {
        PrimaryButton(onGoogle, Modifier.fillMaxWidth().height(buttonHeight), padding = PaddingValues(horizontal = 12.dp)) {
            if (googleLoading) {
                CircularProgressIndicator(Modifier.size(24.dp), color = Palette.charcoal50, strokeWidth = 2.5.dp)
            } else Row(verticalAlignment = Alignment.CenterVertically) {
                Icon(R.drawable.ic_google_logo, 24.dp, Palette.charcoal50)
                Spacer(Modifier.width(8.dp))
                BasicText(stringResource(R.string.auth_continue_google), style = nunito(16f, 700, Palette.charcoal50))
            }
        }
        Spacer(Modifier.height(16.dp))
        SecondaryButton(onEmail, Modifier.fillMaxWidth().height(buttonHeight), padding = PaddingValues(horizontal = 16.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Icon(R.drawable.ic_item_envelope_simple, 24.dp, inkBlue)
                Spacer(Modifier.width(12.dp))
                BasicText(stringResource(R.string.auth_continue_email), style = nunito(16f, 700, inkBlue))
            }
        }
        if (onGuest == null) return@Column
        Spacer(Modifier.height(16.dp))
        Row(verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.weight(1f).height(2.dp).background(inkRule))
            BasicText(stringResource(R.string.auth_or), Modifier.padding(horizontal = 8.dp), style = nunito(16f, 700, inkOr))
            Box(Modifier.weight(1f).height(2.dp).background(inkRule))
        }
        Spacer(Modifier.height(16.dp))
        SecondaryButton(onGuest, Modifier.fillMaxWidth().height(buttonHeight), padding = PaddingValues(horizontal = 16.dp)) {
            BasicText(stringResource(R.string.auth_continue_guest), style = nunito(16f, 700, inkCoral))
        }
        Spacer(Modifier.height(8.dp))
        BasicText(
            stringResource(R.string.auth_guest_note),
            Modifier.fillMaxWidth().padding(horizontal = 12.dp),
            style = nunito(13f, 400, inkMuted).copy(textAlign = TextAlign.Center),
        )
    }
}

/** Google sign-in, shared by the first-run screen and Settings' sign-in sheet. */
private class GoogleSignIn(val loading: Boolean, val start: () -> Unit)

@Composable
private fun rememberGoogleSignIn(app: ClueApp, toasts: ToastCenter): GoogleSignIn {
    val scope = rememberCoroutineScope()
    val context = LocalContext.current
    val resources = LocalResources.current
    var googleLoading by remember { mutableStateOf(false) }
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
                toasts.show(resources.getString(R.string.toast_signed_in_google))
            } catch (error: CancellationException) {
                throw error
            } catch (error: GetCredentialCancellationException) {
                toasts.show(resources.getString(R.string.error_google_incomplete), isSuccess = false)
            } catch (error: Exception) {
                Log.e(TAG, "Google Sign-In failed", error)
                toasts.show(resources.getString(R.string.error_google_failed), isSuccess = false)
            } finally {
                googleLoading = false
            }
        }
    }
    return GoogleSignIn(googleLoading, ::signInWithGoogle)
}

/**
 * Settings' Sign in for a guest: Google and email in the app's bottom
 * sheet, without the guest option or the first-run splash. Closes itself once
 * signed in. Same as SignInSheet in AuthScreen.swift.
 */
@Composable
fun SignInSheet(app: ClueApp, toasts: ToastCenter, onClose: () -> Unit) {
    val google = rememberGoogleSignIn(app, toasts)
    var showingEmail by remember { mutableStateOf(false) }
    val userId by app.userId.collectAsState()
    LaunchedEffect(userId) { if (userId != null) onClose() }
    BackHandler(showingEmail) { showingEmail = false }
    val keyboard = WindowInsets.ime.asPaddingValues().calculateBottomPadding()
    ClueSheet {
        AnimatedContent(
            showingEmail,
            Modifier.pointerInput(Unit) { detectTapGestures { } },
            transitionSpec = {
                val dir = if (targetState) 1 else -1
                (slideInHorizontally(tween(400, easing = authCurve)) { it * dir } + fadeIn()) togetherWith
                    (slideOutHorizontally(tween(400, easing = authCurve)) { -it * dir } + fadeOut())
            },
            label = "signInSheet",
        ) { email ->
            if (email) {
                EmailContent(app, toasts, onBack = { showingEmail = false })
            } else Column(Modifier.fillMaxWidth()) {
                ClueSheetHeader(R.drawable.ic_line_person_plus, stringResource(R.string.action_sign_in), stringResource(R.string.auth_sheet_message))
                Spacer(Modifier.height(24.dp))
                SignInContent(google.loading, google.start, onEmail = { showingEmail = true }, onGuest = null)
            }
        }
        // Keeps the email form above the keyboard.
        Spacer(Modifier.height(keyboard))
    }
}

private val emailPattern = Regex("""[\w\-.]+@([\w-]+\.)+[\w-]{2,4}""")

@Composable
private fun EmailContent(app: ClueApp, toasts: ToastCenter, onBack: () -> Unit) {
    val scope = rememberCoroutineScope()
    val focusManager = LocalFocusManager.current
    val resources = LocalResources.current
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
            trimmed.isEmpty() -> resources.getString(R.string.error_email_empty)
            !emailPattern.matches(trimmed) -> resources.getString(R.string.error_email_invalid)
            else -> null
        }
        passwordError = when {
            password.isEmpty() -> resources.getString(R.string.error_password_empty)
            password.length < 6 -> resources.getString(R.string.error_password_short)
            else -> null
        }
        if (emailError != null || passwordError != null) return
        loading = true
        scope.launch {
            try {
                if (isSignUp) {
                    app.auth.signUp(trimmed, password)
                    app.didSignIn()
                    toasts.show(resources.getString(R.string.toast_account_created))
                    isSignUp = false
                } else {
                    app.auth.signIn(trimmed, password)
                    app.didSignIn()
                    toasts.show(resources.getString(R.string.toast_welcome_back))
                }
            } catch (error: CancellationException) {
                throw error
            } catch (error: RestException) {
                toasts.show(error.description ?: error.error, isSuccess = false)
            } catch (error: Exception) {
                Log.e(TAG, "Email sign-in failed", error)
                toasts.show(error.message ?: resources.getString(R.string.error_sign_in_failed), isSuccess = false)
            } finally {
                loading = false
            }
        }
    }

    Column(Modifier.fillMaxWidth()) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            SecondaryButton({ focusManager.clearFocus(); onBack() }, Modifier.size(48.dp), padding = PaddingValues(0.dp)) {
                Icon(R.drawable.ic_line_arrow_left, 24.dp, inkText, Modifier.mirrorInRtl())
            }
            BasicText(
                stringResource(R.string.auth_email_title), Modifier.weight(1f),
                style = nunito(24f, 700, inkText, letterSpacing = (-0.06).sp).copy(textAlign = TextAlign.Center),
            )
            Spacer(Modifier.width(48.dp))
        }
        Spacer(Modifier.height(16.dp))
        ModeToggle(isSignUp) { isSignUp = it }
        Spacer(Modifier.height(32.dp))
        AuthField(
            R.drawable.ic_item_envelope_simple, stringResource(R.string.auth_email), address, { address = it }, emailError,
            keyboard = KeyboardOptions(keyboardType = KeyboardType.Email, imeAction = ImeAction.Next, autoCorrectEnabled = false),
            actions = KeyboardActions(onNext = { passwordFocus.requestFocus() }),
        )
        Spacer(Modifier.height(16.dp))
        AuthField(
            R.drawable.ic_item_lock_locked, stringResource(R.string.auth_password), password, { password = it }, passwordError,
            secure = true,
            modifier = Modifier.focusRequester(passwordFocus),
            keyboard = KeyboardOptions(keyboardType = KeyboardType.Password, imeAction = ImeAction.Done),
            actions = KeyboardActions(onDone = { submit() }),
        )
        Spacer(Modifier.height(32.dp))
        PrimaryButton(::submit, Modifier.fillMaxWidth().height(buttonHeight), padding = PaddingValues(horizontal = 12.dp)) {
            if (loading) CircularProgressIndicator(Modifier.size(24.dp), color = Palette.charcoal50, strokeWidth = 2.5.dp)
            else BasicText(stringResource(if (isSignUp) R.string.auth_create_account else R.string.action_sign_in), style = nunito(16f, 700, Palette.charcoal50))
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
            Icon(icon, 24.dp, inkCoral)
            Spacer(Modifier.width(8.dp))
            Box(Modifier.weight(1f)) {
                if (value.isEmpty()) BasicText(hint, style = nunito(16f, 500, inkMuted))
                BasicTextField(
                    value, onChange, modifier.fillMaxWidth(),
                    singleLine = true,
                    textStyle = nunito(16f, 500, inkText),
                    cursorBrush = SolidColor(inkText),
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
            ModeLabel(stringResource(R.string.action_sign_in), !isSignUp, Modifier.weight(1f)) { onChange(false) }
            Spacer(Modifier.width(gap))
            ModeLabel(stringResource(R.string.auth_create_account), isSignUp, Modifier.weight(1f)) { onChange(true) }
        }
    }
}

@Composable
private fun ModeLabel(text: String, active: Boolean, modifier: Modifier, onTap: () -> Unit) {
    Box(modifier.fillMaxHeight().tap(onTap = onTap), contentAlignment = Alignment.Center) {
        BasicText(text, style = nunito(16f, 700, if (active) Palette.charcoal50 else inkToggle, height = 24f / 16f), maxLines = 1)
    }
}
