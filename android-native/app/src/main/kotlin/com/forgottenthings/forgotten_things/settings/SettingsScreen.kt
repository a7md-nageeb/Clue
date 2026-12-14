// Settings on Android: backup, cloud sync, app lock, theme, toasts and text size. The
// account, sign out, tips and the version line live in the menu (MenuScreen.kt).
package com.forgottenthings.forgotten_things.settings

import com.forgottenthings.forgotten_things.ui.mirrorInRtl
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.res.pluralStringResource
import com.forgottenthings.forgotten_things.auth.SignInSheet
import androidx.compose.ui.semantics.semantics
import com.forgottenthings.forgotten_things.ui.cardSurface
import androidx.compose.ui.draw.clip
import com.forgottenthings.forgotten_things.ui.noteCardShadow
import com.forgottenthings.forgotten_things.ui.noteCard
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
import androidx.compose.ui.geometry.Offset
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

val SheetScrim = Color(0x1F1A1A1A)

internal class Colors(dark: Boolean) {
    val text = if (dark) Color.White else Palette.charcoal900
    val muted = if (dark) white(0.5f) else Palette.charcoal400
    val secondary = if (dark) white(0.58f) else Palette.charcoal500
}

@Composable
fun SettingsScreen(app: ClueApp, ui: ClueUi) {
    val dark = Clue.dark
    val c = Colors(dark)
    val activity = LocalContext.current as FragmentActivity
    val scope = rememberCoroutineScope()
    val density = LocalDensity.current
    val userId by app.userId.collectAsState()
    val biometrics by app.settings.biometricsEnabled.collectAsState()
    val themeMode by app.settings.themeMode.collectAsState()
    val textSize by app.settings.noteTextSizeIndex.collectAsState()

    val top = WindowInsets.statusBars.asPaddingValues().calculateTopPadding()
    val bottom = WindowInsets.navigationBars.asPaddingValues().calculateBottomPadding()
    val scroll = rememberScrollState()
    val borderOpacity by remember { derivedStateOf { (scroll.value / with(density) { 40.dp.toPx() }).coerceIn(0f, 1f) } }
    val haze = rememberHazeState()

    fun setBiometrics(on: Boolean) {
        if (!on) return app.settings.setBiometricsEnabled(false)
        Biometrics.authenticate(activity, activity.getString(R.string.biometric_enable_lock)) { ok ->
            if (ok) app.settings.setBiometricsEnabled(true)
            else ui.toasts.show(activity.getString(R.string.error_biometrics_setup), isSuccess = false)
        }
    }

    val devPrefs = remember { activity.getSharedPreferences("clue_dev", android.content.Context.MODE_PRIVATE) }
    // Set by seven taps on the version line in the menu.
    val devToolsUnlocked = remember { devPrefs.getBoolean("developerTools.unlocked", false) }
    Box(Modifier.fillMaxSize().background(if (dark) Palette.darkSurface else Palette.charcoal50)) {
        Column(
            Modifier.fillMaxSize().hazeSource(haze)
                // Page color inside the source keeps the header's blurred copy opaque.
                .background(if (dark) Palette.darkSurface else Palette.charcoal50)
                .verticalScroll(scroll)
                .padding(start = 20.dp, top = top + 84.dp, end = 20.dp, bottom = 32.dp + bottom),
        ) {
            Section(stringResource(R.string.settings_appearance)) {
                ThemeModeControl(themeMode) { app.settings.setThemeMode(it) }
            }

            Section(stringResource(R.string.settings_backup)) {
                SettingsCard(height = 72) {
                    Row(Modifier.fillMaxWidth().tap { ui.navigator.push(Route.Backup) }, verticalAlignment = Alignment.CenterVertically) {
                        Icon(R.drawable.ic_line_history, 24.dp, c.muted)
                        Spacer(Modifier.width(12.dp))
                        Column(Modifier.weight(1f)) {
                            BasicText(stringResource(R.string.backup_restore_title), style = nunito(16f, 600, c.text))
                            BasicText(stringResource(R.string.backup_restore_subtitle), style = nunito(16f, 400, c.secondary))
                        }
                        Icon(R.drawable.ic_line_arrow_right, 24.dp, c.muted)
                    }
                }
            }

            // How to reach the text-selection picker (autofill/ProcessTextActivity).
            Section(stringResource(R.string.settings_insert_clues)) {
                SettingsCard {
                    SettingsRow(R.drawable.ic_line_text_cursor, stringResource(R.string.settings_clue_any_app), stringResource(R.string.settings_clue_any_app_detail)) {}
                }
            }

            Section(stringResource(R.string.settings_security)) {
                SettingsCard {
                    SettingsRow(R.drawable.ic_line_corners_fingerprint, stringResource(R.string.settings_biometric_lock), stringResource(R.string.settings_biometric_lock_detail)) {
                        SettingsToggle(biometrics, ::setBiometrics)
                    }
                }
            }

            Section(stringResource(R.string.text_size)) {
                SettingsCard(height = 76) {
                    NoteTextSizeControl(textSize, showBackground = false) { app.settings.setNoteTextSizeIndex(it) }
                }
            }

            if (devToolsUnlocked) Section(stringResource(R.string.settings_developer)) {
                SettingsCard(height = 72) {
                    Row(Modifier.fillMaxWidth().tap { ui.navigator.push(Route.DeveloperTools) }, verticalAlignment = Alignment.CenterVertically) {
                        Icon(R.drawable.ic_line_code, 24.dp, c.muted)
                        Spacer(Modifier.width(12.dp))
                        Column(Modifier.weight(1f)) {
                            BasicText(stringResource(R.string.settings_developer_tools), style = nunito(16f, 600, c.text))
                            BasicText(stringResource(R.string.settings_developer_tools_detail), style = nunito(16f, 400, c.secondary))
                        }
                        Icon(R.drawable.ic_line_arrow_right, 24.dp, c.muted)
                    }
                }
            }

        }

        PageHeader(stringResource(R.string.settings_title), top, borderOpacity, haze) { ui.navigator.pop() }
    }
}

