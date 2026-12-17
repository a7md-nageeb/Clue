package com.forgottenthings.clue.core

import androidx.sqlite.SQLITE_DATA_FLOAT
import androidx.sqlite.SQLITE_DATA_INTEGER
import androidx.sqlite.SQLITE_DATA_NULL
import androidx.sqlite.SQLITE_DATA_TEXT
import androidx.sqlite.SQLiteConnection
import androidx.sqlite.SQLiteDriver
import androidx.sqlite.SQLiteStatement
import androidx.sqlite.execSQL
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import java.io.File

/**
 * The notes database: one connection, used from one coroutine at a time.
 * Every write runs in a transaction and wakes [observe] flows.
 *
 * The schema is the same as apple/ClueKit's ClueDatabase and the Flutter
 * app's schema 9, so the legacy import is a straight copy. Timestamps are
 * Unix milliseconds.
 */
class ClueDatabase private constructor(
    private val connection: SQLiteConnection,
    private val dispatcher: CoroutineDispatcher,
) {
    private val mutex = Mutex()
    private val version = MutableStateFlow(0L)

    suspend fun <T> read(block: (Db) -> T): T = withContext(dispatcher) {
        mutex.withLock { block(Db(connection)) }
    }

    suspend fun <T> write(block: (Db) -> T): T = withContext(dispatcher) {
        mutex.withLock {
            connection.execSQL("BEGIN IMMEDIATE")
            val result = try {
                block(Db(connection)).also { connection.execSQL("COMMIT") }
            } catch (error: Throwable) {
                connection.execSQL("ROLLBACK")
                throw error
            }
            version.value += 1
            result
        }
    }

    /** Values that update whenever a write commits. */
    fun <T> observe(fetch: (Db) -> T): Flow<T> =
        version.map { read(fetch) }.distinctUntilChanged()

    fun close() = connection.close()

    companion object {
        /** Opens (or creates) the database file. Uses WAL so the widget can read while the app writes. */
        fun open(driver: SQLiteDriver, file: File, dispatcher: CoroutineDispatcher = Dispatchers.IO): ClueDatabase {
            file.parentFile?.mkdirs()
            val connection = driver.open(file.absolutePath)
            connection.execSQL("PRAGMA journal_mode = WAL")
            return prepare(connection, dispatcher)
        }

        /** A private in-memory database, for tests and previews. */
        fun inMemory(driver: SQLiteDriver, dispatcher: CoroutineDispatcher = Dispatchers.IO): ClueDatabase =
            prepare(driver.open(":memory:"), dispatcher)

        private fun prepare(connection: SQLiteConnection, dispatcher: CoroutineDispatcher): ClueDatabase {
            connection.execSQL("PRAGMA foreign_keys = ON")
            migrate(connection)
            return ClueDatabase(connection, dispatcher)
        }

        private fun migrate(connection: SQLiteConnection) {
            val current = connection.prepare("PRAGMA user_version").use { it.step(); it.getLong(0) }
            if (current < 1) {
                connection.execSQL("BEGIN IMMEDIATE")
                SCHEMA_V1.split(";").map(String::trim).filter(String::isNotEmpty).forEach(connection::execSQL)
                connection.execSQL("PRAGMA user_version = 1")
                connection.execSQL("COMMIT")
            }
            // Icon colors (docs/native-migration/icon-colors.md). Null is grey.
            if (current < 2) {
                connection.execSQL("BEGIN IMMEDIATE")
                connection.execSQL("ALTER TABLE items ADD COLUMN icon_color TEXT")
                connection.execSQL("PRAGMA user_version = 2")
                connection.execSQL("COMMIT")
            }
        }

        private const val SCHEMA_V1 = """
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
            )
        """
    }
}

/** SQL helpers on the open connection, used inside [ClueDatabase.read] and [ClueDatabase.write]. */
class Db internal constructor(val connection: SQLiteConnection) {
    fun execute(sql: String, vararg args: Any?) {
        connection.prepare(sql).use { statement ->
            statement.bindAll(args)
            statement.step()
        }
    }

    fun <T> query(sql: String, vararg args: Any?, map: (Row) -> T): List<T> =
        connection.prepare(sql).use { statement ->
            statement.bindAll(args)
            val row = Row(statement)
            buildList { while (statement.step()) add(map(row)) }
        }

    fun <T> queryOne(sql: String, vararg args: Any?, map: (Row) -> T): T? =
        query(sql, *args, map = map).firstOrNull()

    /** Rows changed by the last statement. */
    fun changes(): Int = connection.prepare("SELECT changes()").use { it.step(); it.getLong(0).toInt() }

    fun tableExists(name: String): Boolean =
        queryOne("SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = ?", name) { true } ?: false

    fun columns(table: String): Set<String> =
        query("PRAGMA table_info($table)") { it.string("name") }.toSet()

    private fun SQLiteStatement.bindAll(args: Array<out Any?>) {
        args.forEachIndexed { i, arg ->
            val index = i + 1
            when (arg) {
                null -> bindNull(index)
                is String -> bindText(index, arg)
                is Long -> bindLong(index, arg)
                is Int -> bindLong(index, arg.toLong())
                is Boolean -> bindLong(index, if (arg) 1 else 0)
                is Double -> bindDouble(index, arg)
                else -> error("Can't bind ${arg::class}")
            }
        }
    }
}

/** The current row of a query, read by column name. */
class Row internal constructor(private val statement: SQLiteStatement) {
    private val indexes: Map<String, Int> by lazy {
        (0 until statement.getColumnCount()).associateBy { statement.getColumnName(it) }
    }

    private fun index(name: String) = indexes[name] ?: error("No column $name")

    fun has(name: String) = name in indexes
    fun isNull(name: String) = statement.isNull(index(name))
    fun string(name: String): String = statement.getText(index(name))
    fun stringOrNull(name: String): String? = if (isNull(name)) null else string(name)
    fun long(name: String): Long = statement.getLong(index(name))
    fun longOrNull(name: String): Long? = if (isNull(name)) null else long(name)
    fun bool(name: String): Boolean = long(name) != 0L
    fun double(name: String): Double = statement.getDouble(index(name))

    enum class Type { Integer, Float, Text, Blob, Null }

    fun type(name: String): Type = when (statement.getColumnType(index(name))) {
        SQLITE_DATA_INTEGER -> Type.Integer
        SQLITE_DATA_FLOAT -> Type.Float
        SQLITE_DATA_TEXT -> Type.Text
        SQLITE_DATA_NULL -> Type.Null
        else -> Type.Blob
    }
}
