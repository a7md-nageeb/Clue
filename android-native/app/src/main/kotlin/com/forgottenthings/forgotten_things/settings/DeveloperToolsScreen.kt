// Developer Tools, opened from Settings: tune how menus and popovers animate
// (MenuMotion) with a live preview, and choose where toasts appear.
// Same page as DeveloperToolsScreen.swift.
package com.forgottenthings.forgotten_things.settings

import com.forgottenthings.forgotten_things.ui.GlowStyle
import com.forgottenthings.forgotten_things.ui.TopGlowTuning
import com.forgottenthings.forgotten_things.ui.topGlow
import androidx.compose.runtime.key
import com.forgottenthings.forgotten_things.ui.noteCard
import com.forgottenthings.forgotten_things.ui.ItemIcon
import com.forgottenthings.forgotten_things.home.jiggle
import com.forgottenthings.forgotten_things.ui.cardSurface
import com.forgottenthings.forgotten_things.ui.pageHeaderGlass
import dev.chrisbanes.haze.rememberHazeState
import dev.chrisbanes.haze.hazeSource
import dev.chrisbanes.haze.HazeState
import com.forgottenthings.forgotten_things.Route
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.animateDpAsState
import androidx.compose.animation.animateColorAsState
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.annotation.DrawableRes
import androidx.compose.animation.animateContentSize
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBars
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.fragment.app.FragmentActivity
import com.forgottenthings.clue.core.Item
import com.forgottenthings.clue.core.NoteBackup
import com.forgottenthings.clue.core.SyncState
import com.forgottenthings.clue.core.backup
import com.forgottenthings.clue.core.guestNotes
import com.forgottenthings.clue.core.pendingCount
import com.forgottenthings.forgotten_things.Biometrics
import com.forgottenthings.forgotten_things.BuildConfig
import com.forgottenthings.forgotten_things.ClueApp
import com.forgottenthings.forgotten_things.R
import com.forgottenthings.forgotten_things.items.sheetSurface
import com.forgottenthings.forgotten_things.ui.BoxShadow
import com.forgottenthings.forgotten_things.ui.Clue
import com.forgottenthings.forgotten_things.ui.ClueIcons
import com.forgottenthings.forgotten_things.ui.ClueUi
import com.forgottenthings.forgotten_things.ui.Icon
import com.forgottenthings.forgotten_things.ui.Palette
import com.forgottenthings.forgotten_things.ui.PrimaryButton
import com.forgottenthings.forgotten_things.ui.SecondaryButton
import com.forgottenthings.forgotten_things.ui.SheetRequest
import com.forgottenthings.forgotten_things.ui.boxDecoration
import com.forgottenthings.forgotten_things.ui.glassCard
import com.forgottenthings.forgotten_things.ui.nunito
import com.forgottenthings.forgotten_things.ui.primarySurface
import com.forgottenthings.forgotten_things.ui.tap
import com.forgottenthings.forgotten_things.ui.white
import com.forgottenthings.forgotten_things.items.NoteTextSizeControl
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import androidx.compose.animation.core.Animatable
import androidx.compose.material3.Slider
import androidx.compose.material3.SliderDefaults
import com.forgottenthings.forgotten_things.ui.MenuMotion
import com.forgottenthings.forgotten_things.ui.FluidMotion
import com.forgottenthings.forgotten_things.ui.LocalMenuProgress
import com.forgottenthings.forgotten_things.ui.LocalMenuSource
import com.forgottenthings.forgotten_things.ui.MenuLayer
import com.forgottenthings.forgotten_things.ui.MenuSource
import com.forgottenthings.forgotten_things.ui.menuPanel
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.layout.boundsInRoot
import androidx.compose.ui.layout.onGloballyPositioned
import com.forgottenthings.forgotten_things.ui.EaseInCubic
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.draw.clip
import kotlin.math.roundToInt

