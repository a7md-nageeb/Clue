package com.forgottenthings.forgotten_things.autofill

import com.forgottenthings.forgotten_things.R
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Intent
import android.os.Bundle
import android.widget.Toast
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.fragment.app.FragmentActivity
import androidx.lifecycle.lifecycleScope
import com.forgottenthings.clue.core.FuzzySearch
import com.forgottenthings.clue.core.Item
import com.forgottenthings.clue.core.notePage
import com.forgottenthings.forgotten_things.Biometrics
import com.forgottenthings.forgotten_things.ClueApp
import com.forgottenthings.forgotten_things.ui.ClueTheme
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch

/**
 * "Clue" in the text-selection menu of any app (ACTION_PROCESS_TEXT): pick a
 * clue and it replaces the selected text. In read-only text the clue is
 * copied instead. Android's stand-in for iOS AutoFill text insertion.
 */
class ProcessTextActivity : FragmentActivity() {
    private val app get() = application as ClueApp
    private val state = mutableStateOf<PickerState>(PickerState.Loading)

    /** False when the app that sent the text can't take a replacement. */
    private val canReplace get() =
        !intent.getBooleanExtra(Intent.EXTRA_PROCESS_TEXT_READONLY, false)

    override fun onCreate(savedInstanceState: Bundle?) {
        enableEdgeToEdge()
        super.onCreate(savedInstanceState)
        setContent {
            val mode by app.settings.themeMode.collectAsState()
            val dark = when (mode) { 1 -> false; 2 -> true; else -> isSystemInDarkTheme() }
            ClueTheme(dark) {
                CluePickerSheet(
                    state = state.value,
                    replaces = canReplace,
                    onPick = ::pick,
                    onDismiss = ::cancel,
                    onUnlock = ::load,
                )
            }
        }
        load()
    }

    private fun load() {
        state.value = PickerState.Loading
        lifecycleScope.launch {
            // A cold start restores the account first.
            app.ready.first { it }
            val owner = app.userId.value
            if (owner == null && !app.settings.guestMode.value) {
                state.value = PickerState.SignedOut
                return@launch
            }
            if (app.settings.biometricsEnabled.value && !unlock()) {
                state.value = PickerState.Locked
                return@launch
            }
            val items = app.store.database.read { it.notePage(owner, limit = 500) }
            state.value = PickerState.Ready(items.filter { textFor(it).isNotEmpty() })
        }
    }

    private suspend fun unlock(): Boolean {
        // No screen lock set up: nothing to check against, like the app.
        if (!Biometrics.available(this)) return true
        return kotlinx.coroutines.suspendCancellableCoroutine { continuation ->
            Biometrics.authenticate(this, getString(R.string.biometric_unlock_clues)) { ok -> continuation.resume(ok) { } }
        }
    }

    private fun pick(item: Item) {
        val text = textFor(item)
        if (canReplace) {
            setResult(RESULT_OK, Intent().putExtra(Intent.EXTRA_PROCESS_TEXT, text))
        } else {
            val clipboard = getSystemService(CLIPBOARD_SERVICE) as ClipboardManager
            clipboard.setPrimaryClip(ClipData.newPlainText("Clue", text))
            Toast.makeText(applicationContext, getString(R.string.toast_copied), Toast.LENGTH_SHORT).show()
        }
        finish()
    }

    private fun cancel() {
        setResult(RESULT_CANCELED)
        finish()
    }

    companion object {
        /** What gets typed: the note's text, or its title when it has no text. Same as the widget's copy. */
        fun textFor(item: Item): String = item.content.ifEmpty { item.title.trim() }

        fun search(items: List<Item>, query: String): List<Item> = FuzzySearch.filter(items, query)
    }
}

sealed interface PickerState {
    data object Loading : PickerState
    data object SignedOut : PickerState
    data object Locked : PickerState
    data class Ready(val items: List<Item>) : PickerState
}
