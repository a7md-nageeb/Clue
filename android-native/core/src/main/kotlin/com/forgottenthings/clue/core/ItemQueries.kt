package com.forgottenthings.clue.core

// Reading and writing `items` rows, and the lists the app shows. All lists
// are scoped to one account, or to guest notes when `userId` is null, and
// hide deleted notes. Same queries as apple/ClueKit's ItemQueries.swift.

private const val COLUMNS = "id, user_id, title, content, search_title, search_content, icon, is_pinned, " +
    "show_in_menu_bar, show_archived_in_menu_bar, created_at, updated_at, deleted_at, archived_at, " +
    "server_revision, sync_status, icon_color"

private const val PLACEHOLDERS = "?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?"

fun Row.toItem(): Item {
    val raw = string("sync_status")
    return Item(
        id = string("id"),
        userId = stringOrNull("user_id"),
        title = string("title"),
        content = string("content"),
        icon = stringOrNull("icon"),
        iconColor = stringOrNull("icon_color"),
        isPinned = bool("is_pinned"),
        showInMenuBar = bool("show_in_menu_bar"),
        showArchivedInMenuBar = bool("show_archived_in_menu_bar"),
        createdAt = long("created_at"),
        updatedAt = long("updated_at"),
        deletedAt = longOrNull("deleted_at"),
        archivedAt = longOrNull("archived_at"),
        serverRevision = longOrNull("server_revision"),
        syncStatus = ItemSyncStatus.fromRaw(raw) ?: error("Unknown sync_status $raw"),
    )
}

/** Every write refreshes the search columns from the title and content. */
private fun Item.values(): Array<Any?> = arrayOf(
    id, userId, title, content, title.lowercase(), content.lowercase(), icon, isPinned,
    showInMenuBar, showArchivedInMenuBar, createdAt, updatedAt, deletedAt, archivedAt,
    serverRevision, syncStatus.raw, iconColor,
)

/** Inserts or fully replaces a note, nulls included. */
fun Db.upsert(item: Item) {
    val updates = COLUMNS.split(", ").drop(1).joinToString(", ") { "$it = excluded.$it" }
    execute("INSERT INTO items ($COLUMNS) VALUES ($PLACEHOLDERS) ON CONFLICT (id) DO UPDATE SET $updates", *item.values())
}

/** Inserts a new note; fails if the id exists. */
fun Db.insert(item: Item) = execute("INSERT INTO items ($COLUMNS) VALUES ($PLACEHOLDERS)", *item.values())

/** Inserts a note unless the id exists. */
fun Db.insertOrIgnore(item: Item) = execute("INSERT OR IGNORE INTO items ($COLUMNS) VALUES ($PLACEHOLDERS)", *item.values())

fun Db.item(id: String): Item? = queryOne("SELECT * FROM items WHERE id = ?", id) { it.toItem() }

fun Db.allItems(): List<Item> = query("SELECT * FROM items") { it.toItem() }

fun Db.deleteItem(id: String) = execute("DELETE FROM items WHERE id = ?", id)

/**
 * Home list: pinned first, then in [sort] order (newest by default). `search`
 * matches title or content, ignoring case. `category` matches [Item.category],
 * `color` the icon color.
 */
fun Db.notePage(
    userId: String?,
    search: String = "",
    category: String? = null,
    color: IconColor? = null,
    sort: NoteSort = NoteSort.Newest,
    limit: Int,
): List<Item> {
    val term = search.trim().lowercase()
    // Notes saved under a name the icon pack has since renamed count too.
    val categoryNames = category?.let(IconRenames::names).orEmpty()
    val filters = buildList {
        add("user_id IS ?"); add("deleted_at IS NULL AND archived_at IS NULL")
        if (term.isNotEmpty()) add("(instr(search_title, ?) > 0 OR instr(search_content, ?) > 0)")
        if (category != null) add("coalesce(icon, 'note') IN (${categoryNames.joinToString(", ") { "?" }})")
        if (color != null) add(color.sqlFilter)
    }
    val args = buildList<Any?> {
        add(userId)
        if (term.isNotEmpty()) { add(term); add(term) }
        addAll(categoryNames)
        add(limit)
    }
    return query(
        "SELECT * FROM items WHERE ${filters.joinToString(" AND ")} " +
            "ORDER BY is_pinned DESC, ${sort.orderSql}, id ASC LIMIT ?",
        *args.toTypedArray(),
    ) { it.toItem() }
}

fun Db.archived(userId: String?): List<Item> = query(
    "SELECT * FROM items WHERE user_id IS ? AND deleted_at IS NULL AND archived_at IS NOT NULL " +
        "ORDER BY archived_at DESC",
    userId,
) { it.toItem() }

