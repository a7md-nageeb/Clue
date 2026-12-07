// lib/features/items/widgets/item_more_menu.dart and delete_item_sheet.dart.
package com.forgottenthings.forgotten_things.items

import com.forgottenthings.forgotten_things.ui.MenuLayer
import com.forgottenthings.forgotten_things.ui.menuPanel
import androidx.compose.ui.geometry.Offset
import com.forgottenthings.forgotten_things.ui.cardSurface
import com.forgottenthings.forgotten_things.ui.iconColor
import com.forgottenthings.forgotten_things.ui.IconColorDots
import com.forgottenthings.clue.core.IconColor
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
import androidx.compose.foundation.background
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.layout.onSizeChanged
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
    /**
     * At a long-press point. With the pressed [card] (root px) it opens just
     * under the card, or just above it when there's no room below.
     */
    data class At(val x: Float, val y: Float, val card: androidx.compose.ui.geometry.Rect? = null) : MenuPlacement
}

private const val MENU_WIDTH = 250
const val MENU_RADIUS = 22
val MenuShadows = arrayOf(BoxShadow(Color(0x0A000000), 4f, 2f, dy = 4f), BoxShadow(Color(0x0A000000), 2f, 1f))

@Composable
fun MoreMenu(
    item: Item,
    placement: MenuPlacement,
    dismiss: () -> Unit,
    notes: NoteActions,
    onColorChanged: (IconColor) -> Unit = {},
) {
    val dark = Clue.dark
    val density = LocalDensity.current
    var menuHeight by remember { mutableFloatStateOf(0f) }
    BoxWithConstraints(Modifier.fillMaxSize()) {
        val width = with(density) { maxWidth.toPx() }
        val height = with(density) { maxHeight.toPx() }
        val menuWidth = with(density) { MENU_WIDTH.dp.toPx() }
        val margin = with(density) { 16.dp.toPx() }
        val gap = with(density) { 4.dp.toPx() }
        val (x, y) = when (placement) {
            is MenuPlacement.Below -> (width - menuWidth - with(density) { 20.dp.toPx() }) to placement.y + with(density) { 52.dp.toPx() }
            is MenuPlacement.At -> {
                val card = placement.card
                // Lined up with the card's left edge, like iPhone.
                val left = (card?.left ?: (placement.x - menuWidth / 2)).coerceIn(margin, width - menuWidth - margin)
                val top = when {
                    card == null -> placement.y + gap
                    // Under the card, unless it would run off the bottom.
                    card.bottom + gap + menuHeight <= height - margin -> card.bottom + gap
                    else -> (card.top - gap - menuHeight).coerceAtLeast(margin)
                }
                left to top
            }
        }
        MenuLayer(Offset(if (placement is MenuPlacement.At) placement.x.coerceIn(x, x + menuWidth) else x + menuWidth, y)) {
            Column(
                Modifier
                    .offset { IntOffset(x.roundToInt(), y.roundToInt()) }
                    .width(MENU_WIDTH.dp)
                    .onSizeChanged { menuHeight = it.height.toFloat() }
                    .menuPanel(MENU_RADIUS.dp)
                    .boxShadows(MENU_RADIUS.dp, *MenuShadows)
                    .clip(androidx.compose.foundation.shape.RoundedCornerShape(MENU_RADIUS.dp))
                    .then(LocalRootHaze.current?.let { Modifier.glassBlur(it) { overlayGlass(dark) } } ?: Modifier)
                    .glassCard(dark, radius = MENU_RADIUS.dp, color = if (dark) white(0.06f) else Palette.charcoal50.copy(alpha = 0.5f))
                    .pointerInput(Unit) { detectTapGestures { } },
            ) {
                fun run(action: () -> Unit) { dismiss(); action() }
                // Laid out like Apple's menus: colors, then Share, Move to Top and
                // Archive, then Delete in red, with a band between the groups.
                // Recolors at once, then closes; tapping the picked color again goes back to Default.
                IconColorDots(
                    item.color,
                    Modifier.padding(horizontal = 10.dp, vertical = 12.dp),
                    dotSize = 24.dp,
                    showNames = false,
                ) { color ->
                    run {
                        onColorChanged(color)
                        notes.setIconColor(item, color) { onColorChanged(item.color) }
                    }
                }
                MenuGroupSeparator()
                MenuRow(R.drawable.ic_line_arrow_from_bracket_up, "Share") { run { notes.share(item) } }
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
                MenuGroupSeparator()
                MenuRow(R.drawable.ic_line_bin, "Delete", color = Palette.deleteRed) {
                    run { notes.confirmDelete(item) }
                }
            }
        }
    }
}

/** A hairline between a menu's groups, inset from both edges. */
@Composable
fun MenuGroupSeparator() {
    Box(
        Modifier.padding(horizontal = 16.dp, vertical = 4.dp).fillMaxWidth().height(0.5.dp)
            .background(if (Clue.dark) Color.White.copy(alpha = 0.14f) else Color.Black.copy(alpha = 0.1f)),
    )
}

/** A menu row like Apple's: the label on the left, the icon on the right. */
@Composable
fun MenuRow(
    /** Null for a row with no icon (the filter menu's unticked sorts). */
    @DrawableRes icon: Int?,
    label: String,
    /** Null uses the menu's ink: ocean on light, white on dark. */
    color: Color? = null,
    /** Null draws the icon a touch lighter than the label. */
    iconColor: Color? = null,
    onTap: () -> Unit,
) {
    val ink = color ?: if (Clue.dark) Color.White else Palette.ocean900
    Row(
        Modifier
            .fillMaxWidth()
            .height(46.dp)
            .tap(onTap = onTap)
            .padding(horizontal = 16.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        BasicText(label, Modifier.weight(1f), style = nunito(17f, 600, ink), maxLines = 1)
        if (icon != null) {
            Spacer(Modifier.width(12.dp))
            Icon(icon, 20.dp, iconColor ?: ink.copy(alpha = 0.7f))
        }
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
            Modifier.fillMaxWidth().cardSurface(dark) { glassCard(false) }.padding(12.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            ItemIcon(item.icon, 20.dp, Palette.iconColor(item.color, dark))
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
