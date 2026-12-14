// New note and note detail, with NoteScreen.swift's behaviour. `item == null` creates a note.
package com.forgottenthings.forgotten_things.items

import com.forgottenthings.forgotten_things.ui.mirrorInRtl
import androidx.compose.ui.res.stringResource
import com.forgottenthings.forgotten_things.ui.cardSurface
import com.forgottenthings.forgotten_things.ui.iconColor
import com.forgottenthings.clue.core.IconColor
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.ime
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.rememberUpdatedState
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import com.forgottenthings.clue.core.SyncEngine
import kotlinx.coroutines.launch
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.LocalSoftwareKeyboardController
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.layout.boundsInRoot
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.input.TextFieldValue
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.forgottenthings.clue.core.IconSearch
import com.forgottenthings.clue.core.Item
import com.forgottenthings.forgotten_things.R
import com.forgottenthings.forgotten_things.ui.BoxShadow
import com.forgottenthings.forgotten_things.ui.Clue
import com.forgottenthings.forgotten_things.ui.Icon
import com.forgottenthings.forgotten_things.ui.ItemIcon
import com.forgottenthings.forgotten_things.ui.NoteTextSizes
import com.forgottenthings.forgotten_things.ui.Palette
import com.forgottenthings.forgotten_things.ui.PrimaryButton
import com.forgottenthings.forgotten_things.ui.SecondaryButton
import com.forgottenthings.forgotten_things.ui.Shadows
import com.forgottenthings.forgotten_things.ui.SheetRequest
import com.forgottenthings.forgotten_things.ui.boxDecoration
import com.forgottenthings.forgotten_things.ui.nunito
import com.forgottenthings.forgotten_things.ui.tap
import com.forgottenthings.forgotten_things.ui.white
import kotlinx.coroutines.delay

private val focusShadows = listOf(BoxShadow(Color(0x0A000000), 4f, 2f, dy = 4f), BoxShadow(Color(0x0A000000), 2f, 1f))

/** Loads the note, then shows it. Leaves if the note is gone (deleted elsewhere). */
@Composable
fun NoteRoute(notes: NoteActions, id: String) {
    var item by remember(id) { mutableStateOf<Item?>(null) }
    var loaded by remember(id) { mutableStateOf(false) }
    LaunchedEffect(id) {
        item = notes.app.store.item(id)?.takeIf { it.deletedAt == null }
        loaded = true
        if (item == null) notes.ui.navigator.pop()
    }
    val current = item
    if (current != null) NoteScreen(notes, current)
    else if (!loaded) Box(Modifier.fillMaxSize().background(noteBackground()))
}

@Composable
private fun noteBackground() = if (Clue.dark) Palette.darkSurface else Palette.lightBackground

