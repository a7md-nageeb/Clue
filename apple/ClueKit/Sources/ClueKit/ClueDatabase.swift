import Foundation
import GRDB

/// Opens the notes database and keeps its schema current.
public enum ClueDatabase {
    /// Opens (or creates) the database file. Uses WAL so widgets and
    /// extensions can read while the app writes.
    public static func open(at url: URL) throws -> DatabasePool {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let pool = try DatabasePool(path: url.path, configuration: configuration)
        try migrator.migrate(pool)
        return pool
    }

    /// Opens an existing database for reading only, without migrating it.
    /// For extensions (AutoFill) that must never write while the app does.
    public static func openReadOnly(at url: URL) throws -> DatabaseQueue {
        var config = configuration
        config.readonly = true
        return try DatabaseQueue(path: url.path, configuration: config)
    }

    /// A private in-memory database, for tests and previews.
    public static func inMemory() throws -> DatabaseQueue {
        let queue = try DatabaseQueue(configuration: configuration)
        try migrator.migrate(queue)
        return queue
    }

    private static var configuration: Configuration {
        var config = Configuration()
        config.foreignKeysEnabled = true
        return config
    }

    static var migrator: DatabaseMigrator {
        var migrator = DatabaseMigrator()

        // Same columns and indexes as the Flutter app's schema version 9, so
        // the legacy import is a straight copy. Timestamps are Unix
        // milliseconds.
        migrator.registerMigration("v1") { db in
            try db.execute(sql: """
                CREATE TABLE items (
                  id TEXT NOT NULL PRIMARY KEY,
                  user_id TEXT,
                  title TEXT NOT NULL,
                  content TEXT NOT NULL,
                  search_title TEXT NOT NULL DEFAULT '',
                  search_content TEXT NOT NULL DEFAULT '',
                  icon TEXT,
                  is_pinned INTEGER NOT NULL DEFAULT 0,
                  show_in_menu_bar INTEGER NOT NULL DEFAULT 1,
                  show_archived_in_menu_bar INTEGER NOT NULL DEFAULT 0,
                  created_at INTEGER NOT NULL,
                  updated_at INTEGER NOT NULL,
                  deleted_at INTEGER,
                  archived_at INTEGER,
                  server_revision INTEGER,
                  sync_status TEXT NOT NULL CHECK (sync_status IN
                    ('synced', 'pending_insert', 'pending_update', 'pending_delete'))
                );
                CREATE INDEX items_active_order ON items
                  (user_id, is_pinned DESC, created_at DESC)
                  WHERE deleted_at IS NULL AND archived_at IS NULL;
                CREATE INDEX items_archive_order ON items (user_id, archived_at DESC)
                  WHERE deleted_at IS NULL AND archived_at IS NOT NULL;
                CREATE INDEX items_pending_sync ON items (user_id)
                  WHERE sync_status != 'synced';

                CREATE TABLE item_sync_checkpoints (
                  user_id TEXT NOT NULL PRIMARY KEY,
                  cursor INTEGER NOT NULL
                );

                CREATE TABLE app_meta (
                  key TEXT NOT NULL PRIMARY KEY,
                  value TEXT NOT NULL
                );
                """)
        }

        // Icon colors (docs/native-migration/icon-colors.md). Null is grey.
        migrator.registerMigration("v2-icon-color") { db in
            try db.execute(sql: "ALTER TABLE items ADD COLUMN icon_color TEXT")
        }
        return migrator
    }
}
