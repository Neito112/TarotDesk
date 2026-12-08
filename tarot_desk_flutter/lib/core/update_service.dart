import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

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
