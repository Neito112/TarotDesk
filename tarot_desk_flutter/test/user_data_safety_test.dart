import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tarot_desk_flutter/core/card_image_store.dart';
import 'package:tarot_desk_flutter/data/datasources/cloud_content.dart';
import 'package:tarot_desk_flutter/data/datasources/cloud_sync_service.dart';
import 'package:tarot_desk_flutter/data/datasources/database_helper.dart';
import 'package:tarot_desk_flutter/data/datasources/tarotdesk_api_service.dart';
import 'package:tarot_desk_flutter/data/models/tarot_card.dart';
import 'package:tarot_desk_flutter/data/models/tarot_deck.dart';
import 'package:tarot_desk_flutter/data/models/tarot_reading.dart';
import 'package:tarot_desk_flutter/logic/auth_provider.dart';
import 'package:tarot_desk_flutter/logic/auto_sync.dart';
import 'package:tarot_desk_flutter/logic/reading_provider.dart';
import 'package:tarot_desk_flutter/presentation/widgets/tarot_card_image.dart';

/// Tài khoản giả: khóa phiên chính là sub.
class _FakeAuth extends AuthProvider {
  _FakeAuth(this.sub);
  final String sub;
  @override
  String? get sessionToken => sub;
  @override
  TarotdeskUser? get user =>
      TarotdeskUser(sub: sub, email: '$sub@example.com', name: sub, picture: '');
}

/// Máy chủ giả: mỗi tài khoản một gói JSON, như Worker thật.
class _FakeCloud {
  final Map<String, String> records = {};
  int saves = 0;
  bool offline = false;

  late final TarotdeskApiService api =
      TarotdeskApiService(client: MockClient((request) async {
    if (offline) throw http.ClientException('offline');
    if (request.url.path != '/data') return http.Response('{}', 404);
    final sub = request.headers['Authorization']!.replaceFirst('Bearer ', '');
    if (request.method == 'POST') {
      saves++;
      records[sub] = utf8.decode(request.bodyBytes);
      return http.Response('{"ok":true}', 200);
    }
    return http.Response.bytes(utf8.encode(records[sub] ?? '{}'), 200);
  }));

  Map<String, dynamic> data(String sub) =>
      jsonDecode(records[sub] ?? '{}') as Map<String, dynamic>;
}

final _db = DatabaseHelper.instance;

Future<Database> _newDevice() => databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: DatabaseHelper.schemaVersion,
        singleInstance: false,
        onCreate: DatabaseHelper.createSchema,
        onUpgrade: DatabaseHelper.upgradeSchema,
      ),
    );

void _use(Database device, {String? as}) {
  DatabaseHelper.useDatabase(device);
  _db.ownerSub = as;
}

Future<CloudSyncResult> _sync(_FakeCloud cloud, Database device, String sub) {
  _use(device, as: sub);
  return CloudSyncService(_FakeAuth(sub), api: cloud.api).syncContent();
}

TarotCardModel _card(String name, {String image = '', String? meaning}) =>
    TarotCardModel(
        deckId: 0,
        name: name,
        meaning: meaning ?? 'nghĩa $name',
        imagePath: image);

Future<int> _addDeck(String name, List<TarotCardModel> cards) =>
    _db.insertFullDeckWithCards(
        TarotDeckModel(name: name, createdDate: DateTime.now()), cards);

Future<void> _saveReading(String title, List<TarotCardModel> cards,
    List<bool> reversed, int deckId) async {
  final provider = ReadingProvider()..startManualReading(title);
  for (var i = 0; i < cards.length; i++) {
    provider.addCardToReading(cards[i], isReversed: reversed[i]);
  }
  await provider.saveCurrentReading(deckId: deckId, deckName: 'Bộ thử');
}

Future<List<String>> _titles() async =>
    (await _db.getReadings()).map((r) => r.name).toList()..sort();

Future<Uint8List> _png(int width, int height, [Color color = Colors.teal]) async {
  final recorder = ui.PictureRecorder();
  Canvas(recorder).drawRect(
      Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
      Paint()..color = color);
  final image = await recorder.endRecording().toImage(width, height);
  return (await image.toByteData(format: ui.ImageByteFormat.png))!
      .buffer
      .asUint8List();
}

