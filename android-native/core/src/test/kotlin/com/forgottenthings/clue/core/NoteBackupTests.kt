package com.forgottenthings.clue.core

import kotlinx.coroutines.runBlocking
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import java.io.File
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertNotEquals
import kotlin.test.assertNull
import kotlin.test.assertTrue

class NoteBackupTests {
    private val t0 = 1_795_348_800_000L
    private val t1 = 1_795_352_400_000L
    private val backup get() = File(Fixtures.directory, "backup-v1.json").readText()

    @Test fun readsABackupExportedByTheFlutterApp() {
        val now = 1_800_000_000_000L
        val notes = NoteBackup.decode(backup, userId = "u9", now = now)

        // The Flutter export leaves out deleted notes and other accounts.
        assertEquals(listOf("Title synced", "Title pending-edit", "Title pending-insert", "Title archived"), notes.map { it.title })
        val synced = notes[0]
        assertEquals("cart", synced.icon)
        assertTrue(synced.isPinned)
        assertEquals(t0, synced.createdAt)
        assertEquals("u9", synced.userId)
        assertEquals(now, synced.updatedAt)
        assertEquals(ItemSyncStatus.PendingInsert, synced.syncStatus)
        assertNull(synced.serverRevision)
        assertEquals("Unsynced text", notes[1].content)
        assertEquals(t1, notes[3].archivedAt)
        assertTrue(notes[3].showArchivedInMenuBar)
        assertEquals(4, notes.map { it.id }.toSet().size)
    }

    @Test fun guestRestoreDoesNotQueueUploads() {
        assertTrue(NoteBackup.decode(backup, userId = null).all { it.userId == null && it.syncStatus == ItemSyncStatus.Synced })
    }

    @Test fun roundTripKeepsEveryField() = runBlocking<Unit> {
        val original = listOf(
            Item(userId = "u1", title = "ملاحظة", content = "Private\nline two", icon = "key", isPinned = true,
                showInMenuBar = false, showArchivedInMenuBar = true, createdAt = t0, updatedAt = t1,
                archivedAt = t1, serverRevision = 7, syncStatus = ItemSyncStatus.Synced),
            Item(userId = "u1", title = "", content = "", createdAt = t1, updatedAt = t1, syncStatus = ItemSyncStatus.PendingUpdate),
        )
        val text = NoteBackup.encode(original, exportedAt = t1)
        val json = Json.parseToJsonElement(text).jsonObject
        assertEquals(JsonPrimitive("clue-notes"), json["format"])
        assertEquals(JsonPrimitive(1), json["version"])
        val last = json["notes"]!!.jsonArray.last().jsonObject
        assertEquals(JsonNull, last["icon"]) // explicit null, as Flutter writes it
        assertEquals(JsonNull, last["archived_at"])

        val restored = NoteBackup.decode(text, userId = "u1")
        for ((a, b) in original.zip(restored)) {
            assertEquals(a.copy(id = b.id, updatedAt = b.updatedAt, serverRevision = null, syncStatus = b.syncStatus), b)
            assertNotEquals(a.id, b.id)
        }

        // Restoring inserts new notes next to the originals.
        val store = Fixtures.store()
        original.forEach { store.save(it) }
        store.insertBackup(restored)
        assertEquals(4, store.database.read { it.allItems() }.size)
    }

    @Test fun rejectsOtherFiles() {
        assertFailsWith<NoteBackup.Failure.UnsupportedFormat> { NoteBackup.decode("not json", null) }
        assertFailsWith<NoteBackup.Failure.UnsupportedFormat> {
            NoteBackup.decode("""{"format":"clue-notes","version":2,"notes":[]}""", null)
        }
        val bad = """{"format":"clue-notes","version":1,"notes":[{"title":"ok","content":"","icon":null,"pinned":false,"show_in_menu_bar":true,"show_archived_in_menu_bar":false,"created_at":"2026-11-22T12:00:00Z","archived_at":null},{"title":3}]}"""
        assertEquals(1, assertFailsWith<NoteBackup.Failure.InvalidNote> { NoteBackup.decode(bad, null) }.index)
    }
}
