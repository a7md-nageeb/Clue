// Runs docs/native-migration/fixtures, the same cases the Flutter app is
// tested against in test/sync_fixtures_test.dart.
import Foundation
import GRDB
import Testing
@testable import ClueKit

enum Fixtures {
    static let directory = URL(filePath: #filePath)
        .deletingLastPathComponent() // ClueKitTests
        .deletingLastPathComponent() // Tests
        .deletingLastPathComponent() // ClueKit
        .deletingLastPathComponent() // apple
        .deletingLastPathComponent() // repository root
        .appending(path: "docs/native-migration/fixtures")

    static func load(_ name: String) -> [String: Any] {
        let data = try! Data(contentsOf: directory.appending(path: name))
        return try! JSONSerialization.jsonObject(with: data) as! [String: Any]
    }

    nonisolated(unsafe) static let download = load("download.json")
    nonisolated(unsafe) static let upload = load("upload.json")
    nonisolated(unsafe) static let payload = load("payload.json")

    nonisolated(unsafe) static let defaults = download["defaults"] as! [String: Any]
    nonisolated(unsafe) static let localDefaults = defaults["local"] as! [String: Any]
    nonisolated(unsafe) static let remoteDefaults = defaults["remote"] as! [String: Any]

    static func cases(_ file: [String: Any]) -> [FixtureCase] {
        (file["cases"] as! [[String: Any]]).map(FixtureCase.init)
    }

    static func time(_ value: Any?) -> Date? {
        (value as? String).map { try! Timestamp.parse($0) }
    }

    static func localItem(_ row: [String: Any]) -> Item {
        let j = localDefaults.merging(row) { $1 }
        return Item(
            id: j["id"] as! String,
            userId: j["user_id"] as? String,
            title: j["title"] as! String,
            content: j["content"] as! String,
            icon: j["icon"] as? String,
            isPinned: j["is_pinned"] as! Bool,
            showInMenuBar: j["show_in_menu_bar"] as! Bool,
            showArchivedInMenuBar: j["show_archived_in_menu_bar"] as! Bool,
            createdAt: time(j["created_at"])!,
            updatedAt: time(j["updated_at"])!,
            deletedAt: time(j["deleted_at"]),
            archivedAt: time(j["archived_at"]),
            serverRevision: (j["server_revision"] as? NSNumber)?.int64Value,
            syncStatus: ItemSyncStatus(rawValue: j["sync_status"] as! String)!
        )
    }

    static func decode<T: Decodable>(_ type: T.Type, _ object: Any) throws -> T {
        let data = try JSONSerialization.data(withJSONObject: object)
        return try JSONDecoder().decode(T.self, from: data)
    }

    static func remoteRow(_ row: [String: Any]) -> [String: Any] {
        remoteDefaults.merging(row) { $1 }
    }
}

/// Wraps a fixture case so Swift Testing can show its name per argument.
struct FixtureCase: CustomTestStringConvertible, @unchecked Sendable {
    let json: [String: Any]
    init(_ json: [String: Any]) { self.json = json }
    var name: String { json["name"] as! String }
    var testDescription: String { name }
    subscript(key: String) -> Any? { json[key] }
    var rows: [[String: Any]] { json["local_before"] as! [[String: Any]] }
}

/// A local row with only the fields the fixtures compare.
struct RowView: Equatable, CustomStringConvertible {
    var id: String?
    var userId: String?
    var title, content: String
    var icon: String?
    var isPinned, showInMenuBar, showArchivedInMenuBar: Bool
    var createdAt: Int64?
    var updatedAt: Int64
    var deletedAt, archivedAt, serverRevision: Int64?
    var syncStatus: String

    init(_ item: Item, isNew: Bool = false) {
        id = isNew ? nil : item.id
        userId = item.userId
        title = item.title
        content = item.content
        icon = item.icon
        isPinned = item.isPinned
        showInMenuBar = item.showInMenuBar
        showArchivedInMenuBar = item.showArchivedInMenuBar
        createdAt = isNew ? nil : Timestamp.millis(item.createdAt)
        updatedAt = Timestamp.millis(item.updatedAt)
        deletedAt = item.deletedAt.map(Timestamp.millis)
        archivedAt = item.archivedAt.map(Timestamp.millis)
        serverRevision = item.serverRevision
        syncStatus = item.syncStatus.rawValue
    }

