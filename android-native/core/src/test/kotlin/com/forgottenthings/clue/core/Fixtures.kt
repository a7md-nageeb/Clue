package com.forgottenthings.clue.core

import androidx.sqlite.driver.bundled.BundledSQLiteDriver
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.long
import java.io.File
import kotlin.test.assertEquals

/** docs/native-migration/fixtures, the cases Flutter and Swift are tested against too. */
object Fixtures {
    val directory = File(System.getProperty("clue.fixtures") ?: "../../docs/native-migration/fixtures")

    fun load(name: String): JsonObject = Json.parseToJsonElement(File(directory, name).readText()).jsonObject

    val download = load("download.json")
    val upload = load("upload.json")
    val payload = load("payload.json")

    private val defaults = download["defaults"]!!.jsonObject
    val localDefaults = defaults["local"]!!.jsonObject
    val remoteDefaults = defaults["remote"]!!.jsonObject

    fun cases(file: JsonObject): List<JsonObject> = file["cases"]!!.jsonArray.map { it.jsonObject }

    fun localItem(row: JsonObject): Item {
        val j = JsonObject(localDefaults + row)
        return Item(
            id = j.string("id"),
            userId = j.optionalString("user_id"),
            title = j.string("title"),
            content = j.string("content"),
            icon = j.optionalString("icon"),
            isPinned = j.bool("is_pinned"),
            showInMenuBar = j.bool("show_in_menu_bar"),
            showArchivedInMenuBar = j.bool("show_archived_in_menu_bar"),
            createdAt = Timestamp.parse(j.string("created_at")),
            updatedAt = Timestamp.parse(j.string("updated_at")),
            deletedAt = j.optionalString("deleted_at")?.let(Timestamp::parse),
            archivedAt = j.optionalString("archived_at")?.let(Timestamp::parse),
            serverRevision = j.optionalLong("server_revision"),
            syncStatus = ItemSyncStatus.fromRaw(j.string("sync_status"))!!,
        )
    }

    fun remoteRow(row: JsonObject) = JsonObject(remoteDefaults + row)

    fun store() = ItemStore(ClueDatabase.inMemory(BundledSQLiteDriver()))
}

fun JsonObject.rows(key: String): List<JsonObject> = (this[key] as JsonArray).map { it.jsonObject }
fun JsonObject.name(): String = (this["name"] as JsonPrimitive).content
fun JsonObject.cursor(): Long = (this["cursor"] as JsonPrimitive).long

/** A local row with only the fields the fixtures compare. Conflict copies (`_new`) leave out id and created_at. */
data class RowView(
    val id: String?, val userId: String?, val title: String, val content: String, val icon: String?,
    val isPinned: Boolean, val showInMenuBar: Boolean, val showArchivedInMenuBar: Boolean,
    val createdAt: Long?, val updatedAt: Long, val deletedAt: Long?, val archivedAt: Long?,
    val serverRevision: Long?, val syncStatus: String,
) {
    constructor(item: Item, isNew: Boolean = false) : this(
        if (isNew) null else item.id, item.userId, item.title, item.content, item.icon,
        item.isPinned, item.showInMenuBar, item.showArchivedInMenuBar,
        if (isNew) null else item.createdAt, item.updatedAt, item.deletedAt, item.archivedAt,
        item.serverRevision, item.syncStatus.raw,
    )
}

suspend fun assertLocalRows(store: ItemStore, expected: List<JsonObject>, knownIds: Set<String>, case: String) {
    val rows = store.database.read { it.allItems() }
    val stale = store.database.read { db ->
        db.queryOne("SELECT count(*) AS n FROM items WHERE search_title != lower(title) OR search_content != lower(content)") { it.long("n") }
    }
    assertEquals(0L, stale, "$case: search columns must follow title and content")

    val known = rows.filter { it.id in knownIds }.map { RowView(it) }.sortedBy { it.id }
    val fresh = rows.filter { it.id !in knownIds }.map { RowView(it, isNew = true) }.sortedBy { it.title }
    val isNew = { row: JsonObject -> (row["_new"] as? JsonPrimitive)?.content == "true" }
    val expectedKnown = expected.filterNot(isNew).map { RowView(Fixtures.localItem(it)) }.sortedBy { it.id }
    val expectedFresh = expected.filter(isNew)
        .map { RowView(Fixtures.localItem(JsonObject(it + ("id" to JsonPrimitive("_")))), isNew = true) }
        .sortedBy { it.title }
    assertEquals(expectedKnown, known, case)
    assertEquals(expectedFresh, fresh, case)
}
