import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarot_desk_flutter/main.dart';
import 'package:tarot_desk_flutter/presentation/screens/book_store_screen.dart';

void main() {
  test('gate khoi sprite nhe, nen go sau giao dien toan app', () {
    final smoke = File('lib/presentation/widgets/smoke_particle_effect.dart')
        .readAsStringSync();
    final mainSource = File('lib/main.dart').readAsStringSync();
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final home = File('lib/presentation/screens/home_screen.dart')
        .readAsStringSync();
    final card = File('lib/presentation/widgets/tarot_card_image.dart')
        .readAsStringSync();
    // Ngan sach hieu nang khoi: 7 sprite, 300 buoc/120 giay (2.5/giay),
    // transform/opacity/rotation, raster cache, dung khi tab an.
    expect(mainSource, contains('precacheImage')); for(final a in ['assets/images/tarotdesk_logo_cutout.webp','assets/images/table_bare_wood.webp','assets/images/m16.jpg','assets/images/s03.jpg']){expect(File(a).existsSync(),isTrue);} expect(smoke, contains('kSmokeSpriteCount = 18'));
    expect(smoke, contains('kSmokePhaseSteps = 300'));
    expect(smoke, contains('kSmokeLoopSeconds = 120'));
    expect(smoke, contains('Transform.translate'));
    expect(smoke, contains('Transform.rotate'));
    expect(smoke, contains('Opacity('));
    expect(smoke, contains('RepaintBoundary'));
    expect(smoke, contains('AppLifecycleState.hidden'));
    expect(smoke, contains('Stack(children: [smoke, widget.child])'));
    expect(smoke, contains('table_bare_wood.webp'));
    expect(smoke, contains('tarot_main_background.jpg')); expect(smoke, contains('_SmokeLayer')); expect(smoke, isNot(contains('_primary'))); expect(home, isNot(contains('DecorationImage'))); expect(File('lib/presentation/widgets/glass_panel.dart').readAsStringSync(), isNot(contains('BackdropFilter(')));
    // Cam fragment shader tung pixel va video decode trong khoi.
    expect(smoke, isNot(contains('FragmentProgram')));
    expect(smoke, isNot(contains('mist.frag')));
    expect(smoke, isNot(contains('CustomPaint')));
    expect(pubspec, isNot(contains('shaders:')));
    expect(pubspec, isNot(contains('mist.frag')));
    expect(
      File('lib/presentation/widgets/shaders/mist.frag').existsSync(),
      isFalse,
    );
    // Nen go + khoi toan cuc sau moi man, scaffold trong suot.
    expect(mainSource, contains('AppSmokeBackground'));
    expect(mainSource,
        contains('scaffoldBackgroundColor: Colors.transparent'));
    expect(mainSource, isNot(contains('SmokeParticleEffect(')));
    // Ra toan bo man hinh: cam scaffold nen phang theme.
    final screens = Directory('lib/presentation/screens')
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'));
    expect(screens.length, greaterThanOrEqualTo(14));
    final flatScaffold =
        RegExp(r'return Scaffold\(\s*backgroundColor: theme');
    for (final screen in screens) {
      expect(flatScaffold.hasMatch(screen.readAsStringSync()), isFalse,
          reason: screen.path);
    }
    // Trang chu: nen go lo, logo co du phong, la dong goi khong den.
    expect(home, isNot(contains('table_bare_wood.webp')));
    expect(home, isNot(contains('withOpacity(isDesktop ? 0.82')));
    expect(home, contains('errorBuilder'));
    expect(card, contains('assets/images/'));
    expect(card, isNot(contains('color: Colors.black'))); expect(card, contains('_assetFromName')); expect(File('lib/core/theme/app_theme.dart').readAsStringSync(), contains('cardBackgroundColor: Color(0xE6'));
  });

  testWidgets('app khoi dong desktop', (tester) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(const TarotDeskApp());
    await tester.pump(const Duration(milliseconds: 800));
    expect(find.byType(MaterialApp), findsOneWidget);
  });

  test('gate loi nghiem trong admin X bia lich su cai dat', () { final admin = File('lib/presentation/screens/admin_screen.dart').readAsStringSync(); expect(admin, contains('if (!context.read<AuthProvider>().isAdmin) return;')); final store = File('lib/presentation/screens/book_store_screen.dart').readAsStringSync(); for (final k in ['store.addBook', 'store.editBook', 'store.stock', 'store.visible', 'store.hidden', 'store.orders', 'store.noOrders', 'store.orderCode', 'store.price', 'store.coverUrl', 'store.previewUrl', 'store.description', 'store.save']) { expect(store, contains(k), reason: k); } expect(store, isNot(contains('?? key;'))); final reading = File('lib/presentation/screens/new_reading_screen.dart').readAsStringSync(); expect(reading, contains('onTap: () => _collectStageCard(fromClose: true)')); expect(reading, isNot(contains('onTap: () => _deleteStageCard(activeCard)'))); final history = File('lib/presentation/screens/history_screen.dart').readAsStringSync(); expect(history, contains('history.startReading')); expect(history, contains("tarotPush(context, '/reading/new')")); final cardImg = File('lib/presentation/widgets/tarot_card_image.dart').readAsStringSync(); expect(cardImg, contains('majors')); expect(cardImg, contains('LinearGradient')); final settingsSrc = File('lib/presentation/screens/settings_screen.dart').readAsStringSync(); expect(settingsSrc, contains('maxWidth: 840')); expect(settingsSrc, contains('_sectionGap = 12')); }); testWidgets('app khoi dong dien thoai', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(const TarotDeskApp());
    await tester.pump(const Duration(milliseconds: 800));
    expect(find.byType(MaterialApp), findsOneWidget);
  });

  test('storeVisible doc cot active cua D1: an roi hien lai duoc', () {
    // Admin GET tra active 0/1, khong co visible.
    expect(storeVisible({'active': 0}), isFalse);
    expect(storeVisible({'active': 1}), isTrue);
    expect(storeVisible({'active': false}), isFalse);
    expect(storeVisible({'visible': false, 'active': 1}), isFalse);
    expect(storeVisible({}), isTrue);
    // Toggle an -> hien: trang thai sau khi an phai dao nguoc duoc.
    final hidden = {'active': 0};
    expect(!storeVisible(hidden), isTrue);
  });
}
