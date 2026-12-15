import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

import 'app_platform.dart';
import 'update_installer_stub.dart'
    if (dart.library.io) 'update_installer_io.dart' as update_installer;

/// Số build do CI truyền vào lúc build bản native.
/// Bản dev / bản web không truyền nên mặc định là 0 và sẽ bỏ qua kiểm tra.
// ignore: constant_identifier_names
const int APP_BUILD = int.fromEnvironment('APP_BUILD', defaultValue: 0);

/// Phiên bản hiển thị do CI truyền vào lúc build bản native.
// ignore: constant_identifier_names
const String APP_VERSION =
    String.fromEnvironment('APP_VERSION', defaultValue: '1.0.0');

/// File mô tả bản mới nhất đính kèm trong GitHub Release.
const String updateManifestUrl =
    'https://github.com/Neito112/TarotDesk/releases/latest/download/update.json';

/// Tiến trình tải gói cập nhật trong app.
class UpdateDownloadProgress {
  const UpdateDownloadProgress({
    required this.receivedBytes,
    required this.totalBytes,
  });

  final int receivedBytes;
  final int? totalBytes;

  double? get fraction {
    final total = totalBytes;
    if (total == null || total <= 0) return null;
    return (receivedBytes / total).clamp(0, 1).toDouble();
  }
}

/// Lỗi tải/cài cập nhật để hiện trong app; không cài khi có lỗi này.
class UpdateInstallException implements Exception {
  const UpdateInstallException(this.message);

  final String message;

  @override
  String toString() => message;
}

class UpdateInfo {
  const UpdateInfo({
    required this.version,
    required this.build,
    required this.minBuild,
    required this.notes,
    required this.androidUrl,
    required this.androidSha256,
    required this.windowsUrl,
    required this.windowsSha256,
  });

  final String version;
  final int build;
  final int minBuild;
  final String notes;
  final String androidUrl;
  final String androidSha256;
  final String windowsUrl;
  final String windowsSha256;

  bool isNewerThan(int currentBuild) => build > currentBuild;

  String? sha256ForPlatform(TargetPlatform platform) {
    switch (platform) {
      case TargetPlatform.android:
        return androidSha256.isEmpty ? null : androidSha256;
      case TargetPlatform.windows:
        return windowsSha256.isEmpty ? null : windowsSha256;
      default:
        return null;
    }
  }

  bool isMandatoryFor(int currentBuild) => minBuild > currentBuild;

  String? urlForPlatform(TargetPlatform platform) {
    switch (platform) {
      case TargetPlatform.android:
        return androidUrl.isEmpty ? null : androidUrl;
      case TargetPlatform.windows:
        return windowsUrl.isEmpty ? null : windowsUrl;
      default:
        return null;
    }
  }
}

int? _asInt(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value.trim());
  return null;
}

String _asString(Object? value) => value is String ? value : '';

/// Phân tích nội dung update.json. Trả về null nếu JSON không hợp lệ.
UpdateInfo? parseUpdateManifest(String body) {
  try {
    final decoded = jsonDecode(body);
    if (decoded is! Map<String, dynamic>) return null;

    final build = _asInt(decoded['build']);
    if (build == null) return null;

    final android = decoded['android'];
    final windows = decoded['windows'];
    final androidMap =
        android is Map<String, dynamic> ? android : const <String, dynamic>{};
    final windowsMap =
        windows is Map<String, dynamic> ? windows : const <String, dynamic>{};

    return UpdateInfo(
      version: _asString(decoded['version']),
      build: build,
      minBuild: _asInt(decoded['min_build']) ?? 0,
      notes: _asString(decoded['notes']),
      androidUrl: _asString(androidMap['url']),
      androidSha256: _asString(androidMap['sha256']),
      windowsUrl: _asString(windowsMap['url']),
      windowsSha256: _asString(windowsMap['sha256']),
    );
  } catch (_) {
    return null;
  }
}

