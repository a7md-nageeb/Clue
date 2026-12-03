// lib/features/settings/views/settings_screen.dart and its widgets on
// Android: account, backup, cloud sync, app lock, theme, toasts, text size
// and sign out.
package com.forgottenthings.forgotten_things.settings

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

private val signOutCoral = Color(0xFF992929)
val SheetScrim = Color(0x1F1A1A1A)

private class Colors(dark: Boolean) {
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
    val syncState by app.syncState.collectAsState()
    val biometrics by app.settings.biometricsEnabled.collectAsState()
    val toastFromBottom by app.settings.toastFromBottom.collectAsState()
    val themeMode by app.settings.themeMode.collectAsState()
    val textSize by app.settings.noteTextSizeIndex.collectAsState()
    val pending by remember(userId) {
        userId?.let { id -> app.store.observe { it.pendingCount(id) } } ?: kotlinx.coroutines.flow.flowOf(0)
    }.collectAsState(initial = null)
    val guestNotes by remember(userId) {
        if (userId == null) kotlinx.coroutines.flow.flowOf(emptyList()) else app.store.observe { it.guestNotes() }
    }.collectAsState(initial = emptyList())

    val top = WindowInsets.statusBars.asPaddingValues().calculateTopPadding()
    val bottom = WindowInsets.navigationBars.asPaddingValues().calculateBottomPadding()
    val scroll = rememberScrollState()
    val borderOpacity by remember { derivedStateOf { (scroll.value / with(density) { 40.dp.toPx() }).coerceIn(0f, 1f) } }
    val haze = rememberHazeState()

    fun setBiometrics(on: Boolean) {
        if (!on) return app.settings.setBiometricsEnabled(false)
        Biometrics.authenticate(activity, "Please authenticate to enable biometric app lock.") { ok ->
            if (ok) app.settings.setBiometricsEnabled(true)
            else ui.toasts.show("Biometrics setup failed or not supported.", isSuccess = false)
        }
    }

    Box(Modifier.fillMaxSize().background(if (dark) Palette.darkSurface else Palette.charcoal50)) {
        Column(
            Modifier.fillMaxSize().hazeSource(haze)
                // Page colour inside the source keeps the header's blurred copy opaque.
                .background(if (dark) Palette.darkSurface else Palette.charcoal50)
                .verticalScroll(scroll)
                .padding(start = 20.dp, top = top + 84.dp, end = 20.dp, bottom = 32.dp + bottom),
        ) {
            AccountCard(app, ui, userId)
            if (userId != null && guestNotes.isNotEmpty()) {
                BasicText(
                    "Import guest notes",
                    Modifier.tap { showGuestImport(app, ui, guestNotes) }.padding(horizontal = 12.dp, vertical = 10.dp),
                    style = nunito(14f, 600, Palette.primaryOcean),
                )
            }

            Section("Backup") {
                SettingsCard(height = 72) {
                    Row(Modifier.fillMaxWidth().tap { ui.navigator.push(Route.Backup) }, verticalAlignment = Alignment.CenterVertically) {
                        Icon(ClueIcons.item("history"), 24.dp, c.muted)
                        Spacer(Modifier.width(12.dp))
                        Column(Modifier.weight(1f)) {
                            BasicText("Backup & Restore", style = nunito(16f, 600, c.text))
                            BasicText("Export or recover your notes", style = nunito(16f, 400, c.secondary))
                        }
                        Icon(R.drawable.ic_line_arrow_right_alt2, 24.dp, c.muted)
                    }
                }
            }

            val account = userId
            if (account != null) {
                Section("Cloud sync") {
                    SettingsCard(height = 72) {
                        SettingsRow("cloud", "Sync data", syncSubtitle(app, account, syncState, pending)) {
                            SecondaryButton({ scope.launch { app.engine.sync() } }, Modifier.size(48.dp), padding = PaddingValues(0.dp)) {
                                Icon(ClueIcons.item("arrows-rotate-clockwise-horizontal"), 24.dp, c.text)
                            }
                        }
                    }
                }
            }

            Section("Security") {
                SettingsCard {
                    SettingsRow("id-touch", "Biometric app lock", "Locks Clue and hides notes from widgets") {
                        SettingsToggle(biometrics, ::setBiometrics)
                    }
                }
            }

            Section("Appearance") {
                Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    ThemeModeControl(themeMode) { app.settings.setThemeMode(it) }
                    SettingsCard(height = 72) {
                        SettingsRow("alignLayout-bottom", "Toast at bottom", "Show above the search bar") {
                            SettingsToggle(toastFromBottom) {
                                app.settings.setToastFromBottom(it)
                                ui.toasts.show(if (it) "Toasts at the bottom" else "Toasts at the top")
                            }
                        }
                    }
                }
            }

            Section("Text Size") {
                SettingsCard(height = 76) {
                    NoteTextSizeControl(textSize, showBackground = false) { app.settings.setNoteTextSizeIndex(it) }
                }
            }

            if (account != null) {
                Spacer(Modifier.height(20.dp))
                SecondaryButton({ scope.launch { confirmSignOut(app, ui, account) } }, Modifier.fillMaxWidth().height(56.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Icon(R.drawable.ic_line_arrow_from_bracket_right, 24.dp, if (dark) Palette.coral else signOutCoral)
                        Spacer(Modifier.width(12.dp))
                        BasicText("Sign Out", style = nunito(16f, 700, if (dark) Palette.coral else signOutCoral))
                    }
                }
            }

            Spacer(Modifier.height(24.dp))
            BasicText(
                "Ahmed Nageeb · v${BuildConfig.VERSION_NAME.removeSuffix("-native")}",
                Modifier.fillMaxWidth(),
                style = nunito(11f, 600, if (dark) white(0.38f) else Palette.ocean900.copy(alpha = 0.45f)).copy(textAlign = TextAlign.Center),
            )
        }

