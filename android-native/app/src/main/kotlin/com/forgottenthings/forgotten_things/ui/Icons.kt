// Note and interface icons.
package com.forgottenthings.forgotten_things.ui

import androidx.annotation.DrawableRes
import androidx.compose.foundation.Image
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.unit.Dp
import com.forgottenthings.clue.core.IconRenames
import com.forgottenthings.forgotten_things.R

object ClueIcons {
    /** A note's icon, with the icon pack's renames (IconRenames) and its fallback to `note`. */
    @DrawableRes
    fun item(name: String?): Int =
        IconCatalog.drawables[IconRenames.current(name ?: "note")] ?: R.drawable.ic_item_note
}

/** A tinted icon at a fixed square size, like `SvgPicture` with a `srcIn` filter. */
@Composable
fun Icon(@DrawableRes res: Int, size: Dp, color: Color, modifier: Modifier = Modifier) {
    Image(painterResource(res), null, modifier.size(size), colorFilter = ColorFilter.tint(color))
}

@Composable
fun ItemIcon(name: String?, size: Dp, color: Color, modifier: Modifier = Modifier) =
    Icon(ClueIcons.item(name), size, color, modifier)

/** Mirrors a back or forward arrow in Arabic, where they point the other way. */
@Composable
fun Modifier.mirrorInRtl(): Modifier =
    if (androidx.compose.ui.platform.LocalLayoutDirection.current == androidx.compose.ui.unit.LayoutDirection.Rtl) this.graphicsLayer { scaleX = -1f } else this