internal fun syncSubtitle(app: ClueApp, userId: String, state: SyncState, pending: Int?): String {
    val label = when {
        pending != null && pending >= 1 -> app.resources.getQuantityString(R.plurals.notes_to_sync, pending, pending)
        else -> null
    }
    return when (state) {
        SyncState.Syncing -> app.getString(R.string.sync_syncing)
        SyncState.Offline -> label?.let { app.getString(R.string.sync_offline_detail, it) } ?: app.getString(R.string.sync_offline)
        SyncState.Error -> label?.let { app.getString(R.string.sync_failed_detail, it) } ?: app.getString(R.string.sync_failed)
        SyncState.Pending -> label ?: app.getString(R.string.sync_pending)
        SyncState.Idle, SyncState.Synced -> when {
            label != null -> label
            pending == null -> app.getString(R.string.sync_checking)
            else -> app.settings.lastSyncedAt(userId)?.let {
                app.getString(R.string.sync_last_synced, SimpleDateFormat(
                    // English keeps "3:45 pm"; Arabic gets its own time format.
                    android.text.format.DateFormat.getBestDateTimePattern(app.resources.configuration.locales[0], "hmma"),
                    app.resources.configuration.locales[0],
                ).format(Date(it)).lowercase())
            } ?: app.getString(R.string.sync_waiting)
        }
    }
}

// Pieces

@Composable
internal fun Section(title: String, content: @Composable ColumnScope.() -> Unit) {
    Spacer(Modifier.height(20.dp))
    BasicText(title, style = nunito(16f, 700, Colors(Clue.dark).muted))
    Spacer(Modifier.height(8.dp))
    Column(content = content)
}

/** The home note cards' surface (shadow, fill and rim) in light and dark, for Settings and Menu cards. */
internal fun Modifier.homeCardSurface(dark: Boolean): Modifier =
    noteCardShadow(dark).clip(RoundedCornerShape(16.dp)).noteCard(dark)

