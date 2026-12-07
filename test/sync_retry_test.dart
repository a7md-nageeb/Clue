import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forgotten_things/core/sync/sync_retry.dart';

void main() {
  test('retries back off and cap at one minute', () {
    fakeAsync((clock) {
      final calls = <Duration>[];
      late SyncRetry retry;
      retry = SyncRetry(() {
        calls.add(clock.elapsed);
        retry.failed();
      });
      retry.failed();
      clock.elapse(const Duration(seconds: 182));
      expect(calls.map((time) => time.inSeconds), [2, 6, 14, 30, 62, 122, 182]);
      retry.reset();
      expect(clock.nonPeriodicTimerCount, 0);
    });
  });

  test('failure notifications keep one timer and success resets the delay', () {
    fakeAsync((clock) {
      var calls = 0;
      final retry = SyncRetry(() => calls++);
      retry.failed();
      retry.failed();
      expect(clock.nonPeriodicTimerCount, 1);
      clock.elapse(const Duration(seconds: 2));
      expect(calls, 1);
      retry.failed();
      clock.elapse(const Duration(seconds: 3));
      expect(calls, 1);
      retry.reset();
      clock.elapse(const Duration(minutes: 1));
      expect(calls, 1);
      retry.failed();
      clock.elapse(const Duration(seconds: 2));
      expect(calls, 2);
    });
  });

  test('an immediate reconnect cancels a retry without resetting backoff', () {
    fakeAsync((clock) {
      var calls = 0;
      final retry = SyncRetry(() => calls++);
      retry.failed();
      retry.cancelTimer();
      retry.failed();
      clock.elapse(const Duration(seconds: 2));
      expect(calls, 0);
      clock.elapse(const Duration(seconds: 2));
      expect(calls, 1);
      retry.reset();
    });
  });
}
