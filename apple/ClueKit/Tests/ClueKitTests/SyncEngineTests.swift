import Foundation
import Testing
@testable import ClueKit

/// An in-memory stand-in for the Supabase side: `sync_item` and the change
/// feed, following supabase/migrations/20261122150000_version_item_writes.sql.
actor FakeServer: SyncBackend {
    struct Row {
        var item: Item
        var revision: Int64
        var cursor: Int64
    }

    private var rows: [String: Row] = [:]
    private var nextCursor: Int64 = 0
    var failNetwork = false
    private(set) var calls = 0

    func setFailNetwork(_ value: Bool) { failNetwork = value }

    func row(_ id: String) -> Row? { rows[id] }

    func syncItem(_ params: SyncItemParams) async throws -> UploadResponse {
        calls += 1
        if failNetwork { throw URLError(.notConnectedToInternet) }
        var proposed = params.item
        if proposed.isDeletion {
            let at = proposed.deletedAt ?? proposed.updatedAt
            proposed = Item(id: proposed.id, userId: proposed.userId, title: "", content: "",
                            showInMenuBar: false, createdAt: at, updatedAt: at, deletedAt: at,
                            syncStatus: .synced)
        }

        if params.expectedRevision == nil, rows[proposed.id] == nil {
            return save(proposed, revision: 1)
        }
        guard let saved = rows[proposed.id], saved.item.userId == proposed.userId else {
            return UploadResponse(outcome: "missing", item: nil)
        }
        if sameContent(saved.item, proposed) {
            return UploadResponse(outcome: "saved", item: remote(saved))
        }
        if saved.revision != params.expectedRevision {
            return UploadResponse(outcome: "conflict", item: remote(saved))
        }
        return save(proposed, revision: saved.revision + 1)
    }

    func fetchChanges(userId: String, after cursor: Int64, limit: Int) async throws -> [ItemChange] {
        if failNetwork { throw URLError(.notConnectedToInternet) }
        return rows.values
            .filter { $0.item.userId == userId && $0.cursor > cursor }
            .sorted { $0.cursor < $1.cursor }
            .prefix(limit)
            .map { ItemChange(cursor: $0.cursor, item: remote($0).item) }
    }

    private func save(_ item: Item, revision: Int64) -> UploadResponse {
        nextCursor += 1
        let row = Row(item: item, revision: revision, cursor: nextCursor)
        rows[item.id] = row
        return UploadResponse(outcome: "saved", item: remote(row))
    }

    private func sameContent(_ a: Item, _ b: Item) -> Bool {
        var a = a, b = b
        a.serverRevision = nil; b.serverRevision = nil
        a.syncStatus = .synced; b.syncStatus = .synced
        return a == b
    }

    private func remote(_ row: Row) -> RemoteItem {
        let i = row.item
        let json: [String: Any?] = [
            "id": i.id, "user_id": i.userId, "title": i.title, "content": i.content,
            "icon": i.icon, "is_pinned": i.isPinned, "show_in_menu_bar": i.showInMenuBar,
            "show_archived_in_menu_bar": i.showArchivedInMenuBar,
            "created_at": Timestamp.format(i.createdAt), "updated_at": Timestamp.format(i.updatedAt),
            "deleted_at": i.deletedAt.map(Timestamp.format), "archived_at": i.archivedAt.map(Timestamp.format),
            "revision": row.revision, "sync_cursor": row.cursor,
        ]
        let data = try! JSONSerialization.data(withJSONObject: json.mapValues { $0 ?? NSNull() })
        return try! JSONDecoder().decode(RemoteItem.self, from: data)
    }
}

struct Device {
    let store = ItemStore(try! ClueDatabase.inMemory())
    let engine: SyncEngine

    init(server: FakeServer, userId: String) {
        engine = SyncEngine(store: store, backend: server, currentUserId: { userId })
    }
}

@Suite("Sync engine")
struct SyncEngineTests {
    let userId = "u1"
    let t0 = Date(timeIntervalSince1970: 1_795_000_000)

    func note(_ id: String, _ title: String, content: String = "") -> Item {
        Item(id: id, userId: userId, title: title, content: content,
             createdAt: t0, updatedAt: t0, syncStatus: .pendingInsert)
    }