@Composable
fun SettingsCard(height: Int? = null, content: @Composable () -> Unit) {
    Box(
        Modifier.fillMaxWidth().then(if (height != null) Modifier.height(height.dp) else Modifier)
            .homeCardSurface(Clue.dark).padding(12.dp),
        contentAlignment = Alignment.CenterStart,
    ) { content() }
}

@Composable
internal fun SettingsRow(icon: String, title: String, subtitle: String, trailing: @Composable RowScope.() -> Unit) =
    SettingsRow(ClueIcons.item(icon), title, subtitle, trailing)

/** Outline-style icons (history, code…) come from the line set: the filled pack draws them much bolder. */
@Composable
internal fun SettingsRow(@DrawableRes icon: Int, title: String, subtitle: String, trailing: @Composable RowScope.() -> Unit) {
    val c = Colors(Clue.dark)
    Row(verticalAlignment = Alignment.Top) {
        Icon(icon, 24.dp, c.muted)
        Spacer(Modifier.width(12.dp))
        Column(Modifier.weight(1f)) {
            BasicText(title, style = nunito(16f, 600, c.text), maxLines = 1, overflow = TextOverflow.Ellipsis)
            BasicText(subtitle, style = nunito(16f, 400, c.secondary))
        }
        Spacer(Modifier.width(12.dp))
        trailing()
    }
}

private val toggleInner = listOf(
    BoxShadow(Palette.charcoal200.copy(alpha = 0.96f), 2f, dx = -1f, dy = -1f),
    BoxShadow(Palette.charcoal200.copy(alpha = 0.96f), 2f, dx = 1f, dy = 1f),
)

/** The ocean pill switch. */
@Composable
fun SettingsToggle(on: Boolean, onChange: (Boolean) -> Unit) {
    val view = androidx.compose.ui.platform.LocalView.current
    val position by animateFloatAsState(if (on) 1f else 0f, tween(200, easing = com.forgottenthings.forgotten_things.ui.EaseOutCubic), label = "toggle")
    Box(Modifier.size(48.dp, 28.dp).tap { com.forgottenthings.forgotten_things.ui.Haptics.toggle(view, !on); onChange(!on) }) {
        Box(
            Modifier.fillMaxSize().graphicsLayer { alpha = 1 - position }
                .boxDecoration(200.dp, Palette.charcoal200.copy(alpha = 0.8f), shadows = listOf(BoxShadow(Color(0x0A000000), 2f, 1f)), innerShadows = toggleInner),
        )
        Box(Modifier.fillMaxSize().graphicsLayer { alpha = position }.primarySurface())
        Box(
            Modifier.padding(4.dp).offset(x = 20.dp * position).size(20.dp)
                .boxDecoration(
                    200.dp, Palette.charcoal50,
                    shadows = listOf(BoxShadow(Color(0x1A141414), 2f, dx = -0.5f, dy = -0.5f), BoxShadow(Color(0x26141414), 2f, dx = 1f, dy = 1f)),
                ),
        )
    }
}

/**
 * The theme picker, a compact segmented control: an inset track
 * with a sliding ocean pill, radii nested 10 → 7 around the 3dp inset.
 */
