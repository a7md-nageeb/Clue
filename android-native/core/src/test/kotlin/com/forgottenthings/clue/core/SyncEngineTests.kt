package com.forgottenthings.clue.core

import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.delay
import kotlinx.coroutines.runBlocking
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put
import java.io.IOException
import java.util.Collections
import kotlin.test.AfterTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotNull
import kotlin.test.assertTrue

/** An in-memory stand-in for `sync_item` and the change feed, following supabase/migrations/20261122150000_version_item_writes.sql. */
class FakeServer : SyncBackend {
    data class Row(val item: Item, val revision: Long, val cursor: Long)

    private val rows = mutableMapOf<String, Row>()
    private var nextCursor = 0L
    @Volatile var failNetwork = false
    @Volatile var calls = 0
        private set

    fun row(id: String) = synchronized(this) { rows[id] }

    override suspend fun syncItem(params: SyncItemParams): UploadResponse = synchronized(this) {
        calls += 1
        if (failNetwork) throw IOException("offline")
        var proposed = params.item
        if (proposed.isDeletion) {
            val at = proposed.deletedAt ?: proposed.updatedAt
            proposed = Item(id = proposed.id, userId = proposed.userId, title = "", content = "", showInMenuBar = false,
                createdAt = at, updatedAt = at, deletedAt = at, syncStatus = ItemSyncStatus.Synced)
        }
        if (params.expectedRevision == null && rows[proposed.id] == null) return save(proposed, 1)
        val saved = rows[proposed.id]
        if (saved == null || saved.item.userId != proposed.userId) return UploadResponse("missing", null)
        if (sameContent(saved.item, proposed)) return UploadResponse("saved", remote(saved))
        if (saved.revision != params.expectedRevision) return UploadResponse("conflict", remote(saved))
        save(proposed, saved.revision + 1)
    }

    override suspend fun fetchChanges(userId: String, after: Long, limit: Int): List<ItemChange> = synchronized(this) {
        if (failNetwork) throw IOException("offline")
        rows.values.filter { it.item.userId == userId && it.cursor > after }
            .sortedBy { it.cursor }.take(limit)
            .map { ItemChange(it.cursor, remote(it).item) }
    }

    private fun save(item: Item, revision: Long): UploadResponse {
        nextCursor += 1
        val row = Row(item, revision, nextCursor)
        rows[item.id] = row
        return UploadResponse("saved", remote(row))
    }

    private fun sameContent(a: Item, b: Item) =
        a.copy(serverRevision = null, syncStatus = ItemSyncStatus.Synced) == b.copy(serverRevision = null, syncStatus = ItemSyncStatus.Synced)

    private fun remote(row: Row): RemoteItem {
        val i = row.item
        return RemoteItem.fromJson(buildJsonObject {
            put("id", i.id); put("user_id", i.userId); put("title", i.title); put("content", i.content)
            put("icon", i.icon); put("is_pinned", i.isPinned); put("show_in_menu_bar", i.showInMenuBar)
            put("show_archived_in_menu_bar", i.showArchivedInMenuBar)
            put("created_at", Timestamp.format(i.createdAt)); put("updated_at", Timestamp.format(i.updatedAt))
            put("deleted_at", i.deletedAt?.let(Timestamp::format))
            put("archived_at", i.archivedAt?.let(Timestamp::format))
            put("revision", row.revision); put("sync_cursor", row.cursor)
        })
    }
}

class SyncEngineTests {
    private val userId = "u1"
    private val t0 = 1_795_000_000_000L
    private val scope = CoroutineScope(SupervisorJob())

    @AfterTest fun tearDown() = scope.cancel()

    private inner class Device(server: FakeServer, user: String? = userId, onEvent: (SyncEvent) -> Unit = {}) {
        val store = Fixtures.store()
        val engine = SyncEngine(store, server, scope, currentUserId = { user }, onEvent = onEvent)
    }

