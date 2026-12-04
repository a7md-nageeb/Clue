// lib/features/items/views/home_screen.dart
package com.forgottenthings.forgotten_things.home

import android.content.ClipData
import android.content.ClipboardManager
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.animation.core.tween
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.horizontalScroll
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
import androidx.compose.foundation.layout.ime
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBars
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.material3.pulltorefresh.PullToRefreshDefaults
import androidx.compose.material3.pulltorefresh.rememberPullToRefreshState
import androidx.compose.material3.ripple
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.CompositingStrategy
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.boundsInRoot
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.forgottenthings.clue.core.CategoryCount
import com.forgottenthings.clue.core.Item
import com.forgottenthings.clue.core.categoryCounts
import com.forgottenthings.clue.core.notePage
import com.forgottenthings.clue.core.FuzzySearch
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.flowOn
import kotlinx.coroutines.flow.map
import com.forgottenthings.forgotten_things.ClueApp
import com.forgottenthings.forgotten_things.R
import com.forgottenthings.forgotten_things.items.SwipeAction
import com.forgottenthings.forgotten_things.items.SwipeToDelete
import com.forgottenthings.forgotten_things.ui.BoxShadow
import com.forgottenthings.forgotten_things.ui.ClueUi
import com.forgottenthings.forgotten_things.ui.Clue
import com.forgottenthings.forgotten_things.ui.noteCard
import com.forgottenthings.forgotten_things.ui.noteCardShadow
import com.forgottenthings.forgotten_things.ui.Haptics
import com.forgottenthings.forgotten_things.ui.Icon
import com.forgottenthings.forgotten_things.ui.ItemIcon
import com.forgottenthings.forgotten_things.ui.NoteTextSizes
import com.forgottenthings.forgotten_things.ui.Palette
import com.forgottenthings.forgotten_things.ui.PrimaryButton
import com.forgottenthings.forgotten_things.ui.SecondaryButton
import com.forgottenthings.forgotten_things.ui.Shadows
import com.forgottenthings.forgotten_things.ui.ToastCenter
import com.forgottenthings.forgotten_things.ui.boxShadows
import com.forgottenthings.forgotten_things.ui.glassCard
import com.forgottenthings.forgotten_things.ui.nunito
import com.forgottenthings.forgotten_things.ui.tap
import com.forgottenthings.forgotten_things.ui.white
import dev.chrisbanes.haze.HazeState
import dev.chrisbanes.haze.blur.HazeColorEffect
import com.forgottenthings.forgotten_things.ui.glassBlur
import dev.chrisbanes.haze.hazeSource
import dev.chrisbanes.haze.rememberHazeState
import kotlinx.coroutines.launch

private const val PAGE_SIZE = 50
private val easeOutCubic = CubicBezierEasing(0.33f, 1f, 0.68f, 1f)

