// The notes list.
package com.forgottenthings.forgotten_things.home

import androidx.compose.runtime.key
import androidx.compose.runtime.DisposableEffect
import com.forgottenthings.forgotten_things.ui.HomeSnapshot
import androidx.compose.animation.scaleIn
import androidx.compose.animation.scaleOut
import androidx.compose.animation.EnterExitState
import androidx.compose.ui.draw.blur
import androidx.compose.ui.draw.BlurredEdgeTreatment
import com.forgottenthings.forgotten_things.SplashState
import androidx.compose.ui.platform.LocalResources
import androidx.annotation.StringRes
import androidx.compose.ui.res.stringResource
import com.forgottenthings.forgotten_things.ui.labelRes
import com.forgottenthings.forgotten_things.ui.TopGlowTuning
import com.forgottenthings.forgotten_things.ui.topGlow
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.layout.layout
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.expandHorizontally
import androidx.compose.animation.shrinkHorizontally
import androidx.compose.animation.expandVertically
import androidx.compose.animation.shrinkVertically
import androidx.compose.animation.core.animateDpAsState
import androidx.compose.foundation.layout.fillMaxHeight
import com.forgottenthings.forgotten_things.ui.SheetRequest
import android.provider.Settings
import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.togetherWith
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.spring
import androidx.compose.foundation.gestures.scrollBy
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.composed
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.layout.LayoutCoordinates
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.zIndex
import com.forgottenthings.clue.core.ChipOrder
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.sin
import androidx.compose.foundation.gestures.detectVerticalDragGestures
import androidx.compose.runtime.rememberUpdatedState
import com.forgottenthings.forgotten_things.ui.MenuMotion
import com.forgottenthings.forgotten_things.ui.MenuLayer
import com.forgottenthings.forgotten_things.ui.FluidSurface
import com.forgottenthings.forgotten_things.ui.menuPanel
import androidx.compose.ui.geometry.Offset
import com.forgottenthings.forgotten_things.items.overlayGlass
import com.forgottenthings.forgotten_things.items.MenuShadows
import com.forgottenthings.forgotten_things.ui.cardSurface
import com.forgottenthings.forgotten_things.ui.LocalRootHaze
import com.forgottenthings.forgotten_things.ui.MenuRequest
import com.forgottenthings.forgotten_things.ui.IconColorDots
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.foundation.gestures.detectTapGestures
import kotlin.math.roundToInt
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.role
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.unit.IntOffset
import androidx.compose.foundation.shape.CircleShape
import com.forgottenthings.forgotten_things.ui.iconColor
import com.forgottenthings.clue.core.IconColor
import android.content.ClipData
import android.content.ClipboardManager
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.CubicBezierEasing
import kotlinx.coroutines.delay
import androidx.compose.animation.core.tween
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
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
import androidx.compose.foundation.layout.requiredSize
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
import androidx.compose.material3.pulltorefresh.pullToRefresh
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
import androidx.compose.ui.platform.LocalWindowInfo
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.forgottenthings.clue.core.CategoryCount
import com.forgottenthings.clue.core.Item
import com.forgottenthings.clue.core.categoryCounts
import com.forgottenthings.clue.core.notePage
import com.forgottenthings.clue.core.NoteSort
import com.forgottenthings.forgotten_things.items.MENU_RADIUS
import com.forgottenthings.forgotten_things.items.MenuGroupSeparator
import com.forgottenthings.forgotten_things.items.MenuRow
import com.forgottenthings.clue.core.FuzzySearch
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.flowOn
import kotlinx.coroutines.flow.map
import com.forgottenthings.forgotten_things.ClueApp
import com.forgottenthings.forgotten_things.R
import com.forgottenthings.forgotten_things.ui.AnimatedClueLogo
import com.forgottenthings.forgotten_things.items.SwipeAction
import com.forgottenthings.forgotten_things.items.SwipeToDelete
import com.forgottenthings.forgotten_things.ui.BoxShadow
import com.forgottenthings.forgotten_things.ui.ClueUi
import com.forgottenthings.forgotten_things.ui.Clue
import com.forgottenthings.forgotten_things.ui.noteCard
import com.forgottenthings.forgotten_things.ui.noteCardShadow
import com.forgottenthings.forgotten_things.ui.Haptics
import com.forgottenthings.forgotten_things.ui.Sounds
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
    /** A new note; [icon] is the filter chip picked at the top, if any. */
    fun createNote(icon: String? = null, color: IconColor = IconColor.Grey, from: Rect? = null)
    fun openArchive()
    fun openSettings()
    /** Account, Archive, Settings, tips and downloads. */
    fun openMenu()
    /** A long press at a root point. */
    fun noteMenu(item: Item, x: Float, y: Float, card: Rect) {}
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
    val resources = LocalResources.current
    val focusManager = LocalFocusManager.current
    val scope = rememberCoroutineScope()

    val userId by app.userId.collectAsState()
    val textSizeIndex by app.settings.noteTextSizeIndex.collectAsState()
    var search by rememberSaveable { mutableStateOf("") }
    var searchFocused by remember { mutableStateOf(false) }
    var searchBounds by remember { mutableStateOf(Rect.Zero) }
    var selectedCategory by rememberSaveable { mutableStateOf<String?>(null) }
    // The color filter, set by long pressing a chip. It belongs to the picked
    // chip (All included), so picking another chip clears it.
    var selectedColor by rememberSaveable { mutableStateOf<IconColor?>(null) }
    var limit by remember { mutableIntStateOf(PAGE_SIZE) }
    val searchFocus = remember { FocusRequester() }

    val counts by remember(userId) { app.store.observe { it.categoryCounts(userId) } }
        .collectAsState(initial = emptyList<CategoryCount>())
    val chipOrder by app.chipOrder.order.collectAsState()
    val orderedCounts = remember(counts, chipOrder) { ChipOrder.apply(chipOrder.order, counts) }
    // The tab order when arranging started, for Cancel, however it started
    // (long press or the filter menu).
    var orderBeforeArranging by remember { mutableStateOf(emptyList<String>()) }
    // The icon chips are jiggling, ready to be dragged into a new order.
    var arrangingChips by remember { mutableStateOf(false) }
    LaunchedEffect(searchFocused) { if (searchFocused) arrangingChips = false }
    LaunchedEffect(arrangingChips) { if (arrangingChips) orderBeforeArranging = chipOrder.order }
    BackHandler(arrangingChips) { arrangingChips = false }
    val totalCount = counts.sumOf { it.count }
    val hasTags = totalCount > 0
    val term = search.trim()
    // A search always looks through every note, so the chips show All while
    // there is text in the search bar.
    val category = selectedCategory?.takeIf { c -> term.isEmpty() && counts.any { it.category == c } }
    val color = selectedColor?.takeIf { term.isEmpty() }
    val sortKey by app.settings.homeSort.collectAsState()
    val sort = NoteSort.fromKey(sortKey)
    // A color filter is on. The sort is a lasting preference, not a filter.
    val filtersOn = color != null
    // A new note takes the chip's icon, and the color filter or else the chip's color.
    // [from] is the tapped button's bounds; the new note grows out of it.
    fun createNote(from: Rect?) = actions.createNote(category, color ?: counts.firstOrNull { it.category == category }?.color ?: IconColor.Grey, from)
    val pageKey = listOf(userId, term, category, color, sort)
    LaunchedEffect(pageKey) { limit = PAGE_SIZE }

    val ui = actions.ui
    // A fresh list (launch, or a new tab, color or sort) staggers in: each
    // card rises from a little below, one after another. Typing a search
    // doesn't restagger, so results don't jump with every key.
    val staggerKey = listOf(userId, category, color, sort)
    // Back from another page: the list as it was, without a stagger.
    val snapshot = remember { ui.homeSnapshot?.takeIf { it.key == staggerKey } }
    // Keep the current page on screen while another filter loads, but never
    // carry notes across an account change.
    var shown by remember(userId) { mutableStateOf(snapshot?.items) }
    var shownKey by remember(userId) { mutableStateOf(pageKey) }
    var staggeredKey by remember { mutableStateOf<List<Any?>?>(snapshot?.key) }
    var staggerGeneration by remember { mutableStateOf(0) }
    var staggerActive by remember { mutableStateOf(snapshot == null) }
    var returning by remember { mutableStateOf(snapshot != null) }
    var leaving by remember { mutableStateOf(emptyList<IndexedValue<Item>>()) }
    var revealedNew by remember { mutableStateOf<String?>(null) }
    var homeBack by remember { mutableStateOf(false) }
    // Holds the first card back a moment, so the launch stagger plays as
    // the splash clears rather than under it.
    var staggerLeadMs by remember { mutableStateOf(0) }
    // A cold launch: the list played under the splash, so it plays again as
    // the splash lifts. Cards reset while the splash is still opaque.
    val splashLifted = SplashState.lifted
    var sawSplash by remember { mutableStateOf(!splashLifted) }
    LaunchedEffect(splashLifted) {
        if (splashLifted && sawSplash) {
            sawSplash = false
            staggerLeadMs = 150
            staggerActive = true
            staggerGeneration += 1
        }
    }
    LaunchedEffect(staggerGeneration) {
        delay(1000)
        staggerActive = false
    }
    // Searching reads every active note and ranks them with FuzzySearch;
    // the list still shows them a page at a time.
    val fetch = if (term.isEmpty()) limit + 1 else Int.MAX_VALUE
    LaunchedEffect(pageKey, fetch) {
        app.store.observe { it.notePage(userId, category = category, color = color, sort = sort, limit = fetch) }
            .map { FuzzySearch.filter(it, term) }
            .flowOn(Dispatchers.Default)
            .collect {
                if (staggeredKey != staggerKey) {
                    staggeredKey = staggerKey
                    staggerLeadMs = 0
                    staggerActive = true
                    staggerGeneration += 1
                    leaving = emptyList()
                } else if (returning) {
                    // Cards removed while away (deleted, archived) stay where
                    // they were until home is back, then fade out.
                    val kept = it.mapTo(HashSet()) { note -> note.id }
                    leaving = snapshot?.items.orEmpty().withIndex().filter { (_, note) -> note.id !in kept }
                }
                returning = false
                shown = it
                shownKey = pageKey
            }
    }
    val list = rememberLazyListState()
    val page = shown
    val hasMore = (page?.size ?: 0) > limit
    val loaded = page?.take(limit).orEmpty()
    // A new clue's card stays out until home is back, then rises in as the
    // cards under it slide down; removed cards fade out as the rest slide up.
    val heldNew = ui.newNoteId?.takeIf { it != revealedNew }
    val items = remember(loaded, heldNew, leaving) {
        buildList {
            addAll(if (heldNew == null) loaded else loaded.filter { it.id != heldNew })
            for ((index, note) in leaving) if (none { it.id == note.id }) add(index.coerceAtMost(size), note)
        }
    }
    val heldNewLoaded = heldNew != null && loaded.any { it.id == heldNew }
    LaunchedEffect(Unit) {
        delay(NEW_NOTE_LEAD_MS.toLong())
        homeBack = true
    }
    LaunchedEffect(homeBack, heldNewLoaded) {
        if (!homeBack) return@LaunchedEffect
        leaving = emptyList()
        if (heldNewLoaded) {
            val id = heldNew
            revealedNew = id
            // Bring its card into view if it landed off screen (+1: the top gap).
            val index = loaded.indexOfFirst { it.id == id }
            if (index >= 0 && list.layoutInfo.visibleItemsInfo.none { it.key == id }) list.animateScrollToItem(index + 1)
        }
    }
    // A card that never arrives (another tab, say) isn't held for good.
    LaunchedEffect(Unit) {
        delay(1000)
        ui.newNoteId?.let { revealedNew = it }
    }
    // Once it's in, it's an ordinary card again.
    LaunchedEffect(revealedNew) {
        val id = revealedNew ?: return@LaunchedEffect
        delay(1500)
        if (ui.newNoteId == id) ui.newNoteId = null
    }
    // Kept for the return trip (see ClueUi.homeSnapshot).
    val latestSnapshot by rememberUpdatedState(HomeSnapshot(staggerKey, loaded))
    DisposableEffect(Unit) { onDispose { ui.homeSnapshot = latestSnapshot } }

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
    // Arranging adds the Cancel and Save Changes buttons under the tabs.
    val arrangeExtent by animateDpAsState(if (hasTags && arrangingChips) 44.dp + 12.dp else 0.dp, label = "arrangeExtent")
    val maxExtent = top + 104.dp + (if (hasTags) 52.dp else 0.dp) + arrangeExtent
    val minExtent = if (hasTags) top + 68.dp + arrangeExtent else 0.dp
    val maxExtentPx = with(density) { maxExtent.toPx() }
    val shrinkPx by remember(maxExtentPx) {
        derivedStateOf { if (list.firstVisibleItemIndex == 0) list.firstVisibleItemScrollOffset.toFloat() else maxExtentPx }
    }

    val listHaze = rememberHazeState()
    var refreshing by remember { mutableStateOf(false) }

    fun copy(item: Item) {
        val clipboard = context.getSystemService(ClipboardManager::class.java)
        clipboard.setPrimaryClip(ClipData.newPlainText("Clue", item.content))
        Haptics.copy(view)
        Sounds.play(Sounds.Effect.Copy)
        val preview = if (item.content.length > 25) item.content.substring(0, 25) + "..." else item.content
        toasts.show(resources.getString(R.string.toast_copied_preview, preview))
    }

    // Turns the color filter off; the sort stays as the user set it.
    fun clearFilters() {
        Haptics.selection(view)
        selectedColor = null
    }

    // The search bar's filter button opens the filter & sort menu above the
    // search bar, exactly as wide as it.
    fun openFilterMenu() {
        Haptics.selection(view)
        focusManager.clearFocus()
        val bar = searchBounds
        actions.ui.showMenu(MenuRequest(focus = bar, focusRadius = 200.dp) { dismiss ->
            FilterMenu(
                bar = bar,
                sort = sort,
                color = color,
                filtersOn = filtersOn,
                onSort = { dismiss(); app.settings.setHomeSort(it) },
                // Tapping the picked color again (it shows an x) turns the filter off.
                onColor = { dismiss(); selectedColor = if (it == IconColor.Grey || it == color) null else it },
                onClear = { dismiss(); clearFilters() },
                // Starts arranging, like a long press on a tab.
                onArrange = if (hasTags) ({ dismiss(); arrangingChips = true }) else null,
            )
        })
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
        // A buzz the moment the pull is far enough to refresh on release, and
        // a release tick if it's pulled back before letting go.
        LaunchedEffect(refreshState) {
            var armed = false
            snapshotFlow { refreshState.distanceFraction >= 1f }.collect { now ->
                if (now == armed || refreshing) return@collect
                armed = now
                if (now) Haptics.threshold(view) else Haptics.thresholdRelease(view)
            }
        }
        // PullToRefreshBox's own Box, with no spinner (the logo winds back while
        // pulling and breathes while it loads) and a shorter pull than
        // Material's 80dp; the logo winds back over the same distance.
        Box(
            // The page color is drawn inside the source so the blurred copy is opaque;
            // without it the sharp notes show through the header and bar.
            Modifier.fillMaxSize()
                .pullToRefresh(
                    isRefreshing = refreshing,
                    state = refreshState,
                    threshold = 56.dp,
                    onRefresh = {
                        refreshing = true
                        scope.launch { app.engine.sync(); refreshing = false }
                    },
                )
                .hazeSource(listHaze).background(Palette.background(dark)),
        ) {
            BoxWithConstraints(Modifier.fillMaxSize()) {
                val viewport = maxHeight
                // A fresh list starts a new column, so the old cards don't fade out over it.
                key(staggerGeneration) {
                LazyColumn(state = list, modifier = Modifier.fillMaxSize()) {
                    item(key = "header") { Spacer(Modifier.height(maxExtent)) }

                    if (page != null && items.isEmpty()) {
                        item(key = "empty") {
                            // Centred on the whole window, whose height the keyboard,
                            // the bar and the tabs don't change, so it stays put. The
                            // slot fills the rest of the window below the header; its
                            // middle sits half the header below the window's, so
                            // the content moves up by that much.
                            val windowHeight = with(density) { LocalWindowInfo.current.containerSize.height.toDp() }
                            val remaining = (windowHeight.takeIf { it > 0.dp } ?: viewport) - maxExtent
                            Box(Modifier.fillMaxWidth().height(remaining.coerceAtLeast(0.dp)), contentAlignment = Alignment.Center) {
                                EmptyState(
                                    isSearching = term.isNotEmpty(),
                                    offsetY = -maxExtent / 2,
                                    onCreate = ::createNote,
                                )
                            }
                        }
                    } else {
                        item(key = "top-gap") { Spacer(Modifier.height(6.dp)) }
                        itemsIndexed(items, key = { _, it -> it.id }) { index, item ->
                            SwipeToDelete(
                                id = item.id,
                                ui = actions.ui,
                                onDelete = { actions.delete(item) },
                                secondary = SwipeAction(R.drawable.ic_line_archive) { actions.archive(item) },
                                // Cards slide to make room for a new clue and to close a
                                // removed one's gap; a removed card fades out where it was.
                                modifier = Modifier
                                    .animateItem(fadeInSpec = null, placementSpec = tween(500, easing = easeOutQuart), fadeOutSpec = tween(300, easing = easeOutCubic))
                                    .padding(start = 20.dp, end = 20.dp, bottom = 12.dp),
                            ) {
                                ItemCard(
                                    item = item,
                                    textSizeIndex = textSizeIndex,
                                    animationKey = listOf(shownKey, staggerGeneration),
                                    entranceDelayMs = when {
                                        item.id == revealedNew -> 0
                                        staggerActive && index < 10 -> staggerLeadMs + index * 35
                                        else -> null
                                    },
                                    onOpen = { if (arrangingChips) arrangingChips = false else actions.openNote(item) },
                                    onCopy = { copy(item) },
                                    onLongPress = { x, y, card -> actions.noteMenu(item, x, y, card) },
                                )
                            }
                        }
                        if (hasMore) item(key = "more") {
                            Box(Modifier.fillMaxWidth().padding(8.dp), contentAlignment = Alignment.Center) {
                                BasicText(stringResource(R.string.home_load_more), Modifier.tap { limit += PAGE_SIZE }, style = nunito(14f, 500, Palette.primaryOcean))
                            }
                        }
                        item(key = "bottom-gap") { Spacer(Modifier.height(listBottom)) }
                    }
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
                    // Still until tapped or pulled. Pulling winds it back (the refresh
                    // threshold reaches the first frame). On release the icon breathes
                    // while the refresh loads, then the rest plays.
                    AnimatedClueLogo(
                        height = 48.dp, modifier = Modifier.width(133.dp), intro = false,
                        loading = refreshing, pull = { refreshState.distanceFraction },
                    )
                    // Account, Archive, Settings, tips and downloads live in the menu.
                    val menuLabel = stringResource(R.string.menu_title)
                    SecondaryButton(
                        actions::openMenu,
                        Modifier.size(48.dp).semantics { contentDescription = menuLabel },
                        padding = PaddingValues(0.dp),
                    ) {
                        Icon(R.drawable.ic_line_menu, 24.dp, if (dark) Color.White else Palette.charcoal900)
                    }
                }
            },
            // While arranging, a tap anywhere in the header outside its buttons
            // and tabs ends arranging, keeping the new order.
            onBackgroundTap = if (arrangingChips) ({ arrangingChips = false }) else null,
            tagsRow = {
                fun endSearch() {
                    // Picking a chip while searching ends the search, so the chip shows its notes.
                    if (term.isNotEmpty()) {
                        search = ""
                        focusManager.clearFocus()
                    }
                }
                Column {
                TagsRow(
                    orderedCounts, category, color,
                    editing = arrangingChips,
                    onStartEditing = {
                        focusManager.clearFocus()
                        arrangingChips = true
                    },
                    onReorder = { app.setChipOrder(it) },
                    onSelect = {
                        endSearch()
                        // The color filter stays on when switching chips.
                        selectedCategory = it
                    },
                    onOpenFilter = { chip, bounds ->
                        Haptics.menuOpen(view)
                        focusManager.clearFocus()
                        val current = if (chip == category) color else null
                        actions.ui.showMenu(MenuRequest(focus = bounds, focusRadius = 200.dp) { dismiss ->
                            ColorFilterPopover(bounds, current) { picked ->
                                dismiss()
                                endSearch()
                                selectedCategory = chip
                                selectedColor = if (picked == current) null else picked
                            }
                        })
                    },
                )
                // Under the tabs while arranging: Cancel puts the order from
                // before arranging back; Save Changes keeps the new one.
                AnimatedVisibility(arrangingChips, enter = fadeIn() + expandVertically(), exit = fadeOut() + shrinkVertically()) {
                    Row(
                        Modifier.fillMaxWidth().padding(start = 20.dp, end = 20.dp, top = 12.dp).height(44.dp),
                        horizontalArrangement = Arrangement.spacedBy(12.dp),
                    ) {
                        SecondaryButton({
                            app.restoreChipOrder(orderBeforeArranging)
                            arrangingChips = false
                        }, Modifier.weight(1f).fillMaxHeight()) {
                            BasicText(stringResource(R.string.action_cancel), Modifier.align(Alignment.Center), style = nunito(16f, 700, if (dark) Color.White else Palette.ocean900))
                        }
                        // Only side padding: the default 16 all round leaves too
                        // little height for the label in a 44 dp button.
                        PrimaryButton({
                            arrangingChips = false
                        }, Modifier.weight(1f).fillMaxHeight(), padding = PaddingValues(horizontal = 12.dp)) {
                            BasicText(stringResource(R.string.action_save_changes_title), Modifier.align(Alignment.Center), style = nunito(16f, 700, Color.White), maxLines = 1)
                        }
                    }
                }
                }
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
            filtersOn = filtersOn,
            onFilter = ::openFilterMenu,
            onCancel = {
                search = ""
                focusManager.clearFocus()
            },
            onCreate = ::createNote,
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
    /** A tap on the header outside its buttons and tabs; null when it does nothing. */
    onBackgroundTap: (() -> Unit)? = null,
) {
    val dark = Clue.dark
    val backgroundTap by rememberUpdatedState(onBackgroundTap)
    val density = LocalDensity.current
    val shrink = with(density) { shrinkPx.toDp() }.coerceAtMost(maxExtent)
    val maxShrink = maxExtent - minExtent
    val progress = if (maxShrink > 0.dp) (shrink / maxShrink).coerceIn(0f, 1f) else 0f
    val height = (maxExtent - shrink).coerceAtLeast(minExtent)
    val logoOpacity = (1f - progress * 2).coerceIn(0f, 1f)
    val dividerProgress = if (progress < 0.08f) 0f else progress

    Box(
        Modifier
            .fillMaxWidth()
            .height(height)
            .pointerInput(Unit) { detectTapGestures { backgroundTap?.invoke() } },
    ) {
        if (hasTags) {
            Box(
                Modifier
                    .fillMaxSize()
                    // Like iOS's ultraThinMaterial: a strong blur tinted with the page color.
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
        // The top glow sits in the header, over its frosted backing, so it
        // stays in the title bar once scrolled: shorter and fainter there.
        // Not clipped to the header: without tags the header is shorter than
        // the glow, which flows on down over the page.
        val glow = TopGlowTuning.style(dark)
        Box(
            Modifier
                .fillMaxSize()
                // Faded without an offscreen layer, which would clip it again.
                .graphicsLayer {
                    alpha = 1f - 0.45f * progress
                    compositingStrategy = CompositingStrategy.ModulateAlpha
                }
                .topGlow(glow, top + (glow.depth * (1f - 0.5f * progress)).dp),
        )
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
private fun TagsRow(
    counts: List<CategoryCount>,
    selected: String?,
    color: IconColor?,
    editing: Boolean,
    onStartEditing: () -> Unit,
    /** The chips' new order, after a drop or a Move action. */
    onReorder: (List<String>) -> Unit,
    onSelect: (String?) -> Unit,
    onOpenFilter: (String?, Rect) -> Unit,
) {
    val dark = Clue.dark
    val view = LocalView.current
    val context = LocalContext.current
    val density = LocalDensity.current
    val list = rememberLazyListState()
    // Reduce Motion: Android's "Remove animations" sets the animator scale to 0.
    val reduceMotion = remember {
        Settings.Global.getFloat(context.contentResolver, Settings.Global.ANIMATOR_DURATION_SCALE, 1f) == 0f
    }
    val spacing = with(density) { 8.dp.toPx() }

    // The order while arranging, ahead of the saved one.
    var order by remember { mutableStateOf<List<String>?>(null) }
    val widths = remember { mutableStateMapOf<String, Int>() }
    var dragging by remember { mutableStateOf<String?>(null) }
    // Where the dragged chip started in the row, and on screen, and how far it has moved.
    var dragStartX by remember { mutableFloatStateOf(0f) }
    var dragStartVisible by remember { mutableFloatStateOf(0f) }
    var dragDx by remember { mutableFloatStateOf(0f) }
    // Arabic lays the row out right to left; the finger is measured left to
    // right. dragDx is kept in the row's direction, and flipped back to draw.
    val rowSign = if (androidx.compose.ui.platform.LocalLayoutDirection.current == androidx.compose.ui.unit.LayoutDirection.Rtl) -1f else 1f
    // How far the row scrolled under the dragged chip while it was held at an edge.
    var autoShift by remember { mutableFloatStateOf(0f) }

    val arranged = order?.let { ids ->
        val byId = counts.associateBy { it.category }
        val listed = ids.toSet()
        ids.mapNotNull { byId[it] } + counts.filter { it.category !in listed }
    } ?: counts

    fun slotX(index: Int, ids: List<String>): Float =
        ids.take(index).sumOf { (widths[it] ?: 0) + spacing.toDouble() }.toFloat()

    fun endDrag(commit: Boolean) {
        if (dragging == null) return
        dragging = null
        dragDx = 0f
        autoShift = 0f
        Haptics.dragDrop(view)
        order?.let { if (commit) onReorder(it) }
    }

    LaunchedEffect(editing) {
        if (editing) {
            if (order == null) order = counts.map { it.category }
        } else {
            endDrag(commit = true)
            order = null
        }
    }

    /** Moves the dragged chip to the slot under it. */
    fun follow(id: String) {
        val current = order ?: return
        val from = current.indexOf(id).takeIf { it >= 0 } ?: return
        val width = widths[id] ?: 0
        val center = dragStartX + dragDx + autoShift + width / 2f
        // It goes after each other chip whose middle it has passed, measured
        // as if it were already beside it.
        var x = 0f
        var target = 0
        for (other in current) {
            if (other == id) continue
            val w = widths[other] ?: 0
            if (center >= x + w / 2f + (width + spacing) / 2f) target++
            x += w + spacing
        }
        if (target != from) {
            // Keep the row where it is: a list keeps its first item in place otherwise.
            list.requestScrollToItem(list.firstVisibleItemIndex, list.firstVisibleItemScrollOffset)
            order = current.toMutableList().apply { removeAt(from); add(target, id) }
            Haptics.dragMove(view)
        }
    }

    fun beginDrag(id: String) {
        if (!editing) {
            order = arranged.map { it.category }
            onStartEditing()
        }
        Haptics.dragStart(view)
        val current = order ?: arranged.map { it.category }
        dragStartX = slotX(current.indexOf(id).coerceAtLeast(0), current)
        dragStartVisible = list.layoutInfo.visibleItemsInfo.firstOrNull { it.key == id }?.offset?.toFloat() ?: 0f
        dragDx = 0f
        autoShift = 0f
        dragging = id
    }

    // Held at an edge, the row scrolls under the dragged chip.
    val edgeDirection by remember {
        derivedStateOf {
            val id = dragging ?: return@derivedStateOf 0
            val center = dragStartVisible + dragDx + (widths[id] ?: 0) / 2f
            val edge = with(density) { 44.dp.toPx() }
            when {
                center < edge -> -1
                center > list.layoutInfo.viewportSize.width - edge -> 1
                else -> 0
            }
        }
    }
    LaunchedEffect(edgeDirection, dragging) {
        val id = dragging ?: return@LaunchedEffect
        if (edgeDirection == 0) return@LaunchedEffect
        val step = with(density) { 5.dp.toPx() } * edgeDirection
        while (dragging == id) {
            val used = list.scrollBy(step)
            if (used == 0f) break
            autoShift += used
            follow(id)
            withFrameNanos { }
        }
    }

    // While arranging, All stays put, dimmed and off, to show it can't be moved.
    val allAlpha by animateFloatAsState(if (editing) 0.4f else 1f, label = "allAlpha")
    Row(Modifier.height(32.dp), verticalAlignment = Alignment.CenterVertically) {
        Row(verticalAlignment = Alignment.CenterVertically) {
                Box(Modifier.padding(start = 20.dp).graphicsLayer { alpha = allAlpha }) {
                    val active = selected == null
                    val filter = if (active) color else null
                    TagChip(active = active, interactive = !editing, onTap = { onSelect(null) }, onOpenFilter = { onOpenFilter(null, it) }) { label, count ->
                        BasicText(stringResource(R.string.filter_all), style = nunito(16f, 700, label))
                        Spacer(Modifier.width(4.dp))
                        BasicText("${counts.sumOf { it.count(filter) }}", style = nunito(16f, 400, count))
                        if (filter != null) ColorFilterDot(filter, active)
                    }
                }
                Box(Modifier.padding(horizontal = 12.dp).width(1.dp).height(22.dp)
                    .background(if (dark) white(0.12f) else Color(0x1F1A1A1A)))
        }
        // Fade the left edge in as the chips scroll under it.
        LazyRow(
            state = list,
            modifier = Modifier
                .weight(1f)
                // A list clips what it draws to its bounds, which cut off the
                // rocking, bobbing and lifted chips. Like the iOS row, it
                // reaches past its slot (left, top and bottom) by this much,
                // and padding brings the chips back to where they were.
                .overflow(horizontal = TABS_OVERFLOW, vertical = TABS_OVERFLOW)
                .graphicsLayer { compositingStrategy = CompositingStrategy.Offscreen }
                .drawWithContent {
                    drawContent()
                    val scrolled = if (list.firstVisibleItemIndex > 0) Float.MAX_VALUE else list.firstVisibleItemScrollOffset.toFloat()
                    val strength = (scrolled / 24.dp.toPx()).coerceIn(0f, 1f)
                    val fadeEnd = if (size.width > 0) (24.dp.toPx() / size.width).coerceIn(0f, 1f) else 1f
                    drawRect(
                        Brush.horizontalGradient(0f to Color.White.copy(alpha = 1 - strength), fadeEnd to Color.White),
                        blendMode = BlendMode.DstIn,
                    )
                },
            contentPadding = PaddingValues(start = TABS_OVERFLOW, end = 20.dp),
            horizontalArrangement = Arrangement.spacedBy(8.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            itemsIndexed(arranged, key = { _, count -> count.category }) { index, count ->
                val id = count.category
                val active = selected == id
                val filter = if (active) color else null
                val isDragged = dragging == id
                val lift by animateFloatAsState(if (isDragged) 1.08f else 1f, spring(dampingRatio = 0.7f, stiffness = 500f), label = "lift")
                val ids = arranged.map { it.category }
                val moveLeft = stringResource(R.string.a11y_move_left)
                val moveRight = stringResource(R.string.a11y_move_right)
                Box(
                    (if (isDragged) Modifier else Modifier.animateItem())
                        .zIndex(if (isDragged) 1f else 0f)
                        .onSizeChanged { widths[id] = it.width }
                        .holdThenDrag(
                            key = id,
                            // Arranging: a short hold grabs a tab (Developer Tools' Grab
                            // hold), so a quick swipe still scrolls the row.
                            // Otherwise a long hold starts arranging.
                            holdMillis = if (editing) (MenuMotion.jiggleHold * 1000).toLong() else 400L,
                            onStart = { beginDrag(id) },
                            onDrag = { dx -> if (dragging == id) { dragDx = dx * rowSign; follow(id) } },
                            onEnd = { if (dragging == id) endDrag(commit = true) },
                        )
                        .graphicsLayer {
                            translationX = if (isDragged) rowSign * (dragStartX + dragDx + autoShift - slotX(index, ids)) else 0f
                            scaleX = lift
                            scaleY = lift
                        }
                        .jiggle(editing && !isDragged && !reduceMotion, id)
                        .then(if (editing && reduceMotion) Modifier.dashedOutline(dark) else Modifier)
                        .semantics {
                            customActions = buildList {
                                if (index > 0) add(CustomAccessibilityAction(moveLeft) { onReorder(ids.moved(id, index - 1)); true })
                                if (index < ids.size - 1) add(CustomAccessibilityAction(moveRight) { onReorder(ids.moved(id, index + 1)); true })
                            }
                        },
                ) {
                    TagChip(
                        active = active,
                        interactive = !editing,
                        onTap = { onSelect(id) },
                        onOpenFilter = { onOpenFilter(id, it) },
                    ) { label, number ->
                        // While arranging, a soft grip says the tab can be dragged.
                        if (editing) {
                            Icon(R.drawable.ic_line_grip_horizontal, 16.dp,
                                if (active) white(0.6f) else if (dark) white(0.3f) else Palette.charcoal300)
                            Spacer(Modifier.width(4.dp))
                        }
                        ItemIcon(id, 20.dp, label)
                        Spacer(Modifier.width(4.dp))
                        BasicText("${count.count(filter)}", style = nunito(16f, 400, number))
                        if (filter != null) ColorFilterDot(filter, active)
                    }
                }
            }
        }
    }
}

private val TABS_OVERFLOW = 10.dp

/**
 * Lays the element out [horizontal] wider to the left and [vertical] taller
 * above and below than its slot, without taking more room, so what it clips
 * to reaches past the slot.
 */
private fun Modifier.overflow(horizontal: Dp, vertical: Dp): Modifier = layout { measurable, constraints ->
    val h = horizontal.roundToPx()
    val v = vertical.roundToPx()
    val placeable = measurable.measure(
        constraints.copy(
            minWidth = constraints.minWidth + h,
            maxWidth = if (constraints.hasBoundedWidth) constraints.maxWidth + h else constraints.maxWidth,
            // The full extra height, not just room for it: a list is only as
            // tall as its chips otherwise, and its layer cuts off whatever
            // rocks, bobs or lifts past them.
            minHeight = if (constraints.hasBoundedHeight) constraints.maxHeight + 2 * v else constraints.minHeight + 2 * v,
            maxHeight = if (constraints.hasBoundedHeight) constraints.maxHeight + 2 * v else constraints.maxHeight,
        ),
    )
    layout(placeable.width - h, placeable.height - 2 * v) { placeable.place(-h, -v) }
}

private fun List<String>.moved(id: String, to: Int): List<String> {
    val from = indexOf(id)
    if (from < 0) return this
    return toMutableList().apply { removeAt(from); add(to.coerceIn(0, size), id) }
}

/**
 * Hold, then drag: [onStart] once the finger has stayed put for
 * [holdMillis], then [onDrag] with how far it has moved on screen. Moving
 * first lets the row scroll instead.
 */
private fun Modifier.holdThenDrag(
    key: Any,
    holdMillis: Long,
    onStart: () -> Unit,
    onDrag: (Float) -> Unit,
    onEnd: () -> Unit,
): Modifier = composed {
    val hold by rememberUpdatedState(holdMillis)
    val start by rememberUpdatedState(onStart)
    val drag by rememberUpdatedState(onDrag)
    val end by rememberUpdatedState(onEnd)
    var coords by remember { mutableStateOf<LayoutCoordinates?>(null) }
    onGloballyPositioned { coords = it }.pointerInput(key) {
        awaitEachGesture {
            val down = awaitFirstDown(requireUnconsumed = false)
            val stayed = withTimeoutOrNull(hold) {
                while (true) {
                    val change = awaitPointerEvent().changes.firstOrNull { it.id == down.id } ?: return@withTimeoutOrNull false
                    if (!change.pressed || change.isConsumed) return@withTimeoutOrNull false
                    if ((change.position - down.position).getDistance() > viewConfiguration.touchSlop) return@withTimeoutOrNull false
                }
                @Suppress("UNREACHABLE_CODE") false
            } == null
            if (!stayed) return@awaitEachGesture
            fun screenX(position: Offset) = coords?.takeIf { it.isAttached }?.localToRoot(position)?.x ?: position.x
            val startX = screenX(down.position)
            start()
            try {
                while (true) {
                    val change = awaitPointerEvent().changes.firstOrNull { it.id == down.id } ?: break
                    // A grabbed tab keeps its lift (and its up) from also
                    // counting as a tap on the header behind it.
                    change.consume()
                    if (!change.pressed) break
                    drag(screenX(change.position) - startX)
                }
            } finally {
                end()
            }
        }
    }
}

/**
 * The home screen jiggle, scaled to our chips: a rock and a bob at different
 * rates, each chip a little off, so it wobbles rather than vibrates. The
 * values come from Developer Tools (MenuMotion). Same as Jiggle in
 * HomeView.swift, which explains the defaults.
 */
@Composable
internal fun Modifier.jiggle(active: Boolean, seed: String): Modifier {
    val hash = seed.hashCode() and 0x7fffffff
    // Each chip's own offset, from -1 to 1, times the variance.
    val rockShift = (hash % 51 - 25) / 25f * MenuMotion.jiggleVariance
    val bounceShift = ((hash ushr 8) % 51 - 25) / 25f * MenuMotion.jiggleVariance
    val rock = ((MenuMotion.jiggleRock + rockShift) * 1000).toInt().coerceAtLeast(40)
    val bounce = ((MenuMotion.jiggleBounce + bounceShift) * 1000).toInt().coerceAtLeast(40)
    val side = if ((hash ushr 16) % 2 == 0) 1f else -1f
    val amount by animateFloatAsState(if (active) 1f else 0f, tween(200, easing = FastOutSlowInEasing), label = "jiggleAmount")
    val motion = rememberInfiniteTransition(label = "jiggle")
    val lean by motion.animateFloat(-side, side, infiniteRepeatable(tween(rock, easing = FastOutSlowInEasing), RepeatMode.Reverse), label = "jiggleLean")
    val lift by motion.animateFloat(side, -side, infiniteRepeatable(tween(bounce, easing = FastOutSlowInEasing), RepeatMode.Reverse), label = "jiggleLift")
    val angle = MenuMotion.jiggleAngle
    val bob = MenuMotion.jiggleBob
    return graphicsLayer {
        rotationZ = amount * lean * angle
        translationY = amount * lift * bob.dp.toPx()
    }
}

/** Reduce Motion: a dashed outline says "movable" instead of the jiggle. */
private fun Modifier.dashedOutline(dark: Boolean): Modifier = drawWithContent {
    drawContent()
    val stroke = 1.5.dp.toPx()
    drawRoundRect(
        color = if (dark) Color.White.copy(alpha = 0.5f) else Palette.ocean900.copy(alpha = 0.4f),
        topLeft = Offset(stroke / 2, stroke / 2),
        size = Size(size.width - stroke, size.height - stroke),
        cornerRadius = CornerRadius(size.height / 2),
        style = Stroke(stroke, pathEffect = PathEffect.dashPathEffect(floatArrayOf(4.dp.toPx(), 3.dp.toPx()))),
    )
}

@Composable
/**
 * A filter chip. The label and count colors animate with the fill, so a
 * chip never shows dark text on blue, or white text on grey, mid-change.
 */
private fun TagChip(
    active: Boolean,
    onTap: () -> Unit,
    /** Off while the chips are being arranged: taps and the swipe do nothing. */
    interactive: Boolean = true,
    /** Opens the color filter, given the chip's bounds in the root. */
    onOpenFilter: (Rect) -> Unit,
    content: @Composable (label: Color, count: Color) -> Unit,
) {
    var bounds by remember { mutableStateOf(Rect.Zero) }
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
    val openFilter by rememberUpdatedState(onOpenFilter)
    val enabled by rememberUpdatedState(interactive)
    Row(
        Modifier.onGloballyPositioned { bounds = it.boundsInRoot() }
            // Swiping down on a chip opens its color filter too (Developer Tools can turn it off).
            .pointerInput(Unit) {
                var total = 0f
                var fired = false
                detectVerticalDragGestures(
                    onDragStart = { total = 0f; fired = false },
                    onVerticalDrag = { change, dy ->
                        total += dy
                        if (!fired && enabled && MenuMotion.swipeForColorFilter && total > 24.dp.toPx()) {
                            fired = true
                            change.consume()
                            openFilter(bounds)
                        }
                    },
                )
            }
            .clip(shape).background(fill).border(1.dp, edge, shape)
            // Active: open the color filter. Inactive: switch to it, so a
            // quick second tap (a double tap) opens the filter too, as on iOS.
            .clickable(interactionSource = null, indication = null, enabled = interactive) { if (active) openFilter(bounds) else onTap() }
            // While arranging the grip sits closer to the left edge.
            .padding(start = if (interactive) 12.dp else 8.dp, end = 12.dp, top = 4.dp, bottom = 4.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) { content(label, count) }
}

/** The color filter's dot at the end of a chip. */
@Composable
private fun ColorFilterDot(color: IconColor, onActive: Boolean) {
    val description = stringResource(R.string.color_only, stringResource(color.labelRes))
    Spacer(Modifier.width(6.dp))
    Box(
        Modifier.size(10.dp)
            .border(1.5.dp, if (onActive) Color.White else Color.Transparent, CircleShape)
            .padding(1.dp)
            .background(Palette.iconColor(color, Clue.dark), CircleShape)
            .semantics { contentDescription = description },
    )
}

/**
 * Long press on a chip: the screen dims and "Filter by color" opens under
 * the chip. Tapping a color applies it to that chip; All, or the picked one, clears it.
 */
@Composable
private fun ColorFilterPopover(chip: Rect, current: IconColor?, onPick: (IconColor?) -> Unit) {
    val dark = Clue.dark
    val density = LocalDensity.current
    BoxWithConstraints(Modifier.fillMaxSize()) {
        val width = with(density) { maxWidth.toPx() }
        // The screen's width less the 16 dp margins (capped on tablets).
        val popoverWidth = (maxWidth - 32.dp).coerceIn(0.dp, 560.dp)
        val popover = with(density) { popoverWidth.toPx() }
        val margin = with(density) { 16.dp.toPx() }
        val x = chip.left.coerceIn(margin, (width - popover - margin).coerceAtLeast(margin))
        val y = chip.bottom + with(density) { 4.dp.toPx() }
        // Placed from screen positions (left to right); in Arabic the offset
        // counts from the right, so measure from there.
        val ox = if (androidx.compose.ui.platform.LocalLayoutDirection.current == androidx.compose.ui.unit.LayoutDirection.Rtl) width - x - popover else x
        MenuLayer(Offset(chip.center.x.coerceIn(x, x + popover), y), FluidSurface.ColorFilter) {
            Column(
                Modifier
                    .offset { IntOffset(ox.roundToInt(), y.roundToInt()) }
                    .width(popoverWidth)
                    .menuPanel(16.dp)
                    .boxShadows(16.dp, *MenuShadows)
                    .clip(RoundedCornerShape(16.dp))
                    .then(LocalRootHaze.current?.let { Modifier.glassBlur(it) { overlayGlass(dark) } } ?: Modifier)
                    .glassCard(dark, radius = 16.dp, color = if (dark) white(0.06f) else Palette.charcoal50.copy(alpha = 0.5f))
                    .pointerInput(Unit) { detectTapGestures { } }
                    .padding(12.dp),
            ) {
                BasicText(stringResource(R.string.filter_by_color), Modifier.padding(horizontal = 4.dp),
                    style = nunito(14f, 700, if (dark) Palette.white60 else Palette.charcoal500))
                Spacer(Modifier.height(12.dp))
                IconColorDots(current, dotSize = 20.dp, onAll = { onPick(null) }, tiles = true, onSelect = onPick)
            }
        }
    }
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun ItemCard(
    item: Item,
    textSizeIndex: Int,
    animationKey: Any?,
    entranceDelayMs: Int? = null,
    onOpen: () -> Unit,
    onCopy: () -> Unit,
    onLongPress: (Float, Float, Rect) -> Unit,
    modifier: Modifier = Modifier,
) {
    var bounds by remember { mutableStateOf(Rect.Zero) }
    var down by remember { mutableStateOf(androidx.compose.ui.geometry.Offset.Zero) }
    val dark = Clue.dark
    val hasTitle = item.title.isNotBlank()
    val text = if (hasTitle) item.title.trim() else item.content.trim()
    val enter = remember(animationKey) { Animatable(0f) }
    // Captured when the card (re)enters, so the stagger ending later
    // doesn't change a card mid-rise.
    val staggered = remember(animationKey) { entranceDelayMs }
    LaunchedEffect(animationKey) {
        if (staggered != null) {
            // Ease-out quart: rises from below and settles without overshoot.
            enter.animateTo(1f, tween(500, delayMillis = staggered, easing = easeOutQuart))
        } else {
            enter.animateTo(1f, tween(180, easing = easeOutCubic))
        }
    }
    val shape = RoundedCornerShape(16.dp)
    var copied by remember { mutableStateOf(false) }
    LaunchedEffect(copied) {
        if (copied) {
            delay(1400)
            copied = false
        }
    }

    Box(
        modifier
            .graphicsLayer {
                if (staggered != null) {
                    alpha = enter.value
                    translationY = 20.dp.toPx() * (1 - enter.value)
                } else {
                    alpha = 0.92f + 0.08f * enter.value
                    translationY = 3.dp.toPx() * (1 - enter.value)
                }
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
                onLongClick = { onLongPress(bounds.left + down.x, bounds.top + down.y, bounds) },
                onClick = onOpen,
            ),
    ) {
        Row(Modifier.padding(12.dp), verticalAlignment = Alignment.CenterVertically) {
            ItemIcon(item.icon, 20.dp, Palette.iconColor(item.color, dark))
            Spacer(Modifier.width(12.dp))
            BasicText(
                text,
                Modifier.weight(1f),
                style = nunito(NoteTextSizes.scaled(16f, textSizeIndex), if (hasTitle) 700 else 400, if (dark) Color.White else Palette.ocean900),
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
            Spacer(Modifier.width(12.dp))
            // A quiet thumbtack before copy marks a pinned clue.
            if (item.isPinned) {
                Box(Modifier.size(20.dp).padding(2.dp)) {
                    Icon(R.drawable.ic_line_thumbtack, 16.dp, if (dark) Color.White.copy(alpha = 0.3f) else Palette.charcoal300)
                }
                Spacer(Modifier.width(12.dp))
            }
            // Just copied: a check stands in for the copy icon for a moment.
            // The leaving icon shrinks and blurs away; the arriving one grows
            // in from a blur.
            AnimatedContent(
                targetState = copied,
                transitionSpec = {
                    (fadeIn(iconSwap) + scaleIn(iconSwap, initialScale = 0.4f)) togetherWith
                        (fadeOut(iconSwap) + scaleOut(iconSwap, targetScale = 0.4f))
                },
                contentAlignment = Alignment.Center,
                label = "copy-check",
            ) { showCheck ->
                val blur by transition.animateFloat(transitionSpec = { iconSwap }, label = "blur") {
                    if (it == EnterExitState.Visible) 0f else 4f
                }
                Box(Modifier.size(24.dp).padding(2.dp).blur(blur.dp, BlurredEdgeTreatment.Unbounded)) {
                    Icon(
                        if (showCheck) R.drawable.ic_line_check else R.drawable.ic_line_copy,
                        20.dp,
                        if (dark) Palette.white38 else Palette.charcoal500,
                    )
                }
            }
        }
        // The copy target is the card's top-right 48 × 48. While the check
        // shows, taps are taken but do nothing.
        Box(Modifier.align(Alignment.TopEnd).size(48.dp).tap(onTap = { if (!copied) { onCopy(); copied = true } }))
    }
}

@Composable
private fun EmptyState(isSearching: Boolean, offsetY: Dp, onCreate: (Rect?) -> Unit) {
    val dark = Clue.dark
    var createBounds by remember { mutableStateOf<Rect?>(null) }
    Column(Modifier.offset(y = offsetY).padding(horizontal = 20.dp), horizontalAlignment = Alignment.CenterHorizontally) {
        Image(painterResource(R.drawable.empty_note_blue), null, Modifier.size(64.dp, 72.dp))
        Spacer(Modifier.height(16.dp))
        BasicText(
            stringResource(if (isSearching) R.string.search_no_results_title else R.string.home_empty_title),
            style = nunito(18f, 700, if (dark) Color.White else Palette.ocean900, letterSpacing = androidx.compose.ui.unit.TextUnit(-0.045f, androidx.compose.ui.unit.TextUnitType.Sp)),
        )
        Spacer(Modifier.height(12.dp))
        BasicText(
            stringResource(if (isSearching) R.string.search_no_results_message else R.string.home_empty_message),
            style = nunito(16f, 400, if (dark) Palette.white60 else Palette.ocean900.copy(alpha = 0.6f)).copy(textAlign = androidx.compose.ui.text.style.TextAlign.Center),
        )
        if (!isSearching) {
            Spacer(Modifier.height(24.dp))
            PrimaryButton(
                { onCreate(createBounds) },
                Modifier.onGloballyPositioned { createBounds = it.boundsInRoot() },
                padding = PaddingValues(start = 16.dp, end = 20.dp, top = 12.dp, bottom = 12.dp),
            ) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Icon(R.drawable.ic_add_rounded, 24.dp, Color.White)
                    Spacer(Modifier.width(8.dp))
                    BasicText(stringResource(R.string.home_add_first_note), style = nunito(16f, 700, Color.White))
                }
            }
        }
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
    filtersOn: Boolean,
    onFilter: () -> Unit,
    onCancel: () -> Unit,
    onCreate: (Rect?) -> Unit,
) {
    val dark = Clue.dark
    var createBounds by remember { mutableStateOf<Rect?>(null) }
    val showCancel = focused || search.isNotBlank()
    val background = Palette.background(dark)
    val filterAndSort = stringResource(R.string.filter_and_sort)
    Box(Modifier.fillMaxSize(), contentAlignment = Alignment.BottomCenter) {
      Box(Modifier.fillMaxWidth()) {
        // Notes blur and fade into the background as they pass under the bar:
        // a tinted blur that fades in from the top, then a color gradient,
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
                    .cardSurface(dark, 200.dp) {
                        boxShadows(200.dp, Shadows.hairline, BoxShadow(Color(0x0A000000), 12f, 2f, dy = 4f))
                            .clip(pill)
                            .glassCard(dark, radius = 200.dp, color = white(if (focused) 0.94f else 0.9f), border = white(0.96f))
                    }
                    .onGloballyPositioned { onBounds(it.boundsInRoot()) }
                    .padding(horizontal = 16.dp, vertical = 12.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Icon(R.drawable.ic_line_magnifying_glass, 24.dp, if (dark) Palette.white38 else Palette.charcoal500,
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
                            if (search.isEmpty()) BasicText(stringResource(R.string.search_clues), style = style.copy(color = if (dark) Palette.white38 else Palette.charcoal500))
                            field()
                        }
                    },
                )
                if (showCancel) {
                    Box(Modifier.tap(onTap = onCancel).padding(start = 12.dp, end = 4.dp, top = 4.dp, bottom = 4.dp)) {
                        Icon(R.drawable.ic_solid_x_circle, 20.dp, if (dark) Palette.white38 else Palette.charcoal400)
                    }
                } else {
                    // Just the icon when no filter is on; a tinted circle when a color filter is.
                    // The circle stays 40dp, but the tap area is 56×64 around it, filling
                    // the bar top to bottom and out to its end, so it's easy to hit.
                    Box(Modifier.offset(x = 8.dp).size(40.dp), contentAlignment = Alignment.Center) {
                        Box(
                            Modifier
                                .requiredSize(56.dp, 64.dp)
                                .tap(onTap = onFilter)
                                .semantics { contentDescription = filterAndSort; role = Role.Button },
                            contentAlignment = Alignment.Center,
                        ) {
                            Box(
                                Modifier
                                    .size(40.dp)
                                    .then(if (filtersOn) Modifier.background(Palette.primaryOcean.copy(alpha = if (dark) 0.24f else 0.14f), CircleShape) else Modifier),
                                contentAlignment = Alignment.Center,
                            ) {
                                Icon(R.drawable.ic_line_sliders, 22.dp,
                                    if (filtersOn) Palette.primaryOcean else if (dark) Palette.white60 else Palette.charcoal500)
                            }
                        }
                    }
                }
            }
            Spacer(Modifier.width(16.dp))
            PrimaryButton(
                { onCreate(createBounds) },
                Modifier.size(64.dp).onGloballyPositioned { createBounds = it.boundsInRoot() },
                padding = PaddingValues(0.dp),
            ) {
                Icon(R.drawable.ic_add_rounded, 36.dp, Color.White)
            }
        }
      }
    }
}

/** The sort's name for display; core's [NoteSort.title] stays English. */
@get:StringRes
private val NoteSort.titleRes: Int
    get() = when (this) {
        NoteSort.Newest -> R.string.sort_newest
        NoteSort.Oldest -> R.string.sort_oldest
        NoteSort.LastEdited -> R.string.sort_last_edited
        NoteSort.Alphabetical -> R.string.sort_alphabetical
    }

/** The gap between the bottom bar and the screen's sides and bottom edge, like the iOS dock. */
private val BAR_INSET = 28.dp

/**
 * The filter & sort menu: above the search bar and exactly as wide as it.
 * Sort by (a tick on the current one), Color, then Clear filter when a color is on.
 */
@Composable
private fun FilterMenu(
    bar: Rect,
    sort: NoteSort,
    color: IconColor?,
    filtersOn: Boolean,
    onSort: (NoteSort) -> Unit,
    onColor: (IconColor) -> Unit,
    onClear: () -> Unit,
    /** Starts arranging the tabs; null when there are none. */
    onArrange: (() -> Unit)?,
) {
    val dark = Clue.dark
    val density = LocalDensity.current
    var menuHeight by remember { mutableFloatStateOf(0f) }
    val gap = with(density) { 8.dp.toPx() }
    val y = bar.top - gap - menuHeight
    val headerStyle = nunito(13f, 700, if (dark) Palette.white60 else Palette.charcoal500)
    // Placed from screen positions (left to right); in Arabic the offset counts from the right.
    val screenWidth = androidx.compose.ui.platform.LocalWindowInfo.current.containerSize.width
    val barX = if (androidx.compose.ui.platform.LocalLayoutDirection.current == androidx.compose.ui.unit.LayoutDirection.Rtl) screenWidth - bar.right else bar.left
    MenuLayer(Offset(bar.right - with(density) { 24.dp.toPx() }, bar.top - gap)) {
        Column(
            Modifier
                .offset { IntOffset(barX.roundToInt(), y.roundToInt()) }
                .width(with(density) { bar.width.toDp() })
                .onSizeChanged { menuHeight = it.height.toFloat() }
                .menuPanel(MENU_RADIUS.dp)
                .boxShadows(MENU_RADIUS.dp, *MenuShadows)
                .clip(RoundedCornerShape(MENU_RADIUS.dp))
                .then(LocalRootHaze.current?.let { Modifier.glassBlur(it) { overlayGlass(dark) } } ?: Modifier)
                .glassCard(dark, radius = MENU_RADIUS.dp, color = if (dark) white(0.06f) else Palette.charcoal50.copy(alpha = 0.5f))
                .pointerInput(Unit) { detectTapGestures { } }
                .padding(vertical = 6.dp),
        ) {
            BasicText(stringResource(R.string.sort_by), Modifier.padding(start = 16.dp, end = 16.dp, top = 8.dp, bottom = 2.dp), style = headerStyle)
            for (option in NoteSort.entries) {
                MenuRow(
                    if (option == sort) R.drawable.ic_line_check else null,
                    stringResource(option.titleRes),
                    iconColor = Palette.primaryOcean,
                ) { onSort(option) }
            }
            MenuGroupSeparator()
            BasicText(stringResource(R.string.filter_color), Modifier.padding(start = 16.dp, end = 16.dp, top = 8.dp, bottom = 2.dp), style = headerStyle)
            IconColorDots(color, Modifier.padding(start = 10.dp, end = 10.dp, top = 4.dp, bottom = 10.dp), dotSize = 24.dp, nameSize = 10f, onSelect = onColor)
            if (onArrange != null) {
                MenuGroupSeparator()
                MenuRow(R.drawable.ic_line_arrows_left_right, stringResource(R.string.arrange_icon_tabs), onTap = onArrange)
            }
            if (filtersOn) {
                MenuGroupSeparator()
                MenuRow(null, stringResource(R.string.clear_filter), color = Palette.primaryOcean, onTap = onClear)
            }
        }
    }
}

private val easeOutQuart = CubicBezierEasing(0.25f, 1f, 0.5f, 1f)

private val iconSwap = tween<Float>(300, easing = easeOutCubic)

/** A new clue rises, and removed cards fade, this long after home is back. */
private const val NEW_NOTE_LEAD_MS = 300
