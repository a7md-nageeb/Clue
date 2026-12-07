import Foundation
import GRDB

/// Reads and writes notes. Each method runs in one transaction, so a check
/// and the write that depends on it can't be split by another writer.
public final class ItemStore: Sendable {
    public let writer: any DatabaseWriter

    public init(_ writer: any DatabaseWriter) {
        self.writer = writer
    }

    // MARK: Local edits

    /// Inserts or fully replaces a note, nulls included.
    public func save(_ item: Item) async throws {
        try await writer.write { db in try item.upsert(db) }
    }

    public func item(id: String) async throws -> Item? {
        try await writer.read { db in try Item.fetchOne(db, key: id) }
    }

    /// Changes one of `userId`'s notes and queues it for upload, like the
    /// Flutter app's `_editItem`. Deleted notes and other accounts' notes
    /// are left alone.
    public func edit(
        id: String,
        userId: String?,
        now: Date = Date(),
        _ change: @escaping @Sendable (inout Item) -> Void
    ) async throws {
        try await writer.write { db in
            guard var item = try Item.fetchOne(db, key: id),
                  item.userId == userId, item.deletedAt == nil
            else { return }
            change(&item)
            item.updatedAt = now
            if userId == nil {
                item.syncStatus = .synced
            } else if item.syncStatus != .pendingInsert {
                item.syncStatus = .pendingUpdate
            }
            try item.upsert(db)
        }
    }

    /// Archives or restores a note. Archiving also takes it off the menu bar.
    public func setArchived(id: String, userId: String?, archived: Bool, now: Date = Date()) async throws {
        try await edit(id: id, userId: userId, now: now) { item in
            item.archivedAt = archived ? now : nil
            if archived { item.showArchivedInMenuBar = false }
        }
    }

    /// Recolors a note's icon. It's an edit like any other, so it syncs.
    public func setIconColor(id: String, userId: String?, color: IconColor, now: Date = Date()) async throws {
        try await edit(id: id, userId: userId, now: now) { item in item.color = color }
    }

    /// Soft delete: the content stays on the device until the server
    /// acknowledges, so undo can bring it back.
    public func softDelete(id: String, now: Date = Date()) async throws {
        let millis = Timestamp.millis(now)
        try await writer.write { db in
            try db.execute(
                sql: """
                    UPDATE items SET deleted_at = ?, updated_at = ?, sync_status = 'pending_delete'
                    WHERE id = ?
                    """,
                arguments: [millis, millis, id]
            )
        }
    }

    /// Guest notes never reach the server, so they are removed outright.
    public func deleteGuestItem(id: String) async throws {
        _ = try await writer.write { db in
            try Item.filter(Item.Columns.id == id && Item.Columns.userId == nil).deleteAll(db)
        }
    }

    /// Undo for a delete, using the note as it was shown before deleting.
    public func restoreDeleted(_ original: Item, userId: String?, now: Date = Date()) async throws {
        try await writer.write { db in
            guard original.userId == userId else { return }
            let current = try Item.fetchOne(db, key: original.id)
            if let current, current.userId != userId || current.deletedAt == nil { return }

            // An acknowledged tombstone keeps only metadata, including the
            // latest revision; the content comes from the original.
            var restored = original
            restored.deletedAt = nil
            restored.serverRevision = current?.serverRevision ?? original.serverRevision
            restored.updatedAt = now
            restored.syncStatus = userId == nil ? .synced : .pendingUpdate
            try restored.upsert(db)
        }
    }

    /// Moves guest notes into an account. Returns how many moved.
    public func importGuestItems(_ ids: Set<String>, into userId: String, now: Date = Date()) async throws -> Int {
        let millis = Timestamp.millis(now)
        return try await writer.write { db in
            var imported = 0
            for id in ids {
                try db.execute(
                    sql: """
                        UPDATE items SET user_id = ?, updated_at = ?, sync_status = 'pending_insert'
                        WHERE id = ? AND user_id IS NULL AND deleted_at IS NULL
                          AND sync_status != 'pending_delete'
                        """,
                    arguments: [userId, millis, id]
                )
                imported += db.changesCount
            }
            return imported
        }
    }

    /// Inserts restored backup notes. Never replaces an existing note.
    public func insertBackup(_ notes: [Item]) async throws {
        try await writer.write { db in
            for note in notes { try note.insert(db) }
        }
    }

    // MARK: Accounts

    public func pendingItems(userId: String) async throws -> [Item] {
        try await writer.read { db in try Item.pending(userId: userId).fetchAll(db) }
    }

    public func pendingCount(userId: String) async throws -> Int {
        try await writer.read { db in try Item.pending(userId: userId).fetchCount(db) }
    }

