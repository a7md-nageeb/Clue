package com.forgottenthings.forgotten_things.home

import androidx.compose.ui.res.stringResource
import androidx.compose.foundation.layout.heightIn
import com.forgottenthings.forgotten_things.items.ClueSheetHeader
import com.forgottenthings.forgotten_things.items.ClueSheet
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.detectDragGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import androidx.compose.ui.zIndex
import com.forgottenthings.clue.core.CategoryCount
import com.forgottenthings.forgotten_things.ClueApp
import com.forgottenthings.forgotten_things.R
import com.forgottenthings.forgotten_things.ui.Clue
import com.forgottenthings.forgotten_things.ui.Haptics
import com.forgottenthings.forgotten_things.ui.Icon
import com.forgottenthings.forgotten_things.ui.ItemIcon
import com.forgottenthings.forgotten_things.ui.Palette
import com.forgottenthings.forgotten_things.ui.PrimaryButton
import com.forgottenthings.forgotten_things.ui.SecondaryButton
import com.forgottenthings.forgotten_things.ui.Shadows
import com.forgottenthings.forgotten_things.ui.boxShadows
import com.forgottenthings.forgotten_things.ui.glassCard
import com.forgottenthings.forgotten_things.ui.iconColor
import com.forgottenthings.forgotten_things.ui.noteCard
import com.forgottenthings.forgotten_things.ui.noteCardShadow
import com.forgottenthings.forgotten_things.ui.nunito
import com.forgottenthings.forgotten_things.ui.white

val ChipOrderScrim = Color(0x1F1A1A1A)

/**
 * "Edit order", in the app's bottom sheet: the icon tabs as a vertical
 * list, dragged by the grip on the left. Save keeps the order; Cancel or
 * closing leaves it as it was. Same as ChipOrderSheet.swift.
 */
@Composable
fun ChipOrderSheet(app: ClueApp, counts: List<CategoryCount>, onSave: (List<String>) -> Unit, onClose: () -> Unit) {
    val dark = Clue.dark
    val view = LocalView.current
    val density = LocalDensity.current
    val order = remember { mutableStateListOf<CategoryCount>().apply { addAll(counts) } }
    var dragging by remember { mutableStateOf<String?>(null) }
    var dragOffset by remember { mutableFloatStateOf(0f) }
    val step = with(density) { (48.dp + 8.dp).toPx() }
    val list = rememberLazyListState()
    val text = if (dark) Color.White else Palette.charcoal900
    val secondary = if (dark) white(0.58f) else Palette.charcoal500

    fun move(from: Int, to: Int) {
        if (to !in order.indices || from == to) return
        list.requestScrollToItem(list.firstVisibleItemIndex, list.firstVisibleItemScrollOffset)
        order.add(to, order.removeAt(from))
    }

    val moveUp = stringResource(R.string.a11y_move_up)
    val moveDown = stringResource(R.string.a11y_move_down)
    ClueSheet {
        ClueSheetHeader(null, stringResource(R.string.chip_order_title), stringResource(R.string.chip_order_message))
        Spacer(Modifier.height(20.dp))
        // Scrolls once it's taller than 360 dp.
        LazyColumn(
            Modifier.fillMaxWidth().heightIn(max = 360.dp),
            state = list,
            contentPadding = PaddingValues(vertical = 4.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            itemsIndexed(order, key = { _, entry -> entry.category }) { index, entry ->
                val id = entry.category
                val isDragged = dragging == id
                val lift by animateFloatAsState(if (isDragged) 1.06f else 1f, label = "rowLift")
                // Grip, then the tab as a bigger copy of its home chip. The
                // grip drags the row.
                Row(
                    (if (isDragged) Modifier else Modifier.animateItem())
                        .zIndex(if (isDragged) 1f else 0f)
                        .graphicsLayer { translationY = if (isDragged) dragOffset else 0f }
                        .fillMaxWidth()
                        .height(48.dp)
                        .semantics {
                            customActions = buildList {
                                if (index > 0) add(CustomAccessibilityAction(moveUp) { move(index, index - 1); true })
                                if (index < order.size - 1) add(CustomAccessibilityAction(moveDown) { move(index, index + 1); true })
                            }
                        },
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Box(
                        Modifier
                            .size(28.dp, 48.dp)
                            .pointerInput(id) {
                                detectDragGestures(
                                    onDragStart = {
                                        dragging = id
                                        dragOffset = 0f
                                        Haptics.dragStart(view)
                                    },
                                    onDrag = { change, amount ->
                                        change.consume()
                                        dragOffset += amount.y
                                        val from = order.indexOfFirst { it.category == id }
                                        if (dragOffset > step / 2 && from < order.size - 1) {
                                            move(from, from + 1)
                                            dragOffset -= step
                                            Haptics.dragMove(view)
                                        } else if (dragOffset < -step / 2 && from > 0) {
                                            move(from, from - 1)
                                            dragOffset += step
                                            Haptics.dragMove(view)
                                        }
                                    },
                                    onDragEnd = { dragging = null; dragOffset = 0f; Haptics.dragDrop(view) },
                                    onDragCancel = { dragging = null; dragOffset = 0f },
                                )
                            },
                        contentAlignment = Alignment.Center,
                    ) {
                        Icon(R.drawable.ic_line_grip_vertical, 20.dp, if (dark) white(0.38f) else Palette.charcoal300)
                    }
                    Spacer(Modifier.width(8.dp))
                    // The home tab itself, drawn bigger, so it reads as the tab row's order.
                    Row(
                        Modifier
                            .height(44.dp)
                            .graphicsLayer { scaleX = lift; scaleY = lift }
                            .clip(RoundedCornerShape(200.dp))
                            .noteCard(dark, radius = 200.dp)
                            .padding(horizontal = 16.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        ItemIcon(id, 24.dp, if (dark) white(0.7f) else Palette.charcoal900)
                        Spacer(Modifier.width(6.dp))
                        BasicText("${entry.count}", style = nunito(18f, 400, if (dark) white(0.38f) else Palette.charcoal600))
                    }
                }
            }
        }
        Spacer(Modifier.height(20.dp))
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            SecondaryButton(onClose, Modifier.weight(1f).height(48.dp), padding = PaddingValues(12.dp)) {
                BasicText(stringResource(R.string.action_cancel), style = nunito(16f, 700, if (dark) Color.White else Palette.ocean900))
            }
            PrimaryButton({ onSave(order.map { it.category }) }, Modifier.weight(1f).height(48.dp), padding = PaddingValues(12.dp)) {
                BasicText(stringResource(R.string.chip_order_save), style = nunito(16f, 700, Palette.charcoal50))
            }
        }
    }
}
