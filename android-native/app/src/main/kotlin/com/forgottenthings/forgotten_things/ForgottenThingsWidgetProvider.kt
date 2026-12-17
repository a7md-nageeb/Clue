// The Notes widget: the logo and a + button, filter chips, and the notes,
// each a tap away from copying. Built with Glance, which keeps one session
// per widget and redraws only when the snapshot or the filter changes.
// The receiver keeps the Flutter app's class name so placed widgets survive.
package com.forgottenthings.forgotten_things

import com.forgottenthings.clue.core.IconRenames
import android.content.Context
import androidx.compose.runtime.Composable
import androidx.compose.ui.unit.DpSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.datastore.preferences.core.Preferences
import androidx.datastore.preferences.core.longPreferencesKey
import androidx.datastore.preferences.core.stringPreferencesKey
import androidx.glance.GlanceId
import androidx.glance.GlanceModifier
import androidx.glance.Image
import androidx.glance.ImageProvider
import androidx.glance.LocalContext
import androidx.glance.LocalSize
import androidx.glance.action.ActionParameters
import androidx.glance.action.actionParametersOf
import androidx.glance.action.clickable
import androidx.glance.appwidget.GlanceAppWidget
import androidx.glance.appwidget.GlanceAppWidgetManager
import androidx.glance.appwidget.GlanceAppWidgetReceiver
import androidx.glance.appwidget.SizeMode
import androidx.glance.appwidget.action.ActionCallback
import androidx.glance.appwidget.action.actionRunCallback
import androidx.glance.appwidget.action.actionStartActivity
import androidx.glance.appwidget.lazy.LazyColumn
import androidx.glance.appwidget.lazy.items
import androidx.glance.appwidget.provideContent
import androidx.glance.appwidget.state.updateAppWidgetState
import androidx.glance.background
import androidx.glance.currentState
import androidx.glance.layout.Alignment
import androidx.glance.layout.Box
import androidx.glance.layout.Column
import androidx.glance.layout.Row
import androidx.glance.layout.Spacer
import androidx.glance.layout.fillMaxSize
import androidx.glance.layout.fillMaxWidth
import androidx.glance.layout.height
import androidx.glance.layout.padding
import androidx.glance.layout.size
import androidx.glance.layout.width
import androidx.glance.state.GlanceStateDefinition
import androidx.glance.state.PreferencesGlanceStateDefinition
import androidx.glance.text.FontWeight
import androidx.glance.text.Text
import androidx.glance.text.TextStyle

class ForgottenThingsWidgetProvider : GlanceAppWidgetReceiver() {
    override val glanceAppWidget: GlanceAppWidget = NotesWidget()

    companion object {
        /** Redraws every placed Clue widget with the latest snapshot. */
        suspend fun refreshAll(context: Context) {
            val manager = GlanceAppWidgetManager(context)
            val version = System.nanoTime()
            for ((widget, type) in listOf(NotesWidget() to NotesWidget::class.java, NoteWidget() to NoteWidget::class.java)) {
                for (id in manager.getGlanceIds(type)) {
                    updateAppWidgetState(context, id) { it[WidgetKeys.version] = version }
                    widget.update(context, id)
                }
            }
        }
    }
}

object WidgetKeys {
    /** Bumped on every snapshot write, so each widget recomposes and rereads it. */
    val version = longPreferencesKey("snapshot_version")
    /** The Notes widget's chip: a category icon, or absent for All. */
    val filter = stringPreferencesKey("filter")
    /** The one-note widget's picked note. */
    val noteId = stringPreferencesKey("note_id")
}

class NotesWidget : GlanceAppWidget() {
    override val sizeMode: SizeMode = SizeMode.Exact
    override val stateDefinition: GlanceStateDefinition<*> = PreferencesGlanceStateDefinition

    override suspend fun provideGlance(context: Context, id: GlanceId) {
        provideContent {
            val state = currentState<Preferences>()
            state[WidgetKeys.version]
            NotesContent(WidgetDataStore.loadSnapshot(context), state[WidgetKeys.filter])
        }
    }
}

class FilterAction : ActionCallback {
    override suspend fun onAction(context: Context, glanceId: GlanceId, parameters: ActionParameters) {
        val icon = parameters[filterParam]
        updateAppWidgetState(context, glanceId) { prefs ->
            if (icon.isNullOrEmpty()) prefs.remove(WidgetKeys.filter) else prefs[WidgetKeys.filter] = icon
        }
        NotesWidget().update(context, glanceId)
    }

    companion object {
        val filterParam = ActionParameters.Key<String>("icon")
    }
}

