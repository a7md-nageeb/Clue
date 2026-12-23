// The menu, opened from Home's menu button: the account (or a sign-up pitch
// for guests), Archive, Settings, Support Clue, and links to the desktop
// apps. Seven taps on the name and version show or hide Developer Tools,
// which then appear in Settings.
package com.forgottenthings.forgotten_things.settings

import android.content.Intent
import android.net.Uri
import androidx.annotation.DrawableRes
import androidx.compose.foundation.background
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
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBars
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.forgottenthings.clue.core.pendingCount
import com.forgottenthings.forgotten_things.BuildConfig
import com.forgottenthings.forgotten_things.ClueApp
import com.forgottenthings.forgotten_things.R
import com.forgottenthings.forgotten_things.Route
import com.forgottenthings.forgotten_things.auth.SignInSheet
import com.forgottenthings.forgotten_things.ui.Clue
import com.forgottenthings.forgotten_things.ui.ClueUi
import com.forgottenthings.forgotten_things.ui.Icon
import com.forgottenthings.forgotten_things.ui.Palette
import com.forgottenthings.forgotten_things.ui.PrimaryButton
import com.forgottenthings.forgotten_things.ui.SecondaryButton
import com.forgottenthings.forgotten_things.ui.SheetRequest
import com.forgottenthings.forgotten_things.ui.nunito
import com.forgottenthings.forgotten_things.ui.tap
import androidx.compose.ui.draw.clip
import com.forgottenthings.forgotten_things.ui.noteCardShadow
import com.forgottenthings.forgotten_things.ui.noteCard
import com.forgottenthings.forgotten_things.ui.white
import dev.chrisbanes.haze.hazeSource
import dev.chrisbanes.haze.rememberHazeState
import kotlinx.coroutines.flow.flowOf
import kotlinx.coroutines.launch

/** Links the menu opens. Placeholders until the real pages exist. */
object AppLinks {
    const val share = "https://play.google.com/store/apps/details?id=com.forgottenthings.forgotten_things"
    // TODO: the Mac and Windows download pages.
    const val macDownload = "https://example.com/clue/mac"
    const val windowsDownload = "https://example.com/clue/windows"
}