    @Test func aNoteReachesAnotherDevice() async throws {
        let server = FakeServer()
        let phone = Device(server: server, userId: userId)
        let mac = Device(server: server, userId: userId)

        try await phone.store.save(note("n1", "Milk", content: "2L"))
        await phone.engine.sync()
        await mac.engine.sync()

        let onMac = try #require(try await mac.store.item(id: "n1"))
        #expect(onMac.title == "Milk")
        #expect(onMac.syncStatus == .synced)
        #expect(onMac.serverRevision == 1)
        #expect(try await phone.store.pendingCount(userId: userId) == 0)
    }

    @Test func concurrentEditsKeepBothVersions() async throws {
        let server = FakeServer()
        let phone = Device(server: server, userId: userId)
        let mac = Device(server: server, userId: userId)
        try await phone.store.save(note("n1", "Milk", content: "2L"))
        await phone.engine.sync()
        await mac.engine.sync()

        var phoneEdit = try #require(try await phone.store.item(id: "n1"))
        phoneEdit.content = "From phone"
        phoneEdit.syncStatus = .pendingUpdate
        try await phone.store.save(phoneEdit)

        var macEdit = try #require(try await mac.store.item(id: "n1"))
        macEdit.content = "From mac"
        macEdit.syncStatus = .pendingUpdate
        try await mac.store.save(macEdit)

        await mac.engine.sync()
        await phone.engine.sync()   // conflict: keeps the Mac's text, copies its own
        await mac.engine.sync()

        for device in [phone, mac] {
            let notes = try await device.store.writer.read { db in
                try Item.notePage(userId: "u1", limit: 10).fetchAll(db)
            }
            #expect(Set(notes.map(\.content)) == ["From mac", "From phone"])
            #expect(notes.contains { $0.title == "Conflict copy — Milk" })
            #expect(try await device.store.pendingCount(userId: userId) == 0)
        }
    }

    @Test func deletesPropagateAsTombstones() async throws {
        let server = FakeServer()
        let phone = Device(server: server, userId: userId)
        let mac = Device(server: server, userId: userId)
        try await phone.store.save(note("n1", "Milk"))
        await phone.engine.sync()
        await mac.engine.sync()

        try await phone.store.softDelete(id: "n1")
        await phone.engine.sync()
        await mac.engine.sync()

        let visible = try await mac.store.writer.read { db in
            try Item.notePage(userId: "u1", limit: 10).fetchCount(db)
        }
        #expect(visible == 0)
        let tombstone = try #require(await server.row("n1"))
        #expect(tombstone.item.title.isEmpty)
        #expect(tombstone.item.deletedAt != nil)
    }

    @Test func networkFailureKeepsNotesQueued() async throws {
        let server = FakeServer()
        await server.setFailNetwork(true)
        let events = EventLog()
        let store = ItemStore(try ClueDatabase.inMemory())
        let engine = SyncEngine(store: store, backend: server, currentUserId: { "u1" },
                                onEvent: { event in Task { await events.add(event) } })
        try await store.save(note("n1", "One"))
        try await store.save(note("n2", "Two"))

        await engine.sync()
        #expect(await server.calls == 1)   // stopped after the first failure
        #expect(try await store.pendingCount(userId: userId) == 2)

        await server.setFailNetwork(false)
        await engine.sync()
        #expect(try await store.pendingCount(userId: userId) == 0)
        try await Task.sleep(for: .milliseconds(50))
        #expect(await events.states.contains(.error))
        #expect(await events.states.last == .synced)
        await engine.stop()
    }

    @Test func aSignedOutDeviceDoesNotSync() async throws {
        let server = FakeServer()
        let store = ItemStore(try ClueDatabase.inMemory())
        let engine = SyncEngine(store: store, backend: server, currentUserId: { nil })
        try await store.save(note("n1", "One"))
        await engine.sync()
        #expect(await server.calls == 0)
    }

    @Test func pausedEngineWritesNothing() async throws {
        let server = FakeServer()
        let store = ItemStore(try ClueDatabase.inMemory())
        let engine = SyncEngine(store: store, backend: server, currentUserId: { "u1" })
        try await store.save(note("n1", "One"))
        await engine.pause()
        await engine.sync()
        #expect(await server.calls == 0)
        #expect(try await store.pendingCount(userId: userId) == 1)
    }
}

actor EventLog {
    private(set) var events: [SyncEvent] = []
    func add(_ event: SyncEvent) { events.append(event) }
    var states: [SyncState] {
        events.compactMap { if case let .stateChanged(_, state) = $0 { state } else { nil } }
    }
}
