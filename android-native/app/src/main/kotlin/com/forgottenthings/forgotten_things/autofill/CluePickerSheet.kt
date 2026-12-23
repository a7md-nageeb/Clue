package com.forgottenthings.forgotten_things.autofill

import androidx.compose.ui.res.stringResource
import com.forgottenthings.forgotten_things.R
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.ripple
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.forgottenthings.clue.core.Item
import com.forgottenthings.forgotten_things.ui.Clue
import com.forgottenthings.forgotten_things.ui.ItemIcon
import com.forgottenthings.forgotten_things.ui.Palette
import com.forgottenthings.forgotten_things.ui.iconColor
import com.forgottenthings.forgotten_things.ui.iconTile
import com.forgottenthings.forgotten_things.ui.nunito

/** A bottom sheet over the other app: search, then the clues. Tapping outside closes it. */
@Composable
fun CluePickerSheet(
    state: PickerState,
    replaces: Boolean,
    onPick: (Item) -> Unit,
    onDismiss: () -> Unit,
    onUnlock: () -> Unit,
) {
    val dark = Clue.dark
    BackHandler(onBack = onDismiss)
    Box(
        Modifier
            .fillMaxSize()
            .background(Color.Black.copy(alpha = 0.32f))
            .clickable(remember { MutableInteractionSource() }, indication = null, onClick = onDismiss),
        contentAlignment = Alignment.BottomCenter,
    ) {
        Column(
            Modifier
                .fillMaxWidth()
                .fillMaxHeight(0.7f)
                .clip(RoundedCornerShape(topStart = 24.dp, topEnd = 24.dp))
                .background(Palette.background(dark))
                // Taps inside the sheet don't close it.
                .clickable(remember { MutableInteractionSource() }, indication = null) {}
                .navigationBarsPadding()
                .imePadding(),
        ) {
            Row(
                Modifier.fillMaxWidth().padding(start = 20.dp, end = 8.dp, top = 16.dp, bottom = 8.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                BasicText(
                    stringResource(if (replaces) R.string.picker_insert_title else R.string.picker_copy_title),
                    Modifier.weight(1f),
                    style = nunito(18f, 700, if (dark) Color.White else Palette.ocean900),
                )
                BasicText(
                    stringResource(R.string.action_cancel),
                    Modifier.clip(RoundedCornerShape(12.dp)).clickable(onClick = onDismiss).padding(12.dp),
                    style = nunito(16f, 500, Palette.primaryOcean),
                )
            }
            when (state) {
                PickerState.Loading -> Message(stringResource(R.string.picker_loading), null)
                PickerState.SignedOut -> Message(stringResource(R.string.picker_signed_out_title), stringResource(R.string.picker_signed_out_message))
                PickerState.Locked -> Message(stringResource(R.string.lock_title), stringResource(R.string.picker_locked_message), stringResource(R.string.action_unlock), onUnlock)
                is PickerState.Ready ->
                    if (state.items.isEmpty()) Message(stringResource(R.string.picker_empty_title), stringResource(R.string.picker_empty_message))
                    else ClueList(state.items, onPick)
            }
        }
    }
}

@Composable
private fun ClueList(items: List<Item>, onPick: (Item) -> Unit) {
    val dark = Clue.dark
    var query by rememberSaveable { mutableStateOf("") }
    val results = remember(items, query) { ProcessTextActivity.search(items, query) }
    val focus = remember { FocusRequester() }
    LaunchedEffect(Unit) { focus.requestFocus() }
    val style = nunito(16f, 400, if (dark) Color.White else Palette.ocean900)

    BasicTextField(
        value = query,
        onValueChange = { query = it },
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 16.dp, vertical = 4.dp)
            .clip(RoundedCornerShape(16.dp))
            .background(if (dark) Palette.darkCard else Color.White)
            .padding(horizontal = 16.dp, vertical = 14.dp)
            .focusRequester(focus),
        textStyle = style,
        singleLine = true,
        cursorBrush = SolidColor(Palette.primaryOcean),
        keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search),
        decorationBox = { field ->
            Box {
                if (query.isEmpty()) BasicText(stringResource(R.string.search_clues), style = style.copy(color = if (dark) Palette.white38 else Palette.charcoal500))
                field()
            }
        },
    )
    if (results.isEmpty()) {
        Message(stringResource(R.string.search_no_results_title), stringResource(R.string.search_no_results_message))
        return
    }
    LazyColumn(
        Modifier.fillMaxSize(),
        contentPadding = androidx.compose.foundation.layout.PaddingValues(16.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        items(results, key = { it.id }) { item -> ClueRow(item) { onPick(item) } }
    }
}

@Composable
private fun ClueRow(item: Item, onClick: () -> Unit) {
    val dark = Clue.dark
    // Titles only; a clue without one shows its content instead.
    val title = item.title.trim()
    Row(
        Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(16.dp))
            .background(if (dark) Palette.darkCard else Color.White)
            .clickable(remember { MutableInteractionSource() }, indication = ripple(), onClick = onClick)
            .padding(12.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(
            Modifier.size(36.dp).clip(RoundedCornerShape(10.dp)).background(Palette.iconTile(item.color, dark)),
            contentAlignment = Alignment.Center,
        ) {
            ItemIcon(item.icon, 20.dp, Palette.iconColor(item.color, dark))
        }
        Spacer(Modifier.width(12.dp))
        BasicText(
            title.ifEmpty { item.content.trim().replace('\n', ' ') },
            Modifier.weight(1f),
            style = nunito(16f, if (title.isNotEmpty()) 700 else 400, if (dark) Color.White else Palette.ocean900),
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
    }
}

@Composable
private fun Message(title: String, detail: String?, action: String? = null, onAction: () -> Unit = {}) {
    val dark = Clue.dark
    Column(
        Modifier.fillMaxWidth().padding(horizontal = 32.dp, vertical = 48.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        BasicText(title, style = nunito(18f, 700, if (dark) Color.White else Palette.ocean900, ))
        if (detail != null) {
            Spacer(Modifier.height(8.dp))
            BasicText(
                detail,
                style = nunito(15f, 400, if (dark) Palette.white60 else Palette.ocean900.copy(alpha = 0.6f))
                    .copy(textAlign = TextAlign.Center),
            )
        }
        if (action != null) {
            Spacer(Modifier.height(20.dp))
            BasicText(
                action,
                Modifier
                    .clip(RoundedCornerShape(14.dp))
                    .background(Palette.primaryOcean)
                    .clickable(onClick = onAction)
                    .padding(horizontal = 24.dp, vertical = 12.dp),
                style = nunito(16f, 700, Color.White),
            )
        }
    }
}
