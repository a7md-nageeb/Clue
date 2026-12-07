// lib/core/constants/icon_assets.dart
package com.forgottenthings.forgotten_things.ui

import androidx.annotation.DrawableRes
import androidx.compose.foundation.Image
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.unit.Dp
import com.forgottenthings.clue.core.IconRenames
import com.forgottenthings.forgotten_things.R

object ClueIcons {
    private val aliases = mapOf(
        "hotel" to listOf("hotel", "bed"),
        "parking" to listOf("parking", "car"),
        "wifi" to listOf("wifi", "radio-waves"),
        "lock" to listOf("lock", "lock-locked"),
        "seat" to listOf("seat", "ticket"),
        "code" to listOf("code", "qr-code"),
        "note" to listOf("note", "sticky-note"),
    )

    /** A note's icon, with the Flutter app's aliases, the icon pack's renames (IconRenames) and its fallback to `note`. */
    @DrawableRes
    fun item(name: String?): Int {
        val key = name ?: "note"
        for (candidate in (aliases[key] ?: listOf(key)).map(IconRenames::current) + "note") {
            IconCatalog.drawables[candidate]?.let { return it }
        }
        return R.drawable.ic_item_note
    }
}

/** A tinted icon at a fixed square size, like `SvgPicture` with a `srcIn` filter. */
@Composable
fun Icon(@DrawableRes res: Int, size: Dp, color: Color, modifier: Modifier = Modifier) {
    Image(painterResource(res), null, modifier.size(size), colorFilter = ColorFilter.tint(color))
}

@Composable
fun ItemIcon(name: String?, size: Dp, color: Color, modifier: Modifier = Modifier) =
    Icon(ClueIcons.item(name), size, color, modifier)
