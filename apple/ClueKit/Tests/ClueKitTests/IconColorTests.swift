import Foundation
import Testing
@testable import ClueKit

@Suite("Icon colors")
struct IconColorTests {
    let t0 = Date(timeIntervalSince1970: 1_795_348_800)
    let t1 = Date(timeIntervalSince1970: 1_795_352_400)

    @Test func unknownAndMissingValuesReadAsBlue() {
        #expect(IconColor(stored: nil) == .grey)
        #expect(IconColor(stored: "magenta") == .grey)
        #expect(IconColor(stored: "grey") == .grey)
        #expect(IconColor(stored: "blue") == .blue)
        #expect(IconColor(stored: "green") == .green)
        #expect(IconColor.grey.stored == nil)
        #expect(IconColor.blue.stored == "blue")
        #expect(IconColor.purple.stored == "purple")
        #expect(IconColor.yellow.name == "Yellow")
    }

    @Test func databaseKeepsTheColorAndRecoloringQueuesAnUpload() async throws {
        let store = ItemStore(try ClueDatabase.inMemory())
        let note = Item(userId: "u1", title: "Locker", content: "1234", iconColor: "red",
                        createdAt: t0, updatedAt: t0, serverRevision: 3, syncStatus: .synced)
        try await store.save(note)
        #expect(try await store.item(id: note.id)?.color == .red)

        try await store.setIconColor(id: note.id, userId: "u1", color: .green, now: t1)
        let saved = try #require(try await store.item(id: note.id))
        #expect(saved.iconColor == "green")
        #expect(saved.updatedAt == t1)
        #expect(saved.syncStatus == .pendingUpdate)
    }

    @Test func payloadAlwaysSendsTheColorExceptForDeletes() throws {
        func payload(_ item: Item) throws -> [String: Any] {
            let data = try JSONEncoder().encode(SyncItemParams(item))
            let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
            return try #require(json?["p_item"] as? [String: Any])
        }
        var note = Item(userId: "u1", title: "", content: "", createdAt: t0, updatedAt: t0, syncStatus: .pendingInsert)
        #expect(try payload(note)["icon_color"] is NSNull)
        note.color = .purple
        #expect(try payload(note)["icon_color"] as? String == "purple")
        note.deletedAt = t1
        #expect(try payload(note)["icon_color"] == nil)
    }

    @Test func remoteRowsReadTheColor() throws {
        let row = """
            {"id":"n1","user_id":"u1","title":"","content":"","icon":"key","icon_color":"yellow",
             "is_pinned":false,"show_in_menu_bar":true,"show_archived_in_menu_bar":false,
             "created_at":"2026-12-05T10:00:00Z","updated_at":"2026-12-05T10:00:00Z",
             "deleted_at":null,"archived_at":null,"revision":1}
            """
        let item = try JSONDecoder().decode(RemoteItem.self, from: Data(row.utf8)).item
        #expect(item.color == .yellow)
        let old = row.replacingOccurrences(of: "\"icon_color\":\"yellow\",", with: "")
        #expect(try JSONDecoder().decode(RemoteItem.self, from: Data(old.utf8)).item.color == .grey)
    }

    @Test func backupWritesOnlyNonBlueColors() throws {
        let notes = [
            Item(userId: nil, title: "a", content: "", iconColor: "green", createdAt: t0, updatedAt: t0, syncStatus: .synced),
            Item(userId: nil, title: "b", content: "", createdAt: t0, updatedAt: t0, syncStatus: .synced),
        ]
        let data = try NoteBackup.encode(notes, exportedAt: t1)
        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        let written = try #require(json?["notes"] as? [[String: Any]])
        #expect(written[0]["icon_color"] as? String == "green")
        #expect(written[1]["icon_color"] == nil)
        let restored = try NoteBackup.decode(data, userId: nil)
        #expect(restored.map(\.color) == [.green, .grey])
    }

    @Test func homeListFiltersAndCountsByColor() async throws {
        let store = ItemStore(try ClueDatabase.inMemory())
        let notes = [
            Item(userId: nil, title: "Locker", content: "", icon: "key", iconColor: "yellow", createdAt: t0, updatedAt: t0, syncStatus: .synced),
            Item(userId: nil, title: "Door", content: "", icon: "key", createdAt: t0, updatedAt: t1, syncStatus: .synced),
            Item(userId: nil, title: "Card", content: "", icon: "creditCard", iconColor: "red", createdAt: t0, updatedAt: t0, syncStatus: .synced),
            Item(userId: nil, title: "Odd", content: "", iconColor: "magenta", createdAt: t0, updatedAt: t0, syncStatus: .synced),
        ]
        for note in notes { try await store.save(note) }
        let (yellowKeys, blue, counts) = try await store.writer.read { db in
            (try Item.notePage(userId: nil, category: "key", color: .yellow, limit: 10).fetchAll(db).map(\.title),
             try Item.notePage(userId: nil, color: .grey, limit: 10).fetchAll(db).map(\.title).sorted(),
             try Item.categoryCounts(db, userId: nil))
        }
        #expect(yellowKeys == ["Locker"])
        #expect(blue == ["Door", "Odd"])  // unknown colors count as grey
        let key = try #require(counts.first { $0.category == "key" })
        #expect(key.count == 2)
        #expect(key.count(in: .yellow) == 1)
        #expect(key.count(in: .red) == 0)
        #expect(key.color == .grey)  // the most recently edited key note
    }
}
