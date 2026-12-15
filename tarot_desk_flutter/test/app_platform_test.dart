import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarot_desk_flutter/core/app_platform.dart';

void main() {
  group('menu tải app', () {
    test('chỉ web mới hiện, kể cả web trên Android/Windows', () {
      expect(
        shouldShowAppDownloadMenuFor(
          isWeb: true,
          platform: TargetPlatform.android,
        ),
        isTrue,
      );
      expect(
        shouldShowAppDownloadMenuFor(
          isWeb: true,
          platform: TargetPlatform.windows,
        ),
        isTrue,
      );
    });

    test('native Android/Windows đã cài nên ẩn menu tải', () {
      expect(
        shouldShowAppDownloadMenuFor(
          isWeb: false,
          platform: TargetPlatform.android,
        ),
        isFalse,
      );
      expect(
        shouldShowAppDownloadMenuFor(
          isWeb: false,
          platform: TargetPlatform.windows,
        ),
        isFalse,
      );
      expect(
        shouldShowAppDownloadMenuFor(
          isWeb: false,
          platform: TargetPlatform.macOS,
        ),
        isFalse,
      );
    });
  });

  group('cập nhật trong app', () {
    test('chỉ native Android/Windows', () {
      expect(
        supportsInAppUpdatePlatformFor(
          isWeb: false,
          platform: TargetPlatform.android,
        ),
        isTrue,
      );
      expect(
        supportsInAppUpdatePlatformFor(
          isWeb: false,
          platform: TargetPlatform.windows,
        ),
        isTrue,
      );
      expect(
        supportsInAppUpdatePlatformFor(
          isWeb: true,
          platform: TargetPlatform.android,
        ),
        isFalse,
      );
      expect(
        supportsInAppUpdatePlatformFor(
          isWeb: false,
          platform: TargetPlatform.macOS,
        ),
        isFalse,
      );
    });
  });
}
