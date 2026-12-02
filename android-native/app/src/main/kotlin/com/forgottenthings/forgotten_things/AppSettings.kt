package com.forgottenthings.forgotten_things

import android.content.Context
import android.content.SharedPreferences
import androidx.core.content.edit
import com.forgottenthings.clue.core.LegacyPreferences

/** The app's own settings, with the same meanings as the Flutter keys. */
class AppSettings(context: Context) {
    private val prefs: SharedPreferences = context.getSharedPreferences("clue", Context.MODE_PRIVATE)

    /** 0 system, 1 light, 2 dark, as the Flutter app stores it. */
    var themeMode: Int
        get() = prefs.getInt("theme_mode", 0)
        set(value) = prefs.edit { putInt("theme_mode", value) }
    var biometricsEnabled: Boolean
        get() = prefs.getBoolean("biometrics_enabled", false)
        set(value) = prefs.edit { putBoolean("biometrics_enabled", value) }
    var noteTextSizeIndex: Int
        get() = prefs.getInt("note_text_size_index", DEFAULT_TEXT_SIZE)
        set(value) = prefs.edit { putInt("note_text_size_index", value) }
    var toastFromBottom: Boolean
        get() = prefs.getBoolean("toast_from_bottom", true)
        set(value) = prefs.edit { putBoolean("toast_from_bottom", value) }
    var guestMode: Boolean
        get() = prefs.getBoolean("guest_mode_enabled", false)
        set(value) = prefs.edit { putBoolean("guest_mode_enabled", value) }

    fun lastSyncedAt(userId: String): Long? =
        prefs.getLong("last_synced_at.$userId", 0).takeIf { it > 0 }
    fun setLastSyncedAt(userId: String, at: Long) = prefs.edit { putLong("last_synced_at.$userId", at) }

    /** Takes over whatever the Flutter app had saved. */
    fun adopt(legacy: LegacyPreferences) {
        legacy.themeMode?.let { themeMode = it }
        legacy.biometricsEnabled?.let { biometricsEnabled = it }
        legacy.noteTextSizeIndex?.let { noteTextSizeIndex = it }
        legacy.toastFromBottom?.let { toastFromBottom = it }
        legacy.guestMode?.let { guestMode = it }
        legacy.lastSyncedAt.forEach { (user, at) -> setLastSyncedAt(user, at) }
    }

    companion object {
        const val DEFAULT_TEXT_SIZE = 2
    }
}
