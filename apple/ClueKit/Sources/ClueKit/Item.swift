import Foundation
import GRDB

/// Where a local note stands with the server.
public enum ItemSyncStatus: String, Sendable, Hashable, CaseIterable {
    case synced
    case pendingInsert = "pending_insert"
    case pendingUpdate = "pending_update"
    case pendingDelete = "pending_delete"
}

/// One note as stored on this device. See docs/native-migration/sync-protocol.md.
///
/// Timestamps are kept at millisecond precision, the precision they are
/// stored with, so a note read back from the database compares equal to the
/// note that was saved.
public struct Item: Sendable, Hashable, Identifiable {
    public var id: String
    /// Nil for a guest note, which never syncs.
    public var userId: String?
    public var title: String
    public var content: String
    public var icon: String?
    /// The icon color's stored name; nil is grey. Read it with `color`.
    public var iconColor: String?
    public var isPinned: Bool
    public var showInMenuBar: Bool
    public var showArchivedInMenuBar: Bool
    public var createdAt: Date { didSet { createdAt = Timestamp.normalized(createdAt) } }
    public var updatedAt: Date { didSet { updatedAt = Timestamp.normalized(updatedAt) } }
    public var deletedAt: Date? { didSet { deletedAt = deletedAt.map(Timestamp.normalized) } }
    public var archivedAt: Date? { didSet { archivedAt = archivedAt.map(Timestamp.normalized) } }
    /// The server revision this local version is based on.
    public var serverRevision: Int64?
    public var syncStatus: ItemSyncStatus

    public init(
        id: String = UUID().uuidString.lowercased(),
        userId: String?,
        title: String,
        content: String,
        icon: String? = nil,
        iconColor: String? = nil,
        isPinned: Bool = false,
        showInMenuBar: Bool = true,
        showArchivedInMenuBar: Bool = false,
        createdAt: Date,
        updatedAt: Date,
        deletedAt: Date? = nil,
        archivedAt: Date? = nil,
        serverRevision: Int64? = nil,
        syncStatus: ItemSyncStatus
    ) {
        self.id = id
        self.userId = userId
        self.title = title
        self.content = content
        self.icon = icon
        self.iconColor = iconColor
        self.isPinned = isPinned
        self.showInMenuBar = showInMenuBar
        self.showArchivedInMenuBar = showArchivedInMenuBar
        self.createdAt = Timestamp.normalized(createdAt)
        self.updatedAt = Timestamp.normalized(updatedAt)
        self.deletedAt = deletedAt.map(Timestamp.normalized)
        self.archivedAt = archivedAt.map(Timestamp.normalized)
        self.serverRevision = serverRevision
        self.syncStatus = syncStatus
    }

    /// Uploads of this note are sent as deletions.
    public var isDeletion: Bool { syncStatus == .pendingDelete || deletedAt != nil }

    /// The icon doubles as the note's category; notes without one are "note".
    /// A name the icon pack has since renamed gives the icon's current name.
    public var category: String { IconRenames.current(icon ?? "note") }

    /// The icon color; unknown or missing values are blue.
    public var color: IconColor {
        get { IconColor(stored: iconColor) }
        set { iconColor = newValue.stored }
    }
}

extension Item: FetchableRecord, PersistableRecord {
    public static let databaseTableName = "items"

    public enum Columns {
        public static let id = Column("id")
        public static let userId = Column("user_id")
        public static let title = Column("title")
        public static let content = Column("content")
        public static let searchTitle = Column("search_title")
        public static let searchContent = Column("search_content")
        public static let icon = Column("icon")
        public static let iconColor = Column("icon_color")
        public static let isPinned = Column("is_pinned")
        public static let showInMenuBar = Column("show_in_menu_bar")
        public static let showArchivedInMenuBar = Column("show_archived_in_menu_bar")
        public static let createdAt = Column("created_at")
        public static let updatedAt = Column("updated_at")
        public static let deletedAt = Column("deleted_at")
        public static let archivedAt = Column("archived_at")
        public static let serverRevision = Column("server_revision")
        public static let syncStatus = Column("sync_status")
    }

    public init(row: Row) throws {
        let rawStatus: String = row["sync_status"]
        guard let status = ItemSyncStatus(rawValue: rawStatus) else {
            throw DatabaseError(message: "Unknown sync_status \(rawStatus)")
        }
        self.init(
            id: row["id"],
            userId: row["user_id"],
            title: row["title"],
            content: row["content"],
            icon: row["icon"],
            iconColor: row["icon_color"],
            isPinned: row["is_pinned"],
            showInMenuBar: row["show_in_menu_bar"],
            showArchivedInMenuBar: row["show_archived_in_menu_bar"],
            createdAt: Timestamp.date(millis: row["created_at"]),
            updatedAt: Timestamp.date(millis: row["updated_at"]),
            deletedAt: (row["deleted_at"] as Int64?).map(Timestamp.date(millis:)),
            archivedAt: (row["archived_at"] as Int64?).map(Timestamp.date(millis:)),
            serverRevision: row["server_revision"],
            syncStatus: status
        )
    }

    /// Every write refreshes the search columns from the title and content.
    public func encode(to container: inout PersistenceContainer) {
        container["id"] = id
        container["user_id"] = userId
        container["title"] = title
        container["content"] = content
        container["search_title"] = title.lowercased()
        container["search_content"] = content.lowercased()
        container["icon"] = icon
        container["icon_color"] = iconColor
        container["is_pinned"] = isPinned
        container["show_in_menu_bar"] = showInMenuBar
        container["show_archived_in_menu_bar"] = showArchivedInMenuBar
        container["created_at"] = Timestamp.millis(createdAt)
        container["updated_at"] = Timestamp.millis(updatedAt)
        container["deleted_at"] = deletedAt.map(Timestamp.millis)
        container["archived_at"] = archivedAt.map(Timestamp.millis)
        container["server_revision"] = serverRevision
        container["sync_status"] = syncStatus.rawValue
    }
}