/** Widgets: active notes with `showInMenuBar`, plus archived notes the user put back with `showArchivedInMenuBar`. */
fun Db.menuBar(userId: String?): List<Item> = query(
    "SELECT * FROM items WHERE user_id IS ? AND deleted_at IS NULL AND " +
        "((archived_at IS NULL AND show_in_menu_bar = 1) OR (archived_at IS NOT NULL AND show_archived_in_menu_bar = 1)) " +
        "ORDER BY is_pinned DESC, created_at DESC",
    userId,
) { it.toItem() }

/** Guest notes that can be moved into an account. */
fun Db.guestNotes(): List<Item> = query(
    "SELECT * FROM items WHERE user_id IS NULL AND deleted_at IS NULL AND sync_status != 'pending_delete' " +
        "ORDER BY created_at DESC",
) { it.toItem() }

/** Notes included in an export. */
fun Db.backup(userId: String?): List<Item> = query(
    "SELECT * FROM items WHERE user_id IS ? AND deleted_at IS NULL AND sync_status != 'pending_delete'",
    userId,
) { it.toItem() }

fun Db.pending(userId: String): List<Item> =
    query("SELECT * FROM items WHERE user_id = ? AND sync_status != 'synced'", userId) { it.toItem() }

fun Db.pendingCount(userId: String): Int =
    queryOne("SELECT count(*) AS n FROM items WHERE user_id = ? AND sync_status != 'synced'", userId) {
        it.long("n").toInt()
    } ?: 0

data class CategoryCount(
    val category: String,
    val count: Int,
    val color: IconColor = IconColor.Grey,
    /** Notes of each color in the category. */
    val colorCounts: Map<IconColor, Int> = emptyMap(),
) {
    /** The pill's count: all its notes, or only those in `color`. */
    fun count(color: IconColor?): Int = if (color == null) count else colorCounts[color] ?: 0
}

/**
 * Active note count per category, ordered by category name, with the count
 * per color. `color` is the color of the category's most recently edited note.
 */
/**
 * The names of each tab's clues, newest first: the title, or the start of
 * the text when there's no title. For the Edit order list.
 */
fun Db.clueNamesByCategory(userId: String?): Map<String, List<String>> {
    val names = LinkedHashMap<String, MutableList<String>>()
    query(
        "SELECT coalesce(icon, 'note') AS category, title, content FROM items " +
            "WHERE deleted_at IS NULL AND archived_at IS NULL AND user_id IS ? ORDER BY updated_at DESC",
        userId,
    ) { Triple(it.string("category"), it.stringOrNull("title") ?: "", it.stringOrNull("content") ?: "") }.forEach { (category, title, content) ->
        val name = title.trim().ifEmpty { content.trim().take(40) }
        if (name.isNotEmpty()) names.getOrPut(IconRenames.current(category)) { mutableListOf() } += name
    }
    return names
}

fun Db.categoryCounts(userId: String?): List<CategoryCount> {
    data class Group(val category: String, val color: IconColor, val n: Int, val latest: Long)
    val groups = query(
        "SELECT coalesce(icon, 'note') AS category, icon_color, count(*) AS n, max(updated_at) AS latest FROM items " +
            "WHERE deleted_at IS NULL AND archived_at IS NULL AND user_id IS ? " +
            "GROUP BY category, icon_color ORDER BY category",
        userId,
    ) { Group(it.string("category"), IconColor.fromStored(it.stringOrNull("icon_color")), it.long("n").toInt(), it.long("latest")) }
    // A name the icon pack has since renamed joins the icon's pill.
    return groups.groupBy { IconRenames.current(it.category) }.map { (category, rows) ->
        val byColor = rows.groupBy { it.color }.mapValues { (_, r) -> r.sumOf { it.n } }
        CategoryCount(category, rows.sumOf { it.n }, rows.maxBy { it.latest }.color, byColor)
    }.sortedBy { it.category }
}

fun Db.cursor(userId: String): Long =
    queryOne("SELECT cursor FROM item_sync_checkpoints WHERE user_id = ?", userId) { it.long("cursor") } ?: 0

fun Db.setCursor(cursor: Long, userId: String) = execute(
    "INSERT INTO item_sync_checkpoints (user_id, cursor) VALUES (?, ?) " +
        "ON CONFLICT (user_id) DO UPDATE SET cursor = excluded.cursor",
    userId, cursor,
)

/** How the home list is ordered. Pinned notes always come first. */
enum class NoteSort(val key: String, val title: String, internal val orderSql: String) {
    Newest("newest", "Newest first", "created_at DESC"),
    Oldest("oldest", "Oldest first", "created_at ASC"),
    LastEdited("lastEdited", "Last edited", "updated_at DESC, created_at DESC"),
    // A–Z goes by the title, or the text when there's no title.
    Alphabetical(
        "alphabetical", "A–Z",
        "CASE WHEN trim(search_title) <> '' THEN search_title ELSE search_content END COLLATE NOCASE ASC, created_at DESC",
    );

    companion object {
        fun fromKey(key: String?): NoteSort = entries.firstOrNull { it.key == key } ?: Newest
    }
}