@Composable
fun DeveloperToolsScreen(app: ClueApp, ui: ClueUi) {
    val dark = Clue.dark
    val c = Colors(dark)
    val density = LocalDensity.current
    val scope = rememberCoroutineScope()
    val toastFromBottom by app.settings.toastFromBottom.collectAsState()
    val sounds by app.settings.soundsEnabled.collectAsState()
    val top = WindowInsets.statusBars.asPaddingValues().calculateTopPadding()
    val bottom = WindowInsets.navigationBars.asPaddingValues().calculateBottomPadding()
    val scroll = rememberScrollState()
    val borderOpacity by remember { derivedStateOf { (scroll.value / with(density) { 40.dp.toPx() }).coerceIn(0f, 1f) } }
    val haze = rememberHazeState()

    // The preview menu: closes, then reopens with the current values.
    val preview = remember { Animatable(1f) }
    var replay by remember { mutableStateOf<Job?>(null) }
    fun play() {
        replay?.cancel()
        replay = scope.launch {
            preview.animateTo(0f, tween((MenuMotion.duration * FluidMotion.slowMotion * 600).toInt().coerceAtLeast(60), easing = EaseInCubic))
            delay(120)
            preview.animateTo(1f, MenuMotion.spec())
        }
    }

    Box(Modifier.fillMaxSize().background(if (dark) Palette.darkSurface else Palette.charcoal50)) {
        Column(
            Modifier.fillMaxSize().hazeSource(haze)
                .background(if (dark) Palette.darkSurface else Palette.charcoal50)
                .verticalScroll(scroll)
                .padding(start = 20.dp, top = top + 84.dp, end = 20.dp, bottom = 32.dp + bottom),
        ) {
            DevSection("Language") {
                val activity = androidx.compose.ui.platform.LocalContext.current as android.app.Activity
                val language = remember { com.forgottenthings.forgotten_things.ui.AppLocale.current(activity) }
                SettingsCard {
                    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                        SettingsRow(R.drawable.ic_line_translate, "App language", "Switch between English and Arabic") {}
                        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            listOf("System" to "", "English" to "en", "العربية" to "ar").forEach { (label, tag) ->
                                val on = language == tag
                                BasicText(
                                    label,
                                    Modifier.weight(1f).clip(RoundedCornerShape(10.dp))
                                        .background(if (on) Palette.primaryOcean else if (dark) white(0.06f) else Palette.charcoal100)
                                        .tap { com.forgottenthings.forgotten_things.ui.AppLocale.set(activity, tag) }
                                        .padding(vertical = 8.dp),
                                    style = nunito(14f, 700, if (on) Color.White else c.text).copy(textAlign = androidx.compose.ui.text.style.TextAlign.Center),
                                )
                            }
                        }
                    }
                }
            }

            DevSection("Menu animation") {
                // Preview
                var previewSize by remember { mutableStateOf(androidx.compose.ui.geometry.Size.Zero) }
                Box(
                    Modifier.fillMaxWidth().height(176.dp)
                        .cardSurface(dark) { glassCard(false) }
                        .onSizeChanged { previewSize = androidx.compose.ui.geometry.Size(it.width.toFloat(), it.height.toFloat()) }
                        .tap { play() },
                ) {
                    val pad = with(density) { 16.dp.toPx() }
                    var button by remember { mutableStateOf<androidx.compose.ui.geometry.Rect?>(null) }
                    // The "⋯" button the preview menu buds out of.
                    Box(
                        Modifier.align(Alignment.TopEnd).padding(12.dp).size(36.dp)
                            .onGloballyPositioned { button = it.boundsInRoot() }
                            .clip(CircleShape)
                            .background(if (dark) white(0.1f) else Color.White),
                        contentAlignment = Alignment.Center,
                    ) { BasicText("⋯", style = nunito(18f, 700, c.text)) }
                    CompositionLocalProvider(
                        LocalMenuProgress provides preview.asState(),
                        LocalMenuSource provides button?.let { MenuSource(it, it.height / 2) },
                    ) {
                        MenuLayer(androidx.compose.ui.geometry.Offset(previewSize.width - pad, pad)) {
                            Column(
                                Modifier.align(Alignment.TopEnd).padding(top = 56.dp, end = 16.dp).width(180.dp)
                                    .menuPanel(12.dp)
                                    .clip(RoundedCornerShape(12.dp))
                                    .glassCard(dark, radius = 12.dp, color = if (dark) white(0.06f) else Palette.charcoal50.copy(alpha = 0.5f)),
                            ) {
                                listOf("Share", "Pin Clue").forEachIndexed { index, label ->
                                    BasicText(label, Modifier.padding(horizontal = 12.dp, vertical = 10.dp),
                                        style = nunito(16f, 600, if (dark) Color.White else Palette.ocean900))
                                    if (index < 1) Box(Modifier.fillMaxWidth().height(1.dp).background(if (dark) white(0.06f) else Color(0x0A0F2343)))
                                }
                            }
                        }
                    }
                    BasicText("Tap to replay", Modifier.align(Alignment.BottomStart).padding(14.dp), style = nunito(13f, 600, c.secondary))
                }
                Spacer(Modifier.height(12.dp))
                SettingsCard {
                    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                        MotionSlider("Start size", MenuMotion.scale, 0.5f..1f, "${(MenuMotion.scale * 100).roundToInt()}%", ::play) { MenuMotion.update(scale = it) }
                        MotionSlider("Blur", MenuMotion.blur, 0f..24f, "%.1f dp".format(MenuMotion.blur), ::play) { MenuMotion.update(blur = it) }
                        MotionSlider("Duration", MenuMotion.duration, 0.1f..0.8f, "%.2f s".format(MenuMotion.duration), ::play) { MenuMotion.update(duration = it) }
                        MotionSlider("Bounce", MenuMotion.bounce, 0f..0.5f, "%.2f".format(MenuMotion.bounce), ::play) { MenuMotion.update(bounce = it) }
                        MotionSlider("Page blur", MenuMotion.pageBlur, 0f..24f, "%.1f dp".format(MenuMotion.pageBlur), {}) { MenuMotion.update(pageBlur = it) }
                        MotionSlider("Page dim", MenuMotion.pageDim, 0f..0.4f, "${(MenuMotion.pageDim * 100).roundToInt()}%", {}) { MenuMotion.update(pageDim = it) }
                        MotionSlider("Long press", MenuMotion.longPress, 0.1f..0.8f, "%.2f s".format(MenuMotion.longPress), {}) { MenuMotion.update(longPress = it) }
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            BasicText("Used by every dropdown menu and the color filter. Long press is how long cards and chips are held to open them.", Modifier.weight(1f), style = nunito(13f, 500, c.secondary))
                            BasicText("Reset", Modifier.tap { MenuMotion.reset(); play() }.padding(8.dp), style = nunito(14f, 700, Palette.primaryOcean))
                        }
                    }
                }
            }

            DevSection("Fluid transitions") {
                SettingsCard {
                    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Column(Modifier.weight(1f)) {
                                BasicText("Fluid transitions", style = nunito(16f, 600, c.text))
                                BasicText(
                                    if (FluidMotion.supported) "Menus bud out of what opened them, then reveal"
                                    else "Needs Android 13. This phone uses the menu animation above.",
                                    style = nunito(13f, 500, c.secondary),
                                )
                            }
                            SettingsToggle(FluidMotion.enabled) { FluidMotion.updateEnabled(it); play() }
                        }
                        MotionSlider("Goo", FluidMotion.goo, 0f..60f, "%.0f dp".format(FluidMotion.goo), ::play) { FluidMotion.update(goo = it) }
                        MotionSlider("Neck length", FluidMotion.neck, 0.1f..0.9f, "%.2f".format(FluidMotion.neck), ::play) { FluidMotion.update(neck = it) }
                        MotionSlider("Source squish", FluidMotion.squish, 0f..0.3f, "%.2f".format(FluidMotion.squish), ::play) { FluidMotion.update(squish = it) }
                        MotionSlider("Stretch", FluidMotion.stretch, 0f..0.5f, "%.2f".format(FluidMotion.stretch), ::play) { FluidMotion.update(stretch = it) }
                        MotionSlider("Reveal start", FluidMotion.revealStart, 0.3f..1f, "%.2f".format(FluidMotion.revealStart), ::play) { FluidMotion.update(revealStart = it) }
                        MotionSlider("Reveal blur", FluidMotion.revealBlur, 0f..16f, "%.1f dp".format(FluidMotion.revealBlur), ::play) { FluidMotion.update(revealBlur = it) }
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            BasicText("Slow motion", Modifier.weight(1f), style = nunito(16f, 600, c.text))
                            listOf(1f, 3f, 10f).forEach { factor ->
                                val on = FluidMotion.slowMotion == factor
                                BasicText(
                                    "${factor.toInt()}×",
                                    Modifier.padding(start = 6.dp).clip(RoundedCornerShape(10.dp))
                                        .background(if (on) Palette.primaryOcean else if (dark) white(0.06f) else Palette.charcoal100)
                                        .tap { FluidMotion.updateSlowMotion(factor); play() }
                                        .padding(horizontal = 12.dp, vertical = 6.dp),
                                    style = nunito(14f, 700, if (on) Color.White else c.text),
                                )
                            }
                        }
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            BasicText("Menus", Modifier.weight(1f), style = nunito(16f, 600, c.text))
                            SettingsToggle(FluidMotion.menus) { FluidMotion.updateMenus(it) }
                        }
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            BasicText("Color filter", Modifier.weight(1f), style = nunito(16f, 600, c.text))
                            SettingsToggle(FluidMotion.colorFilter) { FluidMotion.updateColorFilter(it) }
                        }
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            BasicText("Duration and Bounce above set the spring. Toasts and sheets keep their own animation for now.", Modifier.weight(1f), style = nunito(13f, 500, c.secondary))
                            BasicText("Reset", Modifier.tap { FluidMotion.reset(); play() }.padding(8.dp), style = nunito(14f, 700, Palette.primaryOcean))
                        }
                    }
                }
            }

            DevSection("Tab jiggle") {
                // Sample tabs jiggling with the current values.
                val previewDark = Clue.dark
                Row(
                    Modifier.fillMaxWidth().heightIn(min = 72.dp).cardSurface(previewDark) { glassCard(previewDark) },
                    horizontalArrangement = Arrangement.spacedBy(8.dp, Alignment.CenterHorizontally),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    for (icon in listOf("wifi", "wallet", "car", "key")) {
                        key(icon, MenuMotion.jiggleRock, MenuMotion.jiggleBounce, MenuMotion.jiggleVariance) {
                            Row(
                                Modifier.jiggle(true, icon)
                                    .clip(RoundedCornerShape(200.dp))
                                    .noteCard(Clue.dark, radius = 200.dp)
                                    .padding(horizontal = 12.dp, vertical = 4.dp),
                                verticalAlignment = Alignment.CenterVertically,
                            ) {
                                ItemIcon(icon, 20.dp, if (Clue.dark) white(0.7f) else Palette.charcoal900)
                                Spacer(Modifier.width(4.dp))
                                BasicText("1", style = nunito(16f, 400, if (Clue.dark) white(0.38f) else Palette.charcoal600))
                            }
                        }
                    }
                }
                Spacer(Modifier.height(12.dp))
                SettingsCard {
                    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                        MotionSlider("Rock angle", MenuMotion.jiggleAngle, 0f..4f, "±%.1f°".format(MenuMotion.jiggleAngle), {}) { MenuMotion.updateJiggle(angle = it) }
                        MotionSlider("Rock time", MenuMotion.jiggleRock, 0.06f..0.8f, "%.2f s".format(MenuMotion.jiggleRock), {}) { MenuMotion.updateJiggle(rock = it) }
                        MotionSlider("Bob height", MenuMotion.jiggleBob, 0f..3f, "±%.1f dp".format(MenuMotion.jiggleBob), {}) { MenuMotion.updateJiggle(bob = it) }
                        MotionSlider("Bob time", MenuMotion.jiggleBounce, 0.06f..0.8f, "%.2f s".format(MenuMotion.jiggleBounce), {}) { MenuMotion.updateJiggle(bounce = it) }
                        MotionSlider("Variation", MenuMotion.jiggleVariance, 0f..0.1f, "±%.3f s".format(MenuMotion.jiggleVariance), {}) { MenuMotion.updateJiggle(variance = it) }
                        MotionSlider("Grab hold", MenuMotion.jiggleHold, 0f..0.5f, "%.2f s".format(MenuMotion.jiggleHold), {}) { MenuMotion.updateJiggle(hold = it) }
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            BasicText("How the home tabs move while you arrange them. Times are one swing, side to side or up and down. Variation keeps the tabs out of step. Grab hold is how long a tab is held before it moves; a quicker swipe scrolls.", Modifier.weight(1f), style = nunito(13f, 500, c.secondary))
                            BasicText("Reset", Modifier.tap { MenuMotion.resetJiggle() }.padding(8.dp), style = nunito(14f, 700, Palette.primaryOcean))
                        }
                    }
                }
            }

            DevSection("Home glow") {
                // Which mode's glow is being tuned; starts as the current one.
                var glowDark by remember { mutableStateOf(dark) }
                val style = TopGlowTuning.style(glowDark)
                fun set(change: GlowStyle.() -> GlowStyle) = TopGlowTuning.update(glowDark, style.change())
                // The glow on a small page in the mode being tuned, with a stand-in
                // for the logo row, drawn as tall as Home's from the status bar down.
                Box(
                    Modifier.fillMaxWidth().height(260.dp).clip(RoundedCornerShape(16.dp))
                        .background(Palette.background(glowDark))
                        .topGlow(style, top + style.depth.dp),
                ) {
                    androidx.compose.foundation.Image(
                        androidx.compose.ui.res.painterResource(R.drawable.clue_logo_icon), null,
                        Modifier.padding(start = 20.dp, top = top + 16.dp).height(40.dp),
                    )
                }
                Spacer(Modifier.height(12.dp))
                SettingsCard {
                    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            BasicText("Tuning", Modifier.weight(1f), style = nunito(16f, 600, c.text))
                            listOf("Light" to false, "Dark" to true).forEach { (label, isDark) ->
                                val on = glowDark == isDark
                                BasicText(
                                    label,
                                    Modifier.padding(start = 6.dp).clip(RoundedCornerShape(10.dp))
                                        .background(if (on) Palette.primaryOcean else if (dark) white(0.06f) else Palette.charcoal100)
                                        .tap { glowDark = isDark }
                                        .padding(horizontal = 12.dp, vertical = 6.dp),
                                    style = nunito(14f, 700, if (on) Color.White else c.text),
                                )
                            }
                        }
                        MotionSlider("Top shade", style.topShade, 0f..9f, "ocean ${style.topShadeName}", {}) { v -> set { copy(topShade = v.roundToInt().toFloat()) } }
                        MotionSlider("Main shade", style.shade, 0f..9f, "ocean ${style.shadeName}", {}) { v -> set { copy(shade = v.roundToInt().toFloat()) } }
                        MotionSlider("Top strength", style.top, 0f..1f, "${(style.top * 100).roundToInt()}%", {}) { v -> set { copy(top = v) } }
                        MotionSlider("Main strength", style.middle, 0f..1f, "${(style.middle * 100).roundToInt()}%", {}) { v -> set { copy(middle = v) } }
                        MotionSlider("Main at", style.fade, 0.05f..0.95f, "${(style.fade * 100).roundToInt()}% down", {}) { v -> set { copy(fade = v) } }
                        MotionSlider("Depth", style.depth, 40f..320f, "${style.depth.roundToInt()} dp", {}) { v -> set { copy(depth = v) } }
                        MotionSlider("Width", style.width, 0.4f..2f, "%.2f×".format(style.width), {}) { v -> set { copy(width = v) } }
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            BasicText("The glow at the top of Home. Light and dark are tuned separately; Home follows straight away. Main at is where the main shade is strongest. Depth is how far below the status bar it reaches in the middle; Width is how wide that deeper middle is.", Modifier.weight(1f), style = nunito(13f, 500, c.secondary))
                            BasicText("Reset", Modifier.tap { TopGlowTuning.reset(glowDark) }.padding(8.dp), style = nunito(14f, 700, Palette.primaryOcean))
                        }
                    }
                }
            }

            DevSection("Gestures") {
                SettingsCard {
                    SettingsRow(R.drawable.ic_line_arrow_down, "Swipe down for colors", "Swipe down on a filter chip to filter by color") {
                        SettingsToggle(MenuMotion.swipeForColorFilter) { MenuMotion.updateSwipeForColorFilter(it) }
                    }
                }
                Spacer(Modifier.height(12.dp))
                SettingsCard {
                    SettingsRow(R.drawable.ic_line_arrow_left_right, "Tab order", "Put the home tabs back in alphabetical order") {
                        BasicText("Reset", Modifier.tap {
                            app.resetChipOrder()
                            ui.toasts.show("Tab order reset")
                        }.padding(8.dp), style = nunito(14f, 700, Palette.primaryOcean))
                    }
                }
            }

            DevSection("Toasts") {
                SettingsCard(height = 72) {
                    SettingsRow("align-layout-bottom", "Toast at bottom", "Show above the search bar") {
                        SettingsToggle(toastFromBottom) {
                            app.settings.setToastFromBottom(it)
                            ui.toasts.show(if (it) "Toasts at the bottom" else "Toasts at the top")
                        }
                    }
                }
            }

            DevSection("Sounds") {
                SettingsCard(height = 72) {
                    SettingsRow(R.drawable.ic_line_speaker, "Sounds", "Soft sounds when you copy or delete a note") {
                        SettingsToggle(sounds) { app.settings.setSoundsEnabled(it) }
                    }
                }
            }
        }
        PageHeader("Developer Tools", top, borderOpacity, haze) { ui.navigator.pop() }
    }
}

