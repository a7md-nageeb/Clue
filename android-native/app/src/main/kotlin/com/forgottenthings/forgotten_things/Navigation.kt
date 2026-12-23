package com.forgottenthings.forgotten_things

import androidx.compose.runtime.Stable
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.ui.geometry.Rect

/** The screens, in the order the app pushes them. */
sealed interface Route {
    data object Home : Route
    data object Archive : Route
    data object Menu : Route
    data object Settings : Route
    data object Backup : Route
    data object DeveloperTools : Route
    data class Note(val id: String) : Route
    data class Create(
        val content: String = "",
        val title: String = "",
        val icon: String? = null,
        val color: com.forgottenthings.clue.core.IconColor = com.forgottenthings.clue.core.IconColor.Grey,
    ) : Route
}

/** A plain back stack. */
@Stable
class Navigator {
    val stack = mutableStateListOf<Route>(Route.Home)
    val current: Route get() = stack.last()
    val canPop: Boolean get() = stack.size > 1
    /** Whether the last change went back, so the page slides out instead of in. */
    var wentBack = false
        private set

    /**
     * Where a page opened with [push]'s `from` grows out of. Going back
     * forgets it, so the page slides out like any other instead of
     * shrinking back into the button.
     */
    val origins = mutableStateMapOf<Route, Rect>()

    fun push(route: Route, from: Rect? = null) {
        wentBack = false
        if (from != null) origins[route] = from else origins.remove(route)
        stack.add(route)
    }
    fun pop() {
        if (!canPop) return
        wentBack = true
        origins.remove(stack.removeAt(stack.lastIndex))
    }
    fun popToHome() { while (canPop) pop() }
}