/** What a row tap, long press or swipe asks the app to do. */
interface HomeActions {
    fun openNote(item: Item)
    fun createNote()
    fun openArchive()
    fun openSettings()
    /** A long press at a root point. */
    fun noteMenu(item: Item, x: Float, y: Float) {}
    fun archive(item: Item) {}
    fun delete(item: Item) {}
    val ui: ClueUi
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun HomeScreen(app: ClueApp, toasts: ToastCenter, actions: HomeActions) {
    val dark = Clue.dark
    val density = LocalDensity.current
    val view = LocalView.current
    val context = LocalContext.current
    val focusManager = LocalFocusManager.current
    val scope = rememberCoroutineScope()

    val userId by app.userId.collectAsState()
    val textSizeIndex by app.settings.noteTextSizeIndex.collectAsState()
    var search by rememberSaveable { mutableStateOf("") }
    var searchFocused by remember { mutableStateOf(false) }
    var searchBounds by remember { mutableStateOf(Rect.Zero) }
    var selectedCategory by rememberSaveable { mutableStateOf<String?>(null) }
    var limit by remember { mutableIntStateOf(PAGE_SIZE) }
    val searchFocus = remember { FocusRequester() }

    val counts by remember(userId) { app.store.observe { it.categoryCounts(userId) } }
        .collectAsState(initial = emptyList<CategoryCount>())
    val totalCount = counts.sumOf { it.count }
    val hasTags = totalCount > 0
    val term = search.trim()
    // A search always looks through every note, so the chips show All while
    // there is text in the search bar.
    val category = selectedCategory?.takeIf { c -> term.isEmpty() && counts.any { it.category == c } }
    val pageKey = Triple(userId, term, category)
    LaunchedEffect(pageKey) { limit = PAGE_SIZE }

    // Keep the current page on screen while another filter loads, but never
    // carry notes across an account change.
    var shown by remember(userId) { mutableStateOf<List<Item>?>(null) }
    var shownKey by remember(userId) { mutableStateOf(pageKey) }
    // Searching reads every active note and ranks them with FuzzySearch;
    // the list still shows them a page at a time.
    val fetch = if (term.isEmpty()) limit + 1 else Int.MAX_VALUE
    LaunchedEffect(pageKey, fetch) {
        app.store.observe { it.notePage(userId, category = category, limit = fetch) }
            .map { FuzzySearch.filter(it, term) }
            .flowOn(Dispatchers.Default)
            .collect {
                shown = it
                shownKey = pageKey
            }
    }
    val page = shown
    val hasMore = (page?.size ?: 0) > limit
    val items = page?.take(limit).orEmpty()

    val list = rememberLazyListState()
    LaunchedEffect(list, hasMore) {
        snapshotFlow { list.layoutInfo.let { info -> (info.visibleItemsInfo.lastOrNull()?.index ?: 0) >= info.totalItemsCount - 12 } }
            .collect { nearEnd -> if (nearEnd && hasMore) limit += PAGE_SIZE }
    }

    val top = WindowInsets.statusBars.asPaddingValues().calculateTopPadding()
    val navBottom = WindowInsets.navigationBars.asPaddingValues().calculateBottomPadding()
    val imeBottom = WindowInsets.ime.asPaddingValues().calculateBottomPadding()
    // Like the iOS dock: 20dp from the screen edge over the gesture bar,
    // above the keyboard or the 3-button bar when either is showing.
    val barBottom = when {
        imeBottom > 0.dp -> imeBottom + BAR_INSET
        navBottom > 32.dp -> navBottom + 12.dp
        else -> BAR_INSET
    }
    val listBottom = barBottom.coerceAtLeast(BAR_INSET) + 64.dp + 32.dp
    val maxExtent = top + 104.dp + if (hasTags) 52.dp else 0.dp
    val minExtent = if (hasTags) top + 68.dp else 0.dp
    val maxExtentPx = with(density) { maxExtent.toPx() }
    val shrinkPx by remember(maxExtentPx) {
        derivedStateOf { if (list.firstVisibleItemIndex == 0) list.firstVisibleItemScrollOffset.toFloat() else maxExtentPx }
    }

    val listHaze = rememberHazeState()
    var refreshing by remember { mutableStateOf(false) }

    fun copy(item: Item) {
        val clipboard = context.getSystemService(ClipboardManager::class.java)
        clipboard.setPrimaryClip(ClipData.newPlainText("Clue", item.content))
        Haptics.copySuccess(view)
        val preview = if (item.content.length > 25) item.content.substring(0, 25) + "..." else item.content
        toasts.show("Copied: $preview")
    }

    Box(
        Modifier
            .fillMaxSize()
            .background(Palette.background(dark))
            // onTapOutside: any touch outside the search field ends the search focus.
            .pointerInput(Unit) {
                awaitEachGesture {
                    val down = awaitFirstDown(requireUnconsumed = false, pass = PointerEventPass.Initial)
                    if (!searchBounds.contains(down.position)) focusManager.clearFocus()
                }
            },
    ) {
        val refreshState = rememberPullToRefreshState()
        PullToRefreshBox(
            isRefreshing = refreshing,
            onRefresh = {
                refreshing = true
                scope.launch { app.engine.sync(); refreshing = false }
            },
            state = refreshState,
            // The page colour is drawn inside the source so the blurred copy is opaque;
            // without it the sharp notes show through the header and bar.
            modifier = Modifier.fillMaxSize().hazeSource(listHaze).background(Palette.background(dark)),
            indicator = {
                PullToRefreshDefaults.Indicator(
                    state = refreshState,
                    isRefreshing = refreshing,
                    modifier = Modifier.align(Alignment.TopCenter).padding(top = top + 8.dp),
                    color = Palette.primaryOcean,
                    containerColor = if (dark) Palette.darkSurface else Color.White,
                )
            },
        ) {
            BoxWithConstraints(Modifier.fillMaxSize()) {
                val viewport = maxHeight
                LazyColumn(state = list, modifier = Modifier.fillMaxSize()) {
                    item(key = "header") { Spacer(Modifier.height(maxExtent)) }
                    if (page != null && items.isEmpty()) {
                        item(key = "empty") {
                            val remaining = viewport - maxExtent
                            Box(Modifier.fillMaxWidth().height(remaining), contentAlignment = Alignment.Center) {
                                EmptyState(
                                    isSearching = term.isNotEmpty(),
                                    offsetY = -((top + 104.dp) + listBottom) / 2,
                                )
                            }
                        }
                    } else {
                        item(key = "top-gap") { Spacer(Modifier.height(6.dp)) }
                        items(items, key = { it.id }) { item ->
                            SwipeToDelete(
                                id = item.id,
                                ui = actions.ui,
                                onDelete = { actions.delete(item) },
                                secondary = SwipeAction(R.drawable.ic_line_archive) { actions.archive(item) },
                                modifier = Modifier.padding(start = 20.dp, end = 20.dp, bottom = 12.dp),
                            ) {
                                ItemCard(
                                    item = item,
                                    textSizeIndex = textSizeIndex,
                                    animationKey = shownKey,
                                    onOpen = { actions.openNote(item) },
                                    onCopy = { copy(item) },
                                    onLongPress = { x, y -> actions.noteMenu(item, x, y) },
                                )
                            }
                        }
                        if (hasMore) item(key = "more") {
                            Box(Modifier.fillMaxWidth().padding(8.dp), contentAlignment = Alignment.Center) {
                                BasicText("Load more", Modifier.tap { limit += PAGE_SIZE }, style = nunito(14f, 500, Palette.primaryOcean))
                            }
                        }
                        item(key = "bottom-gap") { Spacer(Modifier.height(listBottom)) }
                    }
                }
            }
        }

        TopNav(
            top = top,
            hasTags = hasTags,
            maxExtent = maxExtent,
            minExtent = minExtent,
            shrinkPx = shrinkPx,
            haze = listHaze,
            logoRow = {
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
                    Image(painterResource(R.drawable.clue_logo), "Clue", Modifier.height(48.dp).width(133.dp))
                    Row {
                        SecondaryButton(actions::openArchive, Modifier.size(48.dp), padding = PaddingValues(0.dp)) {
                            Icon(R.drawable.ic_line_archive, 24.dp, if (dark) Color.White else Palette.charcoal900)
                        }
                        Spacer(Modifier.width(12.dp))
                        SecondaryButton(actions::openSettings, Modifier.size(48.dp), padding = PaddingValues(0.dp)) {
                            Icon(R.drawable.ic_line_gear, 24.dp, if (dark) Color.White else Palette.charcoal900)
                        }
                    }
                }
            },
            tagsRow = {
                TagsRow(counts, totalCount, category, onSelect = {
                    // Picking a chip while searching ends the search, so the chip shows its notes.
                    if (term.isNotEmpty()) {
                        search = ""
                        focusManager.clearFocus()
                    }
                    selectedCategory = it
                })
            },
        )

        BottomBar(
            bottomPadding = barBottom,
            haze = listHaze,
            search = search,
            onSearch = { search = it },
            focused = searchFocused,
            focusRequester = searchFocus,
            onFocusChanged = { searchFocused = it },
            onBounds = { searchBounds = it },
            onCancel = {
                search = ""
                focusManager.clearFocus()
            },
            onCreate = actions::createNote,
        )
    }
}