@Composable
fun MenuScreen(app: ClueApp, ui: ClueUi) {
    val dark = Clue.dark
    val c = Colors(dark)
    val context = LocalContext.current
    val density = LocalDensity.current
    val scope = rememberCoroutineScope()
    val userId by app.userId.collectAsState()
    val syncState by app.syncState.collectAsState()
    val pending by remember(userId) {
        userId?.let { id -> app.store.observe { it.pendingCount(id) } } ?: flowOf(0)
    }.collectAsState(initial = null)

    val top = WindowInsets.statusBars.asPaddingValues().calculateTopPadding()
    val bottom = WindowInsets.navigationBars.asPaddingValues().calculateBottomPadding()
    val scroll = rememberScrollState()
    val borderOpacity by remember { derivedStateOf { (scroll.value / with(density) { 40.dp.toPx() }).coerceIn(0f, 1f) } }
    val haze = rememberHazeState()

    val devPrefs = remember { context.getSharedPreferences("clue_dev", android.content.Context.MODE_PRIVATE) }
    var versionTaps by remember { mutableStateOf(0) }
    var lastVersionTap by remember { mutableStateOf(0L) }

    fun open(url: String) {
        runCatching { context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url))) }
    }

    Box(Modifier.fillMaxSize().background(if (dark) Palette.darkSurface else Palette.charcoal50)) {
        BoxWithConstraints(Modifier.fillMaxSize()) {
            val viewport = maxHeight
            Column(
                Modifier.fillMaxSize().hazeSource(haze)
                    // Page color inside the source keeps the header's blurred copy opaque.
                    .background(if (dark) Palette.darkSurface else Palette.charcoal50)
                    .verticalScroll(scroll),
            ) {
                // At least a screen tall, so the desktop links sit at the bottom
                // when everything fits and follow the rest when it doesn't. The
                // side padding sits inside the scroll, so card shadows aren't cut.
                Column(
                    Modifier.fillMaxWidth().heightIn(min = viewport)
                        .padding(start = 20.dp, top = top + 84.dp, end = 20.dp, bottom = 8.dp + bottom),
                    verticalArrangement = Arrangement.SpaceBetween,
                ) {
                    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                        val account = userId
                        if (account != null) {
                            SignedInCard(app, syncSubtitle(app, account, syncState, pending)) {
                                scope.launch { confirmSignOut(app, ui, account) }
                            }
                        } else {
                            GuestCard {
                                ui.showSheet(SheetRequest(scrim = SheetScrim) { dismiss -> SignInSheet(app, ui.toasts, onClose = dismiss) })
                            }
                        }
                        NavCard(R.drawable.ic_line_archive, stringResource(R.string.archive_page_title)) { ui.navigator.push(Route.Archive) }
                        NavCard(R.drawable.ic_line_gear, stringResource(R.string.settings_title)) { ui.navigator.push(Route.Settings) }
                        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                            BasicText(stringResource(R.string.desktop_section), style = nunito(16f, 700, c.muted))
                            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                DownloadButton(R.drawable.ic_apple_logo, stringResource(R.string.desktop_mac), Modifier.weight(1f)) { open(AppLinks.macDownload) }
                                DownloadButton(R.drawable.ic_item_logo_windows, stringResource(R.string.desktop_windows), Modifier.weight(1f)) { open(AppLinks.windowsDownload) }
                            }
                        }
                        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                            BasicText(stringResource(R.string.tip_section), style = nunito(16f, 700, c.muted))
                            SettingsCard {
                                Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                                    Row(verticalAlignment = Alignment.Top) {
                                        Icon(R.drawable.ic_line_hand_heart, 24.dp, c.muted)
                                        Spacer(Modifier.width(12.dp))
                                        Column(Modifier.weight(1f)) {
                                            BasicText(stringResource(R.string.support_card_title), style = nunito(16f, 600, c.text))
                                            BasicText(stringResource(R.string.support_card_detail), style = nunito(14f, 400, c.secondary))
                                        }
                                    }
                                    PrimaryButton({
                                        ui.showSheet(SheetRequest(scrim = SheetScrim) { dismiss -> SupportSheet(ui, dismiss) })
                                    }, Modifier.fillMaxWidth().height(44.dp), padding = PaddingValues(horizontal = 16.dp)) {
                                        Row(verticalAlignment = Alignment.CenterVertically) {
                                            Icon(R.drawable.ic_line_heart, 20.dp, Palette.charcoal50)
                                            Spacer(Modifier.width(8.dp))
                                            BasicText(stringResource(R.string.tip_section), style = nunito(16f, 700, Palette.charcoal50))
                                        }
                                    }
                                }
                            }
                        }
                    }

                    Column(Modifier.padding(top = 32.dp)) {
                        BasicText(
                            "Ahmed Nageeb · v${BuildConfig.VERSION_NAME.removeSuffix("-native")}",
                            // Seven quick taps show or hide Developer Tools in Settings.
                            Modifier.fillMaxWidth().padding(top = 4.dp).tap {
                                val now = System.currentTimeMillis()
                                versionTaps = if (now - lastVersionTap > 1000) 1 else versionTaps + 1
                                lastVersionTap = now
                                if (versionTaps >= 7) {
                                    versionTaps = 0
                                    val unlocked = !devPrefs.getBoolean("developerTools.unlocked", false)
                                    devPrefs.edit().putBoolean("developerTools.unlocked", unlocked).apply()
                                    ui.toasts.show(context.getString(if (unlocked) R.string.toast_dev_tools_unlocked else R.string.toast_dev_tools_hidden))
                                }
                            }.padding(vertical = 4.dp),
                            style = nunito(12f, 600, if (dark) white(0.38f) else Palette.ocean900.copy(alpha = 0.45f)).copy(textAlign = TextAlign.Center),
                        )
                    }
                }
            }
        }

        PageHeader(stringResource(R.string.menu_title), top, borderOpacity, haze) { ui.navigator.pop() }
    }
}

