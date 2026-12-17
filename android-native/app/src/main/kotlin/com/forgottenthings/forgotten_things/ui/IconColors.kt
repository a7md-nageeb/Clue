// Icon colors (docs/native-migration/icon-colors.md): Hewar color tokens
// and the row of color dots used in Choose Icon and the long-press menu.
// Same as IconColors.swift.
package com.forgottenthings.forgotten_things.ui

import androidx.annotation.StringRes
import androidx.compose.ui.res.stringResource
import com.forgottenthings.forgotten_things.R
import androidx.compose.foundation.background
import androidx.compose.ui.draw.clip
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.forgottenthings.clue.core.IconColor

/** Hewar steps used by the icon colors, alongside the ones in [Palette]. */
object HewarColors {
    val coral400 = Palette.coral
    val coral900 = Color(0xFF551010)
    val yellow50 = Color(0xFFFFFBED)
    val yellow300 = Color(0xFFFFE472)
    val yellow400 = Palette.yellow
    val yellow600 = Color(0xFFBB9E24)
    val yellow900 = Color(0xFF554504)
    val green50 = Color(0xFFEEFFF3)
    val green600 = Palette.green
    val green700 = Color(0xFF1BA546)
    val green900 = Color(0xFF046121)
    val lilac50 = Color(0xFFF5F3FF)
    val lilac400 = Color(0xFF796AD1)
    val lilac900 = Color(0xFF1D173F)
}

/** A note's icon. Pale colors use a deeper step on the light background. */
fun Palette.iconColor(color: IconColor, dark: Boolean): Color = when (color) {
    IconColor.Grey -> if (dark) charcoal100 else charcoal500
    IconColor.Blue -> ocean300
    IconColor.Red -> HewarColors.coral400
    IconColor.Yellow -> if (dark) HewarColors.yellow400 else HewarColors.yellow300
    IconColor.Green -> if (dark) HewarColors.green600 else HewarColors.green700
    IconColor.Purple -> HewarColors.lilac400
}

/** The tile behind a colored icon. */
fun Palette.iconTile(color: IconColor, dark: Boolean): Color = when (color) {
    IconColor.Grey -> if (dark) charcoal700 else charcoal100
    IconColor.Blue -> if (dark) ocean900 else ocean50
    IconColor.Red -> if (dark) HewarColors.coral900 else coral50
    IconColor.Yellow -> if (dark) HewarColors.yellow900 else HewarColors.yellow50
    IconColor.Green -> if (dark) HewarColors.green900 else HewarColors.green50
    IconColor.Purple -> if (dark) HewarColors.lilac900 else HewarColors.lilac50
}

/** Five color dots with their names; the picked one is ringed and its name bold in its color. */
@Composable
fun IconColorDots(
    selected: IconColor?,
    modifier: Modifier = Modifier,
    dotSize: Dp = 24.dp,
    /**
     * When given, an "All" option comes first and is picked when [selected] is null.
     * Without it (picking a note's color), Default isn't shown: nothing is
     * picked, and tapping the picked color again goes back to Default.
     */
    onAll: (() -> Unit)? = null,
    /** Each option on its own tile, like the icon grid (the color filter and Choose Icon); otherwise bare dots. */
    tiles: Boolean = false,
    /** Off for a bare row of dots, like the more menu's. */
    showNames: Boolean = true,
    /** The names' size; the filter menu uses smaller ones. */
    nameSize: Float = 11f,
    onSelect: (IconColor) -> Unit,
) {
    val dark = Clue.dark
    Row(
        modifier.fillMaxWidth(),
        horizontalArrangement = if (tiles) Arrangement.spacedBy(8.dp) else Arrangement.SpaceEvenly,
    ) {
        if (onAll != null) {
            val ink = if (dark) Color.White else Palette.charcoal900
            ColorOption(stringResource(R.string.filter_all), stringResource(R.string.color_all_colors), selected == null, ink, ink, null, dotSize, tiles, showName = showNames, nameSize = nameSize, onTap = onAll)
        }
        for (color in IconColor.choices) {
            val tint = Palette.iconColor(color, dark)
            // Picking a note's color: the x says tapping it again clears it.
            val clears = onAll == null && color == selected
            val colorName = stringResource(color.labelRes)
            ColorOption(colorName, colorName, color == selected, tint, tint, SolidColor(tint), dotSize, tiles,
                clearMark = if (clears) clearMarkColor(color, dark) else null, showName = showNames, nameSize = nameSize) {
                onSelect(if (onAll == null && color == selected) IconColor.Grey else color)
            }
        }
    }
}

