package com.forgottenthings.clue.core

/**
 * A note's icon color, like folder colors on the Mac. See
 * docs/native-migration/icon-colors.md. The name is stored, not the color
 * code; grey is the default and is stored as null. Same rules as
 * IconColor.swift.
 */
enum class IconColor(val raw: String) {
    Grey("grey"), Blue("blue"), Red("red"), Yellow("yellow"), Green("green"), Purple("purple");

    /** The value saved in `icon_color`: null for grey. */
    val stored: String? get() = if (this == Grey) null else raw

    /** The name shown under the color dot and read by TalkBack. */
    val label: String get() = if (this == Grey) "Default" else raw.replaceFirstChar { it.uppercase() }

    /** SQL matching notes of this color; grey includes unknown values, which read as grey. */
    internal val sqlFilter: String
        get() = if (this == Grey) "(icon_color IS NULL OR icon_color NOT IN ('blue', 'red', 'yellow', 'green', 'purple'))"
        else "icon_color = '$raw'"

    companion object {
        /**
         * The colors offered to pick. Grey (Default) isn't one: it's what a
         * note is when no color is picked, so it's never shown as a choice.
         */
        val choices: List<IconColor> = entries.filter { it != Grey }

        /** Unknown values (from a newer app version) and null read as grey. */
        fun fromStored(stored: String?): IconColor = entries.firstOrNull { it.raw == stored && it != Grey } ?: Grey
    }
}
