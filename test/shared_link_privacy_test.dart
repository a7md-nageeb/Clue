import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forgotten_things/features/items/providers/item_providers.dart';
import 'package:forgotten_things/main.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';

void main() {
  testWidgets(
    'shared text reaches the note flow without appearing in logs',
    (tester) async {
      const shared = 'https://example.test/private?token=clue-privacy-check';
      final previousPrint = debugPrint;
      final previousSharing = ReceiveSharingIntent.instance;
      final logs = <String>[];
      debugPrint = (message, {wrapWidth}) {
        if (message != null) logs.add(message);
      };
      ReceiveSharingIntent.setMockValues(
        initialMedia: [
          SharedMediaFile(path: shared, type: SharedMediaType.text),
        ],
        mediaStream: const Stream.empty(),
      );
      final container = ProviderContainer();
      addTearDown(container.dispose);

      try {
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const SharedLinkListener(child: SizedBox.shrink()),
          ),
        );
        await tester.pump();
        expect(container.read(pendingSharedLinkProvider), shared);
        expect(logs, contains('Shared content received.'));
        expect(logs.join(), isNot(contains('clue-privacy-check')));
      } finally {
        debugPrint = previousPrint;
        ReceiveSharingIntent.instance = previousSharing;
      }
    },
    variant: const TargetPlatformVariant({TargetPlatform.android}),
  );
}
