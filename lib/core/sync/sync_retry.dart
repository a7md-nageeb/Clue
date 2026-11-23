import 'dart:async';

/// One retry timer per sync service. Explicit reconnects can run immediately
/// while preserving the delay if the server is still unavailable.
class SyncRetry {
  SyncRetry(this.onRetry);

  final void Function() onRetry;
  Timer? _timer;
  int _failures = 0;

  void failed() {
    if (_timer?.isActive ?? false) return;
    final seconds = [2, 4, 8, 16, 32, 60][_failures.clamp(0, 5)];
    _failures++;
    _timer = Timer(Duration(seconds: seconds), () {
      _timer = null;
      onRetry();
    });
  }

  void cancelTimer() {
    _timer?.cancel();
    _timer = null;
  }

  void reset() {
    cancelTimer();
    _failures = 0;
  }
}
