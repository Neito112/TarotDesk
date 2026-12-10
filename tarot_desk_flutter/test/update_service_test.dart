import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:tarot_desk_flutter/core/update_prompt_gate.dart';
import 'package:tarot_desk_flutter/presentation/widgets/update_prompt_host.dart';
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
  group('UpdatePromptGate', () {
    UpdateInfo info(int build) => UpdateInfo(
          version: '1.0.1',
          build: build,
          minBuild: 0,
          notes: '',
          androidUrl: 'https://example.com/TarotDesk-Android.apk',
          windowsUrl: 'https://example.com/TarotDesk-Windows.zip',
        );

    test('không hiện khi đang trải bài, hiện khi rời về trang chủ', () {
      final gate = UpdatePromptGate();
      expect(gate.offer(info(1901), '/reading/new'), isNull);
      expect(gate.pending?.build, 1901);
      expect(gate.takePendingIfSafe('/reading/new'), isNull);
      expect(gate.takePendingIfSafe('/history/detail/abc'), isNull);
      expect(gate.takePendingIfSafe('/')?.build, 1901);
      expect(gate.pending, isNull);
    });

    test('chỉ hiện ở màn an toàn và khi không có hộp thoại đè', () {
      for (final path in [
        '/reading/new',
        '/history/detail/1',
        '/deck/detail/1/view',
        '/deck/edit-card/1/2',
        '/man-la',
      ]) {
        expect(UpdatePromptGate.isSafeRoute(path), isFalse, reason: path);
      }
      for (final path in ['/', '/deck', '/history', '/book', '/settings']) {
        expect(UpdatePromptGate.isSafeRoute(path), isTrue, reason: path);
      }
      final gate = UpdatePromptGate();
      expect(
        gate.offer(info(1901), '/', hasBlockingRouteOnTop: true),
        isNull,
      );
      expect(
        gate.takePendingIfSafe('/', hasBlockingRouteOnTop: true),
        isNull,
      );
      expect(gate.takePendingIfSafe('/settings')?.build, 1901);
    });

    test('đã hiện một bản thì không nhắc lại trong cùng phiên', () {
      final gate = UpdatePromptGate();
      final first = gate.offer(info(1901), '/');
      expect(first?.build, 1901);
      gate.markShowing(first!);
      gate.markClosed();
      expect(gate.offer(info(1901), '/'), isNull);
      expect(gate.offer(info(1902), '/')?.build, 1902);
    });

    test('kiểm tra định kỳ mỗi 45 phút', () {
      expect(
        UpdatePromptGate().checkInterval,
        const Duration(minutes: 45),
      );
    });
  });

  group('UpdatePromptHost', () {
    UpdateInfo info() => const UpdateInfo(
          version: '1.0.1',
          build: 1901,
          minBuild: 0,
          notes: 'Bản thử nghiệm',
          androidUrl: 'https://example.com/TarotDesk-Android.apk',
          windowsUrl: 'https://example.com/TarotDesk-Windows.zip',
        );

    for (final width in [360.0, 390.0]) {
      testWidgets(
        'bản mới lúc trải bài không hiện, rời màn hiện vừa $width px',
        (tester) async {
          tester.view.physicalSize = Size(width, 800);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          final path = ValueNotifier<String>('/reading/new');
          addTearDown(path.dispose);
          var checks = 0;
          await tester.pumpWidget(
            MaterialApp(
              home: UpdatePromptHost(
                currentPath: () => path.value,
                routeChanges: path,
                gate: UpdatePromptGate(
                  startupDelay: const Duration(milliseconds: 10),
                ),
                checker: () async {
                  checks++;
                  return info();
                },
                child: const Scaffold(body: Text('Màn trải bài')),
              ),
            ),
          );
          await tester.pump(const Duration(milliseconds: 20));
          await tester.pump();
          expect(checks, 1);
          expect(find.text('Có bản mới'), findsNothing);

          path.value = '/';
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 300));
          expect(find.text('Có bản mới'), findsOneWidget);
          final rect = tester.getRect(find.byType(AlertDialog));
          expect(rect.width, lessThanOrEqualTo(width - 32));
          expect(rect.center.dx, closeTo(width / 2, 1));
          expect(rect.left, greaterThanOrEqualTo(16));
          expect(rect.right, lessThanOrEqualTo(width - 16));

          await tester.tap(find.text('Để sau'));
          await tester.pumpAndSettle();
          expect(find.text('Có bản mới'), findsNothing);
          await tester.pumpWidget(const SizedBox());
        },
      );
    }

    testWidgets('kiểm tra lại định kỳ khi app đang mở', (tester) async {
      final path = ValueNotifier<String>('/reading/new');
      addTearDown(path.dispose);
      var checks = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: UpdatePromptHost(
            currentPath: () => path.value,
            routeChanges: path,
            gate: UpdatePromptGate(
              startupDelay: const Duration(milliseconds: 10),
              checkInterval: const Duration(milliseconds: 50),
            ),
            checker: () async {
              checks++;
              return info();
            },
            child: const Scaffold(body: Text('Màn trải bài')),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 130));
      await tester.pump();
      expect(checks, greaterThanOrEqualTo(3));
      expect(find.text('Có bản mới'), findsNothing);
      path.value = '/settings';
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Có bản mới'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });
  });
}
group('UpdatePromptGate', () {
    UpdateInfo info(int build) => UpdateInfo(
          version: '1.0.1',
          build: build,
          minBuild: 0,
          notes: '',
          androidUrl: 'https://example.com/TarotDesk-Android.apk',
          windowsUrl: 'https://example.com/TarotDesk-Windows.zip',
        );

    test('không hiện khi đang trải bài, hiện khi rời về trang chủ', () {
      final gate = UpdatePromptGate();
      expect(gate.offer(info(1901), '/reading/new'), isNull);
      expect(gate.pending?.build, 1901);
      expect(gate.takePendingIfSafe('/reading/new'), isNull);
      expect(gate.takePendingIfSafe('/history/detail/abc'), isNull);
      expect(gate.takePendingIfSafe('/')?.build, 1901);
      expect(gate.pending, isNull);
    });

    test('chỉ hiện ở màn an toàn và khi không có hộp thoại đè', () {
      for (final path in [
        '/reading/new',
        '/history/detail/1',
        '/deck/detail/1/view',
        '/deck/edit-card/1/2',
        '/man-la',
      ]) {
        expect(UpdatePromptGate.isSafeRoute(path), isFalse, reason: path);
      }
      for (final path in ['/', '/deck', '/history', '/book', '/settings']) {
        expect(UpdatePromptGate.isSafeRoute(path), isTrue, reason: path);
      }
      final gate = UpdatePromptGate();
      expect(
        gate.offer(info(1901), '/', hasBlockingRouteOnTop: true),
        isNull,
      );
      expect(
        gate.takePendingIfSafe('/', hasBlockingRouteOnTop: true),
        isNull,
      );
      expect(gate.takePendingIfSafe('/settings')?.build, 1901);
    });

    test('đã hiện một bản thì không nhắc lại trong cùng phiên', () {
      final gate = UpdatePromptGate();
      final first = gate.offer(info(1901), '/');
      expect(first?.build, 1901);
      gate.markShowing(first!);
      gate.markClosed();
      expect(gate.offer(info(1901), '/'), isNull);
      expect(gate.offer(info(1902), '/')?.build, 1902);
    });

    test('kiểm tra định kỳ mỗi 45 phút', () {
      expect(
        UpdatePromptGate().checkInterval,
        const Duration(minutes: 45),
      );
    });
  });

  group('UpdatePromptHost', () {
    UpdateInfo info() => const UpdateInfo(
          version: '1.0.1',
          build: 1901,
          minBuild: 0,
          notes: 'Bản thử nghiệm',
          androidUrl: 'https://example.com/TarotDesk-Android.apk',
          windowsUrl: 'https://example.com/TarotDesk-Windows.zip',
        );

    for (final width in [360.0, 390.0]) {
      testWidgets(
        'bản mới lúc trải bài không hiện, rời màn hiện vừa $width px',
        (tester) async {
          tester.view.physicalSize = Size(width, 800);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          final path = ValueNotifier<String>('/reading/new');
          addTearDown(path.dispose);
          var checks = 0;
          await tester.pumpWidget(
            MaterialApp(
              home: UpdatePromptHost(
                currentPath: () => path.value,
                routeChanges: path,
                gate: UpdatePromptGate(
                  startupDelay: const Duration(milliseconds: 10),
                ),
                checker: () async {
                  checks++;
                  return info();
                },
                child: const Scaffold(body: Text('Màn trải bài')),
              ),
            ),
          );
          await tester.pump(const Duration(milliseconds: 20));
          await tester.pump();
          expect(checks, 1);
          expect(find.text('Có bản mới'), findsNothing);

          path.value = '/';
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 300));
          expect(find.text('Có bản mới'), findsOneWidget);
          final rect = tester.getRect(find.byType(AlertDialog));
          expect(rect.width, lessThanOrEqualTo(width - 32));
          expect(rect.center.dx, closeTo(width / 2, 1));
          expect(rect.left, greaterThanOrEqualTo(16));
          expect(rect.right, lessThanOrEqualTo(width - 16));

          await tester.tap(find.text('Để sau'));
          await tester.pumpAndSettle();
          expect(find.text('Có bản mới'), findsNothing);
          await tester.pumpWidget(const SizedBox());
        },
      );
    }

    testWidgets('kiểm tra lại định kỳ khi app đang mở', (tester) async {
      final path = ValueNotifier<String>('/reading/new');
      addTearDown(path.dispose);
      var checks = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: UpdatePromptHost(
            currentPath: () => path.value,
            routeChanges: path,
            gate: UpdatePromptGate(
              startupDelay: const Duration(milliseconds: 10),
              checkInterval: const Duration(milliseconds: 50),
            ),
            checker: () async {
              checks++;
              return info();
            },
            child: const Scaffold(body: Text('Màn trải bài')),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 130));
      await tester.pump();
      expect(checks, greaterThanOrEqualTo(3));
      expect(find.text('Có bản mới'), findsNothing);
      path.value = '/settings';
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Có bản mới'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });
  });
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
group('UpdatePromptGate', () {
    UpdateInfo info(int build) => UpdateInfo(
          version: '1.0.1',
          build: build,
          minBuild: 0,
          notes: '',
          androidUrl: 'https://example.com/TarotDesk-Android.apk',
          windowsUrl: 'https://example.com/TarotDesk-Windows.zip',
        );

    test('không hiện khi đang trải bài, hiện khi rời về trang chủ', () {
      final gate = UpdatePromptGate();
      expect(gate.offer(info(1901), '/reading/new'), isNull);
      expect(gate.pending?.build, 1901);
      expect(gate.takePendingIfSafe('/reading/new'), isNull);
      expect(gate.takePendingIfSafe('/history/detail/abc'), isNull);
      expect(gate.takePendingIfSafe('/')?.build, 1901);
      expect(gate.pending, isNull);
    });

    test('chỉ hiện ở màn an toàn và khi không có hộp thoại đè', () {
      for (final path in [
        '/reading/new',
        '/history/detail/1',
        '/deck/detail/1/view',
        '/deck/edit-card/1/2',
        '/man-la',
      ]) {
        expect(UpdatePromptGate.isSafeRoute(path), isFalse, reason: path);
      }
      for (final path in ['/', '/deck', '/history', '/book', '/settings']) {
        expect(UpdatePromptGate.isSafeRoute(path), isTrue, reason: path);
      }
      final gate = UpdatePromptGate();
      expect(
        gate.offer(info(1901), '/', hasBlockingRouteOnTop: true),
        isNull,
      );
      expect(
        gate.takePendingIfSafe('/', hasBlockingRouteOnTop: true),
        isNull,
      );
      expect(gate.takePendingIfSafe('/settings')?.build, 1901);
    });

    test('đã hiện một bản thì không nhắc lại trong cùng phiên', () {
      final gate = UpdatePromptGate();
      final first = gate.offer(info(1901), '/');
      expect(first?.build, 1901);
      gate.markShowing(first!);
      gate.markClosed();
      expect(gate.offer(info(1901), '/'), isNull);
      expect(gate.offer(info(1902), '/')?.build, 1902);
    });

    test('kiểm tra định kỳ mỗi 45 phút', () {
      expect(
        UpdatePromptGate().checkInterval,
        const Duration(minutes: 45),
      );
    });
  });

  group('UpdatePromptHost', () {
    UpdateInfo info() => const UpdateInfo(
          version: '1.0.1',
          build: 1901,
          minBuild: 0,
          notes: 'Bản thử nghiệm',
          androidUrl: 'https://example.com/TarotDesk-Android.apk',
          windowsUrl: 'https://example.com/TarotDesk-Windows.zip',
        );

    for (final width in [360.0, 390.0]) {
      testWidgets(
        'bản mới lúc trải bài không hiện, rời màn hiện vừa $width px',
        (tester) async {
          tester.view.physicalSize = Size(width, 800);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          final path = ValueNotifier<String>('/reading/new');
          addTearDown(path.dispose);
          var checks = 0;
          await tester.pumpWidget(
            MaterialApp(
              home: UpdatePromptHost(
                currentPath: () => path.value,
                routeChanges: path,
                gate: UpdatePromptGate(
                  startupDelay: const Duration(milliseconds: 10),
                ),
                checker: () async {
                  checks++;
                  return info();
                },
                child: const Scaffold(body: Text('Màn trải bài')),
              ),
            ),
          );
          await tester.pump(const Duration(milliseconds: 20));
          await tester.pump();
          expect(checks, 1);
          expect(find.text('Có bản mới'), findsNothing);

          path.value = '/';
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 300));
          expect(find.text('Có bản mới'), findsOneWidget);
          final rect = tester.getRect(find.byType(AlertDialog));
          expect(rect.width, lessThanOrEqualTo(width - 32));
          expect(rect.center.dx, closeTo(width / 2, 1));
          expect(rect.left, greaterThanOrEqualTo(16));
          expect(rect.right, lessThanOrEqualTo(width - 16));

          await tester.tap(find.text('Để sau'));
          await tester.pumpAndSettle();
          expect(find.text('Có bản mới'), findsNothing);
          await tester.pumpWidget(const SizedBox());
        },
      );
    }

    testWidgets('kiểm tra lại định kỳ khi app đang mở', (tester) async {
      final path = ValueNotifier<String>('/reading/new');
      addTearDown(path.dispose);
      var checks = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: UpdatePromptHost(
            currentPath: () => path.value,
            routeChanges: path,
            gate: UpdatePromptGate(
              startupDelay: const Duration(milliseconds: 10),
              checkInterval: const Duration(milliseconds: 50),
            ),
            checker: () async {
              checks++;
              return info();
            },
            child: const Scaffold(body: Text('Màn trải bài')),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 130));
      await tester.pump();
      expect(checks, greaterThanOrEqualTo(3));
      expect(find.text('Có bản mới'), findsNothing);
      path.value = '/settings';
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Có bản mới'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });
  });
}