@Composable
fun NoteScreen(
    notes: NoteActions,
    item: Item?,
    initialTitle: String = "",
    initialContent: String = "",
    initialIcon: String? = null,
    initialColor: IconColor = IconColor.Grey,
) {
    val dark = Clue.dark
    val isCreate = item == null
    val savedIndex by notes.app.settings.noteTextSizeIndex.collectAsState()
    var title by rememberSaveable { mutableStateOf(item?.title ?: initialTitle) }
    var content by rememberSaveable { mutableStateOf(item?.content ?: initialContent) }
    // The text field's own value, with the cursor, so list formatting can move it.
    var contentField by remember { mutableStateOf(TextFieldValue(content, TextRange(content.length))) }
    // A saved note without an icon is a "note": it shows that icon picked.
    var icon by rememberSaveable { mutableStateOf(if (item != null) item.icon ?: "note" else initialIcon) }
    var color by rememberSaveable { mutableStateOf(item?.color ?: initialColor) }
    // Saves as you go; there's no Save button. The id is kept across
    // recreation so a new note is never inserted twice.
    val draftId = rememberSaveable { item?.id ?: Item.newId() }
    var createdHere by rememberSaveable { mutableStateOf(false) }
    val draft = remember { NoteDraft(notes, item, draftId, createdHere) }
    LaunchedEffect(draft.createdHere) { createdHere = draft.createdHere }
    LaunchedEffect(Unit) { draft.restore() }
    // A new clue with text: home holds its card back and rises it in on return.
    LaunchedEffect(content.isBlank()) { if (isCreate) notes.ui.newNoteId = if (content.isBlank()) null else draftId }
    val saved = draft.saved
    // Shows the color at once and, for a saved clue, saves it straight away
    // like the long-press menu does. A new clue keeps it until it has text.
    val applyColor: (IconColor) -> Unit = { new ->
        color = new
        val current = draft.saved
        if (current != null && new != current.color) {
            val previous = current.color
            draft.noteSaved(color = new)
            notes.setIconColor(current.withColor(previous), new) { draft.noteSaved(color = previous); color = previous }
        }
    }
    val iconTint = Palette.iconColor(color, dark)
    var showTitle by rememberSaveable { mutableStateOf(!isCreate || initialTitle.isNotBlank()) }
    var textSizeIndex by rememberSaveable { mutableIntStateOf(savedIndex) }
    var titleFocused by remember { mutableStateOf(false) }
    var contentFocused by remember { mutableStateOf(false) }
    var menuOpen by remember { mutableStateOf(false) }
    var moreTop by remember { mutableFloatStateOf(0f) }
    var moreBounds by remember { mutableStateOf(androidx.compose.ui.geometry.Rect.Zero) }
    val titleFocus = remember { FocusRequester() }
    val contentFocus = remember { FocusRequester() }

    // Done shows while typing.
    val editing = titleFocused || contentFocused
    val textColor = if (dark) Color.White else Palette.ocean900

    // Focus as the page opens, so the keyboard rises with the page in one
    // motion instead of after it.
    LaunchedEffect(Unit) {
        if (isCreate) contentFocus.requestFocus()
    }
    // A new note shows its full toolbar once saved, but not mid-typing:
    // nothing should move while the keyboard is up.
    var revealedDetail by rememberSaveable { mutableStateOf(false) }
    LaunchedEffect(saved != null && !editing) { if (saved != null && !editing) revealedDetail = true }
    val showDetail = !isCreate || revealedDetail
    val focusManager = LocalFocusManager.current
    val keyboard = LocalSoftwareKeyboardController.current
    var focusTitle by remember { mutableStateOf(false) }
    LaunchedEffect(focusTitle) { if (focusTitle) { titleFocus.requestFocus(); focusTitle = false } }

    // What auto-save writes.
    // No icon picked: saved as the default note icon.
    val values = NoteDraft.Values(if (showTitle) title.trim() else "", content.trim(), icon ?: "note", color)
    val latestValues by rememberUpdatedState(values)
    // Typing: saves once it pauses (each change restarts the wait).
    var firstValues by remember { mutableStateOf(true) }
    LaunchedEffect(values) {
        if (firstValues) { firstValues = false; return@LaunchedEffect }
        delay(800)
        draft.flush(values, SyncEngine.TYPING_DELAY)
    }
    // Leaving saves; going to the background saves too.
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    DisposableEffect(lifecycle) {
        val observer = LifecycleEventObserver { _, event ->
            if (event == Lifecycle.Event.ON_STOP) draft.flush(latestValues)
        }
        lifecycle.addObserver(observer)
        onDispose {
            lifecycle.removeObserver(observer)
            draft.leave(latestValues)
        }
    }
    fun leave() = notes.ui.navigator.pop()
    // Done: closes the keyboard and saves at once.
    fun done() {
        focusManager.clearFocus()
        keyboard?.hide()
        draft.flush(values)
    }
    val scope = rememberCoroutineScope()

    fun pickIcon() {
        // The sheet sits in our own layer, not a window, so the keyboard
        // would stay up over it: close it first, as iOS does.
        focusManager.clearFocus()
        keyboard?.hide()
        val recent = mutableListOf<String>()
        // Read when the picker opens: the Suggested tab matches the note as written so far.
        val suggested = IconSearch.suggestions(if (showTitle) title else "", content)
        notes.ui.showSheet(SheetRequest(scrim = IconPickerScrim) { dismiss ->
            val icons by remember {
                notes.app.store.observe { db ->
                    db.query(
                        "SELECT icon FROM items WHERE user_id IS ? AND deleted_at IS NULL AND archived_at IS NULL AND icon IS NOT NULL " +
                            "GROUP BY icon ORDER BY max(created_at) DESC",
                        notes.app.userId.value,
                    ) { it.string("icon") }
                }
            }.collectAsState(initial = recent)
            IconPicker(
                icons, suggested, color,
                onColor = applyColor,
                onPick = { name, picked -> icon = name; applyColor(picked); dismiss() },
                onClose = dismiss,
            )
        })
    }

    // Like the home screen bar: 28dp from the bottom edge over the gesture
    // bar, above the keyboard or the 3-button bar when either is showing.
    val navBottom = WindowInsets.navigationBars.asPaddingValues().calculateBottomPadding()
    val imeBottom = WindowInsets.ime.asPaddingValues().calculateBottomPadding()
    val bottomPadding = when {
        imeBottom > 0.dp -> imeBottom + 16.dp
        navBottom > 32.dp -> navBottom + 12.dp
        else -> 28.dp
    }
    Column(
        Modifier
            .fillMaxSize()
            .background(noteBackground())
            .windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Top + WindowInsetsSides.Horizontal))
            .padding(start = 16.dp, end = 16.dp, top = 16.dp, bottom = bottomPadding),
    ) {
        // Header
        Row(Modifier.fillMaxWidth().height(48.dp), verticalAlignment = Alignment.CenterVertically) {
            SecondaryButton({ leave() }, Modifier.size(48.dp), padding = PaddingValues(0.dp)) {
                Icon(R.drawable.ic_line_arrow_left, 24.dp, if (dark) Color.White else Palette.black, Modifier.mirrorInRtl())
            }
            Spacer(Modifier.weight(1f))
            if (showDetail) {
                SecondaryButton({
                    focusManager.clearFocus()
                    keyboard?.hide()
                    notes.ui.showSheet(SheetRequest(scrim = TextSizeScrim) { _ ->
                        TextSizeSheet(textSizeIndex) { textSizeIndex = it }
                    })
                }, Modifier.height(48.dp), padding = PaddingValues(12.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                        Icon(R.drawable.ic_line_text_t, 24.dp, textColor)
                        Icon(R.drawable.ic_line_chevrons_up_down, 24.dp, textColor)
                    }
                }
                Spacer(Modifier.width(12.dp))
                MoreButton(
                    open = menuOpen,
                    modifier = Modifier.onGloballyPositioned { moreBounds = it.boundsInRoot(); moreTop = moreBounds.top },
                ) {
                    focusManager.clearFocus()
                    keyboard?.hide()
                    menuOpen = true
                    // Saves first, so Share, Archive and Delete's Undo all see what's typed.
                    scope.launch {
                        draft.flush(values).join()
                        val current = draft.current()
                        if (current == null) { menuOpen = false; return@launch }
                        notes.showMenu(
                            current, MenuPlacement.Below(moreTop),
                            onColorChanged = { color = it; draft.noteSaved(color = it) },
                            focus = moreBounds, focusRadius = 24.dp,
                        ) { menuOpen = false }
                    }
                }
            }
        }
        Spacer(Modifier.height(24.dp))

        // Title row
        AnimatedContent(showTitle, transitionSpec = { fadeIn(tween(240)) togetherWith fadeOut(tween(240)) }, label = "title") { expanded ->
            if (!expanded) {
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(16.dp)) {
                    // A picked icon shows in the text color, so it stays visible in dark mode.
                    val picked = if (dark) Color.White else Palette.ocean900
                    TitleChip(filled = icon != null, onTap = ::pickIcon, modifier = Modifier.weight(1f)) {
                        // The icon itself takes the note's color.
                        ItemIcon(icon ?: "star", 24.dp, if (icon != null) iconTint else Palette.primaryOcean)
                        Spacer(Modifier.width(8.dp))
                        BasicText(icon?.replaceFirstChar { it.uppercase() } ?: stringResource(R.string.note_add_icon),
                            style = nunito(16f, 700, if (icon != null) picked else Palette.primaryOcean), maxLines = 1)
                    }
                    TitleChip(filled = false, onTap = { showTitle = true; focusTitle = true }, modifier = Modifier.weight(1f)) {
                        Icon(R.drawable.ic_line_text_t, 24.dp, Palette.primaryOcean)
                        Spacer(Modifier.width(8.dp))
                        BasicText(stringResource(R.string.note_add_title), style = nunito(16f, 700, Palette.primaryOcean))
                    }
                }
            } else {
                Row(Modifier.fillMaxWidth().height(48.dp), verticalAlignment = Alignment.CenterVertically) {
                    Box(
                        Modifier.size(48.dp).fieldSurface(dark, 12.dp, focused = false).tap(onTap = ::pickIcon),
                        contentAlignment = Alignment.Center,
                    ) {
                        if (icon != null) ItemIcon(icon, 24.dp, iconTint)
                        else Icon(R.drawable.ic_line_star, 24.dp, Palette.primaryOcean)
                    }
                    Spacer(Modifier.width(12.dp))
                    Box(
                        Modifier.weight(1f).height(48.dp).fieldSurface(dark, 12.dp, focused = titleFocused).padding(horizontal = 12.dp),
                        contentAlignment = Alignment.CenterStart,
                    ) {
                        if (title.isEmpty()) BasicText(stringResource(R.string.note_enter_title), style = nunito(16f, 400, if (dark) Palette.white38 else Color(0x590F2343)))
                        BasicTextField(
                            title, { title = it },
                            Modifier.fillMaxWidth().focusRequester(titleFocus).onFocusChanged { titleFocused = it.isFocused },
                            singleLine = true,
                            textStyle = nunito(16f, 700, textColor),
                            cursorBrush = SolidColor(Palette.primaryOcean),
                            keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Sentences),
                        )
                    }
                }
            }
        }
        Spacer(Modifier.height(12.dp))

        // Text
        Column(
            Modifier.fillMaxWidth().weight(1f).fieldSurface(dark, 16.dp, focused = contentFocused).padding(12.dp),
        ) {
            val style = nunito(
                NoteTextSizes.scaled(18f, textSizeIndex), 500, textColor,
                height = 26f / 18f, letterSpacing = (-0.25).sp,
            )
            Box(Modifier.weight(1f).fillMaxWidth().verticalScroll(rememberScrollState())) {
                if (content.isEmpty()) BasicText(stringResource(R.string.note_enter_text), style = style.copy(color = if (dark) Palette.white38 else Color(0x590F2343)))
                BasicTextField(
                    contentField,
                    { contentField = ListFormatting.apply(contentField, it); content = contentField.text },
                    Modifier.fillMaxWidth().focusRequester(contentFocus).onFocusChanged { contentFocused = it.isFocused },
                    textStyle = style,
                    cursorBrush = SolidColor(Palette.primaryOcean),
                    keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Sentences),
                    visualTransformation = rememberListIndent(style),
                )
            }
        }
        // Below the text card rather than inside it, so no rounded shape sits
        // in another, and as wide as the cards above it.
        // Under the text: the wide Copy Text, or while typing a small Copy
        // Text (once the note is saved) with Done across from it.
        if (showDetail || editing) {
            Spacer(Modifier.height(16.dp))
            if (!editing) {
                PrimaryButton({ notes.copy(content) }, Modifier.fillMaxWidth(), padding = PaddingValues(vertical = 16.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Icon(R.drawable.ic_line_copy, 20.dp, Palette.ocean50)
                        Spacer(Modifier.width(8.dp))
                        BasicText(stringResource(R.string.action_copy_text), style = nunito(16f, 700, Palette.ocean50))
                    }
                }
            } else {
                Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                    if (showDetail) SmallButton(R.drawable.ic_line_copy, stringResource(R.string.action_copy_text), textColor) { notes.copy(content) }
                    Spacer(Modifier.weight(1f))
                    SmallButton(null, stringResource(R.string.action_done), textColor, ::done)
                }
            }
        }
    }
}

