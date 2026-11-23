import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../database/database.dart';
import 'menubar_icon_rasterizer.dart';
import '../widgets/note_surface_key.dart';

typedef MenuBarRefreshHandler = Future<void> Function();

class MenuBarService {
  MenuBarService._();

  static const _channel = MethodChannel('ace/menubar');
  static MenuBarRefreshHandler? _refreshHandler;
  static var _handlerInstalled = false;
  static var _updateGeneration = 0;
  static List<NoteSurfaceKey>? _lastKeys;
  static bool? _lastProtected;

  static void installRefreshHandler(MenuBarRefreshHandler handler) {
    _refreshHandler = handler;
    if (_handlerInstalled || !Platform.isMacOS) return;

    _channel.setMethodCallHandler((call) async {
      if (call.method == 'requestRefresh') {
        await _refreshHandler?.call();
        return null;
      }
      return null;
    });
    _handlerInstalled = true;
  }

  static Future<void> updateItems(
    List<Item> items, {
    required bool protected,
    bool requireSuccess = false,
  }) async {
    if (!Platform.isMacOS) return;

    final generation = ++_updateGeneration;
    final keys = noteSurfaceKeys(items);
    if (!requireSuccess &&
        items.isNotEmpty &&
        listEquals(keys, _lastKeys) &&
        protected == _lastProtected) {
      return;
    }

    try {
      final itemPayloads = <Map<String, dynamic>>[];
      for (final item in items) {
        final iconPng = await MenuBarIconRasterizer.rasterizeItemIcon(
          item.icon,
        );
        if (generation != _updateGeneration) return;

        itemPayloads.add({
          'id': item.id,
          'title': item.title,
          'content': item.content,
          'iconPng': ?iconPng,
        });
      }

      if (generation != _updateGeneration) return;

      await _channel.invokeMethod<void>('updateItems', {
        'items': itemPayloads,
        'protected': protected,
      });
      if (generation == _updateGeneration) {
        _lastKeys = keys;
        _lastProtected = protected;
      }
    } catch (e) {
      if (requireSuccess) rethrow;
      debugPrint('Could not update menu bar notes (${e.runtimeType}).');
    }
  }
}
