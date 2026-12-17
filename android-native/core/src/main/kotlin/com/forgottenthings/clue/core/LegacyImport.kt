package com.forgottenthings.clue.core

import androidx.sqlite.SQLiteDriver
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import java.io.File
import java.util.UUID

/**
 * Copies the Flutter app's Drift database into the native one on first
 * launch. See docs/native-migration/local-state.md. Same as
 * LegacyDatabaseImport.swift.
 *
 * Every row is copied as it is, including guest notes, pending edits,
 * pending deletes and tombstones, along with each account's checkpoint.
 * Works with older schema versions too, in case a device skipped updates.
 */
object LegacyDatabaseImport {
    data class Result(val notes: Int, val checkpoints: Int)

    internal const val DONE_KEY = "legacy_drift_import"

    /** Where the Flutter app kept `db.sqlite`: path_provider's documents folder, `app_flutter`. */
    fun defaultLocation(dataDir: File): File = File(dataDir, "app_flutter/db.sqlite")

    /**
     * Imports `legacy` into `store` unless that already happened. Returns
     * null when there was nothing to do. On success the old file is renamed
     * to `db.sqlite.imported` rather than deleted.
     */
    suspend fun run(legacy: File, store: ItemStore, driver: SQLiteDriver, scratch: File): Result? {
        if (!legacy.exists()) return null
        if (alreadyImported(store)) {
            retire(legacy)
            return null
        }

        // Read a copy, with its WAL files, so the original is never touched.
        val dir = File(scratch, "clue-legacy-${UUID.randomUUID()}").apply { mkdirs() }
        try {
            val copy = File(dir, "db.sqlite")
            for (suffix in listOf("", "-wal", "-shm")) {
                val source = File(legacy.path + suffix)
                if (source.exists()) source.copyTo(File(copy.path + suffix))
            }
            val (notes, checkpoints) = read(copy, driver)

            store.database.write { db ->
                if (db.queryOne("SELECT value FROM app_meta WHERE key = ?", DONE_KEY) { true } == true) return@write
                notes.forEach(db::insertOrIgnore)
                for ((userId, cursor) in checkpoints) {
                    db.execute("INSERT OR IGNORE INTO item_sync_checkpoints (user_id, cursor) VALUES (?, ?)", userId, cursor)
                }
                db.execute("INSERT INTO app_meta (key, value) VALUES (?, ?)", DONE_KEY, Timestamp.format(System.currentTimeMillis()))
            }
            retire(legacy)
            return Result(notes.size, checkpoints.size)
        } finally {
            dir.deleteRecursively()
        }
    }

    internal suspend fun alreadyImported(store: ItemStore): Boolean = store.database.read { db ->
        db.queryOne("SELECT value FROM app_meta WHERE key = ?", DONE_KEY) { true } == true
    }

    private fun retire(legacy: File) {
        for (suffix in listOf("", "-wal", "-shm")) {
            val source = File(legacy.path + suffix)
            if (!source.exists()) continue
            val target = File(legacy.path + ".imported" + suffix)
            target.delete()
            source.renameTo(target)
        }
    }

