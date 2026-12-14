package com.forgottenthings.forgotten_things

import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.unit.IntOffset
import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.animation.slideOutHorizontally
import androidx.compose.animation.slideInHorizontally
import com.forgottenthings.clue.core.IconColor
import com.forgottenthings.forgotten_things.ui.LocalRootHaze
import androidx.compose.runtime.CompositionLocalProvider
import android.graphics.Color as AndroidColor
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import androidx.compose.runtime.MutableState
import androidx.compose.runtime.mutableStateOf
import com.forgottenthings.forgotten_things.ui.Haptics
import androidx.fragment.app.FragmentActivity
import androidx.activity.SystemBarStyle
import androidx.activity.compose.BackHandler
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.EnterTransition
import androidx.compose.animation.ExitTransition
import com.forgottenthings.forgotten_things.ui.expandFromOrigin
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.scaleIn
import androidx.compose.animation.scaleOut
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.background
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.dp
import com.forgottenthings.clue.core.Item
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalView
import com.forgottenthings.forgotten_things.auth.AuthScreen
import com.forgottenthings.forgotten_things.home.HomeActions
import com.forgottenthings.forgotten_things.settings.BackupScreen
import com.forgottenthings.forgotten_things.settings.SettingsScreen
import com.forgottenthings.forgotten_things.items.ArchiveScreen
import com.forgottenthings.forgotten_things.items.NoteActions
import com.forgottenthings.forgotten_things.items.NoteRoute
import com.forgottenthings.forgotten_things.items.NoteScreen
import com.forgottenthings.forgotten_things.ui.ClueUi
import com.forgottenthings.forgotten_things.ui.MenuHost
import com.forgottenthings.forgotten_things.ui.SheetHost
import com.forgottenthings.forgotten_things.home.HomeScreen
import com.forgottenthings.forgotten_things.ui.Clue
import com.forgottenthings.forgotten_things.ui.ClueTheme
import com.forgottenthings.forgotten_things.ui.Icon
import com.forgottenthings.forgotten_things.ui.Palette
import com.forgottenthings.forgotten_things.ui.SecondaryButton
import com.forgottenthings.forgotten_things.ui.ToastCenter
import com.forgottenthings.forgotten_things.ui.ToastHost
import com.forgottenthings.forgotten_things.ui.nunito
import dev.chrisbanes.haze.hazeSource
import dev.chrisbanes.haze.rememberHazeState
import kotlinx.coroutines.launch

class MainActivity : FragmentActivity() {
    private val app get() = application as ClueApp
    /** A note to open from a share or a `forgotten-things://create` link. */
    private val incoming = mutableStateOf<Route?>(null)

