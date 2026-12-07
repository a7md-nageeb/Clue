import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forgotten_things/core/auth/auth_service.dart';
import 'package:forgotten_things/features/settings/providers/settings_provider.dart';
import 'package:forgotten_things/main.dart';

class _TestBiometrics extends BiometricsNotifier {
  _TestBiometrics(this.authenticate);

  final Future<bool> Function() authenticate;

  @override
  bool build() => true;

  @override
  Future<bool> authenticateApp() => authenticate();
}

void backgroundAndResume(WidgetTester tester) {
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
}

Future<void> pumpProtectedApp(
  WidgetTester tester,
  GlobalKey<NavigatorState> key,
  Future<bool> Function() authenticate,
) {
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  return tester.pumpWidget(
    ProviderScope(
      overrides: [
        currentUserProvider.overrideWithValue(null),
        biometricsEnabledProvider.overrideWith(
          () => _TestBiometrics(authenticate),
        ),
      ],
      child: MaterialApp(
        navigatorKey: key,
        builder: (context, child) => AppLockGate(child: child!),
        home: const Scaffold(body: Text('Note list')),
      ),
    ),
  );
}

void main() {
  testWidgets('backgrounding covers a pushed route until reauthentication', (
    tester,
  ) async {
    final key = GlobalKey<NavigatorState>();
    await pumpProtectedApp(tester, key, () async => true);
    await tester.pumpAndSettle();
    unawaited(
      key.currentState!.push<void>(
        MaterialPageRoute(
          builder: (_) => const Scaffold(body: Text('Private editor')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Private editor'), findsOneWidget);

    backgroundAndResume(tester);
    await tester.pumpAndSettle();
    expect(find.text('Private editor'), findsNothing);
    expect(find.text('Clue is locked'), findsOneWidget);

    await tester.tap(find.text('Unlock Clue'));
    await tester.pumpAndSettle();
    expect(find.text('Private editor'), findsOneWidget);
  });

  testWidgets(
    'an authentication result started before backgrounding cannot unlock',
    (tester) async {
      final key = GlobalKey<NavigatorState>();
      final authentication = Completer<bool>();
      await pumpProtectedApp(tester, key, () => authentication.future);
      backgroundAndResume(tester);
      authentication.complete(true);
      await tester.pumpAndSettle();
      expect(find.text('Note list'), findsNothing);
      expect(find.text('Clue is locked'), findsOneWidget);
    },
  );
}
