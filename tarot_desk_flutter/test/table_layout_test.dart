import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tarot_desk_flutter/core/constants/tarot_card_meanings.dart';
import 'package:tarot_desk_flutter/data/models/tarot_card.dart';
import 'package:tarot_desk_flutter/data/models/tarot_deck.dart';
import 'package:tarot_desk_flutter/logic/auth_provider.dart';
import 'package:tarot_desk_flutter/logic/deck_provider.dart';
import 'package:tarot_desk_flutter/logic/reading_provider.dart';
import 'package:tarot_desk_flutter/logic/settings_provider.dart';
import 'package:tarot_desk_flutter/logic/shared_deck.dart';
import 'package:tarot_desk_flutter/presentation/screens/home_screen.dart';
import 'package:tarot_desk_flutter/presentation/screens/new_reading_screen.dart';
import 'package:tarot_desk_flutter/presentation/widgets/table_kit.dart';
// ignore: depend_on_referenced_packages
import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart';

/// Trang chủ và màn trải bài, layout v19. Muốn xem ảnh từng cỡ màn thì chạy:
///   TAROT_SHOTS=/tmp/anh flutter test test/table_layout_test.dart
final _shots = Platform.environment['TAROT_SHOTS'];

final _cards = [
  for (final e in defaultTarotMeanings.entries)
    TarotCardModel(
      id: defaultTarotMeanings.keys.toList().indexOf(e.key) + 1,
      deckId: 1,
      name: e.value['name']!,
      meaning: '${e.value['keywords_up']}\n\n${e.value['upright_general']}\n\n'
          'Tình cảm: ${e.value['upright_love']}\n\n'
          'Công việc: ${e.value['upright_career']}\n\n'
          'Ngược: ${e.value['reversed_general']}',
      imagePath: 'assets/images/${e.key}.jpg',
    ),
];

/// Đóng màn sau mỗi bài.
Future<void> _close(WidgetTester t) => t.pumpWidget(const SizedBox());

class _Decks extends DeckProvider {
  @override
  final List<TarotDeckModel> decks = [
    for (var i = 1; i <= 2; i++)
      TarotDeckModel(id: i, name: 'Bộ $i', createdDate: DateTime(2026, 1, i)),
  ];
  @override
  late TarotDeckModel? selectedDeck = decks.first;
  @override
  String? selectedSharedKey;
  @override
  List<TarotCardModel> get currentDeckCards => _cards;
  @override
  Future<void> fetchDecks() async {}
  @override
  void selectDeck(TarotDeckModel deck) {
    selectedDeck = deck;
    selectedSharedKey = null;
    notifyListeners();
  }

  @override
  Future<void> selectSharedDeck(
      {required String deckKey,
      required TarotDeckModel deck,
      required List<TarotCardModel> cards}) async {
    selectedDeck = deck;
    selectedSharedKey = deckKey;
  }
}

class _Reading extends ReadingProvider {
  @override
  Future<void> fetchReadingsHistory() async {}
}

class _Harness {
  final reading = _Reading();
  final decks = _Decks();
  final settings = SettingsProvider();
  final key = GlobalKey();

  Future<void> open(WidgetTester t, Size size,
      {String? cloth, Widget screen = const NewReadingScreen()}) async {
    SharedPreferences.setMockInitialValues({
      'tarotdesk_user_preferences': '{"show_guide_popup":false}',
    });
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    if (cloth != null) settings.userPrefs.clothStyle = cloth;
    settings.userPrefs.enableSmokeParticles = false;
    // Bộ bài giả chỉ dùng ở trang chủ; màn trải bài sẽ gọi dịch lá thật.
    if (screen is NewReadingScreen) decks.selectedDeck = null;
    await t.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: settings),
        ChangeNotifierProvider<DeckProvider>.value(value: decks),
        ChangeNotifierProvider(create: (_) => AuthProvider()),
        ChangeNotifierProvider<ReadingProvider>.value(value: reading),
      ],
      child: RepaintBoundary(
        key: key,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: ThemeData(brightness: Brightness.dark),
          home: Material(color: Colors.black, child: screen),
        ),
      ),
    ));
    await settle(t);
  }

  Future<void> draw(WidgetTester t, int n) async {
    for (final c in _cards.skip(reading.drawnCards.length).take(n)) {
      reading.addCardToReading(c);
    }
    await settle(t);
  }

  /// Chờ ảnh giải mã xong và hoạt ảnh bay (800ms) đáp xuống.
  Future<void> settle(WidgetTester t) async {
    await t.pump();
    await t.runAsync(() => Future.delayed(const Duration(milliseconds: 250)));
    for (var i = 0; i < 12; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> shot(WidgetTester t, String name) async {
    if (_shots == null) return;
    await t.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 500));
    });
    await t.pump(const Duration(milliseconds: 50));
    await t.runAsync(() async {
      final b = key.currentContext!.findRenderObject() as RenderRepaintBoundary;
      final img = await b.toImage();
      final png = await img.toByteData(format: ui.ImageByteFormat.png);
      File('$_shots/$name.png')
        ..createSync(recursive: true)
        ..writeAsBytesSync(png!.buffer.asUint8List());
    });
  }
}