    override fun attachBaseContext(newBase: android.content.Context) {
        super.attachBaseContext(com.forgottenthings.forgotten_things.ui.AppLocale.wrap(newBase))
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        com.forgottenthings.forgotten_things.ui.AppLanguage.isArabic =
            resources.configuration.locales[0].language == "ar"
        // The launch theme paints the window ocean for the system splash;
        // back to the plain theme so the ocean doesn't show behind screens.
        setTheme(android.R.style.Theme_Material_Light_NoActionBar)
        super.onCreate(savedInstanceState)
        val coldLaunch = savedInstanceState == null
        if (coldLaunch) incoming.value = routeFor(intent)
        if (coldLaunch) SplashState.lifted = false
        enableEdgeToEdge()
        setContent {
            val mode by app.settings.themeMode.collectAsState()
            val dark = when (mode) { 1 -> false; 2 -> true; else -> isSystemInDarkTheme() }
            val signedIn by app.userId.collectAsState()
            val guest by app.settings.guestMode.collectAsState()
            // The ocean sign-in screen and splash take light status bar icons.
            val lightIcons = dark || (signedIn == null && !guest)
            LaunchedEffect(lightIcons) {
                val bars = if (lightIcons) SystemBarStyle.dark(AndroidColor.TRANSPARENT)
                else SystemBarStyle.light(AndroidColor.TRANSPARENT, AndroidColor.TRANSPARENT)
                enableEdgeToEdge(statusBarStyle = bars, navigationBarStyle = bars)
            }
            ClueTheme(dark) {
                // Long presses use the Developer Tools time (MenuMotion.longPress).
                val system = androidx.compose.ui.platform.LocalViewConfiguration.current
                val touch = androidx.compose.runtime.remember(system) { com.forgottenthings.forgotten_things.ui.ClueViewConfiguration(system) }
                androidx.compose.runtime.CompositionLocalProvider(androidx.compose.ui.platform.LocalViewConfiguration provides touch) {
                    // Settles from 103% as the splash lifts, so it feels like moving
                    // into the app. Larger, not smaller, so the screen edges never
                    // show through. Read in the layer block: only the layer redraws.
                    androidx.compose.foundation.layout.Box(
                        androidx.compose.ui.Modifier.graphicsLayer {
                            val s = 1f + 0.03f * (1f - SplashState.exit)
                            scaleX = s
                            scaleY = s
                        },
                    ) {
                        AppLockGate(app) { ClueRoot(app, incoming) }
                    }
                }
                if (coldLaunch) BrandSplash()
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        routeFor(intent)?.let { incoming.value = it }
    }

    /** Shared text opens a new note titled with the link's host. */
    private fun routeFor(intent: Intent?): Route? = when {
        intent == null -> null
        intent.action == Intent.ACTION_SEND && intent.type?.startsWith("text/") == true -> {
            val text = intent.getStringExtra(Intent.EXTRA_TEXT).orEmpty()
            if (text.isEmpty()) null else {
                val host = runCatching { Uri.parse(text.trim()) }.getOrNull()
                    ?.takeIf { it.scheme != null && !it.host.isNullOrEmpty() }?.host
                Route.Create(content = text, title = host ?: getString(R.string.shared_link_title), icon = "note")
            }
        }
        intent.data?.scheme == "forgotten-things" && intent.data?.host == "create" -> Route.Create()
        else -> null
    }

    override fun onStart() {
        super.onStart()
        if (app.ready.value) app.scope.launch { app.engine.sync() }
    }
}

@Composable
private fun ClueRoot(app: ClueApp, incoming: MutableState<Route?>) {
    val navigator = remember { Navigator() }
    val toasts = remember { ToastCenter() }
    val ui = remember { ClueUi(navigator, toasts) }
    val context = LocalContext.current
    val view = LocalView.current
    val notes = remember { NoteActions(app, ui, context, view) }
    val haze = rememberHazeState()
    val fromBottom by app.settings.toastFromBottom.collectAsState()
    val dark = Clue.dark

    val ready by app.ready.collectAsState()
    val userId by app.userId.collectAsState()
    val guest by app.settings.guestMode.collectAsState()
    // Signing out returns to the root.
    LaunchedEffect(userId, guest) { if (userId == null && !guest) navigator.popToHome() }

    BackHandler(ui.hasOverlay || navigator.canPop) { ui.back() }

    // Shares and create links wait for sign-in (or guest) before opening.
    val pending = incoming.value
    LaunchedEffect(pending, ready, userId, guest) {
        if (pending == null || !ready || (userId == null && !guest)) return@LaunchedEffect
        incoming.value = null
        ui.sheet = null
        ui.closeMenu()
        navigator.popToHome()
        navigator.push(pending)
        if ((pending as? Route.Create)?.content?.isNotEmpty() == true) Haptics.confirm(view)
    }

    if (!ready) {
        Box(Modifier.fillMaxSize().background(Palette.primaryOcean))
        return
    }
    if (userId == null && !guest) {
        Box(Modifier.fillMaxSize()) {
            ClueTheme(false) { AuthScreen(app, toasts) }
            ToastHost(toasts, fromBottom, haze)
        }
        return
    }

    Box(Modifier.fillMaxSize().background(Palette.background(dark))) {
        Box(Modifier.fillMaxSize().hazeSource(haze)) {
            AnimatedContent(
                targetState = navigator.current,
                transitionSpec = {
                    // Pages move in from the right and back out to it, like iOS:
                    // the page underneath shifts a third of the way and back.
                    val spec = tween<IntOffset>(350, easing = CubicBezierEasing(0.2f, 0.9f, 0.3f, 1f))
                    if (navigator.origins[if (navigator.wentBack) initialState else targetState] != null) {
                        // A new note grows out of the + button (expandFromOrigin);
                        // the page underneath stays put. Back slides it out as usual.
                        (EnterTransition.None togetherWith ExitTransition.KeepUntilTransitionsFinished)
                            .apply { targetContentZIndex = if (navigator.wentBack) -1f else 1f }
                    } else if (navigator.wentBack) {
                        (slideInHorizontally(spec) { -it / 3 } togetherWith slideOutHorizontally(spec) { it })
                            .apply { targetContentZIndex = -1f }
                    } else {
                        slideInHorizontally(spec) { it } togetherWith slideOutHorizontally(spec) { -it / 3 }
                    }
                },
                label = "route",
            ) { route ->
                val origin = navigator.origins[route]
                Box(if (origin != null) Modifier.expandFromOrigin(origin, transition) else Modifier) {
                when (route) {
                    Route.Home -> HomeScreen(app, toasts, object : HomeActions {
                        override val ui = ui
                        override fun openNote(item: Item) = navigator.push(Route.Note(item.id))
                        override fun createNote(icon: String?, color: IconColor, from: androidx.compose.ui.geometry.Rect?) =
                            navigator.push(Route.Create(icon = icon, color = color), from)
                        override fun openArchive() = navigator.push(Route.Archive)
                        override fun openSettings() = navigator.push(Route.Settings)
                        override fun openMenu() = navigator.push(Route.Menu)
                        override fun noteMenu(item: Item, x: Float, y: Float, card: androidx.compose.ui.geometry.Rect) = notes.longPressMenu(item, x, y, card)
                        override fun archive(item: Item) = notes.toggleArchived(item)
                        override fun delete(item: Item) = notes.confirmDelete(item)
                    })
                    Route.Archive -> ArchiveScreen(notes) { navigator.push(Route.Note(it.id)) }
                    is Route.Note -> NoteRoute(notes, route.id)
                    is Route.Create -> NoteScreen(notes, null, route.title, route.content, route.icon, route.color)
                    Route.Menu -> com.forgottenthings.forgotten_things.settings.MenuScreen(app, ui)
                    Route.Settings -> SettingsScreen(app, ui)
                    Route.Backup -> BackupScreen(app, ui)
                    Route.DeveloperTools -> com.forgottenthings.forgotten_things.settings.DeveloperToolsScreen(app, ui)
                }
                }
            }
        }
        CompositionLocalProvider(LocalRootHaze provides haze) {
            MenuHost(ui)
            SheetHost(ui)
        }
        ToastHost(toasts, fromBottom, haze)
    }
}