void main() {
  sqfliteFfiInit();
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    _db.ownerSub = null;
    _db.onUserDataChanged = null;
    DatabaseHelper.useDatabase(null);
  });

  group('Lịch sử', () {
    test('lá hiện đúng thứ tự đã rút, chiều ngược đi đúng lá', () async {
      _use(await _newDevice());
      final cards = await _db.getCardsByDeckId(1);
      final ids = [cards[49].id!, cards[2].id!, cards[20].id!];
      expect((await _db.getCardsByIds(ids)).map((c) => c.id), ids);

      // Lượt lưu kiểu cũ (chỉ có id), một lá đã bị xóa khỏi bảng.
      await _db.insertReading(TarotReadingModel(
        deckId: 1,
        name: 'cũ',
        date: DateTime.now(),
        cardIds: [ids[0], 99999, ids[1]],
        isReversedList: const [false, false, true],
      ));
      final drawn = await _db.getDrawnCards((await _db.getReadings()).single);
      expect(drawn.cards.map((c) => c.id), [ids[0], ids[1]]);
      expect(drawn.reversed, [false, true]);
    });

    test('xóa bộ bài không làm mất lá trong lịch sử', () async {
      _use(await _newDevice());
      final deckId = await _addDeck('Của tôi', [_card('A'), _card('B')]);
      final cards = await _db.getCardsByDeckId(deckId);
      await _db.insertReading(TarotReadingModel(
        deckId: deckId,
        name: 'cũ',
        date: DateTime.now(),
        cardIds: [cards[1].id!, cards[0].id!],
        isReversedList: const [true, false],
      ));
      await _saveReading('mới', cards, [false, true], deckId);
      await _db.deleteDeck(deckId);
      for (final reading in await _db.getReadings()) {
        final drawn = await _db.getDrawnCards(reading);
        final isOld = reading.name == 'cũ';
        expect(drawn.cards.map((c) => c.name), isOld ? ['B', 'A'] : ['A', 'B']);
        expect(drawn.reversed, isOld ? [true, false] : [false, true]);
      }
    });
  });

  group('Đồng bộ', () {
    test('lượt mới sau lần đầu vẫn lên tài khoản và sang máy khác', () async {
      final cloud = _FakeCloud();
      final phone = await _newDevice(), pc = await _newDevice();
      _use(phone, as: 'an');
      final base = await _db.getCardsByDeckId(1);
      await _saveReading('một', [base[49], base[2]], [true, false], 1);
      await _sync(cloud, phone, 'an');
      await _sync(cloud, pc, 'an');

      // Trước đây dừng ở đây: hai bên đều có dữ liệu thì không gửi nữa.
      _use(phone, as: 'an');
      await _saveReading('hai', [base[5]], [false], 1);
      await _sync(cloud, phone, 'an');
      _use(pc, as: 'an');
      final deckId = await _addDeck('Của tôi', [_card('A'), _card('B')]);
      await _saveReading(
          'ba', await _db.getCardsByDeckId(deckId), [false, true], deckId);
      await _sync(cloud, pc, 'an');
      await _sync(cloud, phone, 'an');

      for (final device in [phone, pc]) {
        _use(device, as: 'an');
        expect(await _titles(), ['ba', 'hai', 'một']);
        expect((await _db.getDecks()).map((d) => d.name).toSet(),
            {'Bộ bài cơ bản', 'Của tôi'});
        final one = (await _db.getReadings()).firstWhere((r) => r.name == 'một');
        final drawn = await _db.getDrawnCards(one);
        expect(drawn.cards.map((c) => c.name), [base[49].name, base[2].name]);
        expect(drawn.cards.map((c) => c.meaning),
            [base[49].meaning, base[2].meaning]);
        expect(drawn.reversed, [true, false]);
        expect(one.deckName, 'Bộ thử');
      }
      expect((await phone.query('TarotCards')).length, 80);
      expect((await pc.query('TarotCards')).length, 80);
    });

    test('không có gì mới thì không gửi lại, máy nào cũng vậy', () async {
      final cloud = _FakeCloud();
      final phone = await _newDevice(), pc = await _newDevice();
      _use(pc, as: 'an');
      await _addDeck('PC', [_card('X'), _card('X'), _card('Y')]);
      _use(phone, as: 'an');
      final deckId = await _addDeck('Phone', [_card('A')]);
      await _db.insertCard(TarotCardModel(
          deckId: deckId, name: 'B', meaning: 'b', imagePath: ''));
      await _saveReading('một', await _db.getCardsByDeckId(deckId),
          [true, false], deckId);
      await _sync(cloud, phone, 'an');
      await _sync(cloud, pc, 'an');
      await _sync(cloud, phone, 'an');
      final saves = cloud.saves;
      for (var i = 0; i < 2; i++) {
        for (final device in [phone, pc]) {
          final result = await _sync(cloud, device, 'an');
          expect(result.uploaded, isFalse);
          expect(result.localChanged, isFalse);
        }
      }
      expect(cloud.saves, saves);
      expect((await pc.query('TarotCards')).length, 78 + 3 + 2);
    });

    test('đổi tên bộ, đổi tên lá, sửa nghĩa: bản sửa sau thắng, không nhân đôi',
        () async {
      final cloud = _FakeCloud();
      final phone = await _newDevice(), pc = await _newDevice();
      _use(phone, as: 'an');
      final deckId = await _addDeck('Tên cũ', [_card('A'), _card('B')]);
      await _sync(cloud, phone, 'an');
      await _sync(cloud, pc, 'an');

      await Future<void>.delayed(const Duration(milliseconds: 5));
      _use(phone, as: 'an');
      final deck = (await _db.getDecks()).firstWhere((d) => d.id == deckId);
      await _db.updateDeck(TarotDeckModel(
          id: deckId, name: 'Tên mới', createdDate: deck.createdDate));
      final a = (await _db.getCardsByDeckId(deckId)).first;
      await _db.updateCard(TarotCardModel(
          id: a.id, deckId: deckId, name: 'A2', meaning: 'mới', imagePath: ''));
      await _sync(cloud, phone, 'an');
      await _sync(cloud, pc, 'an');

      _use(pc, as: 'an');
      final own =
          (await _db.getDecks()).where((d) => d.name != 'Bộ bài cơ bản');
      expect(own.map((d) => d.name), ['Tên mới']);
      final cards = await _db.getCardsByDeckId(own.single.id!);
      expect(cards.map((c) => c.name), ['A2', 'B']);
      expect(cards.first.meaning, 'mới');
    });

    test('mục đã xóa không hiện lại, máy khác vẫn giữ bản của nó', () async {
      final cloud = _FakeCloud();
      final phone = await _newDevice(), pc = await _newDevice();
      _use(phone, as: 'an');
      final deckId = await _addDeck('Bỏ', [_card('A')]);
      await _saveReading(
          'bỏ', await _db.getCardsByDeckId(deckId), [false], deckId);
      await _sync(cloud, phone, 'an');
      await _sync(cloud, pc, 'an');

      _use(phone, as: 'an');
      await _db.deleteReading((await _db.getReadings()).single.id!);
      await _db.deleteDeck(deckId);
      await _sync(cloud, phone, 'an');
      await _sync(cloud, pc, 'an');
      await _sync(cloud, phone, 'an');

      _use(phone, as: 'an');
      expect(await _titles(), isEmpty);
      expect(await _db.getDecks(), hasLength(1));
      expect(cloud.data('an')['readings'], isEmpty);
      expect(cloud.data('an')['decks'], hasLength(1));
      _use(pc, as: 'an');
      expect(await _titles(), ['bỏ']);
      expect(await _db.getDecks(), hasLength(2));
    });

    test('hai tài khoản trên một máy không trộn dữ liệu', () async {
      final cloud = _FakeCloud();
      final device = await _newDevice();
      _use(device);
      await _saveReading('lúc là khách', [_card('A')], [false], 1);
      await _sync(cloud, device, 'an');
      await _saveReading('của An', [_card('A')], [false], 1);
      await _sync(cloud, device, 'an');

      _use(device, as: 'binh');
      expect(await _titles(), isEmpty);
      await _saveReading('của Bình', [_card('A')], [false], 1);
      await _sync(cloud, device, 'binh');
      expect(cloud.data('binh')['readings'], hasLength(1));
      await _sync(cloud, device, 'an');
      expect(cloud.data('an')['readings'], hasLength(2));
      expect(await _titles(), ['của An', 'lúc là khách']);

      // Đăng xuất không làm mất gì trong máy.
      _use(device);
      expect(await _titles(), hasLength(3));
    });

    test('gói do app bản cũ gửi lên: nhập đủ, bù phần app cũ làm rơi', () async {
      final cloud = _FakeCloud();
      final round = {
        'question': 'q',
        'date': '2026-12-01T10:00:00.000',
        'cards': [_card('A').toMap()],
        'is_reversed': [true],
      };
      cloud.records['an'] = jsonEncode({
        'version': 1,
        'decks': [
          {'id': 9, 'name': 'Của tôi', 'created_date': '2026-12-01T09:00:00.123456'},
        ],
        'cards': [
          {'id': 70, 'deck_id': 9, 'name': 'A', 'meaning': 'a', 'image_path': 'blob:http://x/1'},
          {'id': 71, 'deck_id': 9, 'name': 'B', 'meaning': 'b', 'image_path': ''},
        ],
        'readings': [
          {
            'deck_id': 9, 'name': 'cũ', 'date': '2026-12-01T10:00:00.654321',
            'card_ids': '[71,70]', 'is_reversed_list': '[true,false]',
          },
          {
            'deck_id': 9, 'name': 'nhiều lượt', 'date': '2026-12-02T10:00:00.000',
            'card_ids': '[70]', 'is_reversed_list': '[false]',
            'deck_name': 'Của tôi', 'rounds_json': jsonEncode([round]),
          },
        ],
        'preferences': {'theme': 'x', 'updatedAt': '2026-12-01T00:00:00.000'},
      });
      final device = await _newDevice();
      // Máy từng tải bằng app cũ: có lượt này nhưng mất các lượt xáo.
      _use(device, as: 'an');
      await _db.insertReading(TarotReadingModel(
        deckId: 0,
        name: 'nhiều lượt',
        date: DateTime.parse('2026-12-02T10:00:00.000'),
        cardIds: const [],
        isReversedList: const [],
      ));
      await _sync(cloud, device, 'an');

      final readings = {for (final r in await _db.getReadings()) r.name: r};
      final drawn = await _db.getDrawnCards(readings['cũ']!);
      expect(drawn.cards.map((c) => c.name), ['B', 'A']);
      expect(drawn.reversed, [true, false]);
      expect(readings['nhiều lượt']!.rounds.single.cards.single.meaning,
          'nghĩa A');
      expect(readings['nhiều lượt']!.deckName, 'Của tôi');
      final data = cloud.data('an');
      expect(data['preferences'], containsPair('theme', 'x'));
      expect(data['readings'], hasLength(2));

      // App bản cũ vẫn đọc được gói mới.
      for (final raw in data['readings'] as List) {
        expect(TarotReadingModel.fromMap(Map<String, dynamic>.from(raw)).name,
            isNotEmpty);
      }
      for (final raw in data['cards'] as List) {
        TarotCardModel.fromMap(Map<String, dynamic>.from(raw));
      }
    });

    test('mất mạng không mất gì, lần sau gửi đủ', () async {
      final cloud = _FakeCloud()..offline = true;
      final device = await _newDevice();
      _use(device, as: 'an');
      await _saveReading('một', [_card('A')], [false], 1);
      await expectLater(_sync(cloud, device, 'an'),
          throwsA(isA<TarotdeskApiException>()));
      cloud.offline = false;
      await _sync(cloud, device, 'an');
      expect(cloud.data('an')['readings'], hasLength(1));
    });

    test('gói vẫn nhỏ khi có rất nhiều lượt trải bài', () async {
      final cloud = _FakeCloud();
      final device = await _newDevice();
      _use(device, as: 'an');
      final base = await _db.getCardsByDeckId(1);
      for (var i = 0; i < 600; i++) {
        await _db.insertReading(TarotReadingModel(
          deckId: 1,
          name: 'lượt $i',
          date: DateTime(2026, 1, 1).add(Duration(hours: i)),
          cardIds: [for (var k = 0; k < 5; k++) base[(i + k) % 78].id!],
          isReversedList: List.filled(5, false),
          cardsSnapshot: [for (var k = 0; k < 5; k++) base[(i + k) % 78]],
        ));
      }
      await _sync(cloud, device, 'an');
      expect(cloud.data('an')['readings'], hasLength(600));
      expect(utf8.encode(cloud.records['an']!).length,
          lessThan(CloudContent.maxPayloadBytes ~/ 1.5));
    });
  });

  group('Ảnh lá tự thêm', () {
    test('thu nhỏ, lưu vào DB, sang máy khác vẫn có', () async {
      final cloud = _FakeCloud();
      final phone = await _newDevice(), pc = await _newDevice();
      _use(phone, as: 'an');
      final path = await CardImageStore.save(await _png(2000, 3000));
      expect(path, startsWith('userimg:'));
      final key = path.substring('userimg:'.length);
      final full = (await _db.getCardImage(key))!;
      final frame = await (await ui.instantiateImageCodec(full)).getNextFrame();
      expect([frame.image.width, frame.image.height], [600, 900]);
      final deckId = await _addDeck('Có ảnh', [_card('A', image: path)]);
      await _saveReading(
          'một', await _db.getCardsByDeckId(deckId), [false], deckId);
      await _sync(cloud, phone, 'an');
      await _sync(cloud, pc, 'an');

      _use(pc, as: 'an');
      final deck = (await _db.getDecks()).firstWhere((d) => d.name == 'Có ảnh');
      expect((await _db.getCardsByDeckId(deck.id!)).single.imagePath, path);
      expect((await _db.getReadings()).single.firstCard!.imagePath, path);
      expect(await _db.getCardImage(key), isNotNull);
      // Máy có bản nhỏ không ghi đè bản nét của máy gốc.
      await _sync(cloud, phone, 'an');
      expect(await _db.getCardImage(key), full);
    });

    test('ảnh quá nhiều thì bớt ảnh, chữ và lượt trải vẫn đi đủ', () async {
      final cloud = _FakeCloud();
      final device = await _newDevice();
      _use(device, as: 'an');
      final cards = <TarotCardModel>[];
      for (var i = 0; i < 12; i++) {
        final key = 'k${i.toString().padLeft(2, '0')}';
        final bytes = Uint8List(200000)..fillRange(0, 200000, i);
        await _db.saveCardImage(key, bytes, bytes);
        cards.add(_card('L$i', image: 'userimg:$key'));
      }
      await _addDeck('Nặng', cards);
      await _sync(cloud, device, 'an');
      final images = cloud.data('an')['images'] as Map;
      expect(images.length, inInclusiveRange(4, 7));
      expect(utf8.encode(cloud.records['an']!).length,
          lessThanOrEqualTo(CloudContent.maxPayloadBytes));
      expect(cloud.data('an')['cards'], hasLength(78 + 12));
      expect((await _sync(cloud, device, 'an')).uploaded, isFalse);
    });

    test('cứu ảnh lưu kiểu cũ khi tệp còn trên máy', () async {
      final dir = await Directory.systemTemp.createTemp('tarot');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/anh.png');
      await file.writeAsBytes(await _png(50, 80));
      _use(await _newDevice());
      final deckId = await _addDeck('Cũ', [
        _card('A', image: file.path),
        _card('B', image: '${dir.path}/da-mat.png'),
        _card('C', image: r'C:\Users\an\mat.png'),
      ]);
      expect(await _db.getCardsWithFileImages(), hasLength(3));
      await CardImageStore.rescueFileImages();
      final cards = await _db.getCardsByDeckId(deckId);
      expect(cards[0].imagePath, startsWith('userimg:'));
      expect(cards[1].imagePath, '${dir.path}/da-mat.png');
    });

    testWidgets('lá có ảnh riêng hiện ảnh đó, không bị thay bằng lá cơ bản',
        (tester) async {
      late String path;
      await tester.runAsync(() async {
        _use(await _newDevice());
        path = await CardImageStore.save(await _png(100, 160));
      });
      await tester.pumpWidget(MaterialApp(
          home: TarotCardImage(card: _card('Chàng Khờ', image: path))));
      await tester.pump();
      expect(tester.widget<Image>(find.byType(Image)).image,
          isA<MemoryImage>());
    });
  });

  test('nâng DB v6 lên v7: giữ nguyên dữ liệu, chạy lại không lỗi', () async {
    final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath,
        options: OpenDatabaseOptions(singleInstance: false));
    await db.execute('CREATE TABLE TarotDecks (id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, created_date TEXT NOT NULL)');
    await db.execute('CREATE TABLE TarotCards (id INTEGER PRIMARY KEY AUTOINCREMENT, deck_id INTEGER NOT NULL, name TEXT NOT NULL, meaning TEXT NOT NULL, image_path TEXT NOT NULL)');
    await db.execute('CREATE TABLE TarotReadings (id INTEGER PRIMARY KEY AUTOINCREMENT, deck_id INTEGER NOT NULL, name TEXT NOT NULL, date TEXT NOT NULL, card_ids TEXT NOT NULL, is_reversed_list TEXT, deck_key TEXT, deck_name TEXT, cards_json TEXT, rounds_json TEXT)');
    await db.insert('TarotDecks', {'name': 'Bộ bài cơ bản', 'created_date': '2026-11-01T00:00:00.000'});
    for (final name in ['A', 'A', 'B']) {
      await db.insert('TarotCards', {'deck_id': 1, 'name': name, 'meaning': 'm', 'image_path': ''});
    }
    await db.insert('TarotReadings', {'deck_id': 1, 'name': 'cũ', 'date': '2026-12-01T00:00:00.000', 'card_ids': '[3,1]', 'is_reversed_list': '[true,false]'});
    await DatabaseHelper.upgradeSchema(db, 6, 7);
    await DatabaseHelper.upgradeSchema(db, 6, 7);
    expect((await db.query('TarotCards')).map((c) => c['sync_id']), ['A', 'A#2', 'B']);
    final cloud = _FakeCloud();
    await _sync(cloud, db, 'an');
    final drawn = await _db.getDrawnCards((await _db.getReadings()).single);
    expect(drawn.cards.map((c) => c.name), ['B', 'A']);
    expect(cloud.data('an')['readings'], hasLength(1));
  });

  testWidgets('đổi dữ liệu thì tự đồng bộ một lần, lỗi thì thử lại',
      (tester) async {
    var runs = 0;
    var fail = false;
    var loggedIn = false;
    final auto = AutoSync(
      canSync: () => loggedIn,
      sync: () async {
        runs++;
        if (fail) throw StateError('mất mạng');
      },
    );
    auto.requestSoon();
    await tester.pump(const Duration(seconds: 5));
    expect(runs, 0, reason: 'khách không đồng bộ');
    loggedIn = true;
    auto.requestSoon();
    auto.requestSoon();
    await tester.pump(const Duration(seconds: 3));
    expect(runs, 1);
    fail = true;
    auto.requestSoon();
    await tester.pump(const Duration(seconds: 3));
    expect(runs, 2);
    fail = false;
    await tester.pump(const Duration(seconds: 31));
    expect(runs, 3);
    await tester.pump(const Duration(hours: 1));
    expect(runs, 3);
  });

  test('mọi thao tác của người dùng đều báo có thay đổi', () async {
    _use(await _newDevice());
    var changes = 0;
    _db.onUserDataChanged = () => changes++;
    final deckId = await _addDeck('X', [_card('A')]);
    final card = (await _db.getCardsByDeckId(deckId)).single;
    await _db.updateCard(card);
    await _db.insertCard(TarotCardModel(
        deckId: deckId, name: 'B', meaning: '', imagePath: ''));
    await _saveReading('một', [card], [false], deckId);
    await _db.deleteReading((await _db.getReadings()).single.id!);
    await _db.deleteDeck(deckId);
    expect(changes, 6);
  });
}
