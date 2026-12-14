// The one-note widget (2 × 2): a picked note, tap to copy. Without a pick it
// shows the first pinned note, then the first note, as on iOS.
package com.forgottenthings.forgotten_things

import android.content.Context
import androidx.compose.runtime.Composable
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.datastore.preferences.core.Preferences
import androidx.glance.GlanceId
import androidx.glance.GlanceModifier
import androidx.glance.LocalContext
import androidx.glance.LocalSize
import androidx.glance.action.clickable
import androidx.glance.appwidget.GlanceAppWidget
import androidx.glance.appwidget.GlanceAppWidgetReceiver
import androidx.glance.appwidget.SizeMode
import androidx.glance.appwidget.action.actionStartActivity
import androidx.glance.appwidget.provideContent
import androidx.glance.currentState
import androidx.glance.layout.Alignment
import androidx.glance.layout.Column
import androidx.glance.layout.Row
import androidx.glance.layout.Spacer
import androidx.glance.layout.fillMaxSize
import androidx.glance.layout.fillMaxWidth
import androidx.glance.layout.height
import androidx.glance.layout.width
import androidx.glance.state.GlanceStateDefinition
import androidx.glance.state.PreferencesGlanceStateDefinition
import androidx.glance.text.FontWeight
import androidx.glance.text.Text
import androidx.glance.text.TextStyle

class NoteWidgetReceiver : GlanceAppWidgetReceiver() {
    override val glanceAppWidget: GlanceAppWidget = NoteWidget()
}

class NoteWidget : GlanceAppWidget() {
    override val sizeMode: SizeMode = SizeMode.Exact
    override val stateDefinition: GlanceStateDefinition<*> = PreferencesGlanceStateDefinition

    override suspend fun provideGlance(context: Context, id: GlanceId) {
        provideContent {
            val state = currentState<Preferences>()
            state[WidgetKeys.version]
            val items = WidgetDataStore.loadSnapshot(context)?.items.orEmpty()
            val picked = state[WidgetKeys.noteId]?.let { id -> items.firstOrNull { it.id == id } }
            NoteContent(picked ?: items.firstOrNull { it.isPinned } ?: items.firstOrNull())
        }
    }
}

@Composable
private fun NoteContent(item: WidgetItem?) {
    val context = LocalContext.current
    WidgetSurface(padding = 14) {
        when {
            WidgetDataStore.notesArePrivate(context) -> PrivateNotice(compact = true)
            item == null -> EmptyNotice(compact = true)
            else -> Note(item)
        }
    }
}

@Composable
private fun Note(item: WidgetItem) {
    val context = LocalContext.current
    val roomy = LocalSize.current.height >= 150.dp
    Column(
        GlanceModifier.fillMaxSize().clickable(actionStartActivity(WidgetDataStore.copyIntent(context, item.id))),
    ) {
        Row(GlanceModifier.fillMaxWidth(), verticalAlignment = Alignment.Top) {
            IconTile(item.icon, 40, item.color)
            Spacer(GlanceModifier.defaultWeight())
            if (item.isPinned) TintedIcon(R.drawable.ic_item_pin, 14, WidgetColors.secondary, context.getString(R.string.widget_pinned))
        }
        Spacer(GlanceModifier.defaultWeight())
        if (item.hasTitle) {
            Text(
                item.displayTitle,
                style = TextStyle(color = WidgetColors.secondary, fontSize = 13.sp, fontWeight = FontWeight.Bold),
                maxLines = 1,
            )
        }
        Text(
            item.copyText,
            style = TextStyle(color = WidgetColors.primary, fontSize = if (item.hasTitle) 17.sp else 16.sp, fontWeight = FontWeight.Bold),
            maxLines = if (roomy) (if (item.hasTitle) 2 else 3) else 1,
        )
        if (roomy) {
            Spacer(GlanceModifier.height(8.dp))
            Row(verticalAlignment = Alignment.CenterVertically) {
                TintedIcon(R.drawable.ic_line_copy, 14, WidgetColors.secondary)
                Spacer(GlanceModifier.width(6.dp))
                Text(
                    context.getString(R.string.widget_tap_to_copy),
                    style = TextStyle(color = WidgetColors.secondary, fontSize = 12.sp, fontWeight = FontWeight.Medium),
                    maxLines = 1,
                )
            }
        }
    }
}