    private fun note(id: String, title: String, content: String = "") =
        Item(id = id, userId = userId, title = title, content = content, createdAt = t0, updatedAt = t0, syncStatus = ItemSyncStatus.PendingInsert)

    private suspend fun ItemStore.visible() = database.read { it.notePage(userId, limit = 10) }

    @Test fun aNoteReachesAnotherDevice() = runBlocking<Unit> {
        val server = FakeServer()
        val phone = Device(server)
        val mac = Device(server)
        phone.store.save(note("n1", "Milk", "2L"))
        phone.engine.sync()
        mac.engine.sync()

        val onMac = assertNotNull(mac.store.item("n1"))
        assertEquals("Milk", onMac.title)
        assertEquals(ItemSyncStatus.Synced, onMac.syncStatus)
        assertEquals(1L, onMac.serverRevision)
        assertEquals(0, phone.store.pendingCount(userId))
    }

    @Test fun concurrentEditsKeepBothVersions() = runBlocking<Unit> {
        val server = FakeServer()
        val phone = Device(server)
        val mac = Device(server)
        phone.store.save(note("n1", "Milk", "2L"))
        phone.engine.sync()
        mac.engine.sync()

        phone.store.save(phone.store.item("n1")!!.copy(content = "From phone", syncStatus = ItemSyncStatus.PendingUpdate))
        mac.store.save(mac.store.item("n1")!!.copy(content = "From mac", syncStatus = ItemSyncStatus.PendingUpdate))

        mac.engine.sync()
        phone.engine.sync() // conflict: keeps the Mac's text, copies its own
        mac.engine.sync()

        for (device in listOf(phone, mac)) {
            val notes = device.store.visible()
            assertEquals(setOf("From mac", "From phone"), notes.map { it.content }.toSet())
            assertTrue(notes.any { it.title == "Conflict copy — Milk" })
            assertEquals(0, device.store.pendingCount(userId))
        }
    }

    @Test fun deletesPropagateAsTombstones() = runBlocking<Unit> {
        val server = FakeServer()
        val phone = Device(server)
        val mac = Device(server)
        phone.store.save(note("n1", "Milk"))
        phone.engine.sync()
        mac.engine.sync()

        phone.store.softDelete("n1")
        phone.engine.sync()
        mac.engine.sync()

        assertEquals(0, mac.store.visible().size)
        val tombstone = assertNotNull(server.row("n1"))
        assertTrue(tombstone.item.title.isEmpty())
        assertNotNull(tombstone.item.deletedAt)
    }

    @Test fun networkFailureKeepsNotesQueued() = runBlocking<Unit> {
        val server = FakeServer().apply { failNetwork = true }
        val states = Collections.synchronizedList(mutableListOf<SyncState>())
        val device = Device(server, onEvent = { if (it is SyncEvent.StateChanged) states += it.state })
        device.store.save(note("n1", "One"))
        device.store.save(note("n2", "Two"))

        device.engine.sync()
        assertEquals(1, server.calls) // stopped after the first failure
        assertEquals(2, device.store.pendingCount(userId))

        server.failNetwork = false
        device.engine.sync()
        assertEquals(0, device.store.pendingCount(userId))
        delay(50)
        assertTrue(SyncState.Error in states)
        assertEquals(SyncState.Synced, states.last())
        device.engine.stop().join()
    }

    @Test fun aSignedOutDeviceDoesNotSync() = runBlocking<Unit> {
        val server = FakeServer()
        val device = Device(server, user = null)
        device.store.save(note("n1", "One"))
        device.engine.sync()
        assertEquals(0, server.calls)
    }

    @Test fun pausedEngineWritesNothing() = runBlocking<Unit> {
        val server = FakeServer()
        val device = Device(server)
        device.store.save(note("n1", "One"))
        device.engine.pause()
        device.engine.sync()
        assertEquals(0, server.calls)
        assertEquals(1, device.store.pendingCount(userId))
    }

}