        PageHeader("Settings", top, borderOpacity, haze) { ui.navigator.pop() }
    }
}

private fun syncSubtitle(app: ClueApp, userId: String, state: SyncState, pending: Int?): String {
    val label = when {
        pending == 1 -> "1 note to sync"
        pending != null && pending > 1 -> "$pending notes to sync"
        else -> null
    }
    return when (state) {
        SyncState.Syncing -> "Syncing..."
        SyncState.Offline -> label?.let { "Offline · $it" } ?: "Offline"
        SyncState.Error -> label?.let { "Sync failed · $it" } ?: "Sync failed"
        SyncState.Pending -> label ?: "Sync pending"
        SyncState.Idle, SyncState.Synced -> when {
            label != null -> label
            pending == null -> "Checking sync status..."
            else -> app.settings.lastSyncedAt(userId)?.let {
                "Last synced " + SimpleDateFormat("h:mm a", Locale.US).format(Date(it)).lowercase()
            } ?: "Waiting for first sync"
        }
    }
}

// Pieces

@Composable
private fun Section(title: String, content: @Composable ColumnScope.() -> Unit) {
    Spacer(Modifier.height(20.dp))
    BasicText(title, style = nunito(16f, 700, Colors(Clue.dark).muted))
    Spacer(Modifier.height(8.dp))
    Column(content = content)
}

@Composable
fun SettingsCard(height: Int? = null, content: @Composable () -> Unit) {
    Box(
        Modifier.fillMaxWidth().then(if (height != null) Modifier.height(height.dp) else Modifier)
            .glassCard(Clue.dark).padding(12.dp),
        contentAlignment = Alignment.CenterStart,
    ) { content() }
}