/** Copy Text and Done while typing: secondary, the same height. */
@Composable
private fun SmallButton(icon: Int?, label: String, color: Color, onTap: () -> Unit) {
    SecondaryButton(onTap, Modifier, padding = PaddingValues(start = if (icon == null) 16.dp else 12.dp, top = 8.dp, bottom = 8.dp, end = 16.dp)) {
        // As tall as the icon, so both buttons match.
        Row(Modifier.heightIn(min = 20.dp), verticalAlignment = Alignment.CenterVertically) {
            if (icon != null) {
                Icon(icon, 20.dp, color)
                Spacer(Modifier.width(8.dp))
            }
            BasicText(label, style = nunito(14f, 700, color, height = 20f / 14f))
        }
    }
}

/** The title and text fields' surface. */
@Composable
private fun Modifier.fieldSurface(dark: Boolean, radius: androidx.compose.ui.unit.Dp, focused: Boolean) = cardSurface(dark, radius) {
    boxDecoration(
        radius = radius,
        color = white(0.8f),
        border = white(0.96f),
        shadows = if (focused) focusShadows else listOf(Shadows.hairline),
    )
}

@Composable
private fun TitleChip(filled: Boolean, onTap: () -> Unit, modifier: Modifier = Modifier, content: @Composable RowScope.() -> Unit) {
    val dark = Clue.dark
    Row(
        modifier
            .height(48.dp)
            .boxDecoration(
                radius = 12.dp,
                color = when { dark -> Palette.darkCard; filled -> Color(0xCCFFFFFF); else -> Color(0xCCF5F5F7) },
                border = when { dark -> white(0.08f); filled -> Color(0x1F141414); else -> white(0.96f) },
                shadows = if (filled) focusShadows else listOf(Shadows.hairline),
                innerShadows = if (filled) emptyList() else listOf(BoxShadow(white(if (dark) 0.08f else 0.75f), 4f, dy = 2f)),
            )
            .tap(onTap = onTap)
            .padding(horizontal = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.Center,
        content = content,
    )
}

@Composable
private fun MoreButton(open: Boolean, modifier: Modifier, onTap: () -> Unit) {
    val dark = Clue.dark
    if (!open) {
        SecondaryButton(onTap, modifier.size(48.dp), padding = PaddingValues(0.dp)) {
            Icon(R.drawable.ic_line_dots_three_horizontal, 24.dp, if (dark) Color.White else Palette.ocean900)
        }
    } else {
        Box(
            modifier.size(48.dp).boxDecoration(
                radius = 200.dp,
                color = if (dark) Palette.darkCard else Palette.charcoal50.copy(alpha = 0.8f),
                innerShadows = listOf(BoxShadow(Color(if (dark) 0x40000000 else 0x14000000), 4f, dy = 2f), BoxShadow(white(if (dark) 0.08f else 0.75f), 2f, dy = -1f)),
            ),
            contentAlignment = Alignment.Center,
        ) { Icon(R.drawable.ic_line_dots_three_horizontal, 24.dp, if (dark) Color.White else Palette.ocean900) }
    }
}