@Composable
private fun TopNav(
    top: Dp,
    hasTags: Boolean,
    maxExtent: Dp,
    minExtent: Dp,
    shrinkPx: Float,
    haze: HazeState,
    logoRow: @Composable () -> Unit,
    tagsRow: @Composable () -> Unit,
) {
    val dark = Clue.dark
    val density = LocalDensity.current
    val shrink = with(density) { shrinkPx.toDp() }.coerceAtMost(maxExtent)
    val maxShrink = maxExtent - minExtent
    val progress = if (maxShrink > 0.dp) (shrink / maxShrink).coerceIn(0f, 1f) else 0f
    val height = (maxExtent - shrink).coerceAtLeast(minExtent)
    val logoOpacity = (1f - progress * 2).coerceIn(0f, 1f)
    val dividerProgress = if (progress < 0.08f) 0f else progress

    Box(Modifier.fillMaxWidth().height(height)) {
        if (hasTags) {
            Box(
                Modifier
                    .fillMaxSize()
                    // Like iOS's ultraThinMaterial: a strong blur tinted with the page colour.
                    .then(if (progress > 0f) Modifier.glassBlur(haze) {
                        blurRadius(32.dp)
                        noiseFactor(0f)
                        colorEffects(listOf(HazeColorEffect.tint(Palette.background(dark).copy(alpha = 0.6f))))
                    } else Modifier)
                    .background(Brush.verticalGradient(listOf(
                        (if (dark) Color.Black else Color.White).copy(alpha = 0.8f * progress),
                        (if (dark) Color.Black else Palette.charcoal50).copy(alpha = 0f),
                    )))
                    .drawWithContent {
                        drawContent()
                        val stroke = 0.5.dp.toPx()
                        drawRect(
                            Color(0xFFC2C2C6).copy(alpha = (if (dark) 0.2f else 1f) * dividerProgress),
                            topLeft = androidx.compose.ui.geometry.Offset(0f, size.height - stroke),
                            size = androidx.compose.ui.geometry.Size(size.width, stroke),
                        )
                    },
            )
        }
        Box(
            Modifier
                .offset(y = top + 16.dp - shrink)
                .padding(horizontal = 20.dp)
                .graphicsLayer { alpha = logoOpacity },
        ) { if (logoOpacity > 0f) logoRow() }
        if (hasTags) Box(Modifier.align(Alignment.BottomStart).padding(bottom = 20.dp)) { tagsRow() }
    }
}

