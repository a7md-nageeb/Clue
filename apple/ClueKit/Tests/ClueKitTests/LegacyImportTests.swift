import Foundation
import GRDB
import Testing
@testable import ClueKit

@Suite("Legacy import")
struct LegacyImportTests {
    let t0 = Date(timeIntervalSince1970: 1_795_348_800) // 2026-11-22 12:00 UTC
    let t1 = Date(timeIntervalSince1970: 1_795_352_400) // 13:00

    /// A scratch copy of a legacy database, so tests can rename it.
    func scratchCopy(of source: URL) throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appending(path: "clue-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let target = dir.appending(path: "db.sqlite")
        try FileManager.default.copyItem(at: source, to: target)
        return target
    }

    @Test func importsEveryRowFromTheFlutterDatabase() async throws {
        let legacy = try scratchCopy(of: Fixtures.directory.appending(path: "legacy-drift-v9.sqlite"))
        let store = ItemStore(try ClueDatabase.inMemory())

        let result = try await LegacyDatabaseImport.run(from: legacy, into: store)
        #expect(result == .init(notes: 6, checkpoints: 1))

        let synced = try #require(try await store.item(id: "synced"))
        #expect(synced.userId == "u1")
        #expect(synced.icon == "cart")
        #expect(synced.isPinned)
        #expect(synced.serverRevision == 3)
        #expect(synced.syncStatus == .synced)
        #expect(synced.createdAt == t0)

        let edit = try #require(try await store.item(id: "pending-edit"))
        #expect(edit.content == "Unsynced text")
        #expect(edit.updatedAt == t1)
        #expect(edit.syncStatus == .pendingUpdate)
        #expect(edit.serverRevision == 2)

        let insert = try #require(try await store.item(id: "pending-insert"))
        #expect(insert.serverRevision == nil)
        #expect(insert.syncStatus == .pendingInsert)

        let delete = try #require(try await store.item(id: "pending-delete"))
        #expect(delete.deletedAt == t1)
        #expect(delete.syncStatus == .pendingDelete)

        let archived = try #require(try await store.item(id: "archived"))
        #expect(archived.archivedAt == t1)
        #expect(archived.showArchivedInMenuBar)
        #expect(!archived.showInMenuBar)

        let guest = try #require(try await store.item(id: "guest"))
        #expect(guest.userId == nil)
        #expect(guest.title == "ملاحظة")
        #expect(guest.content == "Ünïcode")

        #expect(try await store.syncCursor(userId: "u1") == 42)
        #expect(try await store.pendingCount(userId: "u1") == 3)

        let search = try await store.writer.read { db in
            try Item.notePage(userId: nil, search: "üNÏ", limit: 10).fetchAll(db)
        }
        #expect(search.map(\.id) == ["guest"])

        // The old file is kept under a new name, not deleted.
        #expect(!FileManager.default.fileExists(atPath: legacy.path))
        #expect(FileManager.default.fileExists(atPath: legacy.path + ".imported"))
    }

    @Test func runsOnlyOnce() async throws {
        let source = Fixtures.directory.appending(path: "legacy-drift-v9.sqlite")
        let store = ItemStore(try ClueDatabase.inMemory())
        _ = try await LegacyDatabaseImport.run(from: scratchCopy(of: source), into: store)

        var edited = try #require(try await store.item(id: "synced"))
        edited.title = "Edited after import"
        try await store.save(edited)

        // A second copy turning up (e.g. restored from a backup) is ignored.
        let again = try scratchCopy(of: source)
        #expect(try await LegacyDatabaseImport.run(from: again, into: store) == nil)
        #expect(try await store.item(id: "synced")?.title == "Edited after import")
    }

    @Test func nothingToImport() async throws {
        let store = ItemStore(try ClueDatabase.inMemory())
        let missing = FileManager.default.temporaryDirectory.appending(path: "no-such-\(UUID().uuidString).sqlite")
        #expect(try await LegacyDatabaseImport.run(from: missing, into: store) == nil)
    }

    /// A device that skipped updates may still have schema 4: no revision,
    /// no checkpoints, no search columns, and possibly guest tombstones.
    @Test func importsAnOlderSchema() async throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: "clue-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let legacy = dir.appending(path: "db.sqlite")
        let old = try DatabaseQueue(path: legacy.path)
        try await old.write { db in
            try db.execute(sql: """
                CREATE TABLE items (
                  id TEXT NOT NULL PRIMARY KEY, user_id TEXT, title TEXT NOT NULL,
                  content TEXT NOT NULL, icon TEXT, is_pinned INTEGER NOT NULL DEFAULT 0,
                  show_in_menu_bar INTEGER NOT NULL DEFAULT 1, created_at INTEGER NOT NULL,
                  updated_at INTEGER NOT NULL, deleted_at INTEGER, archived_at INTEGER,
                  show_archived_in_menu_bar INTEGER NOT NULL DEFAULT 0, sync_status TEXT NOT NULL
                );
                INSERT INTO items VALUES ('a', 'u1', 'Old', 'x', NULL, 0, 1, 1795348800, 1795348800, NULL, NULL, 0, 'synced');
                INSERT INTO items VALUES ('g', NULL, 'Gone', '', NULL, 0, 1, 1795348800, 1795348800, 1795352400, NULL, 0, 'pending_delete');
                PRAGMA user_version = 4;
                """)
        }
        try old.close()

        let store = ItemStore(try ClueDatabase.inMemory())
        let result = try await LegacyDatabaseImport.run(from: legacy, into: store)
        #expect(result == .init(notes: 1, checkpoints: 0))
        let note = try #require(try await store.item(id: "a"))
        #expect(note.serverRevision == nil)
        #expect(note.createdAt == t0)
        #expect(try await store.item(id: "g") == nil)
    }
}

@Suite("Legacy preferences")
struct LegacyPreferencesTests {
    @Test func readsFlutterKeysAndSession() throws {
        let suite = "clue-test-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        defaults.set(2, forKey: "flutter.theme_mode")
        defaults.set(true, forKey: "flutter.biometrics_enabled")
        defaults.set(3, forKey: "flutter.note_text_size_index")
        defaults.set(false, forKey: "flutter.toast_from_bottom")
        defaults.set(true, forKey: "flutter.menuBarOnlyPrefsKey")
        defaults.set(Int64(1_795_348_800_000), forKey: "flutter.last_synced_at.u1")
        defaults.set(#"{"access_token":"a","refresh_token":"r-123","user":{"id":"u1"}}"#,
                     forKey: "flutter.sb-abcdef-auth-token")
        defaults.set("unrelated", forKey: "other")

        let prefs = LegacyPreferences.read(from: defaults, supabaseURL: URL(string: "https://abcdef.supabase.co")!)
        #expect(prefs.themeMode == .dark)
        #expect(prefs.biometricsEnabled == true)
        #expect(prefs.noteTextSizeIndex == 3)
        #expect(prefs.toastFromBottom == false)
        #expect(prefs.menuBarOnly == true)
        #expect(prefs.guestMode == nil)
        #expect(prefs.lastSyncedAt["u1"] == Date(timeIntervalSince1970: 1_795_348_800))
        #expect(prefs.refreshToken == "r-123")

        LegacyPreferences.removeAll(from: defaults)
        #expect(defaults.object(forKey: "flutter.sb-abcdef-auth-token") == nil)
        #expect(defaults.string(forKey: "other") == "unrelated")
        #expect(LegacyPreferences.read(from: defaults, supabaseURL: URL(string: "https://abcdef.supabase.co")!).isEmpty)
    }
}
