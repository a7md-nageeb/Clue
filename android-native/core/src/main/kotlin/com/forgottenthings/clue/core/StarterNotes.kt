package com.forgottenthings.clue.core

/**
 * Three empty example notes that earlier versions gave every new user. No
 * longer added; kept so untouched ones are still recognised. Same as StarterNotes.swift.
 */
object StarterNotes {
    data class Note(val title: String, val content: String, val icon: String, val color: IconColor)

    /** In the order they show at the top of the list, newest first. */
    val notes = listOf(
        Note("WiFi Password", "", "wifi", IconColor.Blue),
        Note("Membership Number", "", "wallet", IconColor.Green),
        Note("Parking Spot", "", "car", IconColor.Yellow),
    )

    /** Still exactly as it was added. Untouched examples aren't offered when guest notes move into an account. */
    fun isUntouched(item: Item): Boolean =
        notes.any { it.title == item.title && it.content == item.content && it.icon == item.icon }
}
