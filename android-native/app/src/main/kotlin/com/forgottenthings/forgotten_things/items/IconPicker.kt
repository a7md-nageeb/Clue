// The icon picker sheet.
package com.forgottenthings.forgotten_things.items

import androidx.compose.foundation.layout.wrapContentHeight
import androidx.compose.ui.res.stringResource
import com.forgottenthings.forgotten_things.ui.cardSurface
import com.forgottenthings.forgotten_things.ui.secondarySurface
import com.forgottenthings.forgotten_things.ui.iconColor
import com.forgottenthings.forgotten_things.ui.IconColorDots
import com.forgottenthings.clue.core.IconRenames
import com.forgottenthings.clue.core.IconColor
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.ime
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.union
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.GridItemSpan
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.unit.dp
import com.forgottenthings.forgotten_things.R
import com.forgottenthings.forgotten_things.ui.Clue
import com.forgottenthings.forgotten_things.ui.IconCatalog
import com.forgottenthings.forgotten_things.ui.Icon
import com.forgottenthings.forgotten_things.ui.ItemIcon
import com.forgottenthings.forgotten_things.ui.Palette
import com.forgottenthings.forgotten_things.ui.SecondaryButton
import com.forgottenthings.forgotten_things.ui.Shadows
import com.forgottenthings.forgotten_things.ui.boxShadows
import com.forgottenthings.forgotten_things.ui.glassCard
import com.forgottenthings.forgotten_things.ui.nunito
import com.forgottenthings.forgotten_things.ui.tap
import com.forgottenthings.forgotten_things.ui.white
import com.forgottenthings.clue.core.IconSearch
import com.forgottenthings.clue.core.IconTags
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.PlainTooltip
import androidx.compose.material3.TooltipAnchorPosition
import androidx.compose.material3.TooltipBox
import androidx.compose.material3.TooltipDefaults
import androidx.compose.material3.rememberTooltipState
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.CompositingStrategy
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.unit.Dp
import kotlinx.coroutines.launch

/** Suggestions and recently used icons together. */
private const val SUGGESTED = "Suggested"

/** The group names from icon-tags.json, shown in the app's language. Unknown names stay as they are. */
private val groupNames = mapOf(
    SUGGESTED to R.string.icon_group_suggested,
    "Passwords & codes" to R.string.icon_group_passwords,
    "Money & cards" to R.string.icon_group_money,
    "Travel" to R.string.icon_group_travel,
    "Home & places" to R.string.icon_group_home,
    "Health" to R.string.icon_group_health,
    "Shopping" to R.string.icon_group_shopping,
    "Work & study" to R.string.icon_group_work,
    "Devices" to R.string.icon_group_devices,
    "Food" to R.string.icon_group_food,
    "Nature" to R.string.icon_group_nature,
    "People" to R.string.icon_group_people,
    "Symbols" to R.string.icon_group_symbols,
    "Arrows & shapes" to R.string.icon_group_arrows,
    "Brands" to R.string.icon_group_brands,
)

/** A labelled run of icons in the picker's grid; no title for a plain grid. */
private class IconSection(val title: String?, val icons: List<String>)
val IconPickerScrim = Color(0x1F1A1A1A)

/** The note-friendly groups from icon-tags.json, limited to icons this build ships. */
private val pickerGroups by lazy {
    IconTags.groups.map { (name, icons) -> name to icons.filter { it in IconCatalog.allSet } }.filter { it.second.isNotEmpty() }
}