/// Kiểm tra bản mới trên GitHub Releases.
///
/// Chỉ chạy trên bản native có số build thật. Mọi lỗi mạng hoặc JSON
/// đều trả về null để không bao giờ làm gián đoạn việc dùng app.
/// Web không tự cập nhật; chỉ Android/Windows native mới tải và cài trong app.
bool get supportsInAppUpdate =>
    supportsInAppUpdatePlatformFor(
        isWeb: kIsWeb,
        platform: defaultTargetPlatform,
      ) &&
      update_installer.isNativeUpdateSupported;

bool get isAndroidUpdatePlatform =>
    currentAppRuntimePlatform == AppRuntimePlatform.android;

bool get isWindowsUpdatePlatform =>
    currentAppRuntimePlatform == AppRuntimePlatform.windows;

bool sha256Matches(List<int> bytes, String expectedSha256) =>
    sha256.convert(bytes).toString() == expectedSha256.trim().toLowerCase();

/// Tải gói đúng nền tảng ngay trong app, kiểm SHA-256 rồi mới cài.
/// Android mở trình cài hệ thống; Windows chạy installer im lặng, đóng app
/// và installer mở lại app sau khi thay file xong.
Future<void> downloadAndInstallUpdate(
  UpdateInfo info, {
  void Function(UpdateDownloadProgress progress)? onProgress,
}) async {
  if (!supportsInAppUpdate) {
    throw const UpdateInstallException(
      'Cập nhật trong ứng dụng chỉ hỗ trợ Android và Windows.',
    );
  }
  final platform = defaultTargetPlatform;
  final urlText = info.urlForPlatform(platform);
  final expectedSha256 = info.sha256ForPlatform(platform);
  if (urlText == null || expectedSha256 == null) {
    throw const UpdateInstallException(
      'Bản cập nhật thiếu liên kết tải hoặc mã SHA-256 cho nền tảng này.',
    );
  }
  final uri = Uri.tryParse(urlText);
  if (uri == null || uri.scheme != 'https') {
    throw const UpdateInstallException('Liên kết cập nhật không hợp lệ.');
  }
  if (expectedSha256.trim().length != 64) {
    throw const UpdateInstallException(
      'Mã SHA-256 trong update.json không hợp lệ.',
    );
  }
  final fileName = uri.pathSegments.isEmpty
      ? (isAndroidUpdatePlatform
          ? 'TarotDesk-Android.apk'
          : 'TarotDesk-Windows-Setup.exe')
      : uri.pathSegments.last;
  final lowerName = fileName.toLowerCase();
  if ((isAndroidUpdatePlatform && !lowerName.endsWith('.apk')) ||
      (isWindowsUpdatePlatform && !lowerName.endsWith('.exe'))) {
    throw const UpdateInstallException(
      'File cập nhật không đúng định dạng cho nền tảng này.',
    );
  }
  try {
    final path = await update_installer.downloadUpdatePackage(
      url: uri,
      fileName: fileName,
      expectedSha256: expectedSha256,
      onProgress: (received, total) => onProgress?.call(
        UpdateDownloadProgress(
          receivedBytes: received,
          totalBytes: total,
        ),
      ),
    );
    await update_installer.installUpdatePackage(path);
  } on update_installer.UpdateInstallException catch (error) {
    throw UpdateInstallException(error.message);
  }
}

Future<UpdateInfo?> checkForUpdate({
  int currentBuild = APP_BUILD,
  bool isWeb = kIsWeb,
  TargetPlatform? platform,
  http.Client? client,
  Uri? manifestUri,
}) async {
  if (isWeb || currentBuild <= 0) return null;

  final targetPlatform = platform ?? defaultTargetPlatform;
  if (targetPlatform != TargetPlatform.android &&
      targetPlatform != TargetPlatform.windows) {
    return null;
  }

  try {
    final uri = manifestUri ?? Uri.parse(updateManifestUrl);
    final response = client == null
        ? await http.get(uri).timeout(const Duration(seconds: 8))
        : await client.get(uri).timeout(const Duration(seconds: 8));
    if (response.statusCode != 200) return null;

    final info = parseUpdateManifest(response.body);
    if (info == null || !info.isNewerThan(currentBuild)) return null;
    if (info.urlForPlatform(targetPlatform) == null) return null;
    return info;
  } catch (_) {
    return null;
  }
}
