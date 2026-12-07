import Foundation

/// The `clue-notes` version 1 backup file, the same format the Flutter app
/// exports (lib/core/database/note_backup.dart), so backups move both ways.
public enum NoteBackup {
    public enum Failure: Error, Equatable {
        case unsupportedFormat
        case invalidNote(index: Int)
    }

    /// The backup file for `notes`.
    public static func encode(_ notes: [Item], exportedAt: Date = Date()) throws -> Data {
        let file = File(
            format: "clue-notes",
            version: 1,
            exportedAt: Timestamp.format(exportedAt),
            notes: notes.map { note in
                Note(
                    title: note.title,
                    content: note.content,
                    icon: note.icon,
                    iconColor: note.color.stored,
                    pinned: note.isPinned,
                    showInMenuBar: note.showInMenuBar,
                    showArchivedInMenuBar: note.showArchivedInMenuBar,
                    createdAt: Timestamp.format(note.createdAt),
                    archivedAt: note.archivedAt.map(Timestamp.format)
                )
            }
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(file)
    }

    /// New notes for a backup file, ready to insert with
    /// `ItemStore.insertBackup`. Each gets a fresh id, so restoring never
    /// replaces a note. They're queued for upload when signed in.
    public static func decode(_ data: Data, userId: String?, now: Date = Date()) throws -> [Item] {
        let header: Header
        do {
            header = try JSONDecoder().decode(Header.self, from: data)
        } catch {
            throw Failure.unsupportedFormat
        }
        guard header.format == "clue-notes", header.version == 1 else {
            throw Failure.unsupportedFormat
        }

        let raw = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["notes"] as? [Any] ?? []
        return try raw.enumerated().map { index, element in
            guard let object = element as? [String: Any],
                  let data = try? JSONSerialization.data(withJSONObject: object),
                  let note = try? JSONDecoder().decode(Note.self, from: data),
                  let createdAt = try? Timestamp.parse(note.createdAt)
            else { throw Failure.invalidNote(index: index) }

            var archivedAt: Date?
            if let text = note.archivedAt {
                guard let date = try? Timestamp.parse(text) else { throw Failure.invalidNote(index: index) }
                archivedAt = date
            }
            return Item(
                userId: userId,
                title: note.title,
                content: note.content,
                icon: note.icon,
                iconColor: IconColor(stored: note.iconColor).stored,
                isPinned: note.pinned,
                showInMenuBar: note.showInMenuBar,
                showArchivedInMenuBar: note.showArchivedInMenuBar,
                createdAt: createdAt,
                updatedAt: now,
                archivedAt: archivedAt,
                syncStatus: userId == nil ? .synced : .pendingInsert
            )
        }
    }

    private struct Header: Decodable {
        var format: String
        var version: Int
        var notes: [AnyNote]
        struct AnyNote: Decodable { init(from decoder: any Decoder) {} }
    }

    private struct File: Encodable {
        var format: String
        var version: Int
        var exportedAt: String
        var notes: [Note]
        enum CodingKeys: String, CodingKey {
            case format, version, notes
            case exportedAt = "exported_at"
        }
    }

    private struct Note: Codable {
        var title: String
        var content: String
        var icon: String?
        /// Written only when the color isn't grey; older files have none.
        var iconColor: String?
        var pinned: Bool
        var showInMenuBar: Bool
        var showArchivedInMenuBar: Bool
        var createdAt: String
        var archivedAt: String?

        enum CodingKeys: String, CodingKey {
            case title, content, icon, pinned
            case iconColor = "icon_color"
            case showInMenuBar = "show_in_menu_bar"
            case showArchivedInMenuBar = "show_archived_in_menu_bar"
            case createdAt = "created_at"
            case archivedAt = "archived_at"
        }

        /// Writes `icon` and `archived_at` as explicit nulls, like Flutter.
        func encode(to encoder: any Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.encode(title, forKey: .title)
            try c.encode(content, forKey: .content)
            try c.encode(icon, forKey: .icon)
            try c.encodeIfPresent(iconColor, forKey: .iconColor)
            try c.encode(pinned, forKey: .pinned)
            try c.encode(showInMenuBar, forKey: .showInMenuBar)
            try c.encode(showArchivedInMenuBar, forKey: .showArchivedInMenuBar)
            try c.encode(createdAt, forKey: .createdAt)
            try c.encode(archivedAt, forKey: .archivedAt)
        }
    }
}
