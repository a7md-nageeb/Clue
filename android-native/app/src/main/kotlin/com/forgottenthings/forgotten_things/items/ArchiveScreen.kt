// The archive, with the pinned page header's Android look.
package com.forgottenthings.forgotten_things.items

import com.forgottenthings.forgotten_things.ui.mirrorInRtl
import androidx.compose.ui.res.stringResource
import com.forgottenthings.forgotten_things.ui.iconColor
import com.forgottenthings.forgotten_things.ui.pageHeaderGlass
import dev.chrisbanes.haze.rememberHazeState
import dev.chrisbanes.haze.hazeSource
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Box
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
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBars
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.material3.ripple
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.boundsInRoot
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.forgottenthings.clue.core.Item
import com.forgottenthings.clue.core.archived
import com.forgottenthings.forgotten_things.R
import com.forgottenthings.forgotten_things.ui.Clue
import com.forgottenthings.forgotten_things.ui.noteCard
import com.forgottenthings.forgotten_things.ui.noteCardShadow
import com.forgottenthings.forgotten_things.ui.Icon
import com.forgottenthings.forgotten_things.ui.ItemIcon
import com.forgottenthings.forgotten_things.ui.Palette
import com.forgottenthings.forgotten_things.ui.SecondaryButton
import com.forgottenthings.forgotten_things.ui.glassCard
import com.forgottenthings.forgotten_things.ui.nunito

@Composable
fun ArchiveScreen(notes: NoteActions, onOpen: (Item) -> Unit) {
    val dark = Clue.dark
    val density = LocalDensity.current
    val userId by notes.app.userId.collectAsState()
    val items by remember(userId) { notes.app.store.observe { it.archived(userId) } }.collectAsState(initial = null)
    val top = WindowInsets.statusBars.asPaddingValues().calculateTopPadding()
    val bottom = WindowInsets.navigationBars.asPaddingValues().calculateBottomPadding()
    val list = rememberLazyListState()
    val borderOpacity by remember {
        derivedStateOf {
            if (list.firstVisibleItemIndex > 0) 1f
            else (list.firstVisibleItemScrollOffset / with(density) { 40.dp.toPx() }).coerceIn(0f, 1f)
        }
    }
    val haze = rememberHazeState()

    Box(Modifier.fillMaxSize().background(if (dark) Palette.darkSurface else Palette.charcoal50)) {
        val current = items
        if (current != null && current.isEmpty()) {
            Column(Modifier.fillMaxSize().padding(horizontal = 32.dp), horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = androidx.compose.foundation.layout.Arrangement.Center) {
                Icon(R.drawable.ic_line_archive, 48.dp, if (dark) Palette.white60 else Palette.primaryOcean)
                Spacer(Modifier.height(16.dp))
                BasicText(stringResource(R.string.archive_empty_title), style = nunito(18f, 700, if (dark) Color.White else Palette.ocean900))
                Spacer(Modifier.height(8.dp))
                BasicText(
                    stringResource(R.string.archive_empty_message),
                    style = nunito(16f, 400, if (dark) Palette.white60 else Palette.charcoal500).copy(textAlign = TextAlign.Center),
                )
            }
        } else {
            LazyColumn(
                state = list,
                // Page color inside the source keeps the header's blurred copy opaque.
                modifier = Modifier.fillMaxSize().hazeSource(haze)
                    .background(if (dark) Palette.darkSurface else Palette.charcoal50),
                contentPadding = PaddingValues(start = 20.dp, top = top + 96.dp, end = 20.dp, bottom = 32.dp + bottom),
            ) {
                items(current.orEmpty(), key = { it.id }) { item ->
                    SwipeToDelete(
                        id = item.id,
                        ui = notes.ui,
                        onDelete = { notes.confirmDelete(item) },
                        secondary = SwipeAction(R.drawable.ic_line_inbox) { notes.toggleArchived(item) },
                        modifier = Modifier.padding(bottom = 12.dp),
                    ) {
                        ArchiveCard(item, onOpen = { onOpen(item) }, onLongPress = { x, y, card -> notes.longPressMenu(item, x, y, card) })
                    }
                }
            }
        }

        // PageHeaderGlass, Android: clear until the list scrolls, then blurred with a border.
        Row(
            Modifier
                .fillMaxWidth()
                .pageHeaderGlass(haze, dark, borderOpacity)
                .padding(start = 20.dp, top = top + 12.dp, end = 20.dp, bottom = 20.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            SecondaryButton({ notes.ui.navigator.pop() }, Modifier.size(48.dp), padding = PaddingValues(0.dp)) {
                Icon(R.drawable.ic_line_arrow_left, 24.dp, if (dark) Color.White else Palette.black, Modifier.mirrorInRtl())
            }
            BasicText(
                stringResource(R.string.archive_page_title),
                Modifier.weight(1f),
                style = nunito(24f, 700, if (dark) Color.White else Palette.ocean900, letterSpacing = (-0.06).sp).copy(textAlign = TextAlign.Center),
            )
            Spacer(Modifier.width(48.dp))
        }
    }
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun ArchiveCard(item: Item, onOpen: () -> Unit, onLongPress: (Float, Float, androidx.compose.ui.geometry.Rect) -> Unit) {
    val dark = Clue.dark
    val hasTitle = item.title.isNotBlank()
    var bounds by remember { mutableStateOf(Rect.Zero) }
    var down by remember { mutableStateOf(Offset.Zero) }
    Row(
        Modifier
            .fillMaxWidth()
            .onGloballyPositioned { bounds = it.boundsInRoot() }
            .pointerInput(Unit) {
                awaitEachGesture { down = awaitFirstDown(requireUnconsumed = false, pass = PointerEventPass.Initial).position }
            }
            .noteCardShadow(dark)
            .clip(RoundedCornerShape(16.dp))
            .noteCard(dark)
            .combinedClickable(
                interactionSource = remember { MutableInteractionSource() },
                indication = ripple(),
                onLongClick = { onLongPress(bounds.left + down.x, bounds.top + down.y, bounds) },
                onClick = onOpen,
            )
            .padding(12.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        ItemIcon(item.icon, 20.dp, Palette.iconColor(item.color, dark))
        Spacer(Modifier.width(12.dp))
        BasicText(
            if (hasTitle) item.title.trim() else item.content.trim(),
            Modifier.weight(1f),
            style = nunito(16f, if (hasTitle) 700 else 400, if (dark) Color.White else Palette.ocean900),
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
    }
}
