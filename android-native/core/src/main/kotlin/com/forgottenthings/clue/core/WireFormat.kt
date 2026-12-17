package com.forgottenthings.clue.core

import kotlinx.serialization.SerializationException
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.longOrNull
import kotlinx.serialization.json.put

/** An `items` row as returned by PostgREST or the `sync_item` RPC. Same as WireFormat.swift. */
data class RemoteItem(
    val id: String,
    val userId: String,
    val title: String,
    val content: String,
    val icon: String?,
    /** Missing when the server predates icon colors. */
    val iconColor: String?,
    val isPinned: Boolean,
    val showInMenuBar: Boolean,
    val showArchivedInMenuBar: Boolean,
    val createdAt: Long,
    val updatedAt: Long,
    val deletedAt: Long?,
    val archivedAt: Long?,
    val revision: Long,
    /** Present on rows read from the table; absent in RPC responses. */
    val syncCursor: Long?,
    /**
     * False when the row has no `icon_color` key (a server without colors).
     * The note's color is then kept, like the server keeps it for payloads without one.
     */
    val hasIconColor: Boolean = true,
) {
    /** The row as a synced local note, keeping [keepingColorOf]'s color when the row has none. */
    fun item(keepingColorOf: Item?): Item =
        if (!hasIconColor && keepingColorOf != null) item.copy(iconColor = keepingColorOf.iconColor) else item

    /** The row as a synced local note. */
    val item: Item
        get() = Item(
            id = id, userId = userId, title = title, content = content, icon = icon,
            iconColor = iconColor, isPinned = isPinned, showInMenuBar = showInMenuBar, showArchivedInMenuBar = showArchivedInMenuBar,
            createdAt = createdAt, updatedAt = updatedAt, deletedAt = deletedAt, archivedAt = archivedAt,
            serverRevision = revision, syncStatus = ItemSyncStatus.Synced,
        )

    companion object {
        /** Throws [SerializationException] for a missing or mistyped field, and [SyncFormatException] for a bad timestamp. */
        fun fromJson(json: JsonElement): RemoteItem {
            val o = json as? JsonObject ?: throw SerializationException("Expected an object")
            return RemoteItem(
                id = o.string("id"),
                userId = o.string("user_id"),
                title = o.string("title"),
                content = o.string("content"),
                icon = o.optionalString("icon"),
                iconColor = o.optionalString("icon_color"),
                hasIconColor = "icon_color" in o,
                isPinned = o.bool("is_pinned"),
                showInMenuBar = o.bool("show_in_menu_bar"),
                showArchivedInMenuBar = o.bool("show_archived_in_menu_bar"),
                createdAt = Timestamp.parse(o.string("created_at")),
                updatedAt = Timestamp.parse(o.string("updated_at")),
                deletedAt = o.optionalString("deleted_at")?.let(Timestamp::parse),
                archivedAt = o.optionalString("archived_at")?.let(Timestamp::parse),
                revision = o.long("revision"),
                syncCursor = o.optionalLong("sync_cursor"),
            )
        }
    }
}

/** The `sync_item` RPC result. */
data class UploadResponse(val outcome: String, val item: RemoteItem?) {
    companion object {
        fun fromJson(json: JsonElement): UploadResponse {
            val o = json as? JsonObject ?: throw SerializationException("Expected an object")
            val item = o["item"]?.takeUnless { it is JsonNull }?.let(RemoteItem::fromJson)
            return UploadResponse(o.string("outcome"), item)
        }
    }
}

/** The `sync_item(p_item, p_expected_revision)` arguments for a pending note. */
class SyncItemParams(val item: Item) {
    val expectedRevision: Long? = item.serverRevision

    fun toJson(): JsonObject = buildJsonObject {
        put("p_item", payload(item))
        put("p_expected_revision", expectedRevision)
    }

    /**
     * A live note sends every editable field with explicit nulls. A deletion
     * sends only its id, owner and deletion time; the server clears the rest.
     */
    private fun payload(item: Item): JsonObject = buildJsonObject {
        put("id", item.id)
        put("user_id", item.userId)
        if (item.isDeletion) {
            put("deleted_at", Timestamp.format(item.deletedAt ?: item.updatedAt))
            return@buildJsonObject
        }
        put("title", item.title)
        put("content", item.content)
        put("icon", item.icon)
        // Always sent, null for grey: a payload without it keeps the server's color.
        put("icon_color", item.color.stored)
        put("is_pinned", item.isPinned)
        put("show_in_menu_bar", item.showInMenuBar)
        put("show_archived_in_menu_bar", item.showArchivedInMenuBar)
        put("created_at", Timestamp.format(item.createdAt))
        put("updated_at", Timestamp.format(item.updatedAt))
        put("deleted_at", JsonNull)
        put("archived_at", item.archivedAt?.let(Timestamp::format))
    }
}

// Strict field readers, like Swift's `decode` (required) and `decodeIfPresent`.

internal fun JsonObject.primitive(key: String): JsonPrimitive {
    val value = this[key] ?: throw SerializationException("Missing $key")
    return value as? JsonPrimitive ?: throw SerializationException("Expected a value for $key")
}

internal fun JsonObject.string(key: String): String {
    val p = primitive(key)
    if (!p.isString) throw SerializationException("Expected a string for $key")
    return p.content
}

internal fun JsonObject.optionalString(key: String): String? =
    if (this[key] == null || this[key] is JsonNull) null else string(key)

internal fun JsonObject.bool(key: String): Boolean {
    val p = primitive(key)
    if (p.isString) throw SerializationException("Expected a bool for $key")
    return p.booleanOrNull ?: throw SerializationException("Expected a bool for $key")
}

internal fun JsonObject.long(key: String): Long {
    val p = primitive(key)
    if (p.isString) throw SerializationException("Expected a number for $key")
    return p.longOrNull ?: throw SerializationException("Expected a number for $key")
}

internal fun JsonObject.optionalLong(key: String): Long? =
    if (this[key] == null || this[key] is JsonNull) null else long(key)
