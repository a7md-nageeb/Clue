package com.forgottenthings.clue.core

import kotlinx.coroutines.flow.Flow

/**
 * Reads and writes notes. Each method runs in one transaction, so a check
 * and the write that depends on it can't be split by another writer.
 * Same behaviour as apple/ClueKit's ItemStore.swift.
 */
class ItemStore(val database: ClueDatabase) {
    // Local edits

    /** Inserts or fully replaces a note, nulls included. */
    suspend fun save(item: Item) = database.write { it.upsert(item) }

    suspend fun item(id: String): Item? = database.read { it.item(id) }

    /**
     * Changes one of `userId`'s notes and queues it for upload, like the
     * Flutter app's `_editItem`. Deleted notes and other accounts' notes are
     * left alone.
     */
    suspend fun edit(id: String, userId: String?, now: Long = System.currentTimeMillis(), change: (Item) -> Item) =
        database.write { db ->
            val item = db.item(id) ?: return@write
            if (item.userId != userId || item.deletedAt != null) return@write
            val changed = change(item)
            val status = when {
                userId == null -> ItemSyncStatus.Synced
                changed.syncStatus != ItemSyncStatus.PendingInsert -> ItemSyncStatus.PendingUpdate
                else -> changed.syncStatus
            }
            db.upsert(changed.copy(updatedAt = now, syncStatus = status))
        }

    /** Archives or restores a note. Archiving also takes it off the menu bar. */
    suspend fun setArchived(id: String, userId: String?, archived: Boolean, now: Long = System.currentTimeMillis()) =
        edit(id, userId, now) { item ->
            item.copy(
                archivedAt = if (archived) now else null,
                showArchivedInMenuBar = if (archived) false else item.showArchivedInMenuBar,
            )
        }

    /** Recolors a note's icon. It's an edit like any other, so it syncs. */
    suspend fun setIconColor(id: String, userId: String?, color: IconColor, now: Long = System.currentTimeMillis()) =
        edit(id, userId, now) { it.withColor(color) }

    /** Soft delete: the content stays on the device until the server acknowledges, so undo can bring it back. */
    suspend fun softDelete(id: String, now: Long = System.currentTimeMillis()) = database.write { db ->
        db.execute(
            "UPDATE items SET deleted_at = ?, updated_at = ?, sync_status = 'pending_delete' WHERE id = ?",
            now, now, id,
        )
    }

    /** Guest notes never reach the server, so they are removed outright. */
    suspend fun deleteGuestItem(id: String) = database.write { db ->
        db.execute("DELETE FROM items WHERE id = ? AND user_id IS NULL", id)
    }

    /** Undo for a delete, using the note as it was shown before deleting. */
    suspend fun restoreDeleted(original: Item, userId: String?, now: Long = System.currentTimeMillis()) =
        database.write { db ->
            if (original.userId != userId) return@write
            val current = db.item(original.id)
            if (current != null && (current.userId != userId || current.deletedAt == null)) return@write

            // An acknowledged tombstone keeps only metadata, including the
            // latest revision; the content comes from the original.
            db.upsert(
                original.copy(
                    deletedAt = null,
                    serverRevision = current?.serverRevision ?: original.serverRevision,
                    updatedAt = now,
                    syncStatus = if (userId == null) ItemSyncStatus.Synced else ItemSyncStatus.PendingUpdate,
                )
            )
        }

    /** Moves guest notes into an account. Returns how many moved. */
    suspend fun importGuestItems(ids: Set<String>, userId: String, now: Long = System.currentTimeMillis()): Int =
        database.write { db ->
            ids.sumOf { id ->
                db.execute(
                    "UPDATE items SET user_id = ?, updated_at = ?, sync_status = 'pending_insert' " +
                        "WHERE id = ? AND user_id IS NULL AND deleted_at IS NULL AND sync_status != 'pending_delete'",
                    userId, now, id,
                )
                db.changes()
            }
        }