    private fun read(file: File, driver: SQLiteDriver): Pair<List<Item>, List<Pair<String, Long>>> {
        val connection = driver.open(file.absolutePath)
        try {
            val db = Db(connection)
            if (!db.tableExists("items")) return emptyList<Item>() to emptyList()
            val columns = db.columns("items")
            val now = System.currentTimeMillis()

            val notes = db.query("SELECT * FROM items") { row ->
                val userId = row.stringOrNull("user_id")
                val deletedAt = row.time("deleted_at")
                val status = ItemSyncStatus.fromRaw(row.string("sync_status")) ?: ItemSyncStatus.PendingUpdate
                // Flutter schema 7 dropped guest tombstones; a device that
                // never ran it may still have some.
                if (userId == null && (deletedAt != null || status == ItemSyncStatus.PendingDelete)) return@query null
                Item(
                    id = row.string("id"),
                    userId = userId,
                    title = row.string("title"),
                    content = row.string("content"),
                    icon = row.stringOrNull("icon"),
                    isPinned = row.bool("is_pinned"),
                    showInMenuBar = if ("show_in_menu_bar" in columns) row.bool("show_in_menu_bar") else true,
                    showArchivedInMenuBar = if ("show_archived_in_menu_bar" in columns) row.bool("show_archived_in_menu_bar") else false,
                    createdAt = row.time("created_at") ?: now,
                    updatedAt = row.time("updated_at") ?: now,
                    deletedAt = deletedAt,
                    archivedAt = if ("archived_at" in columns) row.time("archived_at") else null,
                    serverRevision = if ("server_revision" in columns) row.longOrNull("server_revision") else null,
                    syncStatus = status,
                )
            }.filterNotNull()

            val checkpoints = if (db.tableExists("item_sync_checkpoints")) {
                db.query("SELECT user_id, cursor FROM item_sync_checkpoints") { it.string("user_id") to it.long("cursor") }
            } else emptyList()
            return notes to checkpoints
        } finally {
            connection.close()
        }
    }

    /** Drift stores DateTime as Unix seconds by default. Text is accepted in case a build ever switched to ISO-8601 storage. */
    private fun Row.time(name: String): Long? = when (type(name)) {
        Row.Type.Null -> null
        Row.Type.Integer -> long(name) * 1000
        Row.Type.Float -> Math.round(double(name) * 1000)
        Row.Type.Text -> Timestamp.parse(string(name))
        Row.Type.Blob -> error("Unexpected timestamp")
    }
}

/**
 * Settings the Flutter app saved through `shared_preferences`. On Android
 * they live in the `FlutterSharedPreferences` file with a `flutter.` prefix,
 * ints stored as Long. Pass that file's `all` map. Same as LegacyPreferences.swift.
 */
data class LegacyPreferences(
    val themeMode: Int? = null,
    val biometricsEnabled: Boolean? = null,
    val noteTextSizeIndex: Int? = null,
    val toastFromBottom: Boolean? = null,
    val guestMode: Boolean? = null,
    val lastSyncedAt: Map<String, Long> = emptyMap(),
    /** The supabase_flutter session JSON, including the refresh token. */
    val supabaseSession: String? = null,
) {
    val isEmpty: Boolean get() = this == LegacyPreferences()

    /** The refresh token from the stored session, if there is one. */
    val refreshToken: String?
        get() = try {
            val session = supabaseSession?.let { Json.parseToJsonElement(it) as? JsonObject }
            (session?.get("refresh_token") as? JsonPrimitive)?.takeIf { it.isString }?.content
        } catch (_: Exception) {
            null
        }

    companion object {
        const val PREFIX = "flutter."

        /** `supabaseHost` is the project host; the session key is `sb-<project ref>-auth-token`. */
        fun read(values: Map<String, *>, supabaseHost: String): LegacyPreferences {
            fun value(key: String) = values[PREFIX + key]
            fun bool(key: String) = value(key) as? Boolean
            fun int(key: String) = (value(key) as? Number)?.toInt()
            val syncedPrefix = PREFIX + "last_synced_at."
            return LegacyPreferences(
                themeMode = int("theme_mode")?.takeIf { it in 0..2 },
                biometricsEnabled = bool("biometrics_enabled"),
                noteTextSizeIndex = int("note_text_size_index"),
                toastFromBottom = bool("toast_from_bottom"),
                guestMode = bool("guest_mode_enabled"),
                supabaseSession = value(sessionKey(supabaseHost)) as? String,
                lastSyncedAt = values.filterKeys { it.startsWith(syncedPrefix) }
                    .mapNotNull { (key, raw) -> (raw as? Number)?.let { key.removePrefix(syncedPrefix) to it.toLong() } }
                    .toMap(),
            )
        }

        /** The `flutter.` keys to remove once the settings and session have moved over. */
        fun keys(values: Map<String, *>): List<String> = values.keys.filter { it.startsWith(PREFIX) }

        internal fun sessionKey(supabaseHost: String) = "sb-${supabaseHost.substringBefore('.')}-auth-token"
    }
}
