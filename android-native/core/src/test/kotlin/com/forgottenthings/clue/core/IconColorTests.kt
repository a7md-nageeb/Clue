package com.forgottenthings.clue.core

import kotlinx.coroutines.runBlocking
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

/** Same cases as IconColorTests.swift. */
class IconColorTests {
    private val t0 = 1_795_348_800_000L
    private val t1 = 1_795_352_400_000L

    @Test fun unknownAndMissingValuesReadAsBlue() {
        assertEquals(IconColor.Grey, IconColor.fromStored(null))
        assertEquals(IconColor.Grey, IconColor.fromStored("magenta"))
        assertEquals(IconColor.Grey, IconColor.fromStored("grey"))
        assertEquals(IconColor.Blue, IconColor.fromStored("blue"))
        assertEquals(IconColor.Green, IconColor.fromStored("green"))
        assertNull(IconColor.Grey.stored)
        assertEquals("blue", IconColor.Blue.stored)
        assertEquals("purple", IconColor.Purple.stored)
        assertEquals("Yellow", IconColor.Yellow.label)
    }

    @Test fun databaseKeepsTheColorAndRecoloringQueuesAnUpload() = runBlocking {
        val store = Fixtures.store()
        val note = Item(userId = "u1", title = "Locker", content = "1234", iconColor = "red",
            createdAt = t0, updatedAt = t0, serverRevision = 3, syncStatus = ItemSyncStatus.Synced)
        store.save(note)
        assertEquals(IconColor.Red, store.item(note.id)?.color)

        store.setIconColor(note.id, "u1", IconColor.Green, now = t1)
        val saved = store.item(note.id)!!
        assertEquals("green", saved.iconColor)
        assertEquals(t1, saved.updatedAt)
        assertEquals(ItemSyncStatus.PendingUpdate, saved.syncStatus)
    }

    @Test fun payloadAlwaysSendsTheColorExceptForDeletes() {
        fun payload(item: Item) = SyncItemParams(item).toJson()["p_item"]!!.jsonObject
        val note = Item(userId = "u1", title = "", content = "", createdAt = t0, updatedAt = t0,
            syncStatus = ItemSyncStatus.PendingInsert)
        assertEquals(JsonNull, payload(note)["icon_color"])
        assertEquals("purple", payload(note.withColor(IconColor.Purple))["icon_color"]?.jsonPrimitive?.content)
        assertNull(payload(note.withColor(IconColor.Purple).copy(deletedAt = t1))["icon_color"])
    }

    @Test fun remoteRowsReadTheColor() {
        val row = """
            {"id":"n1","user_id":"u1","title":"","content":"","icon":"key","icon_color":"yellow",
             "is_pinned":false,"show_in_menu_bar":true,"show_archived_in_menu_bar":false,
             "created_at":"2026-12-05T10:00:00Z","updated_at":"2026-12-05T10:00:00Z",
             "deleted_at":null,"archived_at":null,"revision":1}
        """
        assertEquals(IconColor.Yellow, RemoteItem.fromJson(Json.parseToJsonElement(row)).item.color)
        val old = row.replace("\"icon_color\":\"yellow\",", "")
        assertEquals(IconColor.Grey, RemoteItem.fromJson(Json.parseToJsonElement(old)).item.color)
    }

    @Test fun backupWritesOnlyNonBlueColors() {
        val notes = listOf(
            Item(userId = null, title = "a", content = "", iconColor = "green", createdAt = t0, updatedAt = t0,
                syncStatus = ItemSyncStatus.Synced),
            Item(userId = null, title = "b", content = "", createdAt = t0, updatedAt = t0,
                syncStatus = ItemSyncStatus.Synced),
        )
        val text = NoteBackup.encode(notes, exportedAt = t1)
        val written = Json.parseToJsonElement(text).jsonObject["notes"]!!.jsonArray
        assertEquals("green", written[0].jsonObject["icon_color"]?.jsonPrimitive?.content)
        assertNull(written[1].jsonObject["icon_color"])
        assertEquals(listOf(IconColor.Green, IconColor.Grey), NoteBackup.decode(text, userId = null).map { it.color })
    }

    @Test fun homeListFiltersAndCountsByColor() = runBlocking {
        val store = Fixtures.store()
        listOf(
            Item(userId = null, title = "Locker", content = "", icon = "key", iconColor = "yellow", createdAt = t0, updatedAt = t0, syncStatus = ItemSyncStatus.Synced),
            Item(userId = null, title = "Door", content = "", icon = "key", createdAt = t0, updatedAt = t1, syncStatus = ItemSyncStatus.Synced),
            Item(userId = null, title = "Card", content = "", icon = "creditCard", iconColor = "red", createdAt = t0, updatedAt = t0, syncStatus = ItemSyncStatus.Synced),
            Item(userId = null, title = "Odd", content = "", iconColor = "magenta", createdAt = t0, updatedAt = t0, syncStatus = ItemSyncStatus.Synced),
        ).forEach { store.save(it) }
        store.database.read { db ->
            assertEquals(listOf("Locker"), db.notePage(null, category = "key", color = IconColor.Yellow, limit = 10).map { it.title })
            // Unknown colors count as grey.
            assertEquals(listOf("Door", "Odd"), db.notePage(null, color = IconColor.Grey, limit = 10).map { it.title }.sorted())
            val key = db.categoryCounts(null).first { it.category == "key" }
            assertEquals(2, key.count)
            assertEquals(1, key.count(IconColor.Yellow))
            assertEquals(0, key.count(IconColor.Red))
            assertEquals(IconColor.Grey, key.color)
        }
    }
}
