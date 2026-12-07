import Foundation

/// One pulled row and its position in the account's change feed.
public struct ItemChange: Sendable {
    public var cursor: Int64
    public var item: Item
    /// The row had no `icon_color` (a server without colors): keep the local color.
    public var keepsLocalColor: Bool

    public init(cursor: Int64, item: Item, keepsLocalColor: Bool = false) {
        self.cursor = cursor
        self.item = item
        self.keepsLocalColor = keepsLocalColor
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
/// page comes back empty or the account changes. Returns true when colored
/// notes were queued to upload again (see `ItemStore.requeueColorsOnce`).
@discardableResult
public func downloadItemChanges(
    store: ItemStore,
    userId: String,
    fetchPage: @Sendable (_ after: Int64) async throws -> [ItemChange],
    isCurrentAccount: @Sendable () async -> Bool
) async throws -> Bool {
    var cursor = try await store.syncCursor(userId: userId)
    var requeued = false
    while await isCurrentAccount() {
        let page = try await fetchPage(cursor)
        guard !page.isEmpty, await isCurrentAccount() else { return requeued }

        var next = cursor
        for change in page {
            guard change.cursor > next, change.item.userId == userId, change.item.serverRevision != nil else {
                throw SyncError.format("Unexpected sync page")
            }
            next = change.cursor
        }
        try await store.applySyncPage(userId: userId, cursor: next, remoteItems: page.map(\.item),
            keepingLocalColor: Set(page.filter(\.keepsLocalColor).map(\.item.id)))
        cursor = next
        if page.contains(where: { !$0.keepsLocalColor }), try await store.requeueColorsOnce(userId: userId) {
            requeued = true
        }
    }
    return requeued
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
    let remote = response.item?.item(keepingColorOf: sent)
    if let remote, remote.id != sent.id || remote.userId != userId {
        throw SyncError.format("Sync returned an unexpected note")
    }

    switch (response.outcome, remote) {
    case ("saved", let remote?):
        try await store.acknowledgeUpload(sent: sent, remote: remote)
        // The first save the server answers with a color: upload the rest.
        if response.item?.hasIconColor == true, try await store.requeueColorsOnce(userId: userId) {
            return true
        }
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
