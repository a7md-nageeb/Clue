import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/auth/auth_service.dart';
import '../../../core/auth/guest_provider.dart';
import '../../../core/constants/icon_assets.dart';
import '../../../core/database/database.dart';
import '../../../core/sync/sync_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/page_header_glass.dart';
import '../../../core/widgets/app_buttons.dart';
import '../../../core/widgets/custom_toast.dart';
import '../../items/providers/item_providers.dart';
import '../../items/widgets/note_text_size_sheet.dart';
import '../providers/settings_provider.dart';
import '../widgets/guest_note_import_dialog.dart';
import '../widgets/note_backup_actions.dart';
import '../widgets/settings_glass_card.dart';
import '../widgets/theme_mode_control.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  static const _signOutCoral = Color(0xFF992929);
  static const _accountGreenBg = Color(0xFFEEFFF3);
  static const _accountGreenBorder = Color(0xFFA2FFBF);

  String _getSyncSubtitle(SyncState state, DateTime? lastSynced, int? pending) {
    final pendingLabel = switch (pending) {
      1 => '1 note to sync',
      final count? when count > 1 => '$count notes to sync',
      _ => null,
    };
    switch (state) {
      case SyncState.syncing:
        return 'Syncing...';
      case SyncState.offline:
        return pendingLabel != null ? 'Offline · $pendingLabel' : 'Offline';
      case SyncState.error:
        return pendingLabel != null
            ? 'Sync failed · $pendingLabel'
            : 'Sync failed';
      case SyncState.pending:
        return pendingLabel ?? 'Sync pending';
      case SyncState.idle:
      case SyncState.synced:
        if (pendingLabel != null) return pendingLabel;
        if (pending == null) return 'Checking sync status...';
        if (lastSynced != null) {
          return 'Last synced ${_formatSyncTime(lastSynced)}';
        }
        return 'Waiting for first sync';
    }
  }

  String _formatSyncTime(DateTime time) {
    final hour = time.hour % 12 == 0 ? 12 : time.hour % 12;
    final minute = time.minute.toString().padLeft(2, '0');
    final period = time.hour >= 12 ? 'pm' : 'am';
    return '$hour:$minute $period';
  }

  String _getAuthProviderLabel(User user) {
    final provider =
        user.appMetadata['provider'] as String? ??
        (user.identities?.isNotEmpty == true
            ? user.identities!.first.provider
            : null);

    switch (provider) {
      case 'google':
        return 'Signed in by google';
      case 'apple':
        return 'Signed in by apple';
      case 'email':
        return 'Signed in by email';
      default:
        return 'Signed in';
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isBiometricsEnabled = ref.watch(biometricsEnabledProvider);
    final startAtStartup = ref.watch(startAtStartupProvider);
    final menuBarOnly = ref.watch(menuBarOnlyProvider);
    final toastFromBottom = ref.watch(toastFromBottomProvider);
    final noteTextSizeIndex = ref.watch(noteTextSizeIndexProvider);
    final currentUser = ref.watch(currentUserProvider);
    final guestItems = currentUser == null
        ? const <Item>[]
        : ref.watch(guestItemsProvider).value ?? const <Item>[];
    final userId = currentUser?.id;
    final syncState = userId == null
        ? SyncState.idle
        : ref.watch(syncStateProvider(userId));
    final lastSyncedAt = userId == null
        ? null
        : ref.watch(lastSyncedAtProvider(userId));
    final pendingSyncCount = userId == null
        ? 0
        : ref.watch(pendingSyncCountProvider(userId)).value;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final topInset = MediaQuery.paddingOf(context).top;

    return Scaffold(
      backgroundColor: isDark ? AppTheme.darkSurface : AppTheme.charcoal50,
      body: Stack(
        children: [
          Positioned.fill(
            child: ListView(
              padding: EdgeInsets.fromLTRB(20, topInset + 84, 20, 32),
              children: [
                _buildAccountCard(context, ref, isDark, currentUser),
                if (currentUser != null && guestItems.isNotEmpty)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                      onPressed: () => _importGuestNotes(
                        context,
                        ref,
                        currentUser,
                        guestItems,
                      ),
                      child: const Text('Import guest notes'),
                    ),
                  ),
                const SizedBox(height: 20),
                _buildSection(
                  isDark: isDark,
                  title: 'Export and Recover',
                  child: const NoteBackupActions(),
                ),
                const SizedBox(height: 20),
                if (currentUser != null) ...[
                  _buildSection(
                    isDark: isDark,
                    title: 'Cloud sync',
                    child: SettingsGlassCard(
                      isDark: isDark,
                      height: 72,
                      child: _buildSettingsRow(
                        isDark: isDark,
                        iconName: 'cloud',
                        title: 'Sync data',
                        subtitle: _getSyncSubtitle(
                          syncState,
                          lastSyncedAt,
                          pendingSyncCount,
                        ),
                        trailing: SecondaryButton(
                          width: 48,
                          height: 48,
                          padding: EdgeInsets.zero,
                          onTap: () async {
                            await ref.read(syncServiceProvider).sync();
                          },
                          child: SvgPicture(
                            IconAssets.loader(
                              IconAssets.getPath(
                                'arrows-rotate-clockwise-horizontal',
                              ),
                            ),
                            width: 24,
                            height: 24,
                            colorFilter: ColorFilter.mode(
                              isDark ? Colors.white : AppTheme.charcoal900,
                              BlendMode.srcIn,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (!kIsWeb &&
                      defaultTargetPlatform == TargetPlatform.macOS) ...[
                    const SizedBox(height: 20),
                    _buildSection(
                      isDark: isDark,
                      title: 'macOS',
                      child: Column(
                        children: [
                          SettingsGlassCard(
                            isDark: isDark,
                            height: 72,
                            child: _buildSettingsRow(
                              isDark: isDark,
                              iconName: 'power',
                              title: 'Start at startup',
                              subtitle: 'Launch when you log in',
                              trailing: _SettingsToggle(
                                value: startAtStartup,
                                onChanged: (value) async {
                                  final success = await ref
                                      .read(startAtStartupProvider.notifier)
                                      .setEnabled(value);
                                  if (!success && context.mounted) {
                                    CustomToast.show(
                                      context,
                                      'Failed to update startup setting.',
                                      isSuccess: false,
                                    );
                                  }
                                },
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          SettingsGlassCard(
                            isDark: isDark,
                            height: 72,
                            child: _buildSettingsRow(
                              isDark: isDark,
                              iconName: 'menu',
                              title: 'Menu bar only',
                              subtitle: 'Hide Clue from the dock',
                              trailing: _SettingsToggle(
                                value: menuBarOnly,
                                onChanged: (value) async {
                                  final success = await ref
                                      .read(menuBarOnlyProvider.notifier)
                                      .setEnabled(value);
                                  if (!success && context.mounted) {
                                    CustomToast.show(
                                      context,
                                      'Failed to update menu bar setting.',
                                      isSuccess: false,
                                    );
                                  } else if (value && context.mounted) {
                                    CustomToast.show(
                                      context,
                                      'Clue is now in the menu bar. Open it from the Clue icon.',
                                      isSuccess: true,
                                    );
                                  }
                                },
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),
                ],
                _buildSection(
                  isDark: isDark,
                  title: 'Security',
                  child: SettingsGlassCard(
                    isDark: isDark,
                    child: _buildSettingsRow(
                      isDark: isDark,
                      iconName: 'id-touch',
                      title: 'Biometric app lock',
                      subtitle:
                          'Locks Clue and hides notes from widgets and the menu bar',
                      trailing: _SettingsToggle(
                        value: isBiometricsEnabled,
                        onChanged: (value) async {
                          final success = await ref
                              .read(biometricsEnabledProvider.notifier)
                              .toggleBiometrics(value);
                          if (!success && context.mounted) {
                            CustomToast.show(
                              context,
                              value
                                  ? 'Biometrics setup failed or not supported.'
                                  : 'Failed to disable biometrics.',
                              isSuccess: false,
                            );
                          }
                        },
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                _buildSection(
                  isDark: isDark,
                  title: 'Appearance',
                  child: Column(
                    children: [
                      const ThemeModeControl(),
                      const SizedBox(height: 12),
                      SettingsGlassCard(
                        isDark: isDark,
                        height: 72,
                        child: _buildSettingsRow(
                          isDark: isDark,
                          iconName: 'alignLayout-bottom',
                          title: 'Toast at bottom',
                          subtitle: 'Show above the search bar',
                          trailing: _SettingsToggle(
                            value: toastFromBottom,
                            onChanged: (value) async {
                              await ref
                                  .read(toastFromBottomProvider.notifier)
                                  .setEnabled(value);
                              if (context.mounted) {
                                CustomToast.show(
                                  context,
                                  value
                                      ? 'Toasts at the bottom'
                                      : 'Toasts at the top',
                                );
                              }
                            },
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                _buildSection(
                  isDark: isDark,
                  title: 'Text Size',
                  child: SettingsGlassCard(
                    isDark: isDark,
                    height: 76,
                    child: NoteTextSizeControl(
                      isDark: isDark,
                      index: noteTextSizeIndex,
                      showBackground: false,
                      onChanged: (value) {
                        ref
                            .read(noteTextSizeIndexProvider.notifier)
                            .setIndex(value);
                      },
                    ),
                  ),
                ),
                if (currentUser != null) ...[
                  const SizedBox(height: 20),
                  SecondaryButton(
                    height: 56,
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    onTap: () => _confirmSignOut(context, ref, currentUser.id),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SvgPicture.asset(
                          IconAssets.getLinePath('arrow-fromBracket-right'),
                          width: 24,
                          height: 24,
                          colorFilter: ColorFilter.mode(
                            isDark ? AppTheme.coral : _signOutCoral,
                            BlendMode.srcIn,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Text(
                          'Sign Out',
                          style: GoogleFonts.nunito(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            height: 1,
                            color: isDark ? AppTheme.coral : _signOutCoral,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 24),
                FutureBuilder<PackageInfo>(
                  future: PackageInfo.fromPlatform(),
                  builder: (context, snapshot) {
                    final version = snapshot.data?.version ?? '';
                    if (version.isEmpty) return const SizedBox.shrink();
                    return Center(
                      child: Text(
                        'Ahmed Nageeb · v$version',
                        style: GoogleFonts.nunito(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: isDark
                              ? Colors.white.withValues(alpha: 0.38)
                              : AppTheme.ocean900.withValues(alpha: 0.45),
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
          Align(
            alignment: Alignment.topCenter,
            child: _buildHeader(context, isDark),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(BuildContext context, bool isDark) {
    final topInset = MediaQuery.paddingOf(context).top;
    return PageHeaderGlass(
      padding: EdgeInsets.fromLTRB(20, topInset + 8, 20, 12),
      child: Row(
        children: [
          SecondaryButton(
            width: 48,
            height: 48,
            padding: EdgeInsets.zero,
            onTap: () => Navigator.of(context).pop(),
            child: SvgPicture.asset(
              IconAssets.getLinePath('arrow-left-alt2'),
              width: 24,
              height: 24,
              colorFilter: ColorFilter.mode(
                isDark ? Colors.white : AppTheme.charcoal900,
                BlendMode.srcIn,
              ),
            ),
          ),
          Expanded(
            child: Text(
              'Settings',
              textAlign: TextAlign.center,
              style: GoogleFonts.nunito(
                fontSize: 24,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.06,
                color: isDark ? Colors.white : AppTheme.charcoal900,
              ),
            ),
          ),
          const SizedBox(width: 48, height: 48),
        ],
      ),
    );
  }

  Widget _buildSection({
    required bool isDark,
    required String title,
    required Widget child,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: GoogleFonts.nunito(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: isDark
                ? Colors.white.withValues(alpha: 0.5)
                : AppTheme.charcoal400,
          ),
        ),
        const SizedBox(height: 8),
        child,
      ],
    );
  }

  Widget _buildAccountCard(
    BuildContext context,
    WidgetRef ref,
    bool isDark,
    User? currentUser,
  ) {
    if (currentUser == null) {
      return SettingsGlassCard(
        isDark: isDark,
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.06)
                    : AppTheme.charcoal50,
                borderRadius: BorderRadius.circular(200),
                border: Border.all(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.1)
                      : AppTheme.charcoal100,
                ),
              ),
              child: SvgPicture(
                IconAssets.loader(IconAssets.getPath('person-plus')),
                width: 24,
                height: 24,
                colorFilter: ColorFilter.mode(
                  isDark ? Colors.white : AppTheme.charcoal900,
                  BlendMode.srcIn,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Guest',
                    style: GoogleFonts.nunito(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: isDark ? Colors.white : AppTheme.charcoal900,
                    ),
                  ),
                  Text(
                    'Link account to sync',
                    style: GoogleFonts.nunito(
                      fontSize: 16,
                      fontWeight: FontWeight.w400,
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.58)
                          : AppTheme.charcoal500,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            PrimaryButton(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              onTap: () => _goToSignIn(context, ref),
              child: Text(
                'Sign in',
                style: GoogleFonts.nunito(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.charcoal50,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return SettingsGlassCard(
      isDark: isDark,
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isDark
                  ? AppTheme.accentGreen.withValues(alpha: 0.12)
                  : _accountGreenBg,
              borderRadius: BorderRadius.circular(200),
              border: Border.all(
                color: isDark
                    ? AppTheme.accentGreen.withValues(alpha: 0.3)
                    : _accountGreenBorder,
              ),
            ),
            child: SvgPicture(
              IconAssets.loader(IconAssets.getPath('person-checkmark')),
              width: 24,
              height: 24,
              colorFilter: const ColorFilter.mode(
                AppTheme.accentGreen,
                BlendMode.srcIn,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  currentUser.email ?? 'No email',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.nunito(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.white : AppTheme.charcoal900,
                  ),
                ),
                Text(
                  _getAuthProviderLabel(currentUser),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.nunito(
                    fontSize: 16,
                    fontWeight: FontWeight.w400,
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.58)
                        : AppTheme.charcoal500,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSettingsRow({
    required bool isDark,
    required String iconName,
    required String title,
    required String subtitle,
    required Widget trailing,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SvgPicture(
          IconAssets.loader(IconAssets.getPath(iconName)),
          width: 24,
          height: 24,
          colorFilter: ColorFilter.mode(
            isDark ? Colors.white.withValues(alpha: 0.5) : AppTheme.charcoal400,
            BlendMode.srcIn,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: GoogleFonts.nunito(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: isDark ? Colors.white : AppTheme.charcoal900,
                ),
              ),
              Text(
                subtitle,
                style: GoogleFonts.nunito(
                  fontSize: 16,
                  fontWeight: FontWeight.w400,
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.58)
                      : AppTheme.charcoal500,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        trailing,
      ],
    );
  }

  Future<void> _importGuestNotes(
    BuildContext context,
    WidgetRef ref,
    User user,
    List<Item> guestItems,
  ) async {
    final selection = await showDialog<Set<String>>(
      context: context,
      builder: (_) => GuestNoteImportDialog(
        destination: user.email ?? 'account ${user.id}',
        items: guestItems,
      ),
    );
    if (selection == null || selection.isEmpty || !context.mounted) return;

    try {
      final count = await ref
          .read(syncServiceProvider)
          .importGuestItems(user.id, selection);
      if (!context.mounted) return;
      CustomToast.show(context, switch (count) {
        0 => 'The selected notes are no longer available.',
        1 => '1 note moved to your account.',
        _ => '$count notes moved to your account.',
      }, isSuccess: count > 0);
    } catch (_) {
      if (context.mounted) {
        CustomToast.show(
          context,
          'Couldn’t move the selected notes.',
          isSuccess: false,
        );
      }
    }
  }

  Future<void> _goToSignIn(BuildContext context, WidgetRef ref) async {
    final navigator = Navigator.of(context);
    await ref.read(guestModeProvider.notifier).setMode(false);
    if (navigator.mounted) navigator.popUntil((route) => route.isFirst);
  }

  Future<void> _confirmSignOut(
    BuildContext context,
    WidgetRef ref,
    String userId,
  ) async {
    if (ref.read(deviceSignOutInProgressProvider)) return;
    final navigator = Navigator.of(context, rootNavigator: true);
    final sync = ref.read(syncServiceProvider);
    final auth = ref.read(authServiceProvider);
    final db = ref.read(appDatabaseProvider);
    try {
      final pending = await db.pendingSyncCount(userId).getSingle();
      if (!context.mounted || auth.currentUser?.id != userId) return;

      var removeLocalData = false;
      final remove = await showDialog<bool>(
        context: context,
        builder: (context) => StatefulBuilder(
          builder: (context, setState) => AlertDialog(
            title: const Text('Sign out'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: removeLocalData,
                  title: const Text(
                    'Remove this account’s notes from this device',
                  ),
                  onChanged: (value) =>
                      setState(() => removeLocalData = value ?? false),
                ),
                if (removeLocalData)
                  Text(
                    pending == 0
                        ? 'You can download your synced notes again after signing in.'
                        : pending == 1
                        ? 'One note has unsynced changes. Removing local data permanently discards those changes.'
                        : '$pending notes have unsynced changes. Removing local data permanently discards those changes.',
                  ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(removeLocalData),
                child: Text(
                  removeLocalData ? 'Sign out and remove' : 'Sign out',
                ),
              ),
            ],
          ),
        ),
      );
      if (remove == null || !context.mounted) return;

      CustomToast.dismiss();
      ref.read(searchQueryProvider.notifier).setQuery('');
      ref.read(pendingSharedLinkProvider.notifier).setLink(null);
      ref.read(pendingCreateItemProvider.notifier).setPending(false);
      final outcome = await sync.signOutOnDevice(
        userId,
        removeLocalData: remove,
        approvedPending: pending,
      );
      if (!navigator.mounted) return;
      CustomToast.show(navigator.context, switch (outcome) {
        DeviceSignOutResult.kept => 'Signed out. Local notes kept.',
        DeviceSignOutResult.removed => 'Signed out and removed local notes.',
        DeviceSignOutResult.pendingChanged =>
          'Unsynced changes increased. Review them before removing local notes.',
      }, isSuccess: outcome != DeviceSignOutResult.pendingChanged);
    } catch (_) {
      if (!navigator.mounted) return;
      CustomToast.show(
        navigator.context,
        auth.currentUser?.id == userId
            ? 'Couldn’t finish signing out. Try again.'
            : 'Signed out. Some local data couldn’t be cleared.',
        isSuccess: false,
      );
    }
  }
}

class _SettingsToggle extends StatelessWidget {
  const _SettingsToggle({required this.value, required this.onChanged});

  static const _width = 48.0;
  static const _height = 28.0;
  static const _padding = 4.0;
  static const _thumbSize = 20.0;

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => onChanged(!value),
      child: SizedBox(
        width: _width,
        height: _height,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(200),
          child: Stack(
            fit: StackFit.expand,
            children: [
              _SettingsToggleTrack(isOn: value),
              _SettingsToggleInnerShadow(isOn: value),
              Padding(
                padding: const EdgeInsets.all(_padding),
                child: AnimatedAlign(
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOutCubic,
                  alignment: value
                      ? Alignment.centerRight
                      : Alignment.centerLeft,
                  child: Container(
                    width: _thumbSize,
                    height: _thumbSize,
                    decoration: BoxDecoration(
                      color: AppTheme.charcoal50,
                      shape: BoxShape.circle,
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x1A141414),
                          offset: Offset(-0.5, -0.5),
                          blurRadius: 2,
                        ),
                        BoxShadow(
                          color: Color(0x26141414),
                          offset: Offset(1, 1),
                          blurRadius: 2,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SettingsToggleTrack extends StatelessWidget {
  const _SettingsToggleTrack({required this.isOn});

  final bool isOn;

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 200),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeOutCubic,
      child: isOn
          ? const SizedBox.expand(
              child: PrimaryButtonSurface(
                key: ValueKey(true),
                borderRadius: 200,
              ),
            )
          : const _SettingsToggleOffTrack(key: ValueKey(false)),
    );
  }
}

class _SettingsToggleOffTrack extends StatelessWidget {
  const _SettingsToggleOffTrack({super.key});

  @override
  Widget build(BuildContext context) {
    final track = DecoratedBox(
      decoration: BoxDecoration(
        color: AppTheme.charcoal200.withValues(alpha: 0.8),
        borderRadius: BorderRadius.circular(200),
        boxShadow: const [
          BoxShadow(color: Color(0x0A000000), blurRadius: 2, spreadRadius: 1),
        ],
      ),
      child: const SizedBox.expand(),
    );

    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
        child: track,
      );
    }

    return track;
  }
}

class _SettingsToggleInnerShadow extends StatelessWidget {
  const _SettingsToggleInnerShadow({required this.isOn});

  final bool isOn;

  @override
  Widget build(BuildContext context) {
    if (isOn) {
      return const SizedBox.shrink();
    }

    return IgnorePointer(
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(200),
          boxShadow: [
            BoxShadow(
              color: AppTheme.charcoal200.withValues(alpha: 0.96),
              blurRadius: 2,
              offset: const Offset(-1, -1),
              blurStyle: BlurStyle.inner,
            ),
            BoxShadow(
              color: AppTheme.charcoal200.withValues(alpha: 0.96),
              blurRadius: 2,
              offset: const Offset(1, 1),
              blurStyle: BlurStyle.inner,
            ),
          ],
        ),
      ),
    );
  }
}