@Composable
private fun MotionSlider(
    title: String,
    value: Float,
    range: ClosedFloatingPointRange<Float>,
    label: String,
    onFinished: () -> Unit,
    onChange: (Float) -> Unit,
) {
    val c = Colors(Clue.dark)
    Column {
        Row(verticalAlignment = Alignment.CenterVertically) {
            BasicText(title, Modifier.weight(1f), style = nunito(16f, 600, c.text))
            BasicText(label, style = nunito(14f, 600, c.secondary))
        }
        Slider(
            value = value,
            onValueChange = onChange,
            valueRange = range,
            onValueChangeFinished = onFinished,
            colors = SliderDefaults.colors(
                thumbColor = Palette.primaryOcean,
                activeTrackColor = Palette.primaryOcean,
                inactiveTrackColor = if (Clue.dark) white(0.12f) else Palette.charcoal200,
            ),
        )
    }
}

/** Dev Tools sections opened this run; they start closed each time the app starts. */
private val openDevSections = androidx.compose.runtime.mutableStateListOf<String>()

/** A titled group that opens and closes with a tap on its title. */
@Composable
private fun DevSection(title: String, content: @Composable ColumnScope.() -> Unit) {
    val open = title in openDevSections
    val muted = Colors(Clue.dark).muted
    val turn by androidx.compose.animation.core.animateFloatAsState(if (open) 180f else 0f, label = "chevron")
    Spacer(Modifier.height(20.dp))
    Row(
        Modifier.fillMaxWidth().tap { if (open) openDevSections.remove(title) else openDevSections.add(title) },
        verticalAlignment = Alignment.CenterVertically,
    ) {
        BasicText(title, Modifier.weight(1f), style = nunito(16f, 700, muted))
        Box(Modifier.graphicsLayer { rotationZ = turn }) { Icon(R.drawable.ic_line_chevron_down, 20.dp, muted) }
    }
    androidx.compose.animation.AnimatedVisibility(open) {
        Column {
            Spacer(Modifier.height(8.dp))
            content()
        }
    }
}
