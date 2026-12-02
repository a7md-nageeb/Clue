import Foundation
import GRDB

/// The lists the app shows. All of them are scoped to one account, or to
/// guest notes when `userId` is nil, and hide deleted notes.
extension Item {
    static func owned(by userId: String?) -> QueryInterfaceRequest<Item> {
        Item.filter(Columns.userId == userId)
    }

    static func pending(userId: String) -> QueryInterfaceRequest<Item> {
        Item.filter(Columns.userId == userId && Columns.syncStatus != ItemSyncStatus.synced.rawValue)
    }

    /// Home list: pinned first, then newest. `search` matches title or
    /// content, ignoring case. `category` matches `Item.category`.
    public static func notePage(
        userId: String?,
        search: String = "",
        category: String? = nil,
        limit: Int
    ) -> QueryInterfaceRequest<Item> {
        var request = owned(by: userId)
            .filter(Columns.deletedAt == nil && Columns.archivedAt == nil)
        let term = search.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !term.isEmpty {
            request = request.filter(
                sql: "instr(search_title, ?) > 0 OR instr(search_content, ?) > 0",
                arguments: [term, term]
            )
        }
        if let category {
            request = request.filter(sql: "coalesce(icon, 'note') = ?", arguments: [category])
        }
        return request
            .order(Columns.isPinned.desc, Columns.createdAt.desc, Columns.id.asc)
            .limit(limit)
    }

    public static func archived(userId: String?) -> QueryInterfaceRequest<Item> {
        owned(by: userId)
            .filter(Columns.deletedAt == nil && Columns.archivedAt != nil)
            .order(Columns.archivedAt.desc)
    }

    /// Menu bar and widgets: active notes with `showInMenuBar`, plus archived
    /// notes the user put back with `showArchivedInMenuBar`.
    public static func menuBar(userId: String?) -> QueryInterfaceRequest<Item> {
        owned(by: userId)
            .filter(Columns.deletedAt == nil)
            .filter(
                (Columns.archivedAt == nil && Columns.showInMenuBar == true)
                    || (Columns.archivedAt != nil && Columns.showArchivedInMenuBar == true)
            )
            .order(Columns.isPinned.desc, Columns.createdAt.desc)
    }

    /// Guest notes that can be moved into an account.
    public static func guestNotes() -> QueryInterfaceRequest<Item> {
        owned(by: nil)
            .filter(Columns.deletedAt == nil && Columns.syncStatus != ItemSyncStatus.pendingDelete.rawValue)
            .order(Columns.createdAt.desc)
    }

    /// Notes included in an export.
    public static func backup(userId: String?) -> QueryInterfaceRequest<Item> {
        owned(by: userId)
            .filter(Columns.deletedAt == nil && Columns.syncStatus != ItemSyncStatus.pendingDelete.rawValue)
    }

    /// Notes of `userId` waiting to upload.
    public static func pendingCount(_ db: Database, userId: String) throws -> Int {
        try pending(userId: userId).fetchCount(db)
    }

    /// Active note count per category, ordered by category name.
    public static func categoryCounts(_ db: Database, userId: String?) throws -> [CategoryCount] {
        try Row.fetchAll(
            db,
            sql: """
                SELECT coalesce(icon, 'note') AS category, count(*) AS n FROM items
                WHERE deleted_at IS NULL AND archived_at IS NULL AND user_id IS ?
                GROUP BY category ORDER BY category
                """,
            arguments: [userId]
        ).map { CategoryCount(category: $0["category"], count: $0["n"]) }
    }
}

public struct CategoryCount: Sendable, Hashable {
    public var category: String
    public var count: Int
}

extension ItemStore {
    /// Values that update whenever the notes they read change.
    public func observe<Value: Sendable>(
        _ fetch: @escaping @Sendable (Database) throws -> Value
    ) -> AsyncValueObservation<Value> {
        ValueObservation.tracking(fetch).values(in: writer)
    }
}