@Composable
private fun ThemeModeControl(mode: Int, onChange: (Int) -> Unit) {
    val dark = Clue.dark
    val c = Colors(dark)
    val options = listOf(Triple(0, stringResource(R.string.theme_system), R.drawable.ic_line_desktop), Triple(1, stringResource(R.string.theme_light), R.drawable.ic_line_sun), Triple(2, stringResource(R.string.theme_dark), R.drawable.ic_line_crescent))
    SettingsCard {
        Column {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Icon(R.drawable.ic_line_palette, 24.dp, c.muted)
                Spacer(Modifier.width(12.dp))
                BasicText(stringResource(R.string.theme_title), style = nunito(16f, 600, c.text))
            }
            Spacer(Modifier.height(10.dp))
            val track = RoundedCornerShape(10.dp)
            BoxWithConstraints(
                Modifier.fillMaxWidth().height(40.dp)
                    .background(if (dark) white(0.06f) else Palette.charcoal50, track)
                    .border(1.dp, if (dark) white(0.08f) else Color(0x0D000000), track)
                    .padding(3.dp),
            ) {
                val segment = maxWidth / options.size
                val offset by animateDpAsState(segment * options.indexOfFirst { it.first == mode }.coerceAtLeast(0),
                    spring(dampingRatio = 0.85f, stiffness = 500f), label = "themePill")
                Box(Modifier.offset(x = offset).width(segment).fillMaxHeight().primarySurface(radius = 7.dp))
                Row(Modifier.fillMaxSize()) {
                    options.forEach { (value, label, icon) ->
                        val selected = mode == value
                        val labelColor by animateColorAsState(if (selected) Color.White else c.text, tween(200), label = "themeLabel")
                        val iconColor by animateColorAsState(if (selected) Color.White else c.muted, tween(200), label = "themeIcon")
                        Row(
                            Modifier.weight(1f).fillMaxHeight().tap { onChange(value) },
                            horizontalArrangement = Arrangement.Center,
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            Icon(icon, 18.dp, iconColor)
                            Spacer(Modifier.width(6.dp))
                            BasicText(label, style = nunito(14f, 700, labelColor), maxLines = 1)
                        }
                    }
                }
            }
        }
    }
}

// Backup

