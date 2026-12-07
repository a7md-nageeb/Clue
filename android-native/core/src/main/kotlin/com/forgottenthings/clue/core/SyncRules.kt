package com.forgottenthings.clue.core

/** One pulled row and its position in the account's change feed. */
data class ItemChange(
    val cursor: Long,
    val item: Item,
    /** The row had no `icon_color` (a server without colors): keep the local color. */
    val keepsLocalColor: Boolean = false,
)

/** The local version of a note that lost a conflict, saved as a new note so no text is lost. */
fun makeConflictCopy(of: Item, now: Long = System.currentTimeMillis(), id: String = Item.newId()): Item {
    val label = if (of.deletedAt == null) "Conflict copy" else "Delete conflict"
    val title = of.title.trim()
    return of.copy(
        id = id,
        title = if (title.isEmpty()) label else "$label — $title",
        createdAt = now,
        showInMenuBar = false,
        showArchivedInMenuBar = false,
        deletedAt = null,
        archivedAt = null,
        serverRevision = null,
        syncStatus = ItemSyncStatus.PendingInsert,
    )
}

/**
 * Pulls every change after the stored checkpoint, a page at a time, until a page comes back empty or the account changes.
 * Returns true when colored notes were queued to upload again (see [ItemStore.requeueColorsOnce]).
 */
suspend fun downloadItemChanges(
    store: ItemStore,
    userId: String,
    fetchPage: suspend (after: Long) -> List<ItemChange>,
    isCurrentAccount: suspend () -> Boolean,
): Boolean {
    var cursor = store.syncCursor(userId)
    var requeued = false
    while (isCurrentAccount()) {
        val page = fetchPage(cursor)
        if (page.isEmpty() || !isCurrentAccount()) return requeued

        var next = cursor
        for (change in page) {
            if (change.cursor <= next || change.item.userId != userId || change.item.serverRevision == null) {
                throw SyncFormatException("Unexpected sync page")
            }
            next = change.cursor
        }
        store.applySyncPage(userId, next, page.map(ItemChange::item), page.filter { it.keepsLocalColor }.map { it.item.id }.toSet())
        cursor = next
        if (page.any { !it.keepsLocalColor } && store.requeueColorsOnce(userId)) requeued = true
    }
    return requeued
}

/** Applies the `sync_item` response for one uploaded note. Returns true when a conflict copy was saved and another sync pass should upload it. */
suspend fun applyUploadResponse(
    store: ItemStore,
    userId: String,
    sent: Item,
    response: UploadResponse,
    now: Long = System.currentTimeMillis(),
): Boolean {
    val remote = response.item?.item(keepingColorOf = sent)
    if (remote != null && (remote.id != sent.id || remote.userId != userId)) {
        throw SyncFormatException("Sync returned an unexpected note")
    }
    return when {
        response.outcome == "saved" && remote != null -> {
            store.acknowledgeUpload(sent, remote)
            // The first save the server answers with a color: upload the rest.
            response.item?.hasIconColor == true && store.requeueColorsOnce(userId)
        }
        (response.outcome == "conflict" && remote != null) || response.outcome == "missing" -> {
            val needsCopy = !(sent.isDeletion && (remote == null || remote.deletedAt != null))
            val applied = store.applySyncResult(
                id = sent.id,
                expected = sent,
                replacement = remote,
                conflictCopy = if (needsCopy) makeConflictCopy(sent, now) else null,
            )
            needsCopy && applied
        }
        else -> throw SyncFormatException("Unexpected item sync response")
    }
}
