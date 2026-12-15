import 'package:flutter/foundation.dart';

/// Nơi duy nhất quyết định app đang chạy ở nền tảng nào.
///
/// Quy tắc tải/cập nhật:
/// - Web: chưa cài app nên hiện menu tải Android/Windows.
/// - Native Android/Windows: đã cài rồi, ẩn menu tải; cập nhật qua
///   kiểm tra phiên bản mới ngay trong app.
/// - Native khác: cũng đã cài rồi nên ẩn menu tải.
enum AppRuntimePlatform { web, android, windows, otherNative }

AppRuntimePlatform resolveAppRuntimePlatform({
  required bool isWeb,
  required TargetPlatform platform,
}) {
  // Trên web, defaultTargetPlatform vẫn có thể là Android/Windows theo
  // trình duyệt/thiết bị, nên isWeb phải thắng trước.
  if (isWeb) return AppRuntimePlatform.web;
  return switch (platform) {
    TargetPlatform.android => AppRuntimePlatform.android,
    TargetPlatform.windows => AppRuntimePlatform.windows,
    _ => AppRuntimePlatform.otherNative,
  };
}

bool shouldShowAppDownloadMenuFor({
  required bool isWeb,
  required TargetPlatform platform,
}) =>
    resolveAppRuntimePlatform(isWeb: isWeb, platform: platform) ==
    AppRuntimePlatform.web;

bool supportsInAppUpdatePlatformFor({
  required bool isWeb,
  required TargetPlatform platform,
}) {
  final runtime = resolveAppRuntimePlatform(isWeb: isWeb, platform: platform);
  return runtime == AppRuntimePlatform.android ||
      runtime == AppRuntimePlatform.windows;
}

AppRuntimePlatform get currentAppRuntimePlatform =>
    resolveAppRuntimePlatform(isWeb: kIsWeb, platform: defaultTargetPlatform);

bool get shouldShowAppDownloadMenu =>
    currentAppRuntimePlatform == AppRuntimePlatform.web;

bool get isNativeInstalledApp =>
    currentAppRuntimePlatform != AppRuntimePlatform.web;
