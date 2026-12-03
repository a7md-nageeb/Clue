// lib/features/items/widgets/item_more_menu.dart and delete_item_sheet.dart.
package com.forgottenthings.forgotten_things.items

import dev.chrisbanes.haze.blur.HazeColorEffect
import dev.chrisbanes.haze.blur.HazeBlurStyleScope
import com.forgottenthings.forgotten_things.ui.glassBlur
import com.forgottenthings.forgotten_things.ui.LocalRootHaze
import androidx.annotation.DrawableRes
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.forgottenthings.clue.core.Item
import com.forgottenthings.forgotten_things.R
import com.forgottenthings.forgotten_things.ui.BoxShadow
import com.forgottenthings.forgotten_things.ui.Clue
import com.forgottenthings.forgotten_things.ui.DangerButton
import com.forgottenthings.forgotten_things.ui.Icon
import com.forgottenthings.forgotten_things.ui.ItemIcon
import com.forgottenthings.forgotten_things.ui.Palette
import com.forgottenthings.forgotten_things.ui.SecondaryButton
import com.forgottenthings.forgotten_things.ui.boxDecoration
import com.forgottenthings.forgotten_things.ui.boxShadows
import com.forgottenthings.forgotten_things.ui.glassCard
import com.forgottenthings.forgotten_things.ui.nunito
import com.forgottenthings.forgotten_things.ui.tap
import com.forgottenthings.forgotten_things.ui.white
import kotlin.math.roundToInt

/** Where a menu opens, in root pixels. */
sealed interface MenuPlacement {
    /** Under a header button whose top is at `y`, right-aligned to the 20 pt margin. */
    data class Below(val y: Float) : MenuPlacement
    /** At a long-press point. */
    data class At(val x: Float, val y: Float) : MenuPlacement
}

private const val MENU_WIDTH = 224
val MenuShadows = arrayOf(BoxShadow(Color(0x0A000000), 4f, 2f, dy = 4f), BoxShadow(Color(0x0A000000), 2f, 1f))

@Composable
fun MoreMenu(item: Item, placement: MenuPlacement, dismiss: () -> Unit, notes: NoteActions) {
    val dark = Clue.dark
    val density = LocalDensity.current
    BoxWithConstraints(Modifier.fillMaxSize()) {
        val width = with(density) { maxWidth.toPx() }
        val menuWidth = with(density) { MENU_WIDTH.dp.toPx() }
        val margin = with(density) { 16.dp.toPx() }
        val (x, y) = when (placement) {
            is MenuPlacement.Below -> (width - menuWidth - with(density) { 20.dp.toPx() }) to placement.y + with(density) { 52.dp.toPx() }
            is MenuPlacement.At -> (placement.x - menuWidth / 2).coerceIn(margin, width - menuWidth - margin) to placement.y + with(density) { 8.dp.toPx() }
        }
        Column(
            Modifier
                .offset { IntOffset(x.roundToInt(), y.roundToInt()) }
                .width(MENU_WIDTH.dp)
                .boxShadows(12.dp, *MenuShadows)
                .clip(androidx.compose.foundation.shape.RoundedCornerShape(12.dp))
                .then(LocalRootHaze.current?.let { Modifier.glassBlur(it) { overlayGlass(dark) } } ?: Modifier)
                .glassCard(dark, radius = 12.dp, color = if (dark) white(0.06f) else Palette.charcoal50.copy(alpha = 0.5f))
                .pointerInput(Unit) { detectTapGestures { } }
                .padding(horizontal = 10.dp),
        ) {
            fun run(action: () -> Unit) { dismiss(); action() }
            MenuRow(R.drawable.ic_line_send, "Share") { run { notes.share(item) } }
            if (item.archivedAt == null) {
                MenuRow(
                    if (item.isPinned) R.drawable.ic_line_arrow_from_line_down else R.drawable.ic_line_arrow_to_line_up,
                    if (item.isPinned) "Remove from Top" else "Move to Top",
                ) { run { notes.setPinned(item, !item.isPinned) } }
            }
            MenuRow(
                if (item.archivedAt == null) R.drawable.ic_line_archive else R.drawable.ic_line_inbox,
                if (item.archivedAt == null) "Archive" else "Unarchive",
            ) { run { notes.toggleArchived(item) } }
            MenuRow(R.drawable.ic_line_bin, "Delete", iconColor = Palette.coral, textColor = Palette.coral600, last = true) {
                run { notes.confirmDelete(item) }
            }
        }
    }
}

