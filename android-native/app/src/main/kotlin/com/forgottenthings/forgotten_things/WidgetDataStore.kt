package com.forgottenthings.forgotten_things

import android.content.Context
import android.content.Intent
import android.net.Uri
import org.json.JSONArray
import org.json.JSONObject
import java.io.File

data class WidgetCategory(
    val icon: String,
    val count: Int,
)

data class WidgetItem(
    val id: String,
    val title: String,
    val content: String,
    val icon: String,
    val color: String? = null,
    val isPinned: Boolean,
    val hasTitle: Boolean,
    val displayTitle: String,
) {
    /** What a tap copies: the note's text, or its title when it has none. */
    val copyText: String get() = content.ifBlank { displayTitle }
}

data class WidgetSnapshot(
    val totalCount: Int,
    val categories: List<WidgetCategory>,
    val items: List<WidgetItem>,
) {
    /** Pinned notes first, as the app lists them. */
    val sorted: List<WidgetItem> get() = items.filter { it.isPinned } + items.filterNot { it.isPinned }
}

/** The snapshot WidgetBridge writes and the widgets read, plus their links. */
object WidgetDataStore {
    const val ACTION_COPY = "com.forgottenthings.forgotten_things.action.COPY"
    const val EXTRA_ITEM_ID = "com.forgottenthings.forgotten_things.EXTRA_ITEM_ID"

    fun dataDirectory(context: Context): File = File(context.filesDir, "widget_data")

    fun snapshotFile(context: Context): File = File(dataDirectory(context), "snapshot.json")

    fun copyUri(itemId: String): Uri =
        Uri.Builder().scheme("clue-widget").authority("copy").appendPath(itemId).build()

    /** Opens the invisible copy activity, which copies the note and shows a toast. */
    fun copyIntent(context: Context, itemId: String): Intent =
        Intent(context, WidgetCopyActivity::class.java).apply {
            action = ACTION_COPY
            data = copyUri(itemId)
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_NO_ANIMATION or
                Intent.FLAG_ACTIVITY_EXCLUDE_FROM_RECENTS
        }

    fun openIntent(context: Context): Intent =
        Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_NEW_TASK
        }

    fun createIntent(context: Context): Intent =
        Intent(Intent.ACTION_VIEW, Uri.parse("forgotten-things://create"), context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_NEW_TASK
        }

    /** "person-square" -> "Person square", "sticky-note" -> "Sticky note". */
    fun displayName(icon: String): String {
        val words = mutableListOf<String>()
        val current = StringBuilder()
        for (character in icon) {
            if (character == '-' || character == '_' || character.isUpperCase()) {
                if (current.isNotEmpty()) words.add(current.toString())
                current.clear()
                if (character.isUpperCase()) current.append(character)
            } else {
                current.append(character)
            }
        }
        if (current.isNotEmpty()) words.add(current.toString())
        return words.joinToString(" ") { it.lowercase() }.replaceFirstChar { it.uppercase() }
    }

    /** App lock hides notes from the widget. The app's own settings, see AppSettings. */
    fun notesArePrivate(context: Context): Boolean =
        context.getSharedPreferences("clue", Context.MODE_PRIVATE)
            .getBoolean("biometrics_enabled", false)

    fun loadSnapshot(context: Context): WidgetSnapshot? {
        if (notesArePrivate(context)) return null
        val file = snapshotFile(context)
        if (!file.exists()) return null
        return try {
            val root = JSONObject(file.readText())
            val categoryArray = root.optJSONArray("categories") ?: JSONArray()
            val categories = (0 until categoryArray.length()).map { i ->
                val obj = categoryArray.getJSONObject(i)
                WidgetCategory(obj.optString("icon", "note"), obj.optInt("count", 0))
            }
            val itemArray = root.optJSONArray("items") ?: JSONArray()
            val items = (0 until itemArray.length()).map { i ->
                val obj = itemArray.getJSONObject(i)
                val title = obj.optString("title", "")
                val content = obj.optString("content", "")
                val hasTitle = obj.optBoolean("hasTitle", title.isNotBlank())
                WidgetItem(
                    id = obj.optString("id"),
                    title = title,
                    content = content,
                    icon = obj.optString("icon", "note"),
                    color = obj.optString("color").ifEmpty { null },
                    isPinned = obj.optBoolean("isPinned", false),
                    hasTitle = hasTitle,
                    displayTitle = obj.optString("displayTitle", if (hasTitle) title else content),
                )
            }
            WidgetSnapshot(root.optInt("totalCount", items.size), categories, items)
        } catch (_: Exception) {
            null
        }
    }
}