@Composable
private fun TagsRow(counts: List<CategoryCount>, total: Int, selected: String?, onSelect: (String?) -> Unit) {
    val dark = Clue.dark
    val scroll = rememberScrollState()
    Row(Modifier.height(32.dp), verticalAlignment = Alignment.CenterVertically) {
        Box(Modifier.padding(start = 20.dp)) {
            TagChip(active = selected == null, onTap = { onSelect(null) }) { label, count ->
                BasicText("All", style = nunito(16f, 700, label))
                Spacer(Modifier.width(4.dp))
                BasicText("$total", style = nunito(16f, 400, count))
            }
        }
        Box(Modifier.padding(horizontal = 12.dp).width(1.dp).height(22.dp)
            .background(if (dark) white(0.12f) else Color(0x1F1A1A1A)))
        // Fade the left edge in as the chips scroll under it.
        Row(
            Modifier
                .weight(1f)
                .graphicsLayer { compositingStrategy = CompositingStrategy.Offscreen }
                .drawWithContent {
                    drawContent()
                    val strength = (scroll.value / 24.dp.toPx()).coerceIn(0f, 1f)
                    val fadeEnd = if (size.width > 0) (24.dp.toPx() / size.width).coerceIn(0f, 1f) else 1f
                    drawRect(
                        Brush.horizontalGradient(0f to Color.White.copy(alpha = 1 - strength), fadeEnd to Color.White),
                        blendMode = BlendMode.DstIn,
                    )
                }
                .horizontalScroll(scroll)
                .padding(end = 20.dp),
            horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            for (count in counts) {
                val active = selected == count.category
                TagChip(active = active, onTap = { onSelect(if (active) null else count.category) }) { label, number ->
                    ItemIcon(count.category, 20.dp, label)
                    Spacer(Modifier.width(4.dp))
                    BasicText("${count.count}", style = nunito(16f, 400, number))
                }
            }
        }
    }
}

@Composable
/**
 * A filter chip. The label and count colours animate with the fill, so a
 * chip never shows dark text on blue, or white text on grey, mid-change.
 */