Finder get _trayCards =>
    find.byWidgetPredicate((w) => w is CardFrame && w.small);
Finder get _stageCard =>
    find.byWidgetPredicate((w) => w is CardFrame && !w.small);

void main() {
  setUpAll(() async {
    WebViewPlatform.instance = _NoWebView();
    for (final (family, files) in [
      (
        kTableFont,
        ['Regular', 'SemiBold', 'Italic']
            .map((s) => 'assets/fonts/NotoSerif-$s.ttf')
      ),
      ('MaterialIcons', ['fonts/MaterialIcons-Regular.otf']),
    ]) {
      final loader = FontLoader(family);
      for (final f in files) {
        loader.addFont(rootBundle.load(f));
      }
      await loader.load();
    }
  });

  const sizes = {
    'pc-1440': Size(1440, 900),
    'pc-1920': Size(1920, 1080),
    'pc-1280-thap': Size(1280, 620),
    'tablet-768': Size(768, 1024),
    'phone-390': Size(390, 844),
    'phone-360': Size(360, 640),
    'phone-ngang': Size(844, 390),
  };
  for (final e in sizes.entries) {
    testWidgets('${e.key}: trống, 6 lá, 30 lá đều không tràn', (t) async {
      final h = _Harness();
      await h.open(t, e.value);
      expect(_trayCards, findsNothing);
      await h.shot(t, '${e.key}-0-trong');
      await h.draw(t, 6);
      expect(_trayCards, findsWidgets, reason: 'lá đã rút nằm trong khay');
      expect(_stageCard, findsNothing);
      await h.shot(t, '${e.key}-1-khay');
      await t.tap(_trayCards.first);
      await h.settle(t);
      expect(_stageCard, findsOneWidget);
      await h.shot(t, '${e.key}-2-doc');
      await h.draw(t, 24);
      await h.shot(t, '${e.key}-3-30la');
      expect(t.takeException(), isNull);
      await _close(t);
    });
  }

  for (final e in sizes.entries) {
    testWidgets('trang chủ ${e.key} không tràn', (t) async {
      final h = _Harness();
      await h.open(t, e.value, screen: const HomeScreen());
      expect(_stageCard, findsOneWidget);
      await h.shot(t, 'chu-${e.key}');
      expect(t.takeException(), isNull);
      await _close(t);
    });
  }

  testWidgets('kéo ngang ở trang chủ thì đổi bộ bài', (t) async {
    final h = _Harness();
    await h.open(t, const Size(390, 844), screen: const HomeScreen());
    await t.fling(_stageCard, const Offset(-220, 0), 900);
    await h.settle(t);
    expect(h.decks.selectedDeck!.name, 'Bộ 2');
    await t.fling(_stageCard, const Offset(220, 0), 900);
    await h.settle(t);
    expect(h.decks.selectedDeck!.name, 'Bộ 1');
    await _close(t);
  });

  test('vòng đổi bộ đi qua cả bộ trong máy và bộ chung', () async {
    final decks = _Decks();
    final shared = [
      {
        'id': 'chung-1',
        'deck': {'name': 'Bộ chung', 'created_date': '2026-01-01'},
        'cards': <Map<String, dynamic>>[]
      },
    ];
    final seen = <String>[];
    for (var i = 0; i < 3; i++) {
      await selectNeighbourDeck(decks, shared, 1);
      seen.add(decks.selectedDeck!.name);
    }
    expect(seen, ['Bộ 2', 'Bộ chung', 'Bộ 1']);
    await selectNeighbourDeck(decks, shared, -1);
    expect(decks.selectedSharedKey, 'chung-1');
  });

  testWidgets('cỡ lá trong khay đúng cỡ đã chốt', (t) async {
    for (final (size, min) in [
      (const Size(1440, 900), 176.0),
      (const Size(1920, 1080), 205.0),
      (const Size(768, 1024), 140.0),
      (const Size(390, 844), 128.0),
    ]) {
      final h = _Harness();
      await h.open(t, size);
      await h.draw(t, 30);
      expect(t.getSize(_trayCards.first).height, greaterThanOrEqualTo(min),
          reason: '$size');
      await _close(t);
    }
  });

  testWidgets('đổi lá, bỏ lá, xáo lại, mở lượt cũ, xóa hết', (t) async {
    final h = _Harness();
    await h.open(t, const Size(1440, 900));
    await h.draw(t, 3);
    await t.tap(_trayCards.at(1));
    await h.settle(t);
    expect(t.widget<CardFrame>(_stageCard).card.name, _cards[1].name);
    expect(_trayCards, findsNWidgets(2), reason: 'lá trên bàn rời khay');

    // Đổi sang lá khác: lá cũ về khay, không mất lá nào.
    await t.tap(_trayCards.first);
    await h.settle(t);
    expect(t.widget<CardFrame>(_stageCard).card.name, _cards[0].name);
    expect(_trayCards, findsNWidgets(2));

    // Chạm lá trên bàn thì thu về khay.
    await t.tap(_stageCard);
    await h.settle(t);
    expect(_stageCard, findsNothing);
    expect(_trayCards, findsNWidgets(3));

    // × trong khay bỏ đúng lá đó.
    await t.tap(find.byType(CornerX).first);
    await h.settle(t);
    expect(h.reading.drawnCards.map((c) => c.name),
        [_cards[1].name, _cards[2].name]);

    await t.tap(find.text('Xáo lại'));
    await h.settle(t);
    expect(h.reading.drawnCards, isEmpty);
    await t.sendKeyEvent(LogicalKeyboardKey.escape); // đóng bảng chọn lá
    await h.settle(t);
    await h.shot(t, 'pc-1440-4-luot-cu');
    await t.tap(find.textContaining('• 2'));
    await h.settle(t);
    expect(h.reading.drawnCards, hasLength(2));
    await t.tap(find.text('Xóa hết'));
    await h.settle(t);
    expect(h.reading.drawnCards, isEmpty);
    expect(_trayCards, findsNothing);
    await _close(t);
  });

  testWidgets('cảnh cũ người dùng đã chọn vẫn dùng được', (t) async {
    final h = _Harness();
    await h.open(t, const Size(1440, 900), cloth: 'Nhung Xanh Ngọc');
    await h.draw(t, 6);
    await t.tap(_trayCards.first);
    await h.settle(t);
    await h.shot(t, 'pc-1440-5-canh-cu');
    await _close(t);
  });
}

