package com.forgottenthings.clue.core

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonArray
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put

/**
 * The `clue-notes` version 1 backup file, the same format the Flutter app
 * exports (lib/core/database/note_backup.dart) and NoteBackup.swift reads,
 * so backups move between all of them.
 */
object NoteBackup {
    sealed class Failure(message: String) : Exception(message) {
        data object UnsupportedFormat : Failure("Unsupported backup format")
        data class InvalidNote(val index: Int) : Failure("Invalid note at $index")
    }

    private val json = Json {
        prettyPrint = true
        prettyPrintIndent = "  "
    }

    /** The backup file for `notes`, keys sorted, with explicit nulls like Flutter. */
    fun encode(notes: List<Item>, exportedAt: Long = System.currentTimeMillis()): String {
        val file = buildJsonObject {
            put("exported_at", Timestamp.format(exportedAt))
            put("format", "clue-notes")
            put("notes", buildJsonArray {
                for (note in notes) add(buildJsonObject {
                    put("archived_at", note.archivedAt?.let(Timestamp::format))
                    put("content", note.content)
                    put("created_at", Timestamp.format(note.createdAt))
                    put("icon", note.icon)
                    // Only when the color isn't grey; older files have none.
                    note.color.stored?.let { put("icon_color", it) }
                    put("pinned", note.isPinned)
                    put("show_archived_in_menu_bar", note.showArchivedInMenuBar)
                    put("show_in_menu_bar", note.showInMenuBar)
                    put("title", note.title)
                })
            })
            put("version", 1)
        }
        return json.encodeToString(JsonObject.serializer(), file)
    }

    /**
     * New notes for a backup file, ready for [ItemStore.insertBackup]. Each
     * gets a fresh id, so restoring never replaces a note. They're queued for
     * upload when signed in.
     */
    fun decode(text: String, userId: String?, now: Long = System.currentTimeMillis()): List<Item> {
        val file = try {
            Json.parseToJsonElement(text) as? JsonObject
        } catch (_: Exception) {
            null
        } ?: throw Failure.UnsupportedFormat
        val format = (file["format"] as? JsonPrimitive)?.takeIf { it.isString }?.content
        val version = (file["version"] as? JsonPrimitive)?.takeIf { !it.isString }?.content?.toIntOrNull()
        val notes = file["notes"] as? JsonArray
        if (format != "clue-notes" || version != 1 || notes == null) throw Failure.UnsupportedFormat

        return notes.mapIndexed { index, element ->
            try {
                val note = element as JsonObject
                Item(
                    userId = userId,
                    title = note.string("title"),
                    content = note.string("content"),
                    icon = note.optionalString("icon"),
                    iconColor = IconColor.fromStored(note["icon_color"]?.let { (it as? JsonPrimitive)?.takeIf { p -> p.isString }?.content }).stored,
                    isPinned = note.bool("pinned"),
                    showInMenuBar = note.bool("show_in_menu_bar"),
                    showArchivedInMenuBar = note.bool("show_archived_in_menu_bar"),
                    createdAt = Timestamp.parse(note.string("created_at")),
                    updatedAt = now,
                    archivedAt = note.optionalString("archived_at")?.let(Timestamp::parse),
                    syncStatus = if (userId == null) ItemSyncStatus.Synced else ItemSyncStatus.PendingInsert,
                )
            } catch (_: Exception) {
                throw Failure.InvalidNote(index)
            }
        }
    }
}
