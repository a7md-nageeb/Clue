import Foundation

/// One pulled row and its position in the account's change feed.
public struct ItemChange: Sendable {
    public var cursor: Int64
    public var item: Item

    public init(cursor: Int64, item: Item) {
        self.cursor = cursor
        self.item = item
    }
}

/// The local version of a note that lost a conflict, saved as a new note so
/// no text is lost.
public func makeConflictCopy(of item: Item, now: Date = Date(), id: String = UUID().uuidString.lowercased()) -> Item {
    let label = item.deletedAt == nil ? "Conflict copy" : "Delete conflict"
    let title = item.title.trimmingCharacters(in: .whitespacesAndNewlines)
    var copy = item
    copy.id = id
    copy.title = title.isEmpty ? label : "\(label) — \(title)"
    copy.createdAt = now
    copy.showInMenuBar = false
    copy.showArchivedInMenuBar = false
    copy.deletedAt = nil
    copy.archivedAt = nil
    copy.serverRevision = nil
    copy.syncStatus = .pendingInsert
    return copy
}

/// Pulls every change after the stored checkpoint, a page at a time, until a
/// page comes back empty or the account changes.
public func downloadItemChanges(
    store: ItemStore,
    userId: String,
    fetchPage: @Sendable (_ after: Int64) async throws -> [ItemChange],
    isCurrentAccount: @Sendable () async -> Bool
) async throws {
    var cursor = try await store.syncCursor(userId: userId)
    while await isCurrentAccount() {
        let page = try await fetchPage(cursor)
        guard !page.isEmpty, await isCurrentAccount() else { return }

        var next = cursor
        for change in page {
            guard change.cursor > next, change.item.userId == userId, change.item.serverRevision != nil else {
                throw SyncError.format("Unexpected sync page")
            }
            next = change.cursor
        }
        try await store.applySyncPage(userId: userId, cursor: next, remoteItems: page.map(\.item))
        cursor = next
    }
}

/// Applies the `sync_item` response for one uploaded note. Returns true when
/// a conflict copy was saved and another sync pass should upload it.
public func applyUploadResponse(
    store: ItemStore,
    userId: String,
    sent: Item,
    response: UploadResponse,
    now: Date = Date()
) async throws -> Bool {
    let remote = response.item?.item
    if let remote, remote.id != sent.id || remote.userId != userId {
        throw SyncError.format("Sync returned an unexpected note")
    }

    switch (response.outcome, remote) {
    case ("saved", let remote?):
        try await store.acknowledgeUpload(sent: sent, remote: remote)
        return false
    case ("conflict", .some), ("missing", _):
        let needsCopy = !(sent.isDeletion && (remote == nil || remote?.deletedAt != nil))
        let applied = try await store.applySyncResult(
            id: sent.id,
            expected: sent,
            replacement: remote,
            conflictCopy: needsCopy ? makeConflictCopy(of: sent, now: now) : nil
        )
        return needsCopy && applied
    default:
        throw SyncError.format("Unexpected item sync response")
    }
}
