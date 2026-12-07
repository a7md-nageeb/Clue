// lib/features/items/views/create_item_sheet.dart and item_detail_sheet.dart,
// with NoteScreen.swift's behaviour. `item == null` creates a note.
package com.forgottenthings.forgotten_things.items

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
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.LocalSoftwareKeyboardController
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.layout.boundsInRoot
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.text.input.KeyboardCapitalization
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
    var icon by rememberSaveable { mutableStateOf(item?.icon ?: initialIcon) }
    var color by rememberSaveable { mutableStateOf(item?.color ?: initialColor) }
    // The color already saved on the device. Colors save as soon as they're
    // picked, so a color change alone never needs Save.
    var savedColor by rememberSaveable { mutableStateOf(item?.color ?: initialColor) }
    // Shows the color at once and, for a saved clue, saves it straight away
    // like the long-press menu does. A new clue keeps it until it's saved.
    val applyColor: (IconColor) -> Unit = { new ->
        color = new
        if (item != null && new != savedColor) {
            val previous = savedColor
            savedColor = new
            notes.setIconColor(item.withColor(previous), new) { savedColor = previous; color = previous }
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

    val changed = item != null && (title != item.title || content != item.content || icon != item.icon || color != savedColor)
    val editing = isCreate || titleFocused || contentFocused || changed
    val textColor = if (dark) Color.White else Palette.ocean900

    LaunchedEffect(Unit) {
        if (isCreate) {
            delay(350)
            contentFocus.requestFocus()
        }
    }
    val focusManager = LocalFocusManager.current
    val keyboard = LocalSoftwareKeyboardController.current
    var focusTitle by remember { mutableStateOf(false) }
    LaunchedEffect(focusTitle) { if (focusTitle) { titleFocus.requestFocus(); focusTitle = false } }

    fun save() = notes.save(item, if (showTitle) title.trim() else "", content, icon, color)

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
            SecondaryButton({ notes.ui.navigator.pop() }, Modifier.size(48.dp), padding = PaddingValues(0.dp)) {
                Icon(R.drawable.ic_line_arrow_left, 24.dp, if (dark) Color.White else Palette.black)
            }
            Spacer(Modifier.weight(1f))
            if (item != null) {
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
                    menuOpen = true
                    notes.showMenu(
                        item.withColor(color), MenuPlacement.Below(moreTop),
                        onColorChanged = { color = it; savedColor = it },
                        focus = moreBounds, focusRadius = 24.dp,
                    ) { menuOpen = false }
                }
            }
            if (editing) {
                if (item != null) Spacer(Modifier.width(12.dp))
                PrimaryButton(::save, Modifier.size(96.dp, 48.dp), padding = PaddingValues(0.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Icon(R.drawable.ic_line_check, 24.dp, Palette.ocean50)
                        Spacer(Modifier.width(6.dp))
                        BasicText("Save", style = nunito(16f, 700, Palette.charcoal50))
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
                        BasicText(icon?.replaceFirstChar { it.uppercase() } ?: "Add Icon",
                            style = nunito(16f, 700, if (icon != null) picked else Palette.primaryOcean), maxLines = 1)
                    }
                    TitleChip(filled = false, onTap = { showTitle = true; focusTitle = true }, modifier = Modifier.weight(1f)) {
                        Icon(R.drawable.ic_line_text_t, 24.dp, Palette.primaryOcean)
                        Spacer(Modifier.width(8.dp))
                        BasicText("Add Title", style = nunito(16f, 700, Palette.primaryOcean))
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
                        if (title.isEmpty()) BasicText("Enter Title", style = nunito(16f, 400, if (dark) Palette.white38 else Color(0x590F2343)))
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
                if (content.isEmpty()) BasicText("Enter Text", style = style.copy(color = if (dark) Palette.white38 else Color(0x590F2343)))
                BasicTextField(
                    content, { content = it },
                    Modifier.fillMaxWidth().focusRequester(contentFocus).onFocusChanged { contentFocused = it.isFocused },
                    textStyle = style,
                    cursorBrush = SolidColor(Palette.primaryOcean),
                    keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Sentences),
                )
            }
        }
        // Below the text card rather than inside it, so no rounded shape sits
        // in another, and as wide as the cards above it.
        if (item != null) {
            Spacer(Modifier.height(16.dp))
            if (!editing) {
                PrimaryButton({ notes.copy(content) }, Modifier.fillMaxWidth(), padding = PaddingValues(vertical = 16.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Icon(R.drawable.ic_line_copy, 20.dp, Palette.ocean50)
                        Spacer(Modifier.width(8.dp))
                        BasicText("Copy Text", style = nunito(16f, 700, Palette.ocean50))
                    }
                }
            } else {
                SecondaryButton(
                    { notes.copy(content) },
                    Modifier,
                    padding = PaddingValues(start = 12.dp, top = 8.dp, bottom = 8.dp, end = 16.dp),
                ) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Icon(R.drawable.ic_line_copy, 20.dp, textColor)
                        Spacer(Modifier.width(8.dp))
                        BasicText("Copy Text", style = nunito(14f, 700, textColor, height = 20f / 14f))
                    }
                }
            }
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