@Composable
private fun MenuRow(
    @DrawableRes icon: Int,
    label: String,
    iconColor: Color? = null,
    textColor: Color? = null,
    last: Boolean = false,
    onTap: () -> Unit,
) {
    val dark = Clue.dark
    val divider = if (dark) white(0.08f) else Color(0x0A0F2343)
    Row(
        Modifier
            .fillMaxWidth()
            .tap(onTap = onTap)
            .drawBehind {
                if (!last) drawRect(divider, topLeft = androidx.compose.ui.geometry.Offset(0f, size.height - 1.dp.toPx()),
                    size = androidx.compose.ui.geometry.Size(size.width, 1.dp.toPx()))
            }
            .padding(vertical = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Icon(icon, 20.dp, iconColor ?: if (dark) Color.White else Palette.ocean900)
        Spacer(Modifier.width(8.dp))
        BasicText(label, style = nunito(16f, 600, textColor ?: if (dark) Color.White else Palette.ocean900, height = 24f / 16f))
    }
}

val DeleteSheetScrim = Color(0x1F1A1A1A)

/**
 * The surface every bottom sheet shares: the screen behind blurred and
 * tinted, like iOS's sheet material, with a 28 pt top radius.
 */
@Composable
fun Modifier.sheetSurface(): Modifier {
    val dark = Clue.dark
    val haze = LocalRootHaze.current
    return this
        .clip(androidx.compose.foundation.shape.RoundedCornerShape(topStart = 28.dp, topEnd = 28.dp))
        .then(if (haze != null) Modifier.glassBlur(haze) { overlayGlass(dark) } else Modifier)
        .glassCard(dark, radius = 0.dp, color = if (dark) white(0.04f) else white(0.3f))
}

/** Blurred, tinted glass for sheets and menus. */
fun HazeBlurStyleScope.overlayGlass(dark: Boolean) {
    blurRadius(32.dp)
    noiseFactor(0f)
    backgroundColor(if (dark) Palette.darkSurface else Palette.lightBackground)
    colorEffects(listOf(HazeColorEffect.tint(if (dark) Palette.darkSurface.copy(alpha = 0.72f) else Palette.charcoal50.copy(alpha = 0.72f))))
}

@Composable
fun DeleteSheet(item: Item, onCancel: () -> Unit, onDelete: () -> Unit) {
    val dark = Clue.dark
    val inset = WindowInsets.navigationBars.asPaddingValues().calculateBottomPadding()
    val text = if (dark) Color.White else Palette.ocean900
    Column(
        Modifier
            .fillMaxWidth()
            .sheetSurface()
            .padding(start = 16.dp, top = 16.dp, end = 16.dp, bottom = maxOf(48.dp, 16.dp + inset)),
    ) {
        Box(
            Modifier.size(48.dp).boxDecoration(
                radius = 200.dp,
                color = if (dark) Palette.coral.copy(alpha = 0.16f) else Palette.coral50,
                innerShadows = listOf(BoxShadow(white(if (dark) 0.08f else 0.75f), 4f, dy = 2f), BoxShadow(Color(0x14000000), 4f, dy = -2f)),
            ),
            contentAlignment = Alignment.Center,
        ) { Icon(R.drawable.ic_line_bin, 24.dp, Palette.coral) }
        Spacer(Modifier.height(12.dp))
        BasicText("Delete Item", style = nunito(18f, 800, text, height = 26f / 18f, letterSpacing = (-0.25).sp))
        Spacer(Modifier.height(4.dp))
        BasicText("Are you sure you want to delete this item?", style = nunito(18f, 500, text, height = 26f / 18f))
        Spacer(Modifier.height(24.dp))
        Row(
            Modifier.fillMaxWidth().glassCard(dark).padding(12.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            ItemIcon(item.icon, 20.dp, if (dark) Palette.white70 else Palette.primaryOcean)
            Spacer(Modifier.width(12.dp))
            val label = item.title.trim().ifEmpty { item.content.trim() }.ifEmpty { "Untitled" }
            BasicText(label, Modifier.weight(1f), style = nunito(16f, 700, text, height = 24f / 16f), maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
        Spacer(Modifier.height(24.dp))
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            SecondaryButton(onCancel, Modifier.weight(1f).height(48.dp), padding = PaddingValues(12.dp)) {
                BasicText("Cancel", style = nunito(16f, 700, text))
            }
            DangerButton(onDelete, Modifier.weight(1f).height(48.dp)) {
                BasicText("Delete", style = nunito(16f, 700, Palette.charcoal50))
            }
        }
    }
}
