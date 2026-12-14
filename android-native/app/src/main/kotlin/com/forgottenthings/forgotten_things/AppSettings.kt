package com.forgottenthings.forgotten_things

import android.content.Context
import android.content.SharedPreferences
import androidx.core.content.edit
import com.forgottenthings.clue.core.LegacyPreferences
import com.forgottenthings.clue.core.NoteSort
import com.forgottenthings.forgotten_things.ui.NoteTextSizes
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow

/** The app's own settings. Screens watch the flows. */
class AppSettings(context: Context) {
    private val prefs: SharedPreferences = context.getSharedPreferences("clue", Context.MODE_PRIVATE)

    private inner class IntSetting(private val key: String, default: Int) {
        val flow = MutableStateFlow(prefs.getInt(key, default))
        fun set(value: Int) { prefs.edit { putInt(key, value) }; flow.value = value }
    }
    private inner class BoolSetting(private val key: String, default: Boolean) {
        val flow = MutableStateFlow(prefs.getBoolean(key, default))
        fun set(value: Boolean) { prefs.edit { putBoolean(key, value) }; flow.value = value }
    }

    private inner class StringSetting(private val key: String, default: String) {
        val flow = MutableStateFlow(prefs.getString(key, default) ?: default)
        fun set(value: String) { prefs.edit { putString(key, value) }; flow.value = value }
    }

    private val theme = IntSetting("theme_mode", 0)
    private val biometrics = BoolSetting("biometrics_enabled", false)
    private val textSize = IntSetting("note_text_size_index", NoteTextSizes.DEFAULT_INDEX)
    private val toastBottom = BoolSetting("toast_from_bottom", true)
    private val guest = BoolSetting("guest_mode_enabled", false)
    private val sort = StringSetting("home_sort", NoteSort.Newest.key)
    private val sounds = BoolSetting("sounds_enabled", true)

    /** 0 system, 1 light, 2 dark (the stored value). */
    val themeMode: StateFlow<Int> = theme.flow
    val biometricsEnabled: StateFlow<Boolean> = biometrics.flow
    val noteTextSizeIndex: StateFlow<Int> = textSize.flow
    val toastFromBottom: StateFlow<Boolean> = toastBottom.flow
    val guestMode: StateFlow<Boolean> = guest.flow
    /** The home list's order ([NoteSort.key]). */
    val homeSort: StateFlow<String> = sort.flow
    /** The copy and delete sounds, on this device only. */
    val soundsEnabled: StateFlow<Boolean> = sounds.flow

    fun setThemeMode(value: Int) = theme.set(value)
    fun setBiometricsEnabled(value: Boolean) = biometrics.set(value)
    fun setNoteTextSizeIndex(value: Int) = textSize.set(NoteTextSizes.clamp(value))
    fun setToastFromBottom(value: Boolean) = toastBottom.set(value)
    fun setGuestMode(value: Boolean) = guest.set(value)
    fun setHomeSort(value: NoteSort) = sort.set(value.key)
    fun setSoundsEnabled(value: Boolean) = sounds.set(value)

    fun lastSyncedAt(userId: String): Long? =
        prefs.getLong("last_synced_at.$userId", 0).takeIf { it > 0 }
    fun setLastSyncedAt(userId: String, at: Long) = prefs.edit { putLong("last_synced_at.$userId", at) }

    /** Takes over whatever the Flutter app had saved. */
    fun adopt(legacy: LegacyPreferences) {
        legacy.themeMode?.let(::setThemeMode)
        legacy.biometricsEnabled?.let(::setBiometricsEnabled)
        legacy.noteTextSizeIndex?.let(::setNoteTextSizeIndex)
        legacy.toastFromBottom?.let(::setToastFromBottom)
        legacy.guestMode?.let(::setGuestMode)
        legacy.lastSyncedAt.forEach { (user, at) -> setLastSyncedAt(user, at) }
    }
}
