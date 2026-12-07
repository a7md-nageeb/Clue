// The note operations behind the menus, swipes and the note screen:
// lib/features/items/widgets/item_more_menu.dart and AppModel.swift.
package com.forgottenthings.forgotten_things.items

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
import com.forgottenthings.forgotten_things.ui.SheetRequest
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch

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

    fun copy(text: String, message: String = "Copied to clipboard!") {
        context.getSystemService(ClipboardManager::class.java).setPrimaryClip(ClipData.newPlainText("Clue", text))
        Haptics.copySuccess(view)
        toasts.show(message)
    }

    /** Saves a new note or the changes to `item`. Empty content does nothing. */
    fun save(item: Item?, title: String, content: String, icon: String?, color: IconColor = IconColor.Grey) {
        if (content.trim().isEmpty()) return
        val failure = "Couldn’t save on this device. Your draft is still here. Check available storage and try again."
        write(failure, {
            val uid = userId
            if (item == null) {
                val now = System.currentTimeMillis()
                app.store.save(
                    Item(
                        userId = uid, title = title, content = content, icon = icon, iconColor = color.stored,
                        createdAt = now, updatedAt = now,
                        syncStatus = if (uid == null) ItemSyncStatus.Synced else ItemSyncStatus.PendingInsert,
                    )
                )
            } else if (item.title != title || item.content != content || item.icon != icon || item.color != color) {
                app.store.edit(item.id, uid) { it.copy(title = title, content = content, icon = icon).withColor(color) }
            }
        }) {
            ui.navigator.pop()
            toasts.show("Saved!")
        }
    }

    fun setPinned(item: Item, pinned: Boolean) =
        write("Couldn’t save the pin on this device. Try again.", {
            app.store.edit(item.id, userId) { it.copy(isPinned = pinned) }
        }) { toasts.show(if (pinned) "Moved to top!" else "Removed from top.") }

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
                toasts.show("Couldn’t save the color on this device. Try again.", isSuccess = false)
            }
        }
    }

    fun toggleArchived(item: Item) {
        val archive = item.archivedAt == null
        val failure = if (archive) "Couldn’t archive the note on this device. Try again."
        else "Couldn’t restore the note from the archive. Try again."
        write(failure, { app.store.setArchived(item.id, userId, archive) }) {
            leave(item)
            toasts.show(if (archive) "Archived" else "Moved back to notes", actionLabel = "Undo", durationMs = UNDO_MS) {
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
        val failure = "Couldn’t delete the note on this device. Try again."
        write(failure, {
            if (item.userId == null) app.store.deleteGuestItem(item.id) else app.store.softDelete(item.id)
        }) {
            leave(item)
            toasts.show("Item deleted", actionLabel = "Undo", durationMs = UNDO_MS) {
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
            toasts.show("Nothing to share!", isSuccess = false)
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
        Haptics.longPress(view)
        showMenu(item, MenuPlacement.At(x, y, card), focus = card)
    }
}
