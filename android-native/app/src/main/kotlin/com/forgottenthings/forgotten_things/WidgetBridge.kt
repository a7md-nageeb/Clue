// Feeds the home-screen widget: writes the snapshot.json and icon PNGs the
// widget reads, as lib/core/widgets/widget_snapshot.dart and
// widget_updater.dart did, then asks the widget to redraw.
package com.forgottenthings.forgotten_things

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.PorterDuff
import android.graphics.PorterDuffColorFilter
import android.util.Log
import androidx.core.content.ContextCompat
import com.forgottenthings.clue.core.Item
import com.forgottenthings.clue.core.notePage
import com.forgottenthings.forgotten_things.ui.ClueIcons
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
import java.io.ByteArrayOutputStream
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
        if (items.isEmpty()) {
            snapshot.delete()
            return
        }
        val categories = items.groupingBy { it.icon?.trim()?.takeIf(String::isNotEmpty) ?: "note" }.eachCount()
            .entries.sortedByDescending { it.value }
        val icons = items.map { it.icon ?: "note" }.toSet() + categories.map { it.key }

        writePng(WidgetDataStore.logoFile(context)) { logo() }
        writePng(WidgetDataStore.copyFile(context)) { icon(R.drawable.ic_line_copy, 0xFF5C5C5E.toInt()) }
        for (icon in icons) writePng(WidgetDataStore.iconFile(context, icon)) { icon(ClueIcons.item(icon), 0xFF000000.toInt()) }

        val payload = JSONObject()
            .put("totalCount", items.size)
            .put("categories", JSONArray(categories.map { JSONObject().put("icon", it.key).put("count", it.value) }))
            .put("items", JSONArray(items.map { item ->
                val hasTitle = item.title.trim().isNotEmpty()
                JSONObject()
                    .put("id", item.id)
                    .put("title", item.title)
                    .put("content", item.content)
                    .put("icon", item.icon ?: "note")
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

    /** Writes only when the bytes changed, so the widget doesn't reload identical images. */
    private fun writePng(file: File, render: () -> Bitmap) {
        val bytes = ByteArrayOutputStream().also { render().compress(Bitmap.CompressFormat.PNG, 100, it) }.toByteArray()
        if (file.exists() && file.readBytes().contentEquals(bytes)) return
        file.parentFile?.mkdirs()
        file.writeBytes(bytes)
    }

    private fun icon(res: Int, color: Int, size: Int = 60): Bitmap {
        val bitmap = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
        val drawable = ContextCompat.getDrawable(context, res)!!.mutate()
        drawable.colorFilter = PorterDuffColorFilter(color, PorterDuff.Mode.SRC_IN)
        drawable.setBounds(0, 0, size, size)
        drawable.draw(Canvas(bitmap))
        return bitmap
    }

    /** The logo at 270 × 96, as the Flutter app rasterised it. */
    private fun logo(): Bitmap {
        val source = BitmapFactory.decodeResource(context.resources, R.drawable.clue_logo)
        val scale = minOf(270f / source.width, 96f / source.height)
        return Bitmap.createScaledBitmap(source, (source.width * scale).toInt(), (source.height * scale).toInt(), true)
    }
}