@Composable
private fun SettingsRow(icon: String, title: String, subtitle: String, trailing: @Composable RowScope.() -> Unit) {
    val c = Colors(Clue.dark)
    Row(verticalAlignment = Alignment.Top) {
        Icon(ClueIcons.item(icon), 24.dp, c.muted)
        Spacer(Modifier.width(12.dp))
        Column(Modifier.weight(1f)) {
            BasicText(title, style = nunito(16f, 600, c.text))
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
    val position by animateFloatAsState(if (on) 1f else 0f, tween(200, easing = com.forgottenthings.forgotten_things.ui.EaseOutCubic), label = "toggle")
    Box(Modifier.size(48.dp, 28.dp).tap { onChange(!on) }) {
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
 * theme_mode_control.dart, as a compact segmented control: an inset track
 * with a sliding ocean pill, radii nested 10 → 7 around the 3dp inset.
 */
@Composable
private fun ThemeModeControl(mode: Int, onChange: (Int) -> Unit) {
    val dark = Clue.dark
    val c = Colors(dark)
    val options = listOf(Triple(0, "System", R.drawable.ic_line_display), Triple(1, "Light", R.drawable.ic_line_sun), Triple(2, "Dark", R.drawable.ic_line_moon))
    SettingsCard {
        Column {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Icon(R.drawable.ic_line_palette, 24.dp, c.muted)
                Spacer(Modifier.width(12.dp))
                BasicText("Theme", style = nunito(16f, 600, c.text))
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

@Composable
private fun AccountCard(app: ClueApp, ui: ClueUi, userId: String?) {
    val dark = Clue.dark
    val c = Colors(dark)
    SettingsCard {
        Row(verticalAlignment = Alignment.CenterVertically) {
            val signedIn = userId != null
            Box(
                Modifier.size(48.dp)
                    .background(
                        when { signedIn && dark -> Palette.green.copy(alpha = 0.12f); signedIn -> Color(0xFFEEFFF3); dark -> white(0.06f); else -> Palette.charcoal50 },
                        CircleShape,
                    )
                    .border(
                        1.dp,
                        when { signedIn && dark -> Palette.green.copy(alpha = 0.3f); signedIn -> Color(0xFFA2FFBF); dark -> white(0.1f); else -> Palette.charcoal100 },
                        CircleShape,
                    ),
                contentAlignment = Alignment.Center,
            ) {
                Icon(ClueIcons.item(if (signedIn) "person-checkmark" else "person-plus"), 24.dp, if (signedIn) Palette.green else c.text)
            }
            Spacer(Modifier.width(12.dp))
            Column(Modifier.weight(1f)) {
                BasicText(
                    if (signedIn) app.auth.email ?: "No email" else "Guest",
                    style = nunito(16f, 600, c.text), maxLines = 1, overflow = TextOverflow.Ellipsis,
                )
                BasicText(if (signedIn) app.auth.providerLabel else "Link account to sync", style = nunito(16f, 400, c.secondary), maxLines = 2)
            }
            if (!signedIn) {
                Spacer(Modifier.width(12.dp))
                PrimaryButton({
                    ui.navigator.popToHome()
                    app.settings.setGuestMode(false)
                }, padding = PaddingValues(horizontal = 12.dp, vertical = 8.dp)) {
                    BasicText("Sign in", style = nunito(16f, 700, Palette.charcoal50))
                }
            }
        }
    }
}

// Backup (note_backup_actions.dart)

/** PageHeaderGlass, Android: back button and centred title over a bar that blurs in on scroll. */
@Composable
private fun PageHeader(title: String, top: androidx.compose.ui.unit.Dp, borderOpacity: Float, haze: HazeState, onBack: () -> Unit) {
    val dark = Clue.dark
    Row(
        Modifier
            .fillMaxWidth()
            .pageHeaderGlass(haze, dark, borderOpacity)
            .padding(start = 20.dp, top = top + 8.dp, end = 20.dp, bottom = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        SecondaryButton(onBack, Modifier.size(48.dp), padding = PaddingValues(0.dp)) {
            Icon(R.drawable.ic_line_arrow_left_alt2, 24.dp, if (dark) Color.White else Palette.black)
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
    val scope = rememberCoroutineScope()
    val density = LocalDensity.current
    val userId by app.userId.collectAsState()
    val notes by remember(userId) { app.store.observe { it.backup(userId) } }.collectAsState(initial = null)
    var busy by remember { mutableStateOf(false) }
    var status by remember { mutableStateOf<BackupStatus?>(null) }
    val destination = if (userId == null) "Guest on this device" else app.auth.email ?: "Your account"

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
                BackupStatus("Backup saved. Keep the file somewhere you can find it later.", false)
            } catch (error: Exception) {
                BackupStatus("Couldn’t export your notes. Check available storage and try again.", true)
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
                            BackupStatus(if (picked.size == 1) "1 note restored." else "${picked.size} notes restored.", false)
                        } catch (error: Exception) {
                            BackupStatus("Couldn’t restore the backup. Check the file and available storage, then try again.", true)
                        }
                        busy = false
                    }
                }
            } catch (error: NoteBackup.Failure) {
                status = BackupStatus("This file isn’t a supported Clue backup.", true)
            } catch (error: Exception) {
                status = BackupStatus("Couldn’t read the backup. Check the file and try again.", true)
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
                // Page colour inside the source keeps the header's blurred copy opaque.
                .background(if (dark) Palette.darkSurface else Palette.charcoal50)
                .verticalScroll(scroll)
                .padding(start = 20.dp, top = top + 84.dp, end = 20.dp, bottom = 32.dp + bottom)
                .animateContentSize(tween(200)),
            verticalArrangement = Arrangement.spacedBy(16.dp),
        ) {
            // Summary
            Row(
                Modifier.fillMaxWidth().glassCard(dark, radius = 20.dp).padding(14.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Box(
                    Modifier.size(52.dp).background(Palette.ocean300.copy(alpha = if (dark) 0.16f else 0.12f), RoundedCornerShape(14.dp)),
                    contentAlignment = Alignment.Center,
                ) { Icon(ClueIcons.item("history"), 26.dp, Palette.primaryOcean) }
                Spacer(Modifier.width(14.dp))
                Column(Modifier.weight(1f)) {
                    val list = notes
                    val label = if (list == null) "Your notes" else {
                        val count = if (list.size == 1) "1 note" else "${list.size} notes"
                        val archived = list.count { it.archivedAt != null }
                        if (archived > 0) "$count · $archived archived" else count
                    }
                    BasicText(label, style = nunito(18f, 700, c.text))
                    BasicText(destination, style = nunito(14f, 500, c.secondary), maxLines = 1, overflow = TextOverflow.Ellipsis)
                }
                if (busy) CircularProgressIndicator(Modifier.size(22.dp), color = Palette.ocean300, strokeWidth = 2.5.dp)
            }

            status?.let { BackupBanner(it) }

            BackupCard(
                "arrow-down", Palette.ocean300, "Export backup",
                "Save every active and archived note to a file you can keep in Drive, Files or anywhere else.",
            ) {
                PrimaryButton(
                    { if (!busy) exporter.launch("clue-backup-${System.currentTimeMillis()}.json") },
                    Modifier.fillMaxWidth().height(48.dp), radius = 14.dp, padding = PaddingValues(horizontal = 16.dp),
                ) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Icon(ClueIcons.item("arrow-down"), 20.dp, Palette.ocean50)
                        Spacer(Modifier.width(8.dp))
                        BasicText("Export notes", style = nunito(16f, 700, Palette.ocean50))
                    }
                }
            }
            BackupCard(
                "history", Palette.teal, "Restore backup",
                "Add the notes from a Clue backup file. Restored notes are added as new copies, so nothing here is replaced.",
            ) {
                SecondaryButton(
                    { if (!busy) importer.launch(arrayOf("application/json", "application/octet-stream", "text/plain")) },
                    Modifier.fillMaxWidth().height(48.dp), radius = 14.dp, padding = PaddingValues(horizontal = 16.dp),
                ) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Icon(ClueIcons.item("history"), 20.dp, c.text)
                        Spacer(Modifier.width(8.dp))
                        BasicText("Choose backup file", style = nunito(16f, 700, c.text))
                    }
                }
            }
            Row(Modifier.padding(horizontal = 4.dp), verticalAlignment = Alignment.Top) {
                Icon(R.drawable.ic_line_lock_locked, 18.dp, c.secondary)
                Spacer(Modifier.width(10.dp))
                BasicText(
                    "Backup files hold your note text as plain, readable text. Keep them somewhere private.",
                    style = nunito(13f, 400, c.secondary),
                )
            }
        }
        PageHeader("Backup & Restore", top, borderOpacity, haze) { ui.navigator.pop() }
    }
}

@Composable
private fun BackupCard(icon: String, tint: Color, title: String, detail: String, button: @Composable () -> Unit) {
    val dark = Clue.dark
    val c = Colors(dark)
    Column(
        Modifier.fillMaxWidth().glassCard(dark, radius = 20.dp).padding(14.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        Row(verticalAlignment = Alignment.Top) {
            Box(
                Modifier.size(40.dp).background(tint.copy(alpha = if (dark) 0.16f else 0.12f), CircleShape),
                contentAlignment = Alignment.Center,
            ) { Icon(ClueIcons.item(icon), 22.dp, tint) }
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
        Icon(if (status.failed) R.drawable.ic_line_info_circle else R.drawable.ic_line_checkmark_circle, 18.dp, color)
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
                BasicText("Cancel", style = nunito(16f, 700, if (dark) Color.White else Palette.ocean900))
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
        ) { if (checked) Icon(R.drawable.ic_line_checkmark, 16.dp, Color.White) }
        Spacer(Modifier.width(12.dp))
        Column(Modifier.weight(1f)) {
            BasicText(label, style = nunito(16f, 500, c.text), maxLines = 2, overflow = TextOverflow.Ellipsis)
            if (sublabel != null) BasicText(sublabel, style = nunito(14f, 400, c.secondary))
        }
    }
}

private suspend fun confirmSignOut(app: ClueApp, ui: ClueUi, userId: String) {
    val count = try { app.store.pendingCount(userId) } catch (_: Exception) { 0 }
    ui.showSheet(SheetRequest(scrim = SheetScrim) { dismiss ->
        var remove by remember { mutableStateOf(false) }
        val c = Colors(Clue.dark)
        ConfirmSheet(
            title = "Sign out",
            confirm = if (remove) "Sign out and remove" else "Sign out",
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
            CheckRow(remove, "Remove this account’s notes from this device") { remove = !remove }
            if (remove) {
                BasicText(
                    when (count) {
                        0 -> "You can download your synced notes again after signing in."
                        1 -> "One note has unsynced changes. Removing local data permanently discards those changes."
                        else -> "$count notes have unsynced changes. Removing local data permanently discards those changes."
                    },
                    style = nunito(14f, 400, if (count == 0) c.secondary else Palette.coral600),
                )
            }
        }
    })
}

private fun confirmRestore(app: ClueApp, ui: ClueUi, notes: List<Item>, onRestore: (List<Item>) -> Unit) {
    val destination = if (app.userId.value == null) "Guest on this device" else app.auth.email ?: "your signed-in account"
    ui.showSheet(SheetRequest(scrim = SheetScrim) { dismiss ->
        ConfirmSheet("Restore backup", "Restore", onCancel = dismiss, onConfirm = { dismiss(); onRestore(notes) }) {
            BasicText(
                "Add ${notes.size} notes to $destination as new copies? Archived notes keep their archive status. Restoring the same backup again creates additional copies.",
                style = nunito(16f, 500, Colors(Clue.dark).text),
            )
        }
    })
}

/** guest_note_import_dialog.dart */
private fun showGuestImport(app: ClueApp, ui: ClueUi, notes: List<Item>) {
    val destination = app.auth.email ?: "account ${app.userId.value.orEmpty()}"
    ui.showSheet(SheetRequest(scrim = SheetScrim) { dismiss ->
        var selected by remember { mutableStateOf(emptySet<String>()) }
        val allSelected = selected.size == notes.size
        val c = Colors(Clue.dark)
        ConfirmSheet(
            title = "Import guest notes",
            confirm = if (selected.size == 1) "Move 1 note" else "Move ${selected.size} notes",
            onCancel = dismiss,
            onConfirm = {
                if (selected.isEmpty()) return@ConfirmSheet
                val ids = selected
                dismiss()
                app.scope.launch {
                    val (message, ok) = app.importGuestNotes(ids)
                    ui.toasts.show(message, isSuccess = ok)
                }
            },
        ) {
            BasicText("Selected notes will move from this device to $destination.", style = nunito(14f, 400, c.secondary))
            BasicText(
                if (allSelected) "Clear selection" else "Select all",
                Modifier.tap { selected = if (allSelected) emptySet() else notes.map { it.id }.toSet() },
                style = nunito(14f, 600, Palette.primaryOcean),
            )
            Column(
                Modifier.heightIn(max = 320.dp).verticalScroll(rememberScrollState()),
                verticalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                for (note in notes) {
                    val label = note.title.trim().ifEmpty { note.content.trim() }.ifEmpty { "Untitled note" }
                    CheckRow(note.id in selected, label, if (note.archivedAt != null) "Archived" else null) {
                        selected = if (note.id in selected) selected - note.id else selected + note.id
                    }
                }
            }
        }
    })
}