@Composable
fun IconPicker(
    recent: List<String>,
    suggested: List<String>,
    color: IconColor,
    /** Called as soon as a dot is picked, so the note takes the color without an icon. */
    onColor: (IconColor) -> Unit = {},
    onPick: (String, IconColor) -> Unit,
    onClose: () -> Unit,
) {
    val dark = Clue.dark
    // Picking a dot recolors the grid; picking an icon saves both.
    var picked by remember { mutableStateOf(color) }
    val pick: (String) -> Unit = { onPick(it, picked) }
    val tint = Palette.iconColor(picked, dark)
    val scope = rememberCoroutineScope()
    val height = LocalConfiguration.current.screenHeightDp.dp * 0.8f
    val bottom = WindowInsets.navigationBars.union(WindowInsets.ime).asPaddingValues().calculateBottomPadding()
    var query by remember { mutableStateOf("") }
    val recentIcons = remember(recent) { recent.map(IconRenames::current).filter { it in IconCatalog.allSet }.distinct() }
    val suggestedIcons = remember(suggested) { suggested.filter { it in IconCatalog.allSet } }
    // Suggested opens first when it has any: up to six icons matching the
    // note's words on top, then recently used.
    val recentlyUsed = stringResource(R.string.icon_recently_used)
    val suggestedSections = remember(recentIcons, suggestedIcons, recentlyUsed) {
        val top = suggestedIcons.take(6)
        val rest = recentIcons.filter { it !in top }
        listOfNotNull(
            // The tab already says Suggested, so the first run has no label.
            top.takeIf { it.isNotEmpty() }?.let { IconSection(null, it) },
            rest.takeIf { it.isNotEmpty() }?.let { IconSection(recentlyUsed, it) },
        )
    }
    val tabs = remember(suggestedSections) {
        (if (suggestedSections.isNotEmpty()) listOf(SUGGESTED) else emptyList()) + pickerGroups.map { it.first }
    }
    val pages = remember(suggestedSections) {
        (if (suggestedSections.isNotEmpty()) listOf(suggestedSections) else emptyList()) +
            pickerGroups.map { listOf(IconSection(null, it.second)) }
    }
    val pager = rememberPagerState { tabs.size }
    val tabList = rememberLazyListState()
    LaunchedEffect(pager.currentPage) { tabList.animateScrollToItem(maxOf(0, pager.currentPage - 1)) }
    val term = query.trim().lowercase()
    // Names, tags and typos, best match first (IconSearch).
    val results = remember(term) { if (term.isEmpty()) emptyList() else IconSearch.search(term).filter { it in IconCatalog.allSet } }

    Column(
        Modifier
            .fillMaxWidth()
            .height(height)
            .boxShadows(28.dp, Shadows.hairline)
            .clip(RoundedCornerShape(topStart = 28.dp, topEnd = 28.dp))
            .glassCard(
                dark, radius = 0.dp,
                color = if (dark) Palette.darkSurface.copy(alpha = 0.92f) else Palette.charcoal50.copy(alpha = 0.96f),
                border = if (dark) white(0.08f) else white(0.96f),
            )
            // The grid runs to the sheet's bottom edge and fades out there.
            .padding(top = 16.dp),
    ) {
        Box(
            Modifier.align(Alignment.CenterHorizontally).size(48.dp, 5.dp)
                .background(if (dark) white(0.18f) else Palette.ocean900.copy(alpha = 0.12f), RoundedCornerShape(3.dp)),
        )
        Spacer(Modifier.height(16.dp))
        Row(Modifier.fillMaxWidth().padding(horizontal = 20.dp), verticalAlignment = Alignment.CenterVertically) {
            BasicText(stringResource(R.string.icon_picker_title), Modifier.weight(1f).height(48.dp).wrapContentHeight(), style = nunito(24f, 700, if (dark) Color.White else Palette.charcoal900))
        }
        Spacer(Modifier.height(16.dp))
        // Color first, then the icon search.
        IconColorDots(picked, Modifier.padding(horizontal = 20.dp), dotSize = 20.dp, tiles = true) { picked = it; onColor(it) }
        Spacer(Modifier.height(24.dp))
        Row(
            Modifier.padding(horizontal = 20.dp).fillMaxWidth().height(56.dp)
                .cardSurface(dark, 200.dp) { glassCard(false, radius = 200.dp, color = white(0.9f), border = white(0.96f)) }
                .padding(horizontal = 16.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Icon(R.drawable.ic_line_magnifying_glass, 24.dp, if (dark) Palette.white60 else Palette.ocean900)
            Spacer(Modifier.width(8.dp))
            Box(Modifier.weight(1f)) {
                if (query.isEmpty()) BasicText(stringResource(R.string.icon_search_hint), style = nunito(16f, 500, if (dark) Palette.white38 else Color(0x590F2343)))
                BasicTextField(
                    query, { query = it },
                    Modifier.fillMaxWidth(),
                    singleLine = true,
                    textStyle = nunito(16f, 500, if (dark) Color.White else Palette.ocean900),
                    cursorBrush = SolidColor(Palette.primaryOcean),
                )
            }
            if (query.isNotEmpty()) {
                Spacer(Modifier.width(8.dp))
                Icon(R.drawable.ic_solid_x_circle, 20.dp, if (dark) Palette.white60 else Palette.charcoal400, Modifier.tap { query = "" })
            }
        }
        Spacer(Modifier.height(16.dp))
        if (term.isEmpty()) {
            LazyRow(
                Modifier.height(32.dp),
                state = tabList,
                contentPadding = PaddingValues(horizontal = 20.dp),
                horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                itemsIndexed(tabs) { index, tab ->
                    TabChip(tab, pager.currentPage == index) { scope.launch { pager.animateScrollToPage(index) } }
                }
            }
            Spacer(Modifier.height(12.dp))
            HorizontalPager(pager, Modifier.weight(1f)) { page -> IconGrid(pages[page], tint, bottom, pick) }
        } else if (results.isEmpty()) {
            Box(Modifier.weight(1f).fillMaxWidth(), contentAlignment = Alignment.Center) {
                BasicText(stringResource(R.string.icon_no_results), style = nunito(16f, 500, if (dark) Palette.white60 else Palette.charcoal400))
            }
        } else {
            Box(Modifier.weight(1f)) { IconGrid(listOf(IconSection(null, results)), tint, bottom, pick) }
        }
    }
}

@Composable
private fun TabChip(label: String, active: Boolean, onTap: () -> Unit) {
    val dark = Clue.dark
    val fill by animateColorAsState(
        when { active -> Palette.ocean300; dark -> Palette.darkCard; else -> Color.White }, tween(180), label = "tab",
    )
    val text = when { active -> Color.White; dark -> Color.White; else -> Palette.ocean900 }
    Box(
        Modifier.fillMaxHeight()
            .background(fill, RoundedCornerShape(200.dp))
            .border(1.dp, if (active) Color.Transparent else if (dark) white(0.08f) else Color(0x14141414), RoundedCornerShape(200.dp))
            .tap(onTap = onTap)
            .padding(horizontal = 12.dp),
        contentAlignment = Alignment.Center,
    ) { BasicText(groupNames[label]?.let { stringResource(it) } ?: label, style = nunito(16f, 700, text)) }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun IconGrid(sections: List<IconSection>, tint: Color, bottomInset: Dp, onPick: (String) -> Unit) {
    val dark = Clue.dark
    LazyVerticalGrid(
        GridCells.Fixed(6),
        Modifier.fillMaxSize().fadingEdges(top = 12.dp, bottom = 40.dp),
        // Room above for the tiles' shadows, and below for the last row to
        // scroll clear of the fade and the navigation bar.
        contentPadding = PaddingValues(start = 20.dp, end = 20.dp, top = 8.dp, bottom = 56.dp + bottomInset),
        horizontalArrangement = Arrangement.spacedBy(12.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        sections.forEachIndexed { index, section ->
        // The section's label across the whole row.
        section.title?.let { title ->
            item(key = "header-$title", span = { GridItemSpan(maxLineSpan) }) {
                BasicText(
                    title,
                    Modifier.padding(top = if (index == 0) 0.dp else 12.dp),
                    style = nunito(14f, 700, if (dark) Palette.white60 else Palette.charcoal500),
                )
            }
        }
        items(section.icons, key = { it }) { name ->
            val label = IconSearch.nameOf(name)
            // The icon's name on a long press, and for TalkBack.
            TooltipBox(
                positionProvider = TooltipDefaults.rememberTooltipPositionProvider(TooltipAnchorPosition.Above),
                tooltip = {
                    PlainTooltip(
                        containerColor = if (dark) Palette.charcoal50 else Palette.charcoal900,
                        shape = RoundedCornerShape(8.dp),
                    ) { BasicText(label, style = nunito(14f, 600, if (dark) Palette.charcoal900 else Palette.charcoal50)) }
                },
                state = rememberTooltipState(),
            ) {
                Box(
                    Modifier.aspectRatio(1f)
                        .secondarySurface(dark, 16.dp)
                        .tap { onPick(name) }
                        .semantics(mergeDescendants = true) { contentDescription = label; role = Role.Button }
                        .padding(10.dp),
                    contentAlignment = Alignment.Center,
                ) { ItemIcon(name, 24.dp, tint) }
            }
        }
        }
    }
}

/** Soft edges instead of a hard cut: the content fades out over [top] and [bottom]. */
private fun Modifier.fadingEdges(top: Dp, bottom: Dp): Modifier = this
    .graphicsLayer { compositingStrategy = CompositingStrategy.Offscreen }
    .drawWithContent {
        drawContent()
        val topPx = top.toPx()
        val bottomPx = bottom.toPx()
        drawRect(
            Brush.verticalGradient(listOf(Color.Transparent, Color.Black), startY = 0f, endY = topPx),
            size = size.copy(height = topPx), blendMode = BlendMode.DstIn,
        )
        drawRect(
            Brush.verticalGradient(listOf(Color.Black, Color.Transparent), startY = size.height - bottomPx, endY = size.height),
            topLeft = androidx.compose.ui.geometry.Offset(0f, size.height - bottomPx),
            size = size.copy(height = bottomPx), blendMode = BlendMode.DstIn,
        )
    }
