import Foundation

/// An `items` row as returned by PostgREST or the `sync_item` RPC.
public struct RemoteItem: Decodable, Sendable {
    public var id: String
    public var userId: String
    public var title: String
    public var content: String
    public var icon: String?
    /// Missing when the server predates icon colors.
    public var iconColor: String?
    /// False when the row has no `icon_color` key (a server without colors).
    /// The note's color is then kept, like the server keeps it for payloads without one.
    public var hasIconColor: Bool
    public var isPinned: Bool
    public var showInMenuBar: Bool
    public var showArchivedInMenuBar: Bool
    public var createdAt: Date
    public var updatedAt: Date
    public var deletedAt: Date?
    public var archivedAt: Date?
    public var revision: Int64
    /// Present on rows read from the table; absent in RPC responses.
    public var syncCursor: Int64?

    enum CodingKeys: String, CodingKey {
        case id, title, content, icon, revision
        case iconColor = "icon_color"
        case userId = "user_id"
        case isPinned = "is_pinned"
        case showInMenuBar = "show_in_menu_bar"
        case showArchivedInMenuBar = "show_archived_in_menu_bar"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case deletedAt = "deleted_at"
        case archivedAt = "archived_at"
        case syncCursor = "sync_cursor"
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func time(_ key: CodingKeys) throws -> Date {
            try Timestamp.parse(c.decode(String.self, forKey: key))
        }
        func optionalTime(_ key: CodingKeys) throws -> Date? {
            try c.decodeIfPresent(String.self, forKey: key).map(Timestamp.parse)
        }
        id = try c.decode(String.self, forKey: .id)
        userId = try c.decode(String.self, forKey: .userId)
        title = try c.decode(String.self, forKey: .title)
        content = try c.decode(String.self, forKey: .content)
        icon = try c.decodeIfPresent(String.self, forKey: .icon)
        iconColor = try c.decodeIfPresent(String.self, forKey: .iconColor)
        hasIconColor = c.contains(.iconColor)
        isPinned = try c.decode(Bool.self, forKey: .isPinned)
        showInMenuBar = try c.decode(Bool.self, forKey: .showInMenuBar)
        showArchivedInMenuBar = try c.decode(Bool.self, forKey: .showArchivedInMenuBar)
        createdAt = try time(.createdAt)
        updatedAt = try time(.updatedAt)
        deletedAt = try optionalTime(.deletedAt)
        archivedAt = try optionalTime(.archivedAt)
        revision = try c.decode(Int64.self, forKey: .revision)
        syncCursor = try c.decodeIfPresent(Int64.self, forKey: .syncCursor)
    }

    /// The row as a synced local note, keeping `local`'s color when the row has none.
    public func item(keepingColorOf local: Item?) -> Item {
        var item = item
        if !hasIconColor, let local { item.iconColor = local.iconColor }
        return item
    }

    /// The row as a synced local note.
    public var item: Item {
        Item(
            id: id,
            userId: userId,
            title: title,
            content: content,
            icon: icon,
            iconColor: iconColor,
            isPinned: isPinned,
            showInMenuBar: showInMenuBar,
            showArchivedInMenuBar: showArchivedInMenuBar,
            createdAt: createdAt,
            updatedAt: updatedAt,
            deletedAt: deletedAt,
            archivedAt: archivedAt,
            serverRevision: revision,
            syncStatus: .synced
        )
    }
}

/// The `sync_item` RPC result.
public struct UploadResponse: Decodable, Sendable {
    public var outcome: String
    public var item: RemoteItem?
}

/// The `sync_item(p_item, p_expected_revision)` arguments for a pending note.
public struct SyncItemParams: Encodable, Sendable {
    public var item: Item
    public var expectedRevision: Int64?

    public init(_ item: Item) {
        self.item = item
        self.expectedRevision = item.serverRevision
    }

    enum CodingKeys: String, CodingKey {
        case item = "p_item"
        case expectedRevision = "p_expected_revision"
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(ItemPayload(item: item), forKey: .item)
        try c.encode(expectedRevision, forKey: .expectedRevision)
    }
}

/// A live note sends every editable field with explicit nulls. A deletion
/// sends only its id, owner and deletion time; the server clears the rest.
struct ItemPayload: Encodable {
    var item: Item

    enum Key: String, CodingKey {
        case id, title, content, icon
        case iconColor = "icon_color"
        case userId = "user_id"
        case isPinned = "is_pinned"
        case showInMenuBar = "show_in_menu_bar"
        case showArchivedInMenuBar = "show_archived_in_menu_bar"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case deletedAt = "deleted_at"
        case archivedAt = "archived_at"
    }

    func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: Key.self)
        try c.encode(item.id, forKey: .id)
        try c.encode(item.userId, forKey: .userId)
        if item.isDeletion {
            try c.encode(Timestamp.format(item.deletedAt ?? item.updatedAt), forKey: .deletedAt)
            return
        }
        try c.encode(item.title, forKey: .title)
        try c.encode(item.content, forKey: .content)
        try c.encode(item.icon, forKey: .icon)
        // Always sent, null for grey: a payload without it keeps the server's color.
        try c.encode(item.color.stored, forKey: .iconColor)
        try c.encode(item.isPinned, forKey: .isPinned)
        try c.encode(item.showInMenuBar, forKey: .showInMenuBar)
        try c.encode(item.showArchivedInMenuBar, forKey: .showArchivedInMenuBar)
        try c.encode(Timestamp.format(item.createdAt), forKey: .createdAt)
        try c.encode(Timestamp.format(item.updatedAt), forKey: .updatedAt)
        try c.encodeNil(forKey: .deletedAt)
        try c.encode(item.archivedAt.map(Timestamp.format), forKey: .archivedAt)
    }
}