/** PageHeaderGlass, Android: back button and centred title over a bar that blurs in on scroll. */
@Composable
internal fun PageHeader(title: String, top: androidx.compose.ui.unit.Dp, borderOpacity: Float, haze: HazeState, onBack: () -> Unit) {
    val dark = Clue.dark
    Row(
        Modifier
            .fillMaxWidth()
            .pageHeaderGlass(haze, dark, borderOpacity)
            .padding(start = 20.dp, top = top + 8.dp, end = 20.dp, bottom = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        SecondaryButton(onBack, Modifier.size(48.dp), padding = PaddingValues(0.dp)) {
            Icon(R.drawable.ic_line_arrow_left, 24.dp, if (dark) Color.White else Palette.black, Modifier.mirrorInRtl())
        }
        BasicText(
            title, Modifier.weight(1f),
            style = nunito(24f, 700, if (dark) Color.White else Palette.ocean900, letterSpacing = (-0.06).sp).copy(textAlign = TextAlign.Center),
        )
        Spacer(Modifier.width(48.dp))
    }
}

private data class BackupStatus(val text: String, val failed: Boolean)

/** Backup & Restore, opened from Settings: export the notes to a file, or add the notes from one. */
@Composable
fun BackupScreen(app: ClueApp, ui: ClueUi) {
    val dark = Clue.dark
    val c = Colors(dark)
    val context = LocalContext.current
    val resources = LocalResources.current
    val scope = rememberCoroutineScope()
    val density = LocalDensity.current
    val userId by app.userId.collectAsState()
    val notes by remember(userId) { app.store.observe { it.backup(userId) } }.collectAsState(initial = null)
    var busy by remember { mutableStateOf(false) }
    var status by remember { mutableStateOf<BackupStatus?>(null) }
    val destination = if (userId == null) stringResource(R.string.backup_guest_destination) else app.auth.email ?: stringResource(R.string.backup_your_account)

    val exporter = rememberLauncherForActivityResult(ActivityResultContracts.CreateDocument("application/json")) { uri ->
        if (uri == null) return@rememberLauncherForActivityResult
        busy = true
        status = null
        scope.launch {
            status = try {
                val backup = app.store.database.read { it.backup(app.userId.value) }
                val text = NoteBackup.encode(backup)
                withContext(Dispatchers.IO) {
                    context.contentResolver.openOutputStream(uri, "wt")!!.use { it.write(text.toByteArray()) }
                }
                BackupStatus(resources.getString(R.string.backup_saved), false)
            } catch (error: Exception) {
                BackupStatus(resources.getString(R.string.error_backup_export), true)
            }
            busy = false
        }
    }
    val importer = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        if (uri == null) return@rememberLauncherForActivityResult
        scope.launch {
            try {
                val text = withContext(Dispatchers.IO) {
                    context.contentResolver.openInputStream(uri)!!.use { it.readBytes().decodeToString() }
                }
                val restored = NoteBackup.decode(text, app.userId.value)
                status = null
                confirmRestore(app, ui, restored) { picked ->
                    busy = true
                    scope.launch {
                        status = try {
                            app.restoreBackup(picked)
                            BackupStatus(resources.getQuantityString(R.plurals.notes_restored, picked.size, picked.size), false)
                        } catch (error: Exception) {
                            BackupStatus(resources.getString(R.string.error_backup_restore), true)
                        }
                        busy = false
                    }
                }
            } catch (error: NoteBackup.Failure) {
                status = BackupStatus(resources.getString(R.string.error_backup_unsupported), true)
            } catch (error: Exception) {
                status = BackupStatus(resources.getString(R.string.error_backup_read), true)
            }
        }
    }

    val top = WindowInsets.statusBars.asPaddingValues().calculateTopPadding()
    val bottom = WindowInsets.navigationBars.asPaddingValues().calculateBottomPadding()
    val scroll = rememberScrollState()
    val borderOpacity by remember { derivedStateOf { (scroll.value / with(density) { 40.dp.toPx() }).coerceIn(0f, 1f) } }
    val haze = rememberHazeState()

    Box(Modifier.fillMaxSize().background(if (dark) Palette.darkSurface else Palette.charcoal50)) {
        Column(
            Modifier.fillMaxSize().hazeSource(haze)
                // Page color inside the source keeps the header's blurred copy opaque.
                .background(if (dark) Palette.darkSurface else Palette.charcoal50)
                .verticalScroll(scroll)
                .padding(start = 20.dp, top = top + 84.dp, end = 20.dp, bottom = 32.dp + bottom)
                .animateContentSize(tween(200)),
            verticalArrangement = Arrangement.spacedBy(16.dp),
        ) {
            // Summary
            Row(
                Modifier.fillMaxWidth().cardSurface(dark, 20.dp) { glassCard(false, radius = 20.dp) }.padding(14.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Box(
                    Modifier.size(52.dp).background(Palette.ocean300.copy(alpha = if (dark) 0.16f else 0.12f), RoundedCornerShape(14.dp)),
                    contentAlignment = Alignment.Center,
                ) { Icon(R.drawable.ic_line_history, 26.dp, Palette.primaryOcean) }
                Spacer(Modifier.width(14.dp))
                Column(Modifier.weight(1f)) {
                    val list = notes
                    val label = if (list == null) stringResource(R.string.backup_your_notes) else {
                        val count = pluralStringResource(R.plurals.notes_count, list.size, list.size)
                        val archived = list.count { it.archivedAt != null }
                        if (archived > 0) stringResource(R.string.backup_count_archived, count, archived) else count
                    }
                    BasicText(label, style = nunito(18f, 700, c.text))
                    BasicText(destination, style = nunito(14f, 500, c.secondary), maxLines = 1, overflow = TextOverflow.Ellipsis)
                }
                if (busy) CircularProgressIndicator(Modifier.size(22.dp), color = Palette.ocean300, strokeWidth = 2.5.dp)
            }

            status?.let { BackupBanner(it) }

            BackupCard(
                R.drawable.ic_line_arrow_down, Palette.ocean300, stringResource(R.string.backup_export_title),
                stringResource(R.string.backup_export_detail),
            ) {
                PrimaryButton(
                    { if (!busy) exporter.launch("clue-backup-${System.currentTimeMillis()}.json") },
                    Modifier.fillMaxWidth().height(48.dp), radius = 14.dp, padding = PaddingValues(horizontal = 16.dp),
                ) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Icon(R.drawable.ic_line_arrow_down, 20.dp, Palette.ocean50)
                        Spacer(Modifier.width(8.dp))
                        BasicText(stringResource(R.string.backup_export_button), style = nunito(16f, 700, Palette.ocean50))
                    }
                }
            }
            BackupCard(
                R.drawable.ic_line_history, Palette.teal, stringResource(R.string.backup_restore_card_title),
                stringResource(R.string.backup_restore_detail),
            ) {
                SecondaryButton(
                    { if (!busy) importer.launch(arrayOf("application/json", "application/octet-stream", "text/plain")) },
                    Modifier.fillMaxWidth().height(48.dp), radius = 14.dp, padding = PaddingValues(horizontal = 16.dp),
                ) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Icon(R.drawable.ic_line_history, 20.dp, c.text)
                        Spacer(Modifier.width(8.dp))
                        BasicText(stringResource(R.string.backup_choose_file), style = nunito(16f, 700, c.text))
                    }
                }
            }
            Row(Modifier.padding(horizontal = 4.dp), verticalAlignment = Alignment.Top) {
                Icon(R.drawable.ic_line_lock_locked, 18.dp, c.secondary)
                Spacer(Modifier.width(10.dp))
                BasicText(
                    stringResource(R.string.backup_privacy_note),
                    style = nunito(13f, 400, c.secondary),
                )
            }
        }
        PageHeader(stringResource(R.string.backup_restore_title), top, borderOpacity, haze) { ui.navigator.pop() }
    }
}