/** The color's name for display; core's [IconColor.label] stays English. */
@get:StringRes
val IconColor.labelRes: Int
    get() = when (this) {
        IconColor.Grey -> R.string.color_default
        IconColor.Blue -> R.string.color_blue
        IconColor.Red -> R.string.color_red
        IconColor.Yellow -> R.string.color_yellow
        IconColor.Green -> R.string.color_green
        IconColor.Purple -> R.string.color_purple
    }

@Composable
private fun RowScope.ColorOption(
    name: String,
    description: String,
    isSelected: Boolean,
    ring: Color,
    label: Color,
    /** Null (All): an empty ring, for "no color picked". */
    dot: Brush?,
    dotSize: Dp,
    tiles: Boolean,
    /** When set, a small x in this color on the dot: tapping again clears it. */
    clearMark: Color? = null,
    showName: Boolean = true,
    nameSize: Float = 11f,
    onTap: () -> Unit,
) {
    val dark = Clue.dark
    val view = LocalView.current
    val tileShape = RoundedCornerShape(14.dp)
    val clearDescription = stringResource(R.string.color_tap_again_default, description)
    Column(
        Modifier
            .weight(1f)
            .then(
                // Tiles are our secondary buttons; the picked one gets a light
                // wash and a border in its color.
                if (tiles) Modifier
                    .secondarySurface(dark, 14.dp)
                    .then(
                        if (isSelected) Modifier
                            .background(ring.copy(alpha = if (dark) 0.2f else 0.12f), tileShape)
                            .border(1.5.dp, ring, tileShape)
                        else Modifier
                    )
                    .clip(tileShape)
                else Modifier
            )
            .tap { Haptics.selection(view); onTap() }
            .then(if (tiles) Modifier.padding(vertical = 10.dp, horizontal = 2.dp) else Modifier)
            .semantics(mergeDescendants = true) {
                contentDescription = if (clearMark != null) clearDescription else description
                role = Role.Button
                this.selected = isSelected
            },
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Box(
            Modifier
                .border(2.dp, if (isSelected && !tiles) ring else Color.Transparent, CircleShape)
                .padding(if (tiles) 0.dp else 3.dp)
                .size(dotSize)
                .then(
                    if (dot != null) Modifier.background(dot, CircleShape)
                    else Modifier.border(2.dp, if (dark) Palette.white38 else Palette.charcoal300, CircleShape)
                )
                .then(if (clearMark != null) Modifier.drawBehind {
                    val inset = size.minDimension * 0.34f
                    val stroke = 2.dp.toPx()
                    drawLine(clearMark, Offset(inset, inset), Offset(size.width - inset, size.height - inset), stroke, StrokeCap.Round)
                    drawLine(clearMark, Offset(size.width - inset, inset), Offset(inset, size.height - inset), stroke, StrokeCap.Round)
                } else Modifier),
        )
        if (showName) {
        BasicText(
            name,
            Modifier.padding(top = 4.dp),
            style = nunito(nameSize, if (isSelected) 800 else 500,
                if (isSelected) label else if (dark) Palette.white60 else Palette.charcoal500),
            maxLines = 1,
            softWrap = false,
        )
        }
    }
}

/** The small x on a picked color: white, except on light-mode yellow, where white wouldn't show. */
fun clearMarkColor(color: IconColor, dark: Boolean): Color =
    if (color == IconColor.Yellow && !dark) Palette.charcoal900.copy(alpha = 0.7f) else Color.White
