import 'update_service.dart';

/// Cổng chung duy nhất cho mọi thông báo cập nhật tự động.
///
/// Chỉ hiện khi đang ở một màn an toàn đã biết rõ (trang chủ, danh
/// sách bộ bài, danh sách lịch sử, sách, cài đặt) và không có hộp
/// thoại/trang phụ nào đang đè lên trên. Mọi màn khác, gồm màn
/// trải/bốc bài, chi tiết trải bài, xem lá/giải nghĩa và màn lạ,
/// đều bị chặn; bản mới được xếp hàng chờ đến khi rời màn đó.
class UpdatePromptGate {
  UpdatePromptGate({
    this.startupDelay = const Duration(milliseconds: 800),
    this.checkInterval = const Duration(minutes: 45),
  });

  final Duration startupDelay;
  final Duration checkInterval;

  UpdateInfo? _pending;
  int? _shownBuild;
  bool _showing = false;

  UpdateInfo? get pending => _pending;
  bool get isShowing => _showing;

  static const Set<String> safeRoutes = {
    '/',
    '/deck',
    '/history',
    '/book',
    '/settings',
  };

  static String normalizeRoute(String? path) {
    if (path == null || path.isEmpty) return '/';
    var normalized = path.split('?').first.split('#').first;
    if (normalized.isEmpty) return '/';
    if (normalized.length > 1 && normalized.endsWith('/')) {
      normalized = normalized.substring(0, normalized.length - 1);
    }
    return normalized;
  }

  static bool isSafeRoute(String? path) =>
      safeRoutes.contains(normalizeRoute(path));

  static bool isReadingRoute(String? path) {
    final normalized = normalizeRoute(path);
    return normalized == '/reading/new' ||
        normalized.startsWith('/reading/') ||
        normalized.startsWith('/history/detail/') ||
        normalized.startsWith('/deck/detail/') ||
        normalized.startsWith('/deck/edit-card/');
  }

  bool canShow(String? path, {bool hasBlockingRouteOnTop = false}) =>
      !_showing && !hasBlockingRouteOnTop && isSafeRoute(path);

  /// Trả về bản cần hiện ngay, hoặc null nếu phải xếp hàng / đã hiện
  /// bản này trong phiên app hiện tại (lần mở app sau sẽ hiện lại).
  UpdateInfo? offer(
    UpdateInfo info,
    String? path, {
    bool hasBlockingRouteOnTop = false,
  }) {
    if (_shownBuild == info.build) {
      if (_pending?.build == info.build) _pending = null;
      return null;
    }
    if (canShow(path, hasBlockingRouteOnTop: hasBlockingRouteOnTop)) {
      _pending = null;
      return info;
    }
    if (_pending == null || info.build > _pending!.build) {
      _pending = info;
    }
    return null;
  }

  /// Lấy bản đang chờ ra nếu đã rời màn trải bài về màn an toàn.
  UpdateInfo? takePendingIfSafe(
    String? path, {
    bool hasBlockingRouteOnTop = false,
  }) {
    final pending = _pending;
    if (pending == null) return null;
    if (_shownBuild == pending.build) {
      _pending = null;
      return null;
    }
    if (!canShow(path, hasBlockingRouteOnTop: hasBlockingRouteOnTop)) {
      return null;
    }
    _pending = null;
    return pending;
  }

  void markShowing(UpdateInfo info) {
    _showing = true;
    _shownBuild = info.build;
    if (_pending?.build == info.build) _pending = null;
  }

  void markClosed() {
    _showing = false;
  }
}
