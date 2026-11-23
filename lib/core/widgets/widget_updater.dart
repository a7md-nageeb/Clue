import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/items/providers/item_providers.dart';
import '../../features/settings/providers/settings_provider.dart';
import '../auth/auth_service.dart';
import '../auth/guest_provider.dart';
import '../database/database.dart';
import '../sync/sync_service.dart';
import 'widget_snapshot.dart';
import 'note_surface_key.dart';

typedef WidgetLaunchHandler = void Function(String action, {String? payload});

final pendingWidgetCopyProvider =
    NotifierProvider<PendingWidgetCopyNotifier, String?>(
      PendingWidgetCopyNotifier.new,
    );

class PendingWidgetCopyNotifier extends Notifier<String?> {
  @override
  String? build() => null;

  void setMessage(String? value) {
    state = value;
  }
}

/// Invokes the native MethodChannel to refresh home screen widgets.
Future<void> updateNativeWidget({bool clearPendingCopy = false}) async {
  if (kIsWeb || !(Platform.isAndroid || Platform.isIOS)) return;
  try {
    await widgetChannel.invokeMethod('updateWidget', clearPendingCopy);
  } catch (e) {
    debugPrint('Error updating native widget: (${e.runtimeType}).');
  }
}

var _launchHandlerInstalled = false;

void installWidgetLaunchHandler(WidgetLaunchHandler handler) {
  if (_launchHandlerInstalled) return;
  _launchHandlerInstalled = true;
  widgetChannel.setMethodCallHandler((call) async {
    switch (call.method) {
      case 'openCreate':
        handler('create');
      case 'copied':
        final message = call.arguments as String?;
        if (message != null && message.isNotEmpty) {
          handler('copied', payload: message);
        }
    }
    return null;
  });
  unawaited(_consumePendingCopy(handler));
}

Future<void> _consumePendingCopy(WidgetLaunchHandler handler) async {
  try {
    final message = await widgetChannel.invokeMethod<String>(
      'consumePendingCopy',
    );
    if (message != null && message.isNotEmpty) {
      handler('copied', payload: message);
    }
  } catch (e) {
    debugPrint('Pending widget copy unavailable: (${e.runtimeType}).');
  }
}

/// Listens to active items, writes a snapshot for native widgets, and
/// asks Android/iOS to reload them.
final _widgetItemsProvider = Provider<List<Item>>((ref) {
  final userId = ref.watch(currentUserProvider)?.id;
  final guest = ref.watch(guestModeProvider);
  if (ref.watch(biometricsEnabledProvider) ||
      ref.watch(deviceSignOutInProgressProvider) ||
      (userId == null && !guest)) {
    return const [];
  }
  final items = ref.watch(activeItemsStreamProvider).asData?.value;
  return items?.where((item) => item.userId == userId).toList() ?? const [];
});

final widgetUpdaterProvider = Provider<void>((ref) {
  if (kIsWeb || !(Platform.isAndroid || Platform.isIOS)) return;
  Timer? timer;
  List<NoteSurfaceKey>? lastKeys;
  var disposed = false;
  ref.onDispose(() {
    disposed = true;
    timer?.cancel();
  });
  installWidgetLaunchHandler((action, {payload}) {
    if (action == 'create') {
      ref.read(pendingCreateItemProvider.notifier).setPending(true);
    } else if (action == 'copied' &&
        !ref.read(biometricsEnabledProvider) &&
        !ref.read(deviceSignOutInProgressProvider) &&
        payload != null &&
        payload.isNotEmpty) {
      ref.read(pendingWidgetCopyProvider.notifier).setMessage(payload);
    }
  });

  ref.listen(biometricsEnabledProvider, (_, enabled) {
    if (enabled) ref.read(pendingWidgetCopyProvider.notifier).setMessage(null);
  });
  ref.listen(currentUserProvider.select((user) => user?.id), (_, _) {
    ref.read(pendingWidgetCopyProvider.notifier).setMessage(null);
  });
  ref.listen(deviceSignOutInProgressProvider, (_, active) {
    if (active) ref.read(pendingWidgetCopyProvider.notifier).setMessage(null);
  });
  ref.listen(_widgetItemsProvider, (_, items) {
    final keys = noteSurfaceKeys(items);
    if (items.isNotEmpty && listEquals(keys, lastKeys)) return;
    lastKeys = keys;
    timer?.cancel();
    Future<void> update() async {
      await WidgetSnapshotWriter.write(items);
      if (!disposed) await updateNativeWidget(clearPendingCopy: items.isEmpty);
    }

    // Privacy clears happen immediately. Ordinary edits are coalesced.
    if (items.isEmpty) {
      unawaited(update());
    } else {
      timer = Timer(
        const Duration(milliseconds: 200),
        () => unawaited(update()),
      );
    }
  }, fireImmediately: true);
});