private fun TagChip(active: Boolean, onTap: () -> Unit, content: @Composable (label: Color, count: Color) -> Unit) {
    val dark = Clue.dark
    val spec = tween<Color>(180, easing = easeOutCubic)
    val fill by animateColorAsState(
        if (active) Palette.primaryOcean else if (dark) Palette.darkCard else Palette.charcoal50, spec, label = "chip",
    )
    val edge by animateColorAsState(
        if (active) Color(0x331A1A1A) else if (dark) white(0.08f) else Color(0x1F1A1A1A), spec, label = "chipEdge",
    )
    val label by animateColorAsState(
        if (active) Color.White else if (dark) Palette.white70 else Palette.charcoal900, spec, label = "chipLabel",
    )
    val count by animateColorAsState(
        if (active) Palette.ocean100 else if (dark) Palette.white38 else Palette.charcoal600, spec, label = "chipCount",
    )
    val shape = RoundedCornerShape(200.dp)
    Row(
        Modifier.clip(shape).background(fill).border(1.dp, edge, shape).tap(onTap = onTap)
            .padding(horizontal = 12.dp, vertical = 4.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) { content(label, count) }
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun ItemCard(
    item: Item,
    textSizeIndex: Int,
    animationKey: Any?,
    onOpen: () -> Unit,
    onCopy: () -> Unit,
    onLongPress: (Float, Float) -> Unit,
    modifier: Modifier = Modifier,
) {
    var bounds by remember { mutableStateOf(Rect.Zero) }
    var down by remember { mutableStateOf(androidx.compose.ui.geometry.Offset.Zero) }
    val dark = Clue.dark
    val hasTitle = item.title.isNotBlank()
    val text = if (hasTitle) item.title.trim() else item.content.trim()
    val enter = remember(animationKey) { Animatable(0f) }
    LaunchedEffect(animationKey) { enter.animateTo(1f, tween(180, easing = easeOutCubic)) }
    val shape = RoundedCornerShape(16.dp)

    Box(
        modifier
            .graphicsLayer {
                alpha = 0.92f + 0.08f * enter.value
                translationY = 3.dp.toPx() * (1 - enter.value)
            }
            .onGloballyPositioned { bounds = it.boundsInRoot() }
            .pointerInput(Unit) {
                awaitEachGesture { down = awaitFirstDown(requireUnconsumed = false, pass = PointerEventPass.Initial).position }
            }
            .noteCardShadow(dark)
            .clip(shape)
            .noteCard(dark)
            .combinedClickable(
                interactionSource = remember { MutableInteractionSource() },
                indication = ripple(),
                onLongClick = { onLongPress(bounds.left + down.x, bounds.top + down.y) },
                onClick = onOpen,
            ),
    ) {
        Row(Modifier.padding(12.dp), verticalAlignment = Alignment.CenterVertically) {
            ItemIcon(item.icon, 20.dp, if (dark) Palette.white70 else Palette.primaryOcean)
            Spacer(Modifier.width(12.dp))
            BasicText(
                text,
                Modifier.weight(1f),
                style = nunito(NoteTextSizes.scaled(16f, textSizeIndex), if (hasTitle) 700 else 400, if (dark) Color.White else Palette.ocean900),
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
            Spacer(Modifier.width(12.dp))
            Box(Modifier.size(24.dp).padding(2.dp)) {
                Icon(R.drawable.ic_line_copy, 20.dp, if (dark) Palette.white38 else Palette.charcoal500)
            }
        }
        // The copy target is the card's top-right 48 × 48.
        Box(Modifier.align(Alignment.TopEnd).size(48.dp).tap(onTap = onCopy))
    }
}

@Composable
private fun EmptyState(isSearching: Boolean, offsetY: Dp) {
    val dark = Clue.dark
    Column(Modifier.offset(y = offsetY).padding(horizontal = 20.dp), horizontalAlignment = Alignment.CenterHorizontally) {
        Image(painterResource(R.drawable.empty_note_blue), null, Modifier.size(64.dp, 72.dp))
        Spacer(Modifier.height(16.dp))
        BasicText(
            if (isSearching) "No matching things" else "Nothing is here",
            style = nunito(18f, 700, if (dark) Color.White else Palette.ocean900, letterSpacing = androidx.compose.ui.unit.TextUnit(-0.045f, androidx.compose.ui.unit.TextUnitType.Sp)),
        )
        Spacer(Modifier.height(12.dp))
        BasicText(
            if (isSearching) "Try a different search" else "Add your first note",
            style = nunito(16f, 400, if (dark) Palette.white60 else Palette.ocean900.copy(alpha = 0.6f)),
        )
    }
}

@Composable
private fun BottomBar(
    bottomPadding: Dp,
    haze: HazeState,
    search: String,
    onSearch: (String) -> Unit,
    focused: Boolean,
    focusRequester: FocusRequester,
    onFocusChanged: (Boolean) -> Unit,
    onBounds: (Rect) -> Unit,
    onCancel: () -> Unit,
    onCreate: () -> Unit,
) {
    val dark = Clue.dark
    val showCancel = focused || search.isNotBlank()
    val background = Palette.background(dark)
    Box(Modifier.fillMaxSize(), contentAlignment = Alignment.BottomCenter) {
      Box(Modifier.fillMaxWidth()) {
        // Notes blur and fade into the background as they pass under the bar:
        // a tinted blur that fades in from the top, then a colour gradient,
        // the same layers as the iOS bar.
        Box(
            Modifier
                .matchParentSize()
                .glassBlur(haze) {
                    blurRadius(32.dp)
                    noiseFactor(0f)
                    colorEffects(listOf(HazeColorEffect.tint(background.copy(alpha = 0.5f))))
                    mask(Brush.verticalGradient(0f to Color.Transparent, 0.55f to Color.Black))
                }
                .background(Brush.verticalGradient(
                    0f to background.copy(alpha = 0f),
                    0.5f to background.copy(alpha = 0.7f),
                    1f to background.copy(alpha = 0.95f),
                )),
        )
        Row(
            Modifier
                .fillMaxWidth()
                .padding(start = BAR_INSET, end = BAR_INSET, top = 40.dp, bottom = bottomPadding),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            val pill = RoundedCornerShape(200.dp)
            Row(
                Modifier
                    .weight(1f)
                    .height(64.dp)
                    .boxShadows(200.dp, Shadows.hairline, BoxShadow(Color(0x0A000000), 12f, 2f, dy = 4f))
                    .clip(pill)
                    .glassCard(
                        dark,
                        radius = 200.dp,
                        color = if (dark) Palette.darkCard else white(if (focused) 0.94f else 0.9f),
                        border = if (dark) white(0.08f) else white(0.96f),
                    )
                    .onGloballyPositioned { onBounds(it.boundsInRoot()) }
                    .padding(horizontal = 16.dp, vertical = 12.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Icon(R.drawable.ic_line_search, 24.dp, if (dark) Palette.white38 else Palette.charcoal500,
                    Modifier.tap { focusRequester.requestFocus() })
                Spacer(Modifier.width(8.dp))
                val style = nunito(18f, 500, if (dark) Color.White else Palette.charcoal900)
                BasicTextField(
                    value = search,
                    onValueChange = onSearch,
                    modifier = Modifier.weight(1f).focusRequester(focusRequester).onFocusChanged { onFocusChanged(it.isFocused) },
                    textStyle = style,
                    singleLine = true,
                    cursorBrush = SolidColor(Palette.primaryOcean),
                    keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search),
                    keyboardActions = KeyboardActions(onSearch = { focusRequester.freeFocus() }),
                    decorationBox = { field ->
                        Box(contentAlignment = Alignment.CenterStart) {
                            if (search.isEmpty()) BasicText("Search things", style = style.copy(color = if (dark) Palette.white38 else Palette.charcoal500))
                            field()
                        }
                    },
                )
                if (showCancel) {
                    Box(Modifier.tap(onTap = onCancel).padding(start = 12.dp, end = 4.dp, top = 4.dp, bottom = 4.dp)) {
                        Icon(R.drawable.ic_solid_x_circle, 20.dp, if (dark) Palette.white38 else Palette.charcoal400)
                    }
                }
            }
            Spacer(Modifier.width(16.dp))
            PrimaryButton(onCreate, Modifier.size(64.dp), padding = PaddingValues(0.dp)) {
                Icon(R.drawable.ic_add_rounded, 36.dp, Color.White)
            }
        }
      }
    }
}

/** The gap between the bottom bar and the screen's sides and bottom edge, like the iOS dock. */
private val BAR_INSET = 28.dp