@Composable
private fun SignedInCard(app: ClueApp, syncLine: String, onSignOut: () -> Unit) {
    val dark = Clue.dark
    val c = Colors(dark)
    SettingsCard {
        Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Badge(Palette.green) { Icon(R.drawable.ic_item_person_check, 24.dp, Palette.green) }
                Spacer(Modifier.width(12.dp))
                Column(Modifier.weight(1f)) {
                    BasicText(app.auth.email ?: stringResource(R.string.account_no_email), style = nunito(16f, 600, c.text), maxLines = 1, overflow = TextOverflow.Ellipsis)
                    BasicText(stringResource(app.auth.providerLabel), style = nunito(16f, 400, c.secondary), maxLines = 1)
                }
            }
            Row(verticalAlignment = Alignment.CenterVertically) {
                Icon(R.drawable.ic_item_cloud, 20.dp, Palette.primaryOcean)
                Spacer(Modifier.width(8.dp))
                BasicText(syncLine, Modifier.weight(1f), style = nunito(14f, 500, c.secondary), maxLines = 1, overflow = TextOverflow.Ellipsis)
                Spacer(Modifier.width(8.dp))
                SecondaryButton(onSignOut, Modifier.height(40.dp), padding = PaddingValues(horizontal = 16.dp)) {
                    // The app's plain secondary button, like Cancel, in red.
                    BasicText(stringResource(R.string.action_sign_out), style = nunito(16f, 700, if (dark) Palette.coral else Palette.coral600))
                }
            }
        }
    }
}

@Composable
private fun GuestCard(onSignIn: () -> Unit) {
    val c = Colors(Clue.dark)
    SettingsCard {
        Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Row(verticalAlignment = Alignment.Top) {
                Badge { Icon(R.drawable.ic_item_cloud, 24.dp, Palette.primaryOcean) }
                Spacer(Modifier.width(12.dp))
                Column(Modifier.weight(1f)) {
                    BasicText(stringResource(R.string.menu_sync_pitch_title), style = nunito(16f, 700, c.text))
                    BasicText(stringResource(R.string.menu_sync_pitch_detail), style = nunito(14f, 400, c.secondary))
                }
            }
            PrimaryButton(onSignIn, Modifier.fillMaxWidth().height(44.dp), padding = PaddingValues(horizontal = 16.dp)) {
                BasicText(stringResource(R.string.menu_sign_up), style = nunito(16f, 700, Palette.charcoal50))
            }
        }
    }
}

/** The tinted square behind the account icon. */
@Composable
private fun Badge(tint: androidx.compose.ui.graphics.Color = Palette.primaryOcean, content: @Composable () -> Unit) {
    Box(
        Modifier.size(40.dp).background(tint.copy(alpha = if (Clue.dark) 0.18f else 0.15f), RoundedCornerShape(12.dp)),
        contentAlignment = Alignment.Center,
    ) { content() }
}

@Composable
private fun NavCard(@DrawableRes icon: Int, title: String, onTap: () -> Unit) {
    val c = Colors(Clue.dark)
    Row(
        Modifier.fillMaxWidth().height(50.dp).homeCardSurface(Clue.dark).tap(onTap = onTap).padding(horizontal = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Icon(icon, 24.dp, c.muted)
        Spacer(Modifier.width(12.dp))
        BasicText(title, style = nunito(16f, 600, c.text), maxLines = 1)
    }
}

@Composable
private fun DownloadButton(@DrawableRes icon: Int, label: String, modifier: Modifier, onTap: () -> Unit) {
    val c = Colors(Clue.dark)
    // The Archive and Settings cards' fill, shadow and rim, in a pill;
    // other secondary buttons keep their glass.
    val dark = Clue.dark
    val pill = 200.dp
    Row(
        modifier.height(44.dp)
            .noteCardShadow(dark, pill).clip(RoundedCornerShape(pill)).noteCard(dark, pill)
            .tap(onTap = onTap).padding(horizontal = 12.dp),
        horizontalArrangement = Arrangement.Center,
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Icon(icon, 20.dp, c.text)
        Spacer(Modifier.width(8.dp))
        BasicText(label, style = nunito(16f, 700, c.text))
    }
}
