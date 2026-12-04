import 'dart:async';
import 'package:flutter/material.dart';
import '../core/localization.dart';
import '../core/theme/app_theme.dart';
import '../data/datasources/preferences_service.dart';
import '../data/models/user_preferences.dart';

/// Nguồn duy nhất cho mọi cài đặt của app (single source of truth).
///
/// Quy tắc thống nhất cho mọi setter: validate đầu vào -> ghi vào
/// [_userPrefs] -> [_save] (lưu xuống SharedPreferences + notify).
/// Nhờ đó màn Trải bài (context.watch) cập nhật ngay khi Cài đặt
/// hoặc dialog đổi bàn thay đổi bất cứ thứ gì — không còn setting
/// nào "lưu mà không ai đọc" hay "đổi mà không có tác dụng".
///
/// Các danh sách lựa chọn hợp lệ nằm ở [UserPreferencesModel]
/// (tableStyles / clothStyles / decorOptions / themeIds) và được
/// dùng chung cho provider, SettingsScreen và dialog đổi bàn.
class SettingsProvider extends ChangeNotifier {
  final PreferencesService _prefsService = PreferencesService();
  UserPreferencesModel _userPrefs = UserPreferencesModel();
  bool _isLoaded = false;
  Future<void> Function()? onPreferencesChanged;

  UserPreferencesModel get userPrefs => _userPrefs;
  bool get isLoaded => _isLoaded;

  AppThemeData get currentThemeData {
    return AppThemeData.availableThemes[_userPrefs.themeId] ??
        AppThemeData.availableThemes['default_dark']!;
  }

  /// Ngôn ngữ giao diện hiện tại, suy ra từ mã đã lưu
  /// ([UserPreferencesModel.languageCode]); mã lạ -> Tiếng Việt.
  AppLanguage get language {
    return AppLanguage.values.firstWhere(
      (l) => l.code == _userPrefs.languageCode,
      orElse: () => AppLanguage.vi,
    );
  }

  /// Tải cài đặt đã lưu (nếu có) rồi báo cho UI vẽ lại.
  /// Gọi một lần trong main() trước khi app chạy.
  Future<void> loadPreferences() async {
    _userPrefs = await _prefsService.loadPreferences();
    _isLoaded = true;
    notifyListeners();
  }

  void _save() {
    _userPrefs.updatedAt = DateTime.now();
    _prefsService.savePreferences(_userPrefs);
    notifyListeners();
    final cb = onPreferencesChanged;
    if (cb != null) unawaited(cb().catchError((_) {}));
  }

  void applyCloudPreferences(Map<String, dynamic> map) {
    _userPrefs = UserPreferencesModel.fromMap(map);
    _prefsService.savePreferences(_userPrefs);
    notifyListeners();
  }

  void setTheme(String themeId) {
    if (!UserPreferencesModel.themeIds.contains(themeId)) return;
    _userPrefs.themeId = themeId;
    _save();
  }

  void setLanguage(String languageCode) {
    if (!UserPreferencesModel.languageCodes.contains(languageCode)) return;
    _userPrefs.languageCode = languageCode;
    _save();
  }

  /// Bật/tắt hiệu ứng kính mờ (glassmorphism) trên các thẻ.
  void setGlassmorphism(bool value) {
    _userPrefs.enableGlassmorphism = value;
    _save();
  }

  /// Bật/tắt hiệu ứng hạt khói bay trên màn hình.
  void setSmokeParticles(bool value) {
    _userPrefs.enableSmokeParticles = value;
    _save();
  }

  /// Bật/tắt hiệu ứng chữ lấp lánh (twinkling text).
  void setTwinklingText(bool value) {
    _userPrefs.enableTwinklingText = value;
    _save();
  }

  /// Bật/tắt pop-up hướng dẫn khi vào màn chính.
  void setShowGuidePopup(bool value) {
    _userPrefs.showGuidePopup = value;
    _save();
  }

  /// Bật/tắt lớp mặt bàn trên màn Trải bài.
  void setShowTable(bool value) {
    _userPrefs.showTable = value;
    _save();
  }

  /// Bật/tắt lớp khăn trải bàn trên màn Trải bài.
  void setShowCloth(bool value) {
    _userPrefs.showCloth = value;
    _save();
  }

  /// Bật/tắt lớp đồ decor trang trí trên màn Trải bài.
  void setShowDecor(bool value) {
    _userPrefs.showDecor = value;
    _save();
  }

  /// Đổi kiểu mặt bàn (một trong [UserPreferencesModel.tableStyles]).
  void setTableStyle(String style) {
    if (!UserPreferencesModel.tableStyles.contains(style)) return;
    _userPrefs.tableStyle = style;
    _save();
  }

  /// Đổi kiểu khăn trải bàn (một trong [UserPreferencesModel.clothStyles]).
  void setClothStyle(String style) {
    if (!UserPreferencesModel.clothStyles.contains(style)) return;
    _userPrefs.clothStyle = style;
    _save();
  }

  /// Đặt lại toàn bộ danh sách đồ decor đang hiển thị.
  /// Chỉ giữ món trong [UserPreferencesModel.decorOptions], bỏ trùng,
  /// tối đa [UserPreferencesModel.maxDecorItems] món.
  void setDecorItems(List<String> items) {
    final seen = <String>{};
    final clean = <String>[];
    for (final item in items) {
      if (UserPreferencesModel.decorOptions.contains(item) &&
          seen.add(item)) {
        clean.add(item);
      }
      if (clean.length == UserPreferencesModel.maxDecorItems) break;
    }
    _userPrefs.decorItems = clean;
    _save();
  }

  /// Bật/tắt một món decor: đang có thì gỡ, chưa có thì thêm
  /// (tối đa [UserPreferencesModel.maxDecorItems] món).
  void toggleDecorItem(String item) {
    if (!UserPreferencesModel.decorOptions.contains(item)) return;
    final items = List<String>.from(_userPrefs.decorItems);
    if (items.contains(item)) {
      items.remove(item);
    } else if (items.length < UserPreferencesModel.maxDecorItems) {
      items.add(item);
    }
    _userPrefs.decorItems = items;
    _save();
  }

  /// Đổi kiểu trải bài trên bàn: 'single' (1 hàng) hoặc 'multi' (nhiều hàng).
  void setSpreadMode(String mode) {
    if (mode != 'single' && mode != 'multi') return;
    _userPrefs.spreadMode = mode;
    _save();
  }
}
