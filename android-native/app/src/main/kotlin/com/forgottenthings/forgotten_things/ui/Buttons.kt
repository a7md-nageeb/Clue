// lib/core/widgets/app_buttons.dart
package com.forgottenthings.forgotten_things.ui

import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp

/** Flutter's GestureDetector buttons have no press highlight. */
fun Modifier.tap(enabled: Boolean = true, onTap: () -> Unit) = this.then(
    Modifier.clickable(enabled = enabled, interactionSource = null, indication = null, onClick = onTap)
)

@Composable
fun Modifier.plainTap(onTap: () -> Unit): Modifier {
    val source = remember { MutableInteractionSource() }
    return clickable(interactionSource = source, indication = null, onClick = onTap)
}

/** The main action: solid ocean with the Flutter gloss. */
@Composable
fun PrimaryButton(
    onTap: () -> Unit,
    modifier: Modifier = Modifier,
    color: Color = Palette.ocean300,
    radius: Dp = 200.dp,
    padding: PaddingValues = PaddingValues(16.dp),
    content: @Composable BoxScope.() -> Unit,
) {
    Box(
        modifier.primarySurface(color, radius).tap(onTap = onTap).padding(padding),
        contentAlignment = Alignment.Center,
        content = content,
    )
}

@Composable
fun DangerButton(onTap: () -> Unit, modifier: Modifier = Modifier, content: @Composable BoxScope.() -> Unit) =
    PrimaryButton(onTap, modifier, color = Palette.coral, padding = PaddingValues(12.dp), content = content)

@Composable
fun SecondaryButton(
    onTap: () -> Unit,
    modifier: Modifier = Modifier,
    radius: Dp = 200.dp,
    padding: PaddingValues = PaddingValues(horizontal = 12.dp),
    content: @Composable BoxScope.() -> Unit,
) {
    Box(
        modifier.secondarySurface(Clue.dark, radius).tap(onTap = onTap).padding(padding),
        contentAlignment = Alignment.Center,
        content = content,
    )
}
