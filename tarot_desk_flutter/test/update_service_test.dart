import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarot_desk_flutter/core/update_service.dart';

void main() {
  const manifest = '''
{
  "version": "1.0.0",
  "build": 301,
  "min_build": 201,
  "notes": "Bản thử mới",
  "android": {
    "url": "https://example.com/TarotDesk-Android.apk",
    "sha256": "aaa111"
  },
  "windows": {
    "url": "https://example.com/TarotDesk-Windows.zip",
    "sha256": "bbb222"
  }
}
''';

  group('parseUpdateManifest', () {
    test('đọc đủ version, build, min_build, notes và URL theo nền tảng', () {
      final info = parseUpdateManifest(manifest);

      expect(info, isNotNull);
      expect(info!.version, '1.0.0');
      expect(info.build, 301);
      expect(info.minBuild, 201);
      expect(info.notes, 'Bản thử mới');
      expect(info.androidUrl, 'https://example.com/TarotDesk-Android.apk');
      expect(info.androidSha256, 'aaa111');
      expect(info.windowsUrl, 'https://example.com/TarotDesk-Windows.zip');
      expect(info.windowsSha256, 'bbb222');
      expect(
        info.urlForPlatform(TargetPlatform.android),
        'https://example.com/TarotDesk-Android.apk',
      );
      expect(
        info.urlForPlatform(TargetPlatform.windows),
        'https://example.com/TarotDesk-Windows.zip',
      );
      expect(info.urlForPlatform(TargetPlatform.macOS), isNull);
    });

    test('JSON hỏng hoặc thiếu build thì trả null', () {
      expect(parseUpdateManifest('không phải json'), isNull);
      expect(parseUpdateManifest('{"version": "1.0.0"}'), isNull);
      expect(parseUpdateManifest('[]'), isNull);
    });
  });

  group('so sánh build', () {
    final info = parseUpdateManifest(manifest)!;

    test('build trong manifest lớn hơn thì là bản mới', () {
      expect(info.isNewerThan(201), isTrue);
    });

    test('build bằng nhau thì không phải bản mới', () {
      expect(info.isNewerThan(301), isFalse);
    });

    test('build trong manifest nhỏ hơn thì không phải bản mới', () {
      expect(info.isNewerThan(401), isFalse);
    });

    test('min_build lớn hơn build hiện tại thì bắt buộc cập nhật', () {
      expect(info.isMandatoryFor(101), isTrue);
      expect(info.isMandatoryFor(201), isFalse);
      expect(info.isMandatoryFor(301), isFalse);
    });
  });

  group('cập nhật trong app', () {
    final info = parseUpdateManifest(manifest)!;

    test('lấy SHA-256 đúng nền tảng', () {
      expect(info.sha256ForPlatform(TargetPlatform.android), 'aaa111');
      expect(info.sha256ForPlatform(TargetPlatform.windows), 'bbb222');
      expect(info.sha256ForPlatform(TargetPlatform.iOS), isNull);
    });

    test('kiểm SHA-256 khớp và lệch', () {
      const abcSha =
          'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad';
      expect(sha256Matches('abc'.codeUnits, abcSha), isTrue);
      expect(sha256Matches('abc'.codeUnits, abcSha.toUpperCase()), isTrue);
      expect(sha256Matches('abd'.codeUnits, abcSha), isFalse);
    });

    test('tiến trình tải tính phần trăm', () {
      const progress =
          UpdateDownloadProgress(receivedBytes: 25, totalBytes: 100);
      expect(progress.fraction, 0.25);
      const unknown =
          UpdateDownloadProgress(receivedBytes: 25, totalBytes: null);
      expect(unknown.fraction, isNull);
    });

    test('máy chạy test không tự cài như Android/Windows', () async {
      expect(supportsInAppUpdate, isFalse);
      await expectLater(
        downloadAndInstallUpdate(info),
        throwsA(isA<UpdateInstallException>()),
      );
    });
  });

  test('bản web không kiểm tra cập nhật', () async {
    expect(await checkForUpdate(currentBuild: 201, isWeb: true), isNull);
    expect(await checkForUpdate(currentBuild: 0, isWeb: false), isNull);
  });
}
