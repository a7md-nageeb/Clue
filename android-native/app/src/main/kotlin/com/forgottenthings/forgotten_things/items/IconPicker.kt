// IconPickerSheet in lib/features/items/views/edit_item_screen.dart.
package com.forgottenthings.forgotten_things.items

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
import kotlinx.coroutines.launch

private const val SUGGESTED = "Suggested"
private const val RECENT = "Recently Used"
val IconPickerScrim = Color(0x1F1A1A1A)

@Composable
fun IconPicker(recent: List<String>, suggested: List<String>, onPick: (String) -> Unit, onClose: () -> Unit) {
    val dark = Clue.dark
    val scope = rememberCoroutineScope()
    val height = LocalConfiguration.current.screenHeightDp.dp * 0.8f
    val bottom = WindowInsets.navigationBars.union(WindowInsets.ime).asPaddingValues().calculateBottomPadding()
    var query by remember { mutableStateOf("") }
    val recentIcons = remember(recent) { recent.filter { it in IconCatalog.allSet }.distinct() }
    val suggestedIcons = remember(suggested) { suggested.filter { it in IconCatalog.allSet } }
    // Suggested (icons matching the note's words) opens first when there are any.
    val tabs = remember(recentIcons, suggestedIcons) {
        (if (suggestedIcons.isNotEmpty()) listOf(SUGGESTED) else emptyList()) +
            (if (recentIcons.isNotEmpty()) listOf(RECENT) else emptyList()) + IconCatalog.categories.map { it.first }
    }
    val pages = remember(recentIcons, suggestedIcons) {
        (if (suggestedIcons.isNotEmpty()) listOf(suggestedIcons) else emptyList()) +
            (if (recentIcons.isNotEmpty()) listOf(recentIcons) else emptyList()) + IconCatalog.categories.map { it.second }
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
            .padding(top = 16.dp, bottom = 16.dp + bottom),
    ) {
        Box(
            Modifier.align(Alignment.CenterHorizontally).size(48.dp, 5.dp)
                .background(if (dark) white(0.18f) else Palette.ocean900.copy(alpha = 0.12f), RoundedCornerShape(3.dp)),
        )
        Spacer(Modifier.height(16.dp))
        Row(Modifier.fillMaxWidth().padding(horizontal = 20.dp), verticalAlignment = Alignment.CenterVertically) {
            BasicText("Choose Icon", Modifier.weight(1f), style = nunito(20f, 800, if (dark) Color.White else Palette.charcoal900))
            SecondaryButton(onClose, Modifier.size(48.dp), padding = PaddingValues(0.dp)) {
                Icon(R.drawable.ic_line_x, 24.dp, if (dark) Color.White else Palette.ocean900)
            }
        }
        Spacer(Modifier.height(12.dp))
        Row(
            Modifier.padding(horizontal = 20.dp).fillMaxWidth().height(56.dp)
                .glassCard(dark, radius = 200.dp, color = white(if (dark) 0.04f else 0.9f), border = if (dark) white(0.08f) else white(0.96f))
                .padding(horizontal = 16.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Icon(R.drawable.ic_line_search, 24.dp, if (dark) Palette.white60 else Palette.ocean900)
            Spacer(Modifier.width(8.dp))
            Box(Modifier.weight(1f)) {
                if (query.isEmpty()) BasicText("Search 700+ icons...", style = nunito(16f, 500, if (dark) Palette.white38 else Color(0x590F2343)))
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
            Spacer(Modifier.height(16.dp))
            HorizontalPager(pager, Modifier.weight(1f)) { page -> IconGrid(pages[page], onPick) }
        } else if (results.isEmpty()) {
            Box(Modifier.weight(1f).fillMaxWidth(), contentAlignment = Alignment.Center) {
                BasicText("No icons match your search", style = nunito(16f, 500, if (dark) Palette.white60 else Palette.charcoal400))
            }
        } else {
            Box(Modifier.weight(1f)) { IconGrid(results, onPick) }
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
    ) { BasicText(label, style = nunito(16f, 700, text)) }
}

@Composable
private fun IconGrid(icons: List<String>, onPick: (String) -> Unit) {
    val dark = Clue.dark
    LazyVerticalGrid(
        GridCells.Fixed(6),
        Modifier.fillMaxSize(),
        contentPadding = PaddingValues(horizontal = 20.dp),
        horizontalArrangement = Arrangement.spacedBy(12.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        items(icons, key = { it }) { name ->
            Box(
                Modifier.aspectRatio(1f)
                    .background(if (dark) white(0.06f) else Color.White, RoundedCornerShape(16.dp))
                    .border(1.dp, if (dark) white(0.08f) else Color(0x14141414), RoundedCornerShape(16.dp))
                    .tap { onPick(name) }
                    .padding(10.dp),
                contentAlignment = Alignment.Center,
            ) { ItemIcon(name, 24.dp, if (dark) Palette.white70 else Palette.primaryOcean) }
        }
    }
}
