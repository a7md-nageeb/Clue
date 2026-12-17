package com.forgottenthings.clue.core

import androidx.sqlite.driver.bundled.BundledSQLiteDriver
import kotlinx.coroutines.runBlocking
import java.io.File
import java.nio.file.Files
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

class LegacyImportTests {
    private val t0 = 1_795_348_800_000L // 2026-11-22 12:00 UTC
    private val t1 = 1_795_352_400_000L // 13:00
    private val driver = BundledSQLiteDriver()

    private fun scratchDir(): File = Files.createTempDirectory("clue-test-").toFile()

    /** A scratch copy of a legacy database, so tests can rename it. */
    private fun scratchCopy(): File =
        File(Fixtures.directory, "legacy-drift-v9.sqlite").copyTo(File(scratchDir(), "db.sqlite"))

    @Test fun importsEveryRowFromTheFlutterDatabase() = runBlocking<Unit> {
        val legacy = scratchCopy()
        val store = Fixtures.store()

        assertEquals(LegacyDatabaseImport.Result(6, 1), LegacyDatabaseImport.run(legacy, store, driver, scratchDir()))

        val synced = assertNotNull(store.item("synced"))
        assertEquals("u1", synced.userId)
        assertEquals("cart", synced.icon)
        assertTrue(synced.isPinned)
        assertEquals(3L, synced.serverRevision)
        assertEquals(ItemSyncStatus.Synced, synced.syncStatus)
        assertEquals(t0, synced.createdAt)

        val edit = assertNotNull(store.item("pending-edit"))
        assertEquals("Unsynced text", edit.content)
        assertEquals(t1, edit.updatedAt)
        assertEquals(ItemSyncStatus.PendingUpdate, edit.syncStatus)
        assertEquals(2L, edit.serverRevision)

        val insert = assertNotNull(store.item("pending-insert"))
        assertNull(insert.serverRevision)
        assertEquals(ItemSyncStatus.PendingInsert, insert.syncStatus)

        val delete = assertNotNull(store.item("pending-delete"))
        assertEquals(t1, delete.deletedAt)
        assertEquals(ItemSyncStatus.PendingDelete, delete.syncStatus)

        val archived = assertNotNull(store.item("archived"))
        assertEquals(t1, archived.archivedAt)
        assertTrue(archived.showArchivedInMenuBar)
        assertFalse(archived.showInMenuBar)

        val guest = assertNotNull(store.item("guest"))
        assertNull(guest.userId)
        assertEquals("ملاحظة", guest.title)
        assertEquals("Ünïcode", guest.content)

        assertEquals(42L, store.syncCursor("u1"))
        assertEquals(3, store.pendingCount("u1"))
        assertEquals(listOf("guest"), store.database.read { it.notePage(null, search = "üNÏ", limit = 10) }.map { it.id })

        // The old file is kept under a new name, not deleted.
        assertFalse(legacy.exists())
        assertTrue(File(legacy.path + ".imported").exists())
    }

    @Test fun runsOnlyOnce() = runBlocking<Unit> {
        val store = Fixtures.store()
        LegacyDatabaseImport.run(scratchCopy(), store, driver, scratchDir())
        store.save(store.item("synced")!!.copy(title = "Edited after import"))

        // A second copy turning up (e.g. restored from a backup) is ignored.
        assertNull(LegacyDatabaseImport.run(scratchCopy(), store, driver, scratchDir()))
        assertEquals("Edited after import", store.item("synced")?.title)
    }

    @Test fun nothingToImport() = runBlocking<Unit> {
        assertNull(LegacyDatabaseImport.run(File(scratchDir(), "missing.sqlite"), Fixtures.store(), driver, scratchDir()))
    }

    /** A device that skipped updates may still have schema 4: no revision, no checkpoints, no search columns, and possibly guest tombstones. */
    @Test fun importsAnOlderSchema() = runBlocking<Unit> {
        val legacy = File(scratchDir(), "db.sqlite")
        val old = driver.open(legacy.absolutePath)
        val db = Db(old)
        db.execute("""
            CREATE TABLE items (
              id TEXT NOT NULL PRIMARY KEY, user_id TEXT, title TEXT NOT NULL,
              content TEXT NOT NULL, icon TEXT, is_pinned INTEGER NOT NULL DEFAULT 0,
              show_in_menu_bar INTEGER NOT NULL DEFAULT 1, created_at INTEGER NOT NULL,
              updated_at INTEGER NOT NULL, deleted_at INTEGER, archived_at INTEGER,
              show_archived_in_menu_bar INTEGER NOT NULL DEFAULT 0, sync_status TEXT NOT NULL
            )""")
        db.execute("INSERT INTO items VALUES ('a', 'u1', 'Old', 'x', NULL, 0, 1, 1795348800, 1795348800, NULL, NULL, 0, 'synced')")
        db.execute("INSERT INTO items VALUES ('g', NULL, 'Gone', '', NULL, 0, 1, 1795348800, 1795348800, 1795352400, NULL, 0, 'pending_delete')")
        db.execute("PRAGMA user_version = 4")
        old.close()

        val store = Fixtures.store()
        assertEquals(LegacyDatabaseImport.Result(1, 0), LegacyDatabaseImport.run(legacy, store, driver, scratchDir()))
        val note = assertNotNull(store.item("a"))
        assertNull(note.serverRevision)
        assertEquals(t0, note.createdAt)
        assertNull(store.item("g"))
    }
}

class LegacyPreferencesTests {
    @Test fun readsFlutterKeysAndSession() {
        val values = mapOf(
            "flutter.theme_mode" to 2L,
            "flutter.biometrics_enabled" to true,
            "flutter.note_text_size_index" to 3L,
            "flutter.toast_from_bottom" to false,
            "flutter.last_synced_at.u1" to 1_795_348_800_000L,
            "flutter.sb-abcdef-auth-token" to """{"access_token":"a","refresh_token":"r-123","user":{"id":"u1"}}""",
            "other" to "unrelated",
        )
        val prefs = LegacyPreferences.read(values, "abcdef.supabase.co")
        assertEquals(2, prefs.themeMode)
        assertEquals(true, prefs.biometricsEnabled)
        assertEquals(3, prefs.noteTextSizeIndex)
        assertEquals(false, prefs.toastFromBottom)
        assertNull(prefs.guestMode)
        assertEquals(mapOf("u1" to 1_795_348_800_000L), prefs.lastSyncedAt)
        assertEquals("r-123", prefs.refreshToken)

        val keys = LegacyPreferences.keys(values)
        assertFalse("other" in keys)
        assertTrue(LegacyPreferences.read(values - keys.toSet(), "abcdef.supabase.co").isEmpty)
    }
}
