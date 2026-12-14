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

    /// Home list: pinned first, then in `sort` order (newest by default).
    /// `search` matches title or content, ignoring case. `category` matches
    /// `Item.category`, `color` the icon color.
    public static func notePage(
        userId: String?,
        search: String = "",
        category: String? = nil,
        color: IconColor? = nil,
        sort: NoteSort = .newest,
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
            // Notes saved under a name the icon pack has since renamed count too.
            let names = IconRenames.names(category)
            request = request.filter(
                sql: "coalesce(icon, 'note') IN (\(names.map { _ in "?" }.joined(separator: ", ")))",
                arguments: StatementArguments(names)
            )
        }
        if let color {
            request = request.filter(sql: color.sqlFilter)
        }
        return request
            .order(sql: "is_pinned DESC, \(sort.orderSQL), id ASC")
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

    /// Active note count per category, ordered by category name, with the
    /// count per color. `color` is the color of the category's most
    /// recently edited note.
    public static func categoryCounts(_ db: Database, userId: String?) throws -> [CategoryCount] {
        let rows = try Row.fetchAll(
            db,
            sql: """
                SELECT coalesce(icon, 'note') AS category, icon_color, count(*) AS n, max(updated_at) AS latest
                FROM items
                WHERE deleted_at IS NULL AND archived_at IS NULL AND user_id IS ?
                GROUP BY category, icon_color ORDER BY category
                """,
            arguments: [userId]
        )
        var counts: [CategoryCount] = []
        var index: [String: Int] = [:]
        var latest: [String: Int64] = [:]
        for row in rows {
            // A name the icon pack has since renamed joins the icon's pill.
            let category = IconRenames.current(row["category"] as String)
            let color = IconColor(stored: row["icon_color"])
            let n: Int = row["n"]
            let time: Int64 = row["latest"]
            let i = index[category] ?? {
                counts.append(CategoryCount(category: category, count: 0, color: color))
                index[category] = counts.count - 1
                return counts.count - 1
            }()
            counts[i].count += n
            counts[i].colorCounts[color, default: 0] += n
            if time > latest[category, default: .min] {
                latest[category] = time
                counts[i].color = color
            }
        }
        return counts.sorted { $0.category < $1.category }
    }

    /// The names of each tab's clues, newest first: the title, or the start
    /// of the text when there's no title. For the Edit order list.
    public static func clueNamesByCategory(_ db: Database, userId: String?) throws -> [String: [String]] {
        let rows = try Row.fetchAll(
            db,
            sql: """
                SELECT coalesce(icon, 'note') AS category, title, content
                FROM items
                WHERE deleted_at IS NULL AND archived_at IS NULL AND user_id IS ?
                ORDER BY updated_at DESC
                """,
            arguments: [userId]
        )
        var names: [String: [String]] = [:]
        for row in rows {
            let title = (row["title"] as String? ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let content = (row["content"] as String? ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let name = title.isEmpty ? String(content.prefix(40)) : title
            guard !name.isEmpty else { continue }
            names[IconRenames.current(row["category"] as String), default: []].append(name)
        }
        return names
    }
}

public struct CategoryCount: Sendable, Hashable {
    public var category: String
    public var count: Int
    public var color: IconColor = .grey
    /// Notes of each color in the category.
    public var colorCounts: [IconColor: Int] = [:]

    /// The pill's count: all its notes, or only those in `color`.
    public func count(in color: IconColor?) -> Int {
        color.map { colorCounts[$0] ?? 0 } ?? count
    }
}

extension ItemStore {
    /// Values that update whenever the notes they read change.
    public func observe<Value: Sendable>(
        _ fetch: @escaping @Sendable (Database) throws -> Value
    ) -> AsyncValueObservation<Value> {
        ValueObservation.tracking(fetch).values(in: writer)
    }
}

/// How the home list is ordered. Pinned notes always come first.
public enum NoteSort: String, CaseIterable, Sendable, Identifiable {
    case newest
    case oldest
    case lastEdited
    case alphabetical

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .newest: "Newest first"
        case .oldest: "Oldest first"
        case .lastEdited: "Last edited"
        case .alphabetical: "A–Z"
        }
    }

    /// A–Z goes by the title, or the text when there's no title.
    var orderSQL: String {
        switch self {
        case .newest: "created_at DESC"
        case .oldest: "created_at ASC"
        case .lastEdited: "updated_at DESC, created_at DESC"
        case .alphabetical:
            "CASE WHEN trim(search_title) <> '' THEN search_title ELSE search_content END COLLATE NOCASE ASC, created_at DESC"
        }
    }
}
