import 'dart:async';

/// Quyết định KHI NÀO đồng bộ; việc đồng bộ nằm ở [sync].
///
/// - [requestSoon]: vừa có thay đổi, gom các thay đổi sát nhau lại.
/// - [syncNow]: vừa đăng nhập hoặc mở app.
/// - Lỗi (mất mạng...) thì tự thử lại vài lần; sau đó chờ thay đổi kế
///   tiếp hoặc lần mở app sau. Dữ liệu trong máy vẫn còn đủ nên lần
///   đồng bộ sau luôn gửi cả phần chưa gửi được.
class AutoSync {
  AutoSync({required this.sync, required this.canSync});

  final Future<void> Function() sync;
  final bool Function() canSync;

  static const Duration settle = Duration(seconds: 2);
  static const Duration staleAfter = Duration(minutes: 2);
  static const List<Duration> retries = [
    Duration(seconds: 30),
    Duration(minutes: 2),
    Duration(minutes: 10),
  ];

  Timer? _timer;
  bool _running = false;
  bool _again = false;
  int _failures = 0;
  DateTime? _lastSuccess;

  void requestSoon() {
    if (!canSync()) return;
    _failures = 0;
    _schedule(settle);
  }

  void syncIfStale() {
    final last = _lastSuccess;
    if (last != null && DateTime.now().difference(last) < staleAfter) return;
    requestSoon();
  }

  Future<void> syncNow() async {
    _timer?.cancel();
    if (!canSync()) return;
    if (_running) {
      _again = true;
      return;
    }
    _running = true;
    var ok = false;
    try {
      await sync();
      ok = true;
      _failures = 0;
      _lastSuccess = DateTime.now();
    } catch (_) {
      _failures++;
    } finally {
      _running = false;
    }
    if (_again) {
      _again = false;
      _schedule(settle);
    } else if (!ok && _failures <= retries.length) {
      _schedule(retries[_failures - 1]);
    }
  }

  void _schedule(Duration delay) {
    _timer?.cancel();
    _timer = Timer(delay, () => unawaited(syncNow()));
  }
}
