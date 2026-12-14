// Picks the note a one-note widget shows. Backing out keeps the widget with
// its default note (first pinned, then first).
package com.forgottenthings.forgotten_things

import androidx.compose.ui.res.stringResource
import com.forgottenthings.clue.core.IconColor
import com.forgottenthings.forgotten_things.ui.iconColor
import android.appwidget.AppWidgetManager
import android.content.Intent
import android.content.res.Configuration
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.glance.appwidget.GlanceAppWidgetManager
import androidx.glance.appwidget.state.updateAppWidgetState
import com.forgottenthings.forgotten_things.ui.ItemIcon
import com.forgottenthings.forgotten_things.ui.Palette
import com.forgottenthings.forgotten_things.ui.nunito
import com.forgottenthings.forgotten_things.ui.white
import kotlinx.coroutines.launch

class NoteWidgetConfigureActivity : ComponentActivity() {
    private var appWidgetId = AppWidgetManager.INVALID_APPWIDGET_ID

    override fun onCreate(savedInstanceState: Bundle?) {
        enableEdgeToEdge()
        super.onCreate(savedInstanceState)
        appWidgetId = intent.getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, AppWidgetManager.INVALID_APPWIDGET_ID)
        if (appWidgetId == AppWidgetManager.INVALID_APPWIDGET_ID) {
            finish()
            return
        }
        setResult(RESULT_OK, Intent().putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, appWidgetId))

        val items = WidgetDataStore.loadSnapshot(this)?.sorted.orEmpty()
        val dark = (resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK) == Configuration.UI_MODE_NIGHT_YES
        setContent {
            val scope = rememberCoroutineScope()
            Picker(items, dark) { item ->
                scope.launch {
                    val glanceId = GlanceAppWidgetManager(this@NoteWidgetConfigureActivity).getGlanceIdBy(appWidgetId)
                    updateAppWidgetState(this@NoteWidgetConfigureActivity, glanceId) { it[WidgetKeys.noteId] = item.id }
                    NoteWidget().update(this@NoteWidgetConfigureActivity, glanceId)
                    finish()
                }
            }
        }
    }
}

@Composable
private fun Picker(items: List<WidgetItem>, dark: Boolean, onPick: (WidgetItem) -> Unit) {
    val text = if (dark) androidx.compose.ui.graphics.Color.White else Palette.charcoal900
    val secondary = if (dark) white(0.58f) else Palette.charcoal500
    val card = if (dark) Palette.darkCard else androidx.compose.ui.graphics.Color.White
    val border = if (dark) white(0.08f) else androidx.compose.ui.graphics.Color.Black.copy(alpha = 0.06f)
    Column(
        Modifier.fillMaxSize().background(Palette.background(dark))
            .windowInsetsPadding(WindowInsets.safeDrawing)
            .padding(horizontal = 16.dp),
    ) {
        Text(stringResource(R.string.widget_configure_title), style = nunito(24f, 700, text), modifier = Modifier.padding(top = 20.dp, bottom = 4.dp))
        Text(stringResource(R.string.widget_configure_message), style = nunito(15f, 400, secondary))
        Spacer(Modifier.size(16.dp))
        if (items.isEmpty()) {
            Text(
                stringResource(R.string.widget_configure_empty),
                style = nunito(15f, 500, secondary),
                modifier = Modifier.padding(top = 24.dp),
            )
            return@Column
        }
        LazyColumn(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            items(items, key = { it.id }) { item ->
                val shape = RoundedCornerShape(16.dp)
                Row(
                    Modifier.fillMaxWidth().clip(shape).background(card).border(1.dp, border, shape)
                        .clickable { onPick(item) }
                        .padding(horizontal = 12.dp, vertical = 10.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    val tint = Palette.iconColor(IconColor.fromStored(item.color), dark)
                    Box(
                        Modifier.size(36.dp).clip(RoundedCornerShape(11.dp))
                            .background(tint.copy(alpha = if (dark) 0.16f else 0.12f)),
                        contentAlignment = Alignment.Center,
                    ) { ItemIcon(item.icon, 20.dp, tint) }
                    Spacer(Modifier.width(12.dp))
                    Column(Modifier.weight(1f)) {
                        if (item.hasTitle) {
                            Text(item.displayTitle, style = nunito(13f, 600, secondary), maxLines = 1, overflow = TextOverflow.Ellipsis)
                        }
                        Text(item.copyText, style = nunito(16f, 700, text), maxLines = 1, overflow = TextOverflow.Ellipsis)
                    }
                }
            }
            item { Spacer(Modifier.size(16.dp)) }
        }
    }
}
