import Foundation
import Testing
@testable import ClueKit

@Suite("Note backup")
struct NoteBackupTests {
    let t0 = Date(timeIntervalSince1970: 1_795_348_800)
    let t1 = Date(timeIntervalSince1970: 1_795_352_400)

    @Test func readsABackupExportedByTheFlutterApp() throws {
        let data = try Data(contentsOf: Fixtures.directory.appending(path: "backup-v1.json"))
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let notes = try NoteBackup.decode(data, userId: "u9", now: now)

        // The Flutter export leaves out deleted notes and other accounts.
        #expect(notes.map(\.title) == ["Title synced", "Title pending-edit", "Title pending-insert", "Title archived"])
        let synced = notes[0]
        #expect(synced.icon == "cart")
        #expect(synced.isPinned)
        #expect(synced.createdAt == t0)
        #expect(synced.userId == "u9")
        #expect(synced.updatedAt == Timestamp.normalized(now))
        #expect(synced.syncStatus == .pendingInsert)
        #expect(synced.serverRevision == nil)
        #expect(notes[1].content == "Unsynced text")
        #expect(notes[3].archivedAt == t1)
        #expect(notes[3].showArchivedInMenuBar)
        #expect(Set(notes.map(\.id)).count == 4)
    }

    @Test func guestRestoreDoesNotQueueUploads() throws {
        let data = try Data(contentsOf: Fixtures.directory.appending(path: "backup-v1.json"))
        let notes = try NoteBackup.decode(data, userId: nil)
        #expect(notes.allSatisfy { $0.userId == nil && $0.syncStatus == .synced })
    }

    @Test func roundTripKeepsEveryField() async throws {
        let original = [
            Item(userId: "u1", title: "ملاحظة", content: "Private\nline two", icon: "key", isPinned: true,
                 showInMenuBar: false, showArchivedInMenuBar: true, createdAt: t0, updatedAt: t1,
                 archivedAt: t1, serverRevision: 7, syncStatus: .synced),
            Item(userId: "u1", title: "", content: "", createdAt: t1, updatedAt: t1, syncStatus: .pendingUpdate),
        ]
        let data = try NoteBackup.encode(original, exportedAt: t1)
        let json = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(json["format"] as? String == "clue-notes")
        #expect(json["version"] as? Int == 1)
        let first = try #require((json["notes"] as? [[String: Any]])?.last)
        #expect(first["icon"] is NSNull)        // explicit null, as Flutter writes it
        #expect(first["archived_at"] is NSNull)

        let restored = try NoteBackup.decode(data, userId: "u1")
        for (a, b) in zip(original, restored) {
            #expect(a.title == b.title)
            #expect(a.content == b.content)
            #expect(a.icon == b.icon)
            #expect(a.isPinned == b.isPinned)
            #expect(a.showInMenuBar == b.showInMenuBar)
            #expect(a.showArchivedInMenuBar == b.showArchivedInMenuBar)
            #expect(a.createdAt == b.createdAt)
            #expect(a.archivedAt == b.archivedAt)
            #expect(a.id != b.id)
        }

        // Restoring inserts new notes next to the originals.
        let store = ItemStore(try ClueDatabase.inMemory())
        for note in original { try await store.save(note) }
        try await store.insertBackup(restored)
        let count = try await store.writer.read { db in try Item.fetchCount(db) }
        #expect(count == 4)
    }

    @Test func rejectsOtherFiles() throws {
        #expect(throws: NoteBackup.Failure.unsupportedFormat) {
            try NoteBackup.decode(Data("not json".utf8), userId: nil)
        }
        #expect(throws: NoteBackup.Failure.unsupportedFormat) {
            try NoteBackup.decode(Data(#"{"format":"clue-notes","version":2,"notes":[]}"#.utf8), userId: nil)
        }
        let bad = #"{"format":"clue-notes","version":1,"notes":[{"title":"ok","content":"","icon":null,"pinned":false,"show_in_menu_bar":true,"show_archived_in_menu_bar":false,"created_at":"2026-11-22T12:00:00Z","archived_at":null},{"title":3}]}"#
        #expect(throws: NoteBackup.Failure.invalidNote(index: 1)) {
            try NoteBackup.decode(Data(bad.utf8), userId: nil)
        }
    }
}
