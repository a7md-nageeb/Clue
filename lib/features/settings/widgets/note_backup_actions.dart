import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:share_plus/share_plus.dart';
import 'package:path_provider/path_provider.dart';

import '../../../core/auth/auth_service.dart';
import '../../../core/database/note_backup.dart';
import '../../../core/constants/icon_assets.dart';
import '../../../core/theme/app_theme.dart';
import 'settings_glass_card.dart';
import '../../../core/sync/sync_service.dart';

class NoteBackupActions extends ConsumerStatefulWidget {
  const NoteBackupActions({super.key});

  @override
  ConsumerState<NoteBackupActions> createState() => _NoteBackupActionsState();
}

class _NoteBackupActionsState extends ConsumerState<NoteBackupActions> {
  static const _channel = MethodChannel('clue/backup');
  bool _busy = false;
  String? _message;

  Future<String?> _readBackup() async {
    try {
      return await _channel.invokeMethod<String>('openBackup');
    } on MissingPluginException {
      if (!mounted) return null;
      final controller = TextEditingController();
      try {
        return await showDialog<String>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Paste backup contents'),
            content: SizedBox(
              width: 420,
              child: TextField(
                controller: controller,
                maxLines: 8,
                decoration: const InputDecoration(
                  labelText: 'JSON from a Clue backup file',
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, controller.text),
                child: const Text('Continue'),
              ),
            ],
          ),
        );
      } finally {
        controller.dispose();
      }
    }
  }

  Future<void> _run(bool restore) async {
    if (_busy) return;
    final user = ref.read(currentUserProvider);
    final userId = user?.id;
    final sync = ref.read(syncServiceProvider);
    final database = ref.read(appDatabaseProvider);
    final box = context.findRenderObject() as RenderBox?;
    final origin = box == null
        ? null
        : box.localToGlobal(Offset.zero) & box.size;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      if (!sync.canChangeLocalItems(userId)) {
        throw StateError('Account changed');
      }
      if (restore) {
        final text = await _readBackup();
        if (text == null || !mounted) return;
        final notes = decodeNoteBackup(text, userId);
        final destination = user == null
            ? 'Guest on this device'
            : user.email ?? 'your signed-in account';
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Restore backup'),
            content: Text(
              'Add ${notes.length} notes to $destination as new copies? Archived notes keep their archive status. Restoring the same backup again creates additional copies.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Restore'),
              ),
            ],
          ),
        );
        if (confirmed != true) return;
        await database.transaction(() async {
          if (!sync.canChangeLocalItems(userId)) {
            throw StateError('Account changed');
          }
          await database.restoreBackup(notes);
        });
        sync.scheduleSync();
        _message = '${notes.length} notes restored on this device.';
      } else {
        final notes = await database.notesForBackup(userId);
        final bytes = Uint8List.fromList(utf8.encode(encodeNoteBackup(notes)));
        if (!mounted || !sync.canChangeLocalItems(userId)) return;
        final filename =
            'clue-backup-${DateTime.now().microsecondsSinceEpoch}.json';
        if (!kIsWeb && Platform.isLinux) {
          final directory = await getApplicationDocumentsDirectory();
          final file = File('${directory.path}/$filename');
          await file.writeAsBytes(bytes, flush: true);
          _message = 'Backup saved to ${file.path}';
          return;
        }
        final result = await SharePlus.instance.share(
          ShareParams(
            files: [XFile.fromData(bytes, mimeType: 'application/json')],
            fileNameOverrides: [filename],
            sharePositionOrigin: origin,
          ),
        );
        if (result.status != ShareResultStatus.dismissed) {
          _message =
              'Backup prepared. Save the file somewhere you can recover it.';
        }
      }
    } on FormatException {
      _message = 'This file isn’t a supported Clue backup.';
    } on MissingPluginException {
      _message = 'Backup file selection is unavailable on this platform.';
    } catch (_) {
      _message = restore
          ? 'Couldn’t restore the backup. Check the file and available storage, then try again.'
          : 'Couldn’t export your notes. Check available storage and try again.';
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final secondaryColor = isDark
        ? Colors.white.withValues(alpha: 0.58)
        : AppTheme.charcoal500;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildAction(
          isDark: isDark,
          iconName: 'arrow-down',
          title: 'Export backup',
          subtitle: 'Save a copy of your notes',
          onPressed: () => _run(false),
        ),
        const SizedBox(height: 12),
        _buildAction(
          isDark: isDark,
          iconName: 'history',
          title: 'Restore backup',
          subtitle: 'Recover notes from a backup file',
          onPressed: () => _run(true),
        ),
        const SizedBox(height: 12),
        Text(
          'Backups include active and archived notes for the current account or guest. The file contains readable note text. Save it somewhere private.',
          style: GoogleFonts.nunito(fontSize: 14, color: secondaryColor),
        ),
        if (_busy) ...[
          const SizedBox(height: 12),
          LinearProgressIndicator(
            color: AppTheme.ocean300,
            backgroundColor: isDark
                ? Colors.white.withValues(alpha: 0.08)
                : AppTheme.charcoal100,
            borderRadius: BorderRadius.circular(200),
            semanticsLabel: 'Processing backup',
          ),
        ],
        if (_message != null) ...[
          const SizedBox(height: 12),
          Semantics(
            liveRegion: true,
            child: Text(
              _message!,
              style: GoogleFonts.nunito(fontSize: 14, color: secondaryColor),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildAction({
    required bool isDark,
    required String iconName,
    required String title,
    required String subtitle,
    required VoidCallback onPressed,
  }) {
    final iconColor = isDark
        ? Colors.white.withValues(alpha: 0.5)
        : AppTheme.charcoal400;
    return SettingsGlassCard(
      isDark: isDark,
      child: Opacity(
        opacity: _busy ? 0.5 : 1,
        child: TextButton(
          onPressed: _busy ? null : onPressed,
          style: TextButton.styleFrom(
            padding: EdgeInsets.zero,
            minimumSize: const Size(0, 48),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            foregroundColor: isDark ? Colors.white : AppTheme.charcoal900,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SvgPicture(
                IconAssets.loader(IconAssets.getPath(iconName)),
                width: 24,
                height: 24,
                colorFilter: ColorFilter.mode(iconColor, BlendMode.srcIn),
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
              SvgPicture.asset(
                IconAssets.getLinePath('arrow-right-alt2'),
                width: 24,
                height: 24,
                colorFilter: ColorFilter.mode(iconColor, BlendMode.srcIn),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