    var description: String {
        "\(id ?? "<new>") \(title.debugDescription) \(content.debugDescription) rev=\(serverRevision.map(String.init) ?? "nil") \(syncStatus) deleted=\(deletedAt.map(String.init) ?? "nil")"
    }
}

func expectLocalRows(
    _ store: ItemStore,
    _ expected: [[String: Any]],
    knownIds: Set<String>,
    sourceLocation: SourceLocation = #_sourceLocation
) async throws {
    let rows = try await store.writer.read { db in try Item.fetchAll(db) }
    let staleSearch = try await store.writer.read { db in
        try Int.fetchOne(db, sql: """
            SELECT count(*) FROM items
            WHERE search_title != lower(title) OR search_content != lower(content)
            """)!
    }
    #expect(staleSearch == 0, "search columns must follow title and content", sourceLocation: sourceLocation)

    let known = rows.filter { knownIds.contains($0.id) }.map { RowView($0) }.sorted { $0.id! < $1.id! }
    let fresh = rows.filter { !knownIds.contains($0.id) }.map { RowView($0, isNew: true) }.sorted { $0.title < $1.title }

    let expectedKnown = expected.filter { $0["_new"] as? Bool != true }
        .map { RowView(Fixtures.localItem($0)) }
        .sorted { $0.id! < $1.id! }
    let expectedFresh = expected.filter { $0["_new"] as? Bool == true }
        .map { row -> RowView in
            var row = row
            row["id"] = "_"
            return RowView(Fixtures.localItem(row), isNew: true)
        }
        .sorted { $0.title < $1.title }

    #expect(known == expectedKnown, sourceLocation: sourceLocation)
    #expect(fresh == expectedFresh, sourceLocation: sourceLocation)
}

@Suite("Shared sync fixtures")
struct SyncFixtureTests {
    let store = ItemStore(try! ClueDatabase.inMemory())

    @Test("download", arguments: Fixtures.cases(Fixtures.download))
    func download(_ c: FixtureCase) async throws {
        let userId = Fixtures.download["user_id"] as! String
        for row in c.rows { try await store.save(Fixtures.localItem(row)) }
        if let checkpoint = c["checkpoint_before"] as? Int {
            try await store.setCursor(Int64(checkpoint), userId: userId)
        }

        let pages = try (c["pages"] as! [[[String: Any]]]).map { page in
            try page.map { change in
                let remote = try Fixtures.decode(RemoteItem.self, Fixtures.remoteRow(change["row"] as! [String: Any]))
                return ItemChange(cursor: (change["cursor"] as! NSNumber).int64Value, item: remote.item)
            }
        }
        let feed = PageFeed(pages)
        let run = {
            try await downloadItemChanges(
                store: store,
                userId: userId,
                fetchPage: { _ in await feed.next() },
                isCurrentAccount: { true }
            )
        }

        if c["error"] as? String == "format" {
            await #expect(throws: SyncError.self) { try await run() }
        } else {
            try await run()
        }

        var ids = Set(c.rows.map { $0["id"] as! String })
        for page in pages { for change in page { ids.insert(change.item.id) } }
        try await expectLocalRows(store, c["local_after"] as! [[String: Any]], knownIds: ids)
        #expect(try await store.syncCursor(userId: userId) == (c["checkpoint_after"] as! NSNumber).int64Value)
    }

    @Test("upload", arguments: Fixtures.cases(Fixtures.upload))
    func upload(_ c: FixtureCase) async throws {
        let userId = Fixtures.upload["user_id"] as! String
        for row in c.rows { try await store.save(Fixtures.localItem(row)) }
        let sentRow = c.rows.first!
        let sent = try #require(try await store.item(id: sentRow["id"] as! String))

        if let edit = c["edit_during_flight"] as? [String: Any] {
            try await store.save(Fixtures.localItem(sentRow.merging(edit) { $1 }))
        }

        var raw = c["response"] as! [String: Any]
        if let item = raw["item"] as? [String: Any] { raw["item"] = Fixtures.remoteRow(item) }
        let response = try Fixtures.decode(UploadResponse.self, raw)

        if c["error"] as? String == "format" {
            await #expect(throws: SyncError.self) {
                _ = try await applyUploadResponse(store: store, userId: userId, sent: sent, response: response)
            }
        } else {
            let requeue = try await applyUploadResponse(store: store, userId: userId, sent: sent, response: response)
            #expect(requeue == (c["requeue"] as! Bool))
        }
        try await expectLocalRows(
            store,
            c["local_after"] as! [[String: Any]],
            knownIds: Set(c.rows.map { $0["id"] as! String })
        )
    }

    @Test("payload", arguments: Fixtures.cases(Fixtures.payload))
    func payload(_ c: FixtureCase) throws {
        let item = Fixtures.localItem(c["local"] as! [String: Any])
        let data = try JSONEncoder().encode(SyncItemParams(item))
        let sent = try JSONSerialization.jsonObject(with: data) as! [String: Any]

        #expect(normalized(sent["p_item"] as! [String: Any]) == normalized(c["p_item"] as! [String: Any]))
        #expect((sent["p_expected_revision"] as? NSNumber) == (c["p_expected_revision"] as? NSNumber))
        #expect(sent["p_expected_revision"] is NSNull == c["p_expected_revision"] is NSNull)
    }

    /// Timestamps compared as instants; everything else as JSON values.
    private func normalized(_ object: [String: Any]) -> NSDictionary {
        let timeKeys: Set = ["created_at", "updated_at", "deleted_at", "archived_at"]
        var result = [String: Any]()
        for (key, value) in object {
            if timeKeys.contains(key), let text = value as? String {
                result[key] = Timestamp.millis(try! Timestamp.parse(text))
            } else {
                result[key] = value
            }
        }
        return result as NSDictionary
    }
}

/// Hands out fixture pages in order, then empty pages.
actor PageFeed {
    private var pages: [[ItemChange]]
    init(_ pages: [[ItemChange]]) { self.pages = pages }
    func next() -> [ItemChange] { pages.isEmpty ? [] : pages.removeFirst() }
}
