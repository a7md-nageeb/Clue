package com.forgottenthings.clue.core

import java.util.UUID

/** Where a local note stands with the server. */
enum class ItemSyncStatus(val raw: String) {
    Synced("synced"),
    PendingInsert("pending_insert"),
    PendingUpdate("pending_update"),
    PendingDelete("pending_delete");

    companion object {
        fun fromRaw(raw: String): ItemSyncStatus? = entries.firstOrNull { it.raw == raw }
    }
}

/**
 * One note as stored on this device. See docs/native-migration/sync-protocol.md.
 *
 * Timestamps are Unix milliseconds, the precision they are stored with, so a
 * note read back from the database equals the note that was saved. Same
 * fields as `Item` in apple/ClueKit.
 */
data class Item(
    val id: String = newId(),
    /** Null for a guest note, which never syncs. */
    val userId: String?,
    val title: String,
    val content: String,
    val icon: String? = null,
    /** The icon color's stored name; null is grey. Read it with [color]. */
    val iconColor: String? = null,
    val isPinned: Boolean = false,
    val showInMenuBar: Boolean = true,
    val showArchivedInMenuBar: Boolean = false,
    val createdAt: Long,
    val updatedAt: Long,
    val deletedAt: Long? = null,
    val archivedAt: Long? = null,
    /** The server revision this local version is based on. */
    val serverRevision: Long? = null,
    val syncStatus: ItemSyncStatus,
) {
    /** Uploads of this note are sent as deletions. */
    val isDeletion: Boolean get() = syncStatus == ItemSyncStatus.PendingDelete || deletedAt != null

    /**
     * The icon doubles as the note's category; notes without one are "note".
     * A name the icon pack has since renamed gives the icon's current name.
     */
    val category: String get() = IconRenames.current(icon ?: "note")

    /** The icon color; unknown or missing values are blue. */
    val color: IconColor get() = IconColor.fromStored(iconColor)

    fun withColor(color: IconColor): Item = copy(iconColor = color.stored)

    companion object {
        fun newId(): String = UUID.randomUUID().toString().lowercase()
    }
}