    /** Inserts restored backup notes. Never replaces an existing note. */
    suspend fun insertBackup(notes: List<Item>) = database.write { db -> notes.forEach(db::insert) }

    /** Values that update whenever the notes change. */
    fun <T> observe(fetch: (Db) -> T): Flow<T> = database.observe(fetch)

    // Accounts

    suspend fun pendingItems(userId: String): List<Item> = database.read { it.pending(userId) }

    suspend fun pendingCount(userId: String): Int = database.read { it.pendingCount(userId) }

    /** Removes an account's notes and checkpoint on sign-out. Refuses, and returns false, if more notes are pending than the user approved. */
    suspend fun removeLocalAccountData(userId: String, approvedPending: Int): Boolean = database.write { db ->
        if (db.pendingCount(userId) > approvedPending) return@write false
        db.execute("DELETE FROM items WHERE user_id = ?", userId)
        db.execute("DELETE FROM item_sync_checkpoints WHERE user_id = ?", userId)
        true
    }

    // Sync

    suspend fun syncCursor(userId: String): Long = database.read { it.cursor(userId) }

    /**
     * Once per account, the first time the server is seen storing colors:
     * colored notes that synced while it ignored them are queued to upload
     * again, so other devices get their colors. Returns whether any were queued.
     * Same as ItemStore.swift.
     */
    suspend fun requeueColorsOnce(userId: String): Boolean = database.write { db ->
        val key = "icon_colors_uploaded.$userId"
        if (db.queryOne("SELECT value FROM app_meta WHERE key = ?", key) { it.string("value") } != null) {
            return@write false
        }
        db.execute("INSERT INTO app_meta (key, value) VALUES (?, '1')", key)
        db.execute(
            "UPDATE items SET sync_status = 'pending_update' " +
                "WHERE user_id = ? AND sync_status = 'synced' AND deleted_at IS NULL AND icon_color IS NOT NULL",
            userId,
        )
        db.changes() > 0
    }

    suspend fun setCursor(cursor: Long, userId: String) = database.write { it.setCursor(cursor, userId) }

    /** Applies one pulled page and moves the checkpoint to `cursor`. Does nothing if the checkpoint is already at or past `cursor`. */
    suspend fun applySyncPage(
        userId: String,
        cursor: Long,
        remoteItems: List<Item>,
        keepingLocalColor: Set<String> = emptySet(),
    ) = database.write { db ->
        if (cursor <= db.cursor(userId)) return@write
        for (remote in remoteItems) {
            val local = db.item(remote.id)
            if (local != null) {
                // Pending notes keep their original revision. The next upload
                // checks it against the server, deletions included.
                val isNewer = local.serverRevision?.let { (remote.serverRevision ?: 0) > it } ?: true
                if (local.userId == userId && local.syncStatus == ItemSyncStatus.Synced && isNewer) {
                    db.upsert(if (remote.id in keepingLocalColor) remote.copy(iconColor = local.iconColor) else remote)
                }
            } else if (remote.deletedAt == null) {
                db.upsert(remote)
            }
        }
        db.setCursor(cursor, userId)
    }

    /** Applies a conflict or missing response, only while the note is still exactly as it was sent. Returns whether it applied. */
    suspend fun applySyncResult(id: String, expected: Item?, replacement: Item?, conflictCopy: Item?): Boolean =
        database.write { db ->
            if (db.item(id) != expected) return@write false
            if (replacement != null) db.upsert(replacement) else db.deleteItem(id)
            if (conflictCopy != null) db.insert(conflictCopy)
            true
        }

    /** Records a saved upload. A newer local edit stays pending but moves onto the revision that was just saved. */
    suspend fun acknowledgeUpload(sent: Item, remote: Item) = database.write { db ->
        val current = db.item(sent.id) ?: return@write
        if (current.userId != sent.userId || current.serverRevision != sent.serverRevision) return@write
        if (current == sent) db.upsert(remote) else db.upsert(current.copy(serverRevision = remote.serverRevision))
    }
}
