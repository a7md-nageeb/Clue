package com.forgottenthings.forgotten_things

import android.graphics.Color as AndroidColor
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.SystemBarStyle
import androidx.activity.compose.BackHandler
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.animation.AnimatedContent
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
import com.forgottenthings.forgotten_things.home.HomeActions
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

class MainActivity : ComponentActivity() {
    private val app get() = application as ClueApp

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        setContent {
            val mode by app.settings.themeMode.collectAsState()
            val dark = when (mode) { 1 -> false; 2 -> true; else -> isSystemInDarkTheme() }
            LaunchedEffect(dark) {
                val bars = if (dark) SystemBarStyle.dark(AndroidColor.TRANSPARENT)
                else SystemBarStyle.light(AndroidColor.TRANSPARENT, AndroidColor.TRANSPARENT)
                enableEdgeToEdge(statusBarStyle = bars, navigationBarStyle = bars)
            }
            ClueTheme(dark) { ClueRoot(app) }
        }
    }

    override fun onStart() {
        super.onStart()
        if (app.ready.value) app.scope.launch { app.engine.sync() }
    }
}

@Composable
private fun ClueRoot(app: ClueApp) {
    val navigator = remember { Navigator() }
    val toasts = remember { ToastCenter() }
    val ui = remember { ClueUi(navigator, toasts) }
    val context = LocalContext.current
    val view = LocalView.current
    val notes = remember { NoteActions(app, ui, context, view) }
    val haze = rememberHazeState()
    val fromBottom by app.settings.toastFromBottom.collectAsState()
    val dark = Clue.dark

    BackHandler(ui.hasOverlay || navigator.canPop) { ui.back() }

    Box(Modifier.fillMaxSize().background(Palette.background(dark))) {
        Box(Modifier.fillMaxSize().hazeSource(haze)) {
            AnimatedContent(
                targetState = navigator.current,
                transitionSpec = {
                    // Flutter's Android page transition: zoom and fade.
                    (fadeIn(tween(300)) + scaleIn(tween(300), initialScale = 0.92f)) togetherWith
                        (fadeOut(tween(200)) + scaleOut(tween(300), targetScale = 1.05f))
                },
                label = "route",
            ) { route ->
                when (route) {
                    Route.Home -> HomeScreen(app, toasts, object : HomeActions {
                        override val ui = ui
                        override fun openNote(item: Item) = navigator.push(Route.Note(item.id))
                        override fun createNote() = navigator.push(Route.Create())
                        override fun openArchive() = navigator.push(Route.Archive)
                        override fun openSettings() = navigator.push(Route.Settings)
                        override fun noteMenu(item: Item, x: Float, y: Float) = notes.longPressMenu(item, x, y)
                        override fun archive(item: Item) = notes.toggleArchived(item)
                        override fun delete(item: Item) = notes.confirmDelete(item)
                    })
                    Route.Archive -> ArchiveScreen(notes) { navigator.push(Route.Note(it.id)) }
                    is Route.Note -> NoteRoute(notes, route.id)
                    is Route.Create -> NoteScreen(notes, null, route.title, route.content, route.icon)
                    else -> Placeholder(route, onBack = navigator::pop)
                }
            }
        }
        MenuHost(ui)
        SheetHost(ui)
        ToastHost(toasts, fromBottom, haze)
    }
}

/** Stands in for the screens still to be ported. */
@Composable
private fun Placeholder(route: Route, onBack: () -> Unit) {
    val dark = Clue.dark
    Column(Modifier.fillMaxSize().background(Palette.background(dark)).safeDrawingPadding().padding(20.dp)) {
        SecondaryButton(onBack, Modifier.size(48.dp), padding = PaddingValues(0.dp)) {
            Icon(R.drawable.ic_line_arrow_left, 24.dp, if (dark) Color.White else Palette.charcoal900)
        }
        Spacer(Modifier.height(24.dp))
        BasicText(route.toString(), style = nunito(18f, 700, if (dark) Color.White else Palette.ocean900))
    }
}