@Composable
private fun BackupCard(@DrawableRes icon: Int, tint: Color, title: String, detail: String, button: @Composable () -> Unit) {
    val dark = Clue.dark
    val c = Colors(dark)
    Column(
        Modifier.fillMaxWidth().cardSurface(dark, 20.dp) { glassCard(false, radius = 20.dp) }.padding(14.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        Row(verticalAlignment = Alignment.Top) {
            Box(
                Modifier.size(40.dp).background(tint.copy(alpha = if (dark) 0.16f else 0.12f), CircleShape),
                contentAlignment = Alignment.Center,
            ) { Icon(icon, 22.dp, tint) }
            Spacer(Modifier.width(12.dp))
            Column(Modifier.weight(1f)) {
                BasicText(title, style = nunito(17f, 700, c.text))
                BasicText(detail, style = nunito(14f, 400, c.secondary))
            }
        }
        button()
    }
}

@Composable
private fun BackupBanner(status: BackupStatus) {
    val dark = Clue.dark
    val color = if (status.failed) Palette.coral else Palette.green
    val shape = RoundedCornerShape(14.dp)
    Row(
        Modifier.fillMaxWidth()
            .background(color.copy(alpha = if (dark) 0.14f else 0.1f), shape)
            .border(1.dp, color.copy(alpha = 0.25f), shape)
            .padding(12.dp),
        verticalAlignment = Alignment.Top,
    ) {
        Icon(if (status.failed) R.drawable.ic_line_text_i_circle else R.drawable.ic_line_check_circle, 18.dp, color)
        Spacer(Modifier.width(10.dp))
        BasicText(status.text, style = nunito(14f, 600, Colors(dark).text))
    }
}

// Sheets

/** A confirmation sheet in the delete sheet's style. */
@Composable
private fun ConfirmSheet(
    title: String,
    confirm: String,
    confirmColor: Color = Palette.ocean300,
    onCancel: () -> Unit,
    onConfirm: () -> Unit,
    body: @Composable ColumnScope.() -> Unit,
) {
    val dark = Clue.dark
    val inset = WindowInsets.navigationBars.asPaddingValues().calculateBottomPadding()
    Column(
        Modifier.fillMaxWidth().sheetSurface().animateContentSize(tween(200))
            .padding(start = 20.dp, top = 20.dp, end = 20.dp, bottom = maxOf(48.dp, 20.dp + inset)),
        verticalArrangement = Arrangement.spacedBy(16.dp),
    ) {
        BasicText(title, style = nunito(20f, 700, if (dark) Color.White else Palette.ocean900))
        body()
        Row(Modifier.fillMaxWidth().padding(top = 8.dp), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            SecondaryButton(onCancel, Modifier.weight(1f).height(48.dp)) {
                BasicText(stringResource(R.string.action_cancel), style = nunito(16f, 700, if (dark) Color.White else Palette.ocean900))
            }
            PrimaryButton(onConfirm, Modifier.weight(1f).height(48.dp), color = confirmColor, padding = PaddingValues(horizontal = 12.dp)) {
                BasicText(confirm, style = nunito(16f, 700, Palette.charcoal50), maxLines = 1)
            }
        }
    }
}

@Composable
private fun CheckRow(checked: Boolean, label: String, sublabel: String? = null, onTap: () -> Unit) {
    val c = Colors(Clue.dark)
    Row(Modifier.fillMaxWidth().tap(onTap = onTap), verticalAlignment = Alignment.Top) {
        Box(
            Modifier.size(20.dp)
                .background(if (checked) Palette.primaryOcean else Color.Transparent, androidx.compose.foundation.shape.RoundedCornerShape(5.dp))
                .border(2.dp, if (checked) Palette.primaryOcean else c.muted, androidx.compose.foundation.shape.RoundedCornerShape(5.dp)),
            contentAlignment = Alignment.Center,
        ) { if (checked) Icon(R.drawable.ic_line_check, 16.dp, Color.White) }
        Spacer(Modifier.width(12.dp))
        Column(Modifier.weight(1f)) {
            BasicText(label, style = nunito(16f, 500, c.text), maxLines = 2, overflow = TextOverflow.Ellipsis)
            if (sublabel != null) BasicText(sublabel, style = nunito(14f, 400, c.secondary))
        }
    }
}

internal suspend fun confirmSignOut(app: ClueApp, ui: ClueUi, userId: String) {
    val count = try { app.store.pendingCount(userId) } catch (_: Exception) { 0 }
    ui.showSheet(SheetRequest(scrim = SheetScrim) { dismiss ->
        var remove by remember { mutableStateOf(false) }
        val c = Colors(Clue.dark)
        ConfirmSheet(
            title = stringResource(R.string.action_sign_out),
            confirm = stringResource(if (remove) R.string.sign_out_and_remove else R.string.action_sign_out),
            confirmColor = if (remove) Palette.coral else Palette.ocean300,
            onCancel = dismiss,
            onConfirm = {
                dismiss()
                ui.toasts.dismiss()
                app.scope.launch {
                    val (message, ok) = app.signOut(remove, count)
                    if (ok) ui.navigator.popToHome()
                    ui.toasts.show(message, isSuccess = ok)
                }
            },
        ) {
            CheckRow(remove, stringResource(R.string.sign_out_remove_local)) { remove = !remove }
            if (remove) {
                BasicText(
                    when (count) {
                        0 -> stringResource(R.string.sign_out_no_unsynced)
                        else -> pluralStringResource(R.plurals.sign_out_unsynced, count, count)
                    },
                    style = nunito(14f, 400, if (count == 0) c.secondary else if (Clue.dark) Palette.coral else Palette.coral600),
                )
            }
        }
    })
}

private fun confirmRestore(app: ClueApp, ui: ClueUi, notes: List<Item>, onRestore: (List<Item>) -> Unit) {
    val destination = if (app.userId.value == null) app.getString(R.string.backup_guest_destination)
    else app.auth.email ?: app.getString(R.string.backup_signed_in_account)
    ui.showSheet(SheetRequest(scrim = SheetScrim) { dismiss ->
        ConfirmSheet(stringResource(R.string.backup_restore_card_title), stringResource(R.string.action_restore), onCancel = dismiss, onConfirm = { dismiss(); onRestore(notes) }) {
            BasicText(
                pluralStringResource(R.plurals.restore_confirm, notes.size, notes.size, destination),
                style = nunito(16f, 500, Colors(Clue.dark).text),
            )
        }
    })
}