@Composable
private fun NotesContent(snapshot: WidgetSnapshot?, filter: String?) {
    val context = LocalContext.current
    val size = LocalSize.current
    WidgetSurface(padding = 12) {
        if (WidgetDataStore.notesArePrivate(context)) {
            PrivateNotice()
            return@WidgetSurface
        }
        Column(GlanceModifier.fillMaxSize()) {
            if (size.height >= 200.dp) {
                Header(snapshot?.totalCount ?: 0)
                Spacer(GlanceModifier.height(10.dp))
            }
            if (snapshot == null || snapshot.items.isEmpty()) {
                EmptyNotice()
                return@Column
            }
            // A stale filter (its notes were deleted) falls back to All.
            // A filter saved under a name the icon pack has since renamed keeps working.
            val active = filter?.let(IconRenames::current)?.takeIf { icon -> snapshot.categories.any { it.icon == icon } }
            if (snapshot.categories.size > 1 && size.height >= 150.dp) {
                Chips(snapshot, active, size)
                Spacer(GlanceModifier.height(8.dp))
            }
            val notes = snapshot.sorted.filter { active == null || it.icon == active }
            LazyColumn(GlanceModifier.fillMaxSize()) {
                items(notes, itemId = { it.id.hashCode().toLong() }) { item ->
                    Column(GlanceModifier.fillMaxWidth().padding(bottom = 6.dp)) {
                        NoteRow(item)
                    }
                }
            }
        }
    }
}

@Composable
private fun Header(count: Int) {
    val context = LocalContext.current
    Row(GlanceModifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Image(
            ImageProvider(R.drawable.clue_logo),
            contentDescription = context.getString(R.string.widget_open),
            modifier = GlanceModifier.height(26.dp).width(72.dp)
                .clickable(actionStartActivity(WidgetDataStore.openIntent(context))),
        )
        Spacer(GlanceModifier.width(8.dp))
        Text(
            context.resources.getQuantityString(R.plurals.notes_count, count, count),
            style = TextStyle(color = WidgetColors.secondary, fontSize = 13.sp, fontWeight = FontWeight.Medium),
            modifier = GlanceModifier.defaultWeight(),
            maxLines = 1,
        )
        Box(
            GlanceModifier.size(36.dp)
                .background(ImageProvider(R.drawable.widget_plus_bg))
                .clickable(actionStartActivity(WidgetDataStore.createIntent(context))),
            contentAlignment = Alignment.Center,
        ) {
            Image(ImageProvider(R.drawable.widget_ic_plus), contentDescription = context.getString(R.string.widget_new_note), modifier = GlanceModifier.size(20.dp))
        }
    }
}

/** "All" first, then the most used categories that fit on one line. */
@Composable
private fun Chips(snapshot: WidgetSnapshot, active: String?, size: DpSize) {
    val available = size.width.value - 24f - ALL_CHIP_WIDTH
    val fitting = (available / (CHIP_WIDTH + CHIP_GAP)).toInt().coerceAtLeast(0)
    val context = LocalContext.current
    Row(GlanceModifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Chip(label = context.getString(R.string.widget_all_count, snapshot.totalCount), icon = null, selected = active == null, value = "")
        for (category in snapshot.categories.take(fitting)) {
            Spacer(GlanceModifier.width(CHIP_GAP.dp))
            Chip(label = category.count.toString(), icon = category.icon, selected = active == category.icon, value = category.icon)
        }
    }
}

private const val ALL_CHIP_WIDTH = 62f
private const val CHIP_WIDTH = 54f
private const val CHIP_GAP = 6f

@Composable
private fun Chip(label: String, icon: String?, selected: Boolean, value: String) {
    val color = if (selected) WidgetColors.onAccent else WidgetColors.chipText
    Row(
        GlanceModifier.height(32.dp)
            .background(ImageProvider(if (selected) R.drawable.widget_chip_selected else R.drawable.widget_chip_idle))
            .padding(horizontal = 11.dp)
            .clickable(actionRunCallback<FilterAction>(actionParametersOf(FilterAction.filterParam to value))),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        if (icon != null) {
            TintedIcon(com.forgottenthings.forgotten_things.ui.ClueIcons.item(icon), 16,
                color, WidgetDataStore.displayName(icon))
            Spacer(GlanceModifier.width(5.dp))
        }
        Text(label, style = TextStyle(color = color, fontSize = 13.sp, fontWeight = FontWeight.Bold), maxLines = 1)
    }
}

@Composable
private fun NoteRow(item: WidgetItem) {
    val context = LocalContext.current
    Row(
        GlanceModifier.fillMaxWidth()
            .background(ImageProvider(R.drawable.widget_item_bg))
            .padding(start = 10.dp, end = 12.dp, top = 9.dp, bottom = 9.dp)
            .clickable(actionStartActivity(WidgetDataStore.copyIntent(context, item.id))),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        IconTile(item.icon, 34, item.color)
        Spacer(GlanceModifier.width(10.dp))
        Column(GlanceModifier.defaultWeight()) {
            if (item.hasTitle) {
                Text(
                    item.displayTitle,
                    style = TextStyle(color = WidgetColors.secondary, fontSize = 12.sp, fontWeight = FontWeight.Medium),
                    maxLines = 1,
                )
            }
            Text(
                item.copyText,
                style = TextStyle(color = WidgetColors.primary, fontSize = 15.sp, fontWeight = FontWeight.Bold),
                maxLines = 1,
            )
        }
        Spacer(GlanceModifier.width(8.dp))
        TintedIcon(R.drawable.ic_line_copy, 18, WidgetColors.secondary, context.getString(R.string.widget_copy))
    }
}
