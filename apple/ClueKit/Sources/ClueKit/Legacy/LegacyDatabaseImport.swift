import Foundation
import GRDB

/// Copies the Flutter app's Drift database into the native one on first
/// launch. See docs/native-migration/local-state.md.
///
/// Every row is copied as it is, including guest notes, pending edits,
/// pending deletes and tombstones, along with each account's checkpoint.
/// Works with older schema versions too, in case a device skipped updates.
public enum LegacyDatabaseImport {
    public struct Result: Sendable, Equatable {
        public var notes: Int
        public var checkpoints: Int
    }

    static let doneKey = "legacy_drift_import"

    /// Where the Flutter app kept `db.sqlite` on this platform.
    public static var defaultLocation: URL? {
        // path_provider's getApplicationDocumentsDirectory(): the app's
        // Documents folder on iOS, and ~/Documents for the unsandboxed
        // macOS release build.
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first?
            .appending(path: "db.sqlite")
    }

    /// Imports `legacyURL` into `store` unless that already happened. Returns
    /// nil when there was nothing to do. On success the old file is renamed
    /// to `db.sqlite.imported` rather than deleted.
    @discardableResult
    public static func run(from legacyURL: URL, into store: ItemStore) async throws -> Result? {
        let files = FileManager.default
        guard files.fileExists(atPath: legacyURL.path) else { return nil }
        if try await alreadyImported(store) {
            try? retire(legacyURL)
            return nil
        }

        // Read a copy, with its WAL files, so the original is never touched.
        let scratch = files.temporaryDirectory.appending(path: "clue-legacy-\(UUID().uuidString)")
        try files.createDirectory(at: scratch, withIntermediateDirectories: true)
        defer { try? files.removeItem(at: scratch) }
        let copy = scratch.appending(path: "db.sqlite")
        for suffix in ["", "-wal", "-shm"] {
            let source = URL(filePath: legacyURL.path + suffix)
            if files.fileExists(atPath: source.path) {
                try files.copyItem(at: source, to: URL(filePath: copy.path + suffix))
            }
        }

        let (notes, checkpoints) = try await read(copy)

        try await store.writer.write { db in
            if try String.fetchOne(db, sql: "SELECT value FROM app_meta WHERE key = ?", arguments: [doneKey]) != nil {
                return
            }
            for note in notes {
                try note.insert(db, onConflict: .ignore)
            }
            for (userId, cursor) in checkpoints {
                try db.execute(
                    sql: "INSERT OR IGNORE INTO item_sync_checkpoints (user_id, cursor) VALUES (?, ?)",
                    arguments: [userId, cursor]
                )
            }
            try db.execute(
                sql: "INSERT INTO app_meta (key, value) VALUES (?, ?)",
                arguments: [doneKey, Timestamp.format(Date())]
            )
        }
        try? retire(legacyURL)
        return Result(notes: notes.count, checkpoints: checkpoints.count)
    }

    static func alreadyImported(_ store: ItemStore) async throws -> Bool {
        try await store.writer.read { db in
            try String.fetchOne(db, sql: "SELECT value FROM app_meta WHERE key = ?", arguments: [doneKey]) != nil
        }
    }

    private static func retire(_ url: URL) throws {
        let files = FileManager.default
        for suffix in ["", "-wal", "-shm"] {
            let source = URL(filePath: url.path + suffix)
            guard files.fileExists(atPath: source.path) else { continue }
            let target = URL(filePath: url.path + ".imported" + suffix)
            try? files.removeItem(at: target)
            try files.moveItem(at: source, to: target)
        }
    }

    private static func read(_ url: URL) async throws -> ([Item], [(String, Int64)]) {
        let legacy = try DatabaseQueue(path: url.path)
        defer { try? legacy.close() }
        return try await legacy.read { db in
            guard try db.tableExists("items") else { return ([], []) }
            let columns = Set(try db.columns(in: "items").map(\.name))

            var notes: [Item] = []
            for row in try Row.fetchAll(db, sql: "SELECT * FROM items") {
                let userId: String? = row["user_id"]
                let deletedAt = try time(row["deleted_at"])
                let rawStatus: String = row["sync_status"]
                let status = ItemSyncStatus(rawValue: rawStatus) ?? .pendingUpdate

                // Flutter schema 7 dropped guest tombstones; a device that
                // never ran it may still have some.
                if userId == nil, deletedAt != nil || status == .pendingDelete { continue }

                notes.append(Item(
                    id: row["id"],
                    userId: userId,
                    title: row["title"],
                    content: row["content"],
                    icon: row["icon"],
                    isPinned: row["is_pinned"],
                    showInMenuBar: columns.contains("show_in_menu_bar") ? row["show_in_menu_bar"] : true,
                    showArchivedInMenuBar: columns.contains("show_archived_in_menu_bar") ? row["show_archived_in_menu_bar"] : false,
                    createdAt: try time(row["created_at"]) ?? Date(),
                    updatedAt: try time(row["updated_at"]) ?? Date(),
                    deletedAt: deletedAt,
                    archivedAt: columns.contains("archived_at") ? try time(row["archived_at"]) : nil,
                    serverRevision: columns.contains("server_revision") ? row["server_revision"] : nil,
                    syncStatus: status
                ))
            }

            var checkpoints: [(String, Int64)] = []
            if try db.tableExists("item_sync_checkpoints") {
                for row in try Row.fetchAll(db, sql: "SELECT user_id, cursor FROM item_sync_checkpoints") {
                    checkpoints.append((row["user_id"], row["cursor"]))
                }
            }
            return (notes, checkpoints)
        }
    }

    /// Drift stores DateTime as Unix seconds by default. Text is accepted in
    /// case a build ever switched to ISO-8601 storage.
    private static func time(_ value: DatabaseValue) throws -> Date? {
        switch value.storage {
        case .null: nil
        case .int64(let seconds): Date(timeIntervalSince1970: TimeInterval(seconds))
        case .double(let seconds): Date(timeIntervalSince1970: seconds)
        case .string(let text): try Timestamp.parse(text)
        case .blob: throw DatabaseError(message: "Unexpected timestamp")
        }
    }
}