    /// Removes an account's notes and checkpoint on sign-out. Refuses, and
    /// returns false, if more notes are pending than the user approved.
    public func removeLocalAccountData(userId: String, approvedPending: Int) async throws -> Bool {
        try await writer.write { db in
            if try Item.pending(userId: userId).fetchCount(db) > approvedPending { return false }
            try Item.filter(Item.Columns.userId == userId).deleteAll(db)
            try db.execute(sql: "DELETE FROM item_sync_checkpoints WHERE user_id = ?", arguments: [userId])
            return true
        }
    }

    // MARK: Sync

    public func syncCursor(userId: String) async throws -> Int64 {
        try await writer.read { db in try Self.cursor(db, userId: userId) }
    }

    /// Once per account, the first time the server is seen storing colors:
    /// colored notes that synced while it ignored them are queued to upload
    /// again, so other devices get their colors. Returns whether any were queued.
    public func requeueColorsOnce(userId: String) async throws -> Bool {
        try await writer.write { db in
            let key = "icon_colors_uploaded.\(userId)"
            if try String.fetchOne(db, sql: "SELECT value FROM app_meta WHERE key = ?", arguments: [key]) != nil {
                return false
            }
            try db.execute(sql: "INSERT INTO app_meta (key, value) VALUES (?, '1')", arguments: [key])
            try db.execute(
                sql: """
                    UPDATE items SET sync_status = 'pending_update'
                    WHERE user_id = ? AND sync_status = 'synced' AND deleted_at IS NULL AND icon_color IS NOT NULL
                    """,
                arguments: [userId]
            )
            return db.changesCount > 0
        }
    }

    static func cursor(_ db: Database, userId: String) throws -> Int64 {
        try Int64.fetchOne(
            db,
            sql: "SELECT cursor FROM item_sync_checkpoints WHERE user_id = ?",
            arguments: [userId]
        ) ?? 0
    }

    func setCursor(_ cursor: Int64, userId: String) async throws {
        try await writer.write { db in try Self.setCursor(db, cursor, userId: userId) }
    }

    static func setCursor(_ db: Database, _ cursor: Int64, userId: String) throws {
        try db.execute(
            sql: """
                INSERT INTO item_sync_checkpoints (user_id, cursor) VALUES (?, ?)
                ON CONFLICT (user_id) DO UPDATE SET cursor = excluded.cursor
                """,
            arguments: [userId, cursor]
        )
    }

    /// Applies one pulled page and moves the checkpoint to `cursor`.
    /// Does nothing if the checkpoint is already at or past `cursor`.
    public func applySyncPage(
        userId: String, cursor: Int64, remoteItems: [Item], keepingLocalColor: Set<String> = []
    ) async throws {
        try await writer.write { db in
            guard cursor > (try Self.cursor(db, userId: userId)) else { return }

            for remote in remoteItems {
                if let local = try Item.fetchOne(db, key: remote.id) {
                    // Pending notes keep their original revision. The next
                    // upload checks it against the server, deletions included.
                    let isNewer = local.serverRevision.map { (remote.serverRevision ?? 0) > $0 } ?? true
                    if local.userId == userId, local.syncStatus == .synced, isNewer {
                        var remote = remote
                        if keepingLocalColor.contains(remote.id) { remote.iconColor = local.iconColor }
                        try remote.upsert(db)
                    }
                } else if remote.deletedAt == nil {
                    try remote.upsert(db)
                }
            }
            try Self.setCursor(db, cursor, userId: userId)
        }
    }

    /// Applies a conflict or missing response, only while the note is still
    /// exactly as it was sent. Returns whether it applied.
    public func applySyncResult(
        id: String,
        expected: Item?,
        replacement: Item?,
        conflictCopy: Item?
    ) async throws -> Bool {
        try await writer.write { db in
            guard try Item.fetchOne(db, key: id) == expected else { return false }
            if let replacement {
                try replacement.upsert(db)
            } else {
                try Item.deleteOne(db, key: id)
            }
            if let conflictCopy { try conflictCopy.insert(db) }
            return true
        }
    }

    /// Records a saved upload. A newer local edit stays pending but moves
    /// onto the revision that was just saved.
    public func acknowledgeUpload(sent: Item, remote: Item) async throws {
        try await writer.write { db in
            guard var current = try Item.fetchOne(db, key: sent.id),
                  current.userId == sent.userId,
                  current.serverRevision == sent.serverRevision
            else { return }
            if current == sent {
                try remote.upsert(db)
            } else {
                current.serverRevision = remote.serverRevision
                try current.upsert(db)
            }
        }
    }
}
