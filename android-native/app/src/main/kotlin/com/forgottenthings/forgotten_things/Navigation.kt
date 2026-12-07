package com.forgottenthings.forgotten_things

import androidx.compose.runtime.Stable
import androidx.compose.runtime.mutableStateListOf

/** The screens, in the order the Flutter app pushes them. */
sealed interface Route {
    data object Home : Route
    data object Archive : Route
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

/** A plain back stack, like Flutter's Navigator. */
@Stable
class Navigator {
    val stack = mutableStateListOf<Route>(Route.Home)
    val current: Route get() = stack.last()
    val canPop: Boolean get() = stack.size > 1
    /** Whether the last change went back, so the page slides out instead of in. */
    var wentBack = false
        private set

    fun push(route: Route) { wentBack = false; stack.add(route) }
    fun pop() { if (canPop) { wentBack = true; stack.removeAt(stack.lastIndex) } }
    fun popToHome() { while (canPop) pop() }
}