/// Trình phát nhạc cần WebView, trong bài kiểm chỉ cần nó đứng yên.
class _NoWebView extends WebViewPlatform {
  @override
  PlatformWebViewController createPlatformWebViewController(
          PlatformWebViewControllerCreationParams params) =>
      _Controller(params);
  @override
  PlatformNavigationDelegate createPlatformNavigationDelegate(
          PlatformNavigationDelegateCreationParams params) =>
      _Navigation(params);
  @override
  PlatformWebViewWidget createPlatformWebViewWidget(
          PlatformWebViewWidgetCreationParams params) =>
      _View(params);
}

class _Controller
    with MockPlatformInterfaceMixin
    implements PlatformWebViewController {
  _Controller(this.params);
  @override
  final PlatformWebViewControllerCreationParams params;
  @override
  dynamic noSuchMethod(Invocation i) => i.memberName == #loadHtmlString
      ? Completer<void>().future // trang nhạc không bao giờ tải xong
      : Future<void>.value();
}

class _Navigation
    with MockPlatformInterfaceMixin
    implements PlatformNavigationDelegate {
  _Navigation(this.params);
  @override
  final PlatformNavigationDelegateCreationParams params;
  @override
  dynamic noSuchMethod(Invocation i) => Future<void>.value();
}

class _View extends PlatformWebViewWidget {
  _View(super.params) : super.implementation();
  @override
  Widget build(BuildContext context) => const SizedBox();
}
