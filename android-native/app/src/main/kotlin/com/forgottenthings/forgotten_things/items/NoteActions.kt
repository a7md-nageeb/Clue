// The note operations behind the menus, swipes and the note screen, as in
// AppModel.swift.
package com.forgottenthings.forgotten_things.items

import com.forgottenthings.forgotten_things.R
import androidx.compose.ui.unit.dp
import com.forgottenthings.clue.core.IconColor
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.util.Log
import android.view.View
import androidx.compose.runtime.Stable
import com.forgottenthings.clue.core.Item
import com.forgottenthings.clue.core.ItemSyncStatus
import com.forgottenthings.forgotten_things.ClueApp
import com.forgottenthings.forgotten_things.Route
import com.forgottenthings.forgotten_things.ui.ClueUi
import com.forgottenthings.forgotten_things.ui.Haptics
import com.forgottenthings.forgotten_things.ui.Sounds
import com.forgottenthings.forgotten_things.ui.SheetRequest
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch
import kotlin.time.Duration

private const val TAG = "Clue"
private const val UNDO_MS = 4000L

@Stable
class NoteActions(val app: ClueApp, val ui: ClueUi, private val context: Context, private val view: View) {
    private val toasts get() = ui.toasts
    private val userId get() = app.userId.value

    /** Runs a local write on the app scope, so leaving the screen never cancels it. */
    private fun write(failure: String, block: suspend () -> Unit, done: () -> Unit = {}) {
        app.scope.launch {
            try {
                block()
                if (userId != null) app.engine.scheduleSync()
                done()
            } catch (error: CancellationException) {
                throw error
            } catch (error: Exception) {
                Log.e(TAG, failure, error)
                toasts.show(failure, isSuccess = false)
            }
        }
    }

    /** Leaves the note's own screen, if it is the one showing. */
    private fun leave(item: Item) {
        if ((ui.navigator.current as? Route.Note)?.id == item.id) ui.navigator.pop()
    }

    private fun s(id: Int) = context.getString(id)

    fun copy(text: String, message: String? = null) {
        context.getSystemService(ClipboardManager::class.java).setPrimaryClip(ClipData.newPlainText("Clue", text))
        Haptics.copy(view)
        Sounds.play(Sounds.Effect.Copy)
        toasts.show(message ?: s(R.string.toast_copied_to_clipboard))
    }

    /**
     * The note screen's auto-save: inserts the note the first time ([isNew]),
     * then changes only its title, text and icon, so a pin or color picked
     * meanwhile is kept. The upload waits [upload] after the last save.
     * Returns false if it couldn't save on this device.
     */
    suspend fun autosave(note: Item, isNew: Boolean, upload: Duration): Boolean = try {
        val uid = userId
        if (isNew) {
            app.store.save(note.copy(userId = uid, syncStatus = if (uid == null) ItemSyncStatus.Synced else ItemSyncStatus.PendingInsert))
        } else {
            app.store.edit(note.id, uid) { it.copy(title = note.title, content = note.content, icon = note.icon) }
        }
        if (uid != null) app.engine.scheduleSync(upload)
        true
    } catch (error: CancellationException) {
        throw error
    } catch (error: Exception) {
        Log.e(TAG, "autosave", error)
        false
    }

    /** Removes a note the note screen made this visit whose text was then cleared. */
    suspend fun discardNewNote(note: Item) {
        try {
            if (note.userId == null) app.store.deleteGuestItem(note.id) else app.store.softDelete(note.id)
            if (userId != null) app.engine.scheduleSync()
        } catch (error: CancellationException) {
            throw error
        } catch (error: Exception) {
            Log.e(TAG, "discard new note", error)
        }
    }

    fun showSaveFailure() = toasts.show(s(R.string.error_save_note), isSuccess = false)

    fun setPinned(item: Item, pinned: Boolean) =
        write(s(R.string.error_save_pin), {
            app.store.edit(item.id, userId) { it.copy(isPinned = pinned) }
        }) { toasts.show(s(if (pinned) R.string.toast_pinned else R.string.toast_unpinned)) }

    /** Recolors a note's icon straight from the long-press menu. */
    fun setIconColor(item: Item, color: IconColor, failed: () -> Unit = {}) {
        if (item.color == color) return
        app.scope.launch {
            try {
                app.store.setIconColor(item.id, userId, color)
                if (userId != null) app.engine.scheduleSync()
            } catch (error: CancellationException) {
                throw error
            } catch (error: Exception) {
                Log.e(TAG, "icon color", error)
                failed()
                toasts.show(s(R.string.error_save_color), isSuccess = false)
            }
        }
    }

    fun toggleArchived(item: Item) {
        val archive = item.archivedAt == null
        val failure = if (archive) s(R.string.error_archive_note)
        else s(R.string.error_unarchive_note)
        write(failure, { app.store.setArchived(item.id, userId, archive) }) {
            leave(item)
            Haptics.success(view)
            toasts.show(s(if (archive) R.string.toast_archived else R.string.toast_unarchived), actionLabel = s(R.string.action_undo), durationMs = UNDO_MS) {
                write(failure, { app.store.setArchived(item.id, userId, !archive) })
            }
        }
    }

    /** Asks first, then deletes with an Undo. */
    fun confirmDelete(item: Item) {
        ui.showSheet(SheetRequest(scrim = DeleteSheetScrim) { dismiss ->
            DeleteSheet(item, onCancel = dismiss, onDelete = { dismiss(); delete(item) })
        })
    }

    private fun delete(item: Item) {
        val failure = s(R.string.error_delete_note)
        write(failure, {
            if (item.userId == null) app.store.deleteGuestItem(item.id) else app.store.softDelete(item.id)
        }) {
            leave(item)
            Haptics.warning(view)
            Sounds.play(Sounds.Effect.Delete)
            toasts.show(s(R.string.toast_item_deleted), actionLabel = s(R.string.action_undo), durationMs = UNDO_MS) {
                write(failure, {
                    // A guest note is gone from the database, so put the original back.
                    if (item.userId == null) app.store.save(item) else app.store.restoreDeleted(item, userId)
                })
            }
        }
    }

    fun share(item: Item) {
        val text = listOf(item.title.trim(), item.content.trim()).filter { it.isNotEmpty() }.joinToString("\n\n")
        if (text.isEmpty()) {
            toasts.show(s(R.string.toast_nothing_to_share), isSuccess = false)
            return
        }
        val send = Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, text)
        context.startActivity(Intent.createChooser(send, null))
    }

    /** `onColorChanged` lets the note screen follow a color picked in the menu. */
    fun showMenu(
        item: Item,
        placement: MenuPlacement,
        onColorChanged: (IconColor) -> Unit = {},
        focus: androidx.compose.ui.geometry.Rect? = null,
        focusRadius: androidx.compose.ui.unit.Dp = 16.dp,
        onClosed: () -> Unit = {},
    ) =
        ui.showMenu(com.forgottenthings.forgotten_things.ui.MenuRequest(onClosed, focus, focusRadius) { dismiss ->
            MoreMenu(item, placement, dismiss, this, onColorChanged)
        })

    /** A long press on a card: the medium haptic, then the menu just under the card. */
    fun longPressMenu(item: Item, x: Float, y: Float, card: androidx.compose.ui.geometry.Rect? = null) {
        Haptics.menuOpen(view)
        showMenu(item, MenuPlacement.At(x, y, card), focus = card)
    }
}
