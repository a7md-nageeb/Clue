// Auto-save for the note screen, like NoteDraft.swift: what's typed is
// written to the device a moment after typing stops, and at once on leaving,
// going to the background or opening the more menu. Uploads wait for a pause too.
package com.forgottenthings.forgotten_things.items

import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.forgottenthings.clue.core.IconColor
import com.forgottenthings.clue.core.Item
import com.forgottenthings.clue.core.ItemSyncStatus
import com.forgottenthings.clue.core.SyncEngine
import kotlinx.coroutines.Job
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlin.time.Duration

@Stable
class NoteDraft(private val notes: NoteActions, item: Item?, private val id: String, createdHere: Boolean) {
    /** What the screen would save: the title as shown (empty when hidden), trimmed, the text trimmed, and the icon. */
    data class Values(val title: String, val content: String, val icon: String?, val color: IconColor)

    /** The note as last written to the device; null until a new note has text. */
    var saved by mutableStateOf(item)
        private set
    /** The note was made during this visit, so clearing its text removes it. */
    var createdHere by mutableStateOf(createdHere)
        private set
    private val lock = Mutex()
    private var reportedFailure = false

    /** After the screen comes back from being recreated: picks up a new note it already saved. */
    suspend fun restore() {
        if (saved == null) saved = notes.app.store.item(id)?.takeIf { it.deletedAt == null }
    }

    /** Saves now, on the app's scope so leaving the screen never cancels it. Writes run one after another. */
    fun flush(values: Values, upload: Duration = SyncEngine.EDIT_DELAY): Job =
        notes.app.scope.launch { lock.withLock { write(values, upload) } }

    /** Leaving the screen: saves, and removes a note made this visit whose text was cleared. An older note keeps its last text. */
    fun leave(values: Values) {
        notes.app.scope.launch {
            lock.withLock {
                write(values, SyncEngine.EDIT_DELAY)
                val note = saved
                if (values.content.isEmpty() && createdHere && note != null) {
                    createdHere = false
                    saved = null
                    notes.discardNewNote(note)
                }
            }
        }
    }

    /** Keeps the saved copy in step with a color or pin saved elsewhere. */
    fun noteSaved(color: IconColor? = null, pinned: Boolean? = null) {
        val note = saved ?: return
        saved = note.let { if (color != null) it.withColor(color) else it }
            .let { if (pinned != null) it.copy(isPinned = pinned) else it }
    }

    /** The note as stored now, for the more menu. */
    suspend fun current(): Item? = saved?.let { notes.app.store.item(it.id) ?: it }

    private suspend fun write(values: Values, upload: Duration) {
        // Empty text is never saved.
        if (values.content.isEmpty()) return
        val before = saved
        if (before != null && before.title == values.title && before.content == values.content && before.icon == values.icon) return
        val now = System.currentTimeMillis()
        val note = (before ?: Item(
            id = id, userId = notes.app.userId.value, title = "", content = "", createdAt = now, updatedAt = now,
            syncStatus = ItemSyncStatus.Synced,
        ).withColor(values.color)).copy(title = values.title, content = values.content, icon = values.icon)
        if (notes.autosave(note, isNew = before == null, upload = upload)) {
            // A color or pin picked while this was saving is kept.
            val latest = saved
            saved = if (latest != null) note.copy(iconColor = latest.iconColor, isPinned = latest.isPinned) else note
            if (before == null) createdHere = true
        } else if (!reportedFailure) {
            reportedFailure = true
            notes.app.scope.launch(kotlinx.coroutines.Dispatchers.Main) { notes.showSaveFailure() }
        }
    }
}
