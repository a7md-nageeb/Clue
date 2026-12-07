// Feeds the home-screen widgets: writes the snapshot.json they read, as
// lib/core/widgets/widget_snapshot.dart did, then asks them to redraw.
package com.forgottenthings.forgotten_things

import android.content.Context
import android.util.Log
import com.forgottenthings.clue.core.IconRenames
import com.forgottenthings.clue.core.Item
import com.forgottenthings.clue.core.notePage
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.FlowPreview
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.flatMapLatest
import kotlinx.coroutines.flow.flowOf
import kotlinx.coroutines.launch
import kotlinx.coroutines.delay
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import java.io.File

private const val TAG = "ClueWidget"

class WidgetBridge(private val app: ClueApp) {
    private val context: Context get() = app

    @OptIn(ExperimentalCoroutinesApi::class, FlowPreview::class)
    fun start(scope: CoroutineScope) {
        val visible = combine(app.userId, app.settings.guestMode, app.settings.biometricsEnabled) { userId, guest, locked ->
            // Nothing shows while the app is locked or nobody is signed in.
            if (locked || (userId == null && !guest)) null else userId to true
        }.distinctUntilChanged()
        scope.launch {
            visible.flatMapLatest { target ->
                if (target == null) flowOf(emptyList())
                else app.store.observe { it.notePage(target.first, limit = Int.MAX_VALUE) }
            }.distinctUntilChanged().collectLatest { items ->
                // Privacy clears happen at once; ordinary edits are coalesced.
                if (items.isNotEmpty()) delay(300)
                try {
                    withContext(Dispatchers.IO) { write(items) }
                } catch (error: Exception) {
                    Log.e(TAG, "Widget snapshot write failed", error)
                }
                ForgottenThingsWidgetProvider.refreshAll(context)
            }
        }
    }

    private fun write(items: List<Item>) {
        val directory = WidgetDataStore.dataDirectory(context).apply { mkdirs() }
        val snapshot = WidgetDataStore.snapshotFile(context)
        // The old RemoteViews widget read PNGs from here; the Glance widgets don't.
        directory.listFiles { file -> file.extension == "png" }?.forEach { it.delete() }
        if (items.isEmpty()) {
            snapshot.delete()
            return
        }
        fun category(item: Item) = item.icon?.trim()?.takeIf(String::isNotEmpty)?.let(IconRenames::current) ?: "note"
        val categories = items.groupingBy(::category).eachCount()
            .entries.sortedByDescending { it.value }

        val payload = JSONObject()
            .put("totalCount", items.size)
            .put("categories", JSONArray(categories.map { JSONObject().put("icon", it.key).put("count", it.value) }))
            .put("items", JSONArray(items.map { item ->
                val hasTitle = item.title.trim().isNotEmpty()
                JSONObject()
                    .put("id", item.id)
                    .put("title", item.title)
                    .put("content", item.content)
                    .put("icon", category(item))
                    .apply { item.color.stored?.let { put("color", it) } }
                    .put("isPinned", item.isPinned)
                    .put("hasTitle", hasTitle)
                    .put("displayTitle", if (hasTitle) item.title.trim() else item.content.trim())
            }))
        val temporary = File(directory, "snapshot.${System.nanoTime()}.tmp")
        try {
            temporary.writeText(payload.toString())
            if (!temporary.renameTo(snapshot)) error("Couldn't replace the snapshot")
        } finally {
            temporary.delete()
        }
    }
}
