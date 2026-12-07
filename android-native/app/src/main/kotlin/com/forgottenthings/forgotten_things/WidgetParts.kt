// Pieces both Glance widgets share. Colors come from the widget_* color
// resources, which follow day and night and, on Android 12+, the
// wallpaper's Material You palette (values-v31).
package com.forgottenthings.forgotten_things

import androidx.annotation.DrawableRes
import androidx.compose.runtime.Composable
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.glance.ColorFilter
import androidx.glance.GlanceModifier
import androidx.glance.Image
import androidx.glance.ImageProvider
import androidx.glance.LocalContext
import androidx.glance.action.clickable
import androidx.glance.appwidget.action.actionStartActivity
import androidx.glance.appwidget.appWidgetBackground
import androidx.glance.appwidget.cornerRadius
import androidx.glance.background
import androidx.glance.layout.Alignment
import androidx.glance.layout.Box
import androidx.glance.layout.Column
import androidx.glance.layout.ColumnScope
import androidx.glance.layout.Spacer
import androidx.glance.layout.fillMaxSize
import androidx.glance.layout.height
import androidx.glance.layout.padding
import androidx.glance.layout.size
import androidx.glance.text.FontWeight
import androidx.glance.text.Text
import androidx.glance.text.TextAlign
import androidx.glance.text.TextStyle
import androidx.glance.unit.ColorProvider
import com.forgottenthings.clue.core.IconColor
import com.forgottenthings.forgotten_things.ui.ClueIcons
import com.forgottenthings.forgotten_things.ui.Palette
import com.forgottenthings.forgotten_things.ui.iconColor

object WidgetColors {
    /** A note's icon color, the same Hewar steps as the app, light and dark. */
    fun icon(stored: String?): ColorProvider = when (val color = IconColor.fromStored(stored)) {
        IconColor.Blue -> accent
        else -> androidx.glance.color.ColorProvider(
            day = Palette.iconColor(color, dark = false),
            night = Palette.iconColor(color, dark = true),
        )
    }

    val primary = ColorProvider(R.color.widget_text_primary)
    val secondary = ColorProvider(R.color.widget_text_secondary)
    val chipText = ColorProvider(R.color.widget_text_chip)
    val accent = ColorProvider(R.color.widget_accent)
    val onAccent = ColorProvider(R.color.widget_accent_on)
}

/** The widget's rounded background, matching the launcher's corner radius on Android 12+. */
@Composable
fun WidgetSurface(padding: Int, content: @Composable () -> Unit) {
    Box(
        GlanceModifier.fillMaxSize()
            .appWidgetBackground()
            .background(ImageProvider(R.drawable.widget_bg))
            .cornerRadius(22.dp)
            .padding(padding.dp),
    ) {
        content()
    }
}

@Composable
fun TintedIcon(@DrawableRes res: Int, size: Int, color: ColorProvider, description: String? = null) {
    Image(
        ImageProvider(res),
        contentDescription = description,
        modifier = GlanceModifier.size(size.dp),
        colorFilter = ColorFilter.tint(color),
    )
}

/** A note's icon on a soft card, like the app's icon tiles. */
@Composable
fun IconTile(icon: String, size: Int, color: String? = null) {
    Box(
        GlanceModifier.size(size.dp).background(ImageProvider(R.drawable.widget_icon_tile)),
        contentAlignment = Alignment.Center,
    ) {
        TintedIcon(ClueIcons.item(icon), (size * 0.56f).toInt(), WidgetColors.icon(color), WidgetDataStore.displayName(icon))
    }
}

@Composable
fun PrivateNotice(compact: Boolean = false) {
    val context = LocalContext.current
    CenteredNotice(compact) {
        TintedIcon(R.drawable.ic_line_lock_locked, if (compact) 22 else 26, WidgetColors.accent)
        Spacer(GlanceModifier.height(8.dp))
        NoticeText(context.getString(R.string.widget_notes_private), compact, bold = true)
    }
}

@Composable
fun EmptyNotice(compact: Boolean = false) {
    val context = LocalContext.current
    CenteredNotice(compact) {
        NoticeText(context.getString(R.string.widget_empty), compact, bold = false)
    }
}

@Composable
private fun CenteredNotice(compact: Boolean, content: @Composable ColumnScope.() -> Unit) {
    val context = LocalContext.current
    Column(
        GlanceModifier.fillMaxSize()
            .padding(horizontal = if (compact) 4.dp else 16.dp)
            .clickable(actionStartActivity(WidgetDataStore.openIntent(context))),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalAlignment = Alignment.CenterVertically,
        content = content,
    )
}

@Composable
private fun NoticeText(text: String, compact: Boolean, bold: Boolean) {
    Text(
        text,
        style = TextStyle(
            color = if (bold) WidgetColors.primary else WidgetColors.secondary,
            fontSize = if (compact) 13.sp else 15.sp,
            fontWeight = if (bold) FontWeight.Bold else FontWeight.Medium,
            textAlign = TextAlign.Center,
        ),
    )
}
