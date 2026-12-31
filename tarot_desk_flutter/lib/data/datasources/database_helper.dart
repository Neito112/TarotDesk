import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';
import '../../core/constants/tarot_card_meanings.dart';
import '../models/tarot_card.dart';
import '../models/tarot_deck.dart';
import '../models/tarot_reading.dart';
import 'db_init_stub.dart' if (dart.library.html) 'db_init_web.dart';

class DatabaseHelper {
  static final DatabaseHelper instance = DatabaseHelper._init();
  static Database? _database;

  DatabaseHelper._init();

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDB('tarot_desk.db');
    return _database!;
  }

  Future<Database> _initDB(String filePath) async {
    if (kIsWeb) {
      // Web: dùng sqflite_common_ffi_web (khởi tạo qua conditional import)
      initializeDatabaseFactory();
      return await openDatabase(
        filePath,
        version: schemaVersion,
        onCreate: createSchema,
        onUpgrade: upgradeSchema,
      );
    }

    // Desktop/Mobile: dùng sqflite_common_ffi
    if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    }

    String path;
    try {
      final dbPath = await getDatabasesPath();
      path = join(dbPath, filePath);
    } catch (_) {
      path = inMemoryDatabasePath;
    }

    return await openDatabase(
      path,
      version: schemaVersion,
      onCreate: createSchema,
      onUpgrade: upgradeSchema,
    );
  }

  /// Phiên bản cấu trúc DB. v7 thêm: `owner` (tài khoản sở hữu),
  /// `updated_at`, `sync_id` để đồng bộ hai chiều, bảng CardImages
  /// (ảnh lá người dùng tự thêm) và SyncDeleted (dấu đã xóa).
  static const int schemaVersion = 7;

  /// Tên bộ bài có sẵn — là khóa dữ liệu, không phải chữ hiển thị.
  static const String baseDeckName = 'Bộ bài cơ bản';

  /// Google `sub` của người đang đăng nhập, null khi là khách.
  /// Dòng mới ghi mang chủ này; khi đã đăng nhập chỉ thấy dòng của
  /// mình và dòng chưa có chủ, nên hai tài khoản dùng chung một máy
  /// không trộn dữ liệu của nhau.
  String? ownerSub;

  /// Gọi sau mỗi lần người dùng thêm, sửa, xóa bộ bài, lá bài hay
  /// lượt trải bài. main.dart nối vào đây để đưa thay đổi lên tài
  /// khoản. Dữ liệu do chính việc đồng bộ ghi vào thì không gọi.
  void Function()? onUserDataChanged;

  Future<T> _userWrite<T>(Future<T> Function(Database db) write) async {
    final result = await write(await database);
    onUserDataChanged?.call();
    return result;
  }

  @visibleForTesting
  static void useDatabase(Database? db) => _database = db;

  /// Thêm cột nếu chưa có. Phải chạy lại được: người dùng có thể
  /// quay về bản app cũ (hạ số phiên bản DB) rồi lên lại bản này.
  static Future<void> _addColumn(
      DatabaseExecutor db, String table, String column, String type) async {
    final info = await db.rawQuery('PRAGMA table_info($table)');
    if (info.any((c) => c['name'] == column)) return;
    await db.execute('ALTER TABLE $table ADD COLUMN $column $type');
  }

  /// Nâng cấp CHỈ thêm cột và bảng, không bao giờ xóa dữ liệu.
  static Future<void> upgradeSchema(
      Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 6) {
      for (final c in const ['deck_key', 'deck_name', 'cards_json', 'rounds_json']) {
        await _addColumn(db, 'TarotReadings', c, 'TEXT');
      }
    }
    if (oldVersion < 7) {
      await _addColumn(db, 'TarotDecks', 'owner', 'TEXT');
      await _addColumn(db, 'TarotDecks', 'updated_at', 'TEXT');
      await _addColumn(db, 'TarotCards', 'sync_id', 'TEXT');
      await _addColumn(db, 'TarotCards', 'updated_at', 'TEXT');
      await _addColumn(db, 'TarotReadings', 'owner', 'TEXT');
      await _createSyncTables(db);
      await _fillMissingSyncIds(db);
    }
  }

  static Future<void> _createSyncTables(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS CardImages (
        image_key TEXT PRIMARY KEY,
        full_data BLOB NOT NULL,
        small_data BLOB NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS SyncDeleted (
        kind TEXT NOT NULL,
        item_key TEXT NOT NULL,
        owner TEXT,
        deleted_at TEXT NOT NULL,
        PRIMARY KEY (kind, item_key)
      )
    ''');
  }

  /// `sync_id` nhận ra cùng một lá trên các máy, kể cả sau khi đổi
  /// tên. Lá cũ chưa có thì lấy chính tên lá (giống cách ghép theo
  /// tên trước đây); trùng tên trong một bộ thì thêm số thứ tự.
  static Future<void> _fillMissingSyncIds(DatabaseExecutor db) async {
    final rows = await db.query('TarotCards',
        columns: ['id', 'deck_id', 'name', 'sync_id'], orderBy: 'id');
    final used = <String>{
      for (final r in rows)
        if (r['sync_id'] != null) '${r['deck_id']}|${r['sync_id']}',
    };
    for (final r in rows) {
      if (r['sync_id'] != null) continue;
      final syncId = _uniqueSyncId('${r['name']}',
          (candidate) => !used.add('${r['deck_id']}|$candidate'));
      await db.update('TarotCards', {'sync_id': syncId},
          where: 'id = ?', whereArgs: [r['id']]);
    }
  }

  static String _uniqueSyncId(String name, bool Function(String) taken) {
    if (!taken(name)) return name;
    var n = 2;
    while (taken('$name#$n')) {
      n++;
    }
    return '$name#$n';
  }

  /// Dấu thời gian sửa đổi, luôn UTC và cùng độ dài để so chuỗi được.
  static String _stamp() {
    final iso = DateTime.now().toUtc().toIso8601String();
    return '${iso.substring(0, 23)}Z';
  }

  /// Khóa nhận ra cùng một bộ trên mọi máy, theo id trong [rows]. Bộ
  /// có sẵn (bộ mang tên đó có id nhỏ nhất) là 'base'; bộ tự tạo
  /// nhận theo lúc tạo nên đổi tên vẫn là bộ đó.
  static Map<int, String> deckSyncKeys(List<Map<String, Object?>> rows) {
    final sorted = [...rows]
      ..sort((a, b) => (a['id'] as int).compareTo(b['id'] as int));
    final keys = <int, String>{};
    final used = <String>{};
    for (final row in sorted) {
      final name = '${row['name']}';
      var key = name == baseDeckName && !used.contains('base')
          ? 'base'
          : dateKey('${row['created_date']}');
      if (!used.add(key)) used.add(key = '$key|$name');
      keys[row['id'] as int] = key;
    }
    return keys;
  }

  static String readingSyncKey(String name, String date) =>
      '$name|||${dateKey(date)}';

  /// Cắt về mili giây, ngay trên chuỗi: web làm tròn số lẻ của giây
  /// còn app cài thì giữ, nên đọc rồi ghi lại sẽ ra hai khóa khác nhau.
  static String dateKey(String iso) =>
      iso.length > 23 && iso[19] == '.' ? iso.substring(0, 23) : iso;

  static Future<void> createSchema(Database db, int version) async {
    // 1. Tạo bảng TarotDecks (Lưu trữ các Bộ bài)
    await db.execute('''
      CREATE TABLE TarotDecks (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        created_date TEXT NOT NULL,
        owner TEXT,
        updated_at TEXT
      )
    ''');

    // 2. Tạo bảng TarotCards (Lưu trữ các Lá bài đi kèm nội dung giải nghĩa gộp)
    await db.execute('''
      CREATE TABLE TarotCards (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        deck_id INTEGER NOT NULL,
        name TEXT NOT NULL,
        meaning TEXT NOT NULL,
        image_path TEXT NOT NULL,
        sync_id TEXT,
        updated_at TEXT
      )
    ''');

    // 3. Tạo bảng TarotReadings (Lưu trữ lịch sử các Lượt trải bài)
    await db.execute('''
      CREATE TABLE TarotReadings (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        deck_id INTEGER NOT NULL,
        name TEXT NOT NULL,
        date TEXT NOT NULL,
        card_ids TEXT NOT NULL,
        is_reversed_list TEXT,
    deck_key TEXT,
    deck_name TEXT,
    cards_json TEXT,
    rounds_json TEXT,
        owner TEXT
      )
    ''');

    await _createSyncTables(db);

    // Nạp sẵn Bộ bài Mặc định Tarot ĐẦY ĐỦ 78 LÁ Rider-Waite Chuẩn (Tiếng Việt)
    final defaultDeckId = await db.insert('TarotDecks', {
      'name': baseDeckName,
      'created_date': DateTime.now().toIso8601String(),
    });

    await _seedDefaultCards(db, defaultDeckId);
  }

  /// Nạp danh sách 78 lá mặc định dưới dạng văn bản gộp cho một Deck
  static Future<void> _seedDefaultCards(Database db, int deckId) async {
    final default78Cards = defaultTarotMeanings.entries.map((entry) {
      final key = entry.key;
      final data = entry.value;
      
      final meaningText = StringBuffer();
      final kwUpStr = data['keywords_up'] ?? '';
      final kwRevStr = data['keywords_rev'] ?? '';
      
      meaningText.writeln('TỪ KHÓA XUÔI: $kwUpStr');
      meaningText.writeln('TỪ KHÓA NGƯỢC: $kwRevStr');
      meaningText.writeln('\n=== Ý NGHĨA CHIỀU XUÔI ===');
      meaningText.writeln('TỔNG QUAN:\n${data['upright_general'] ?? ''}');
      if (data['upright_love'] != null && data['upright_love'].toString().isNotEmpty) {
        meaningText.writeln('\nTÌNH CẢM:\n${data['upright_love']}');
      }
      if (data['upright_career'] != null && data['upright_career'].toString().isNotEmpty) {
        meaningText.writeln('\nCÔNG VIỆC:\n${data['upright_career']}');
      }
      meaningText.writeln('\n=== Ý NGHĨA CHIỀU NGƯỢC ===');
      meaningText.writeln('TỔNG QUAN:\n${data['reversed_general'] ?? ''}');
      if (data['reversed_love'] != null && data['reversed_love'].toString().isNotEmpty) {
        meaningText.writeln('\nTÌNH CẢM:\n${data['reversed_love']}');
      }
      if (data['reversed_career'] != null && data['reversed_career'].toString().isNotEmpty) {
        meaningText.writeln('\nCÔNG VIỆC:\n${data['reversed_career']}');
      }

      return {
        'deck_id': deckId,
        'name': data['name'] ?? '',
        'meaning': meaningText.toString().trim(),
        'image_path': 'assets/images/$key.jpg',
        'sync_id': data['name'] ?? '',
      };
    }).toList();

    for (var card in default78Cards) {
      await db.insert('TarotCards', card);
    }
  }

  /// Khách thấy mọi dòng trong máy (đăng xuất không làm mất gì);
  /// người đã đăng nhập thấy dòng của mình và dòng chưa có chủ.
  String? get _visibleWhere =>
      ownerSub == null ? null : '(owner IS NULL OR owner = ?)';
  List<Object?>? get _visibleArgs => ownerSub == null ? null : [ownerSub];

  // ================= TarotDeck Operations =================
  Future<List<TarotDeckModel>> getDecks() async {
    final db = await instance.database;
    final result = await db.query('TarotDecks',
        where: _visibleWhere, whereArgs: _visibleArgs, orderBy: 'id DESC');
    return result.map((json) => TarotDeckModel.fromMap(json)).toList();
  }

  /// Lưu một Bộ bài mới cùng toàn bộ danh sách Lá bài đi kèm (Transaction)
  Future<int> insertFullDeckWithCards(TarotDeckModel deck, List<TarotCardModel> cards) {
    return _userWrite((db) async {
      return await db.transaction((txn) async {
        final now = _stamp();
        final deckId = await txn.insert('TarotDecks',
            {...deck.toMap(), 'owner': ownerSub, 'updated_at': now});
        final used = <String>{};
        for (var card in cards) {
          final cardMap = card.toMap();
          cardMap['deck_id'] = deckId;
          cardMap['sync_id'] = _uniqueSyncId(card.name, (id) => !used.add(id));
          cardMap['updated_at'] = now;
          await txn.insert('TarotCards', cardMap);
        }
        return deckId;
      });
    });
  }

  Future<int> updateDeck(TarotDeckModel deck) {
    return _userWrite((db) async {
      return await db.update(
        'TarotDecks',
        {...deck.toMap(), 'updated_at': _stamp()},
        where: 'id = ?',
        whereArgs: [deck.id],
      );
    });
  }

  /// Xóa bộ bài. Lịch sử trải bài bằng bộ này vẫn phải xem lại được
  /// nên các lá đã rút được chụp lại vào từng lượt trước khi xóa.
  Future<int> deleteDeck(int id) {
    return _userWrite((db) async {
      return await db.transaction((txn) async {
        final decks = await txn.query('TarotDecks');
        final deckKey = deckSyncKeys(decks)[id];
        if (deckKey == null) return 0;
        final deck = decks.firstWhere((d) => d['id'] == id);
        final readings = await txn.query('TarotReadings',
            where: 'deck_id = ? AND deck_key IS NULL', whereArgs: [id]);
        for (final row in readings) {
          final reading = TarotReadingModel.fromMap(row);
          final keep = <String, Object?>{};
          if ((reading.deckName ?? '').isEmpty) keep['deck_name'] = deck['name'];
          if (!reading.hasRounds && reading.cardsSnapshot.isEmpty) {
            final drawn = await _drawnCards(txn, reading);
            if (drawn.cards.isNotEmpty) {
              keep['cards_json'] =
                  jsonEncode(drawn.cards.map((c) => c.toMap()).toList());
              keep['is_reversed_list'] = jsonEncode(drawn.reversed);
            }
          }
          if (keep.isNotEmpty) {
            await txn.update('TarotReadings', keep,
                where: 'id = ?', whereArgs: [row['id']]);
          }
        }
        await _markDeleted(txn, 'deck', deckKey, deck['owner'] as String?);
        await txn.delete('TarotCards', where: 'deck_id = ?', whereArgs: [id]);
        return await txn.delete('TarotDecks', where: 'id = ?', whereArgs: [id]);
      });
    });
  }

  Future<void> _markDeleted(DatabaseExecutor db, String kind, String key,
      String? owner) async {
    await db.insert(
      'SyncDeleted',
      {
        'kind': kind,
        'item_key': key,
        'owner': owner ?? ownerSub,
        'deleted_at': _stamp(),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  // ================= TarotCard Operations =================
  Future<List<TarotCardModel>> getCardsByDeckId(int deckId) async {
    final db = await instance.database;
    var result = await db.query('TarotCards', where: 'deck_id = ?', whereArgs: [deckId]);
    
    // Fail-safe auto-seed: nếu vì lý do nào đó bộ bài cơ bản (ID=1) bị trống lá bài, tự động nạp lại
    if (result.isEmpty && deckId == 1) {
      await _seedDefaultCards(db, 1);
      result = await db.query('TarotCards', where: 'deck_id = ?', whereArgs: [deckId]);
    }
    
    return result.map((json) => TarotCardModel.fromMap(json)).toList();
  }

  /// Trả lá ĐÚNG THỨ TỰ của [ids] (thứ tự rút). `WHERE id IN` tự nó
  /// trả theo id trong bảng, nên phải xếp lại. Id không còn trong
  /// bảng thì bỏ qua.
  Future<List<TarotCardModel>> getCardsByIds(List<int> ids) async {
    final db = await instance.database;
    return _cardsByIds(db, ids);
  }

  Future<List<TarotCardModel>> _cardsByIds(
      DatabaseExecutor db, List<int> ids) async {
    if (ids.isEmpty) return [];
    final result = await db.query(
      'TarotCards',
      where: 'id IN (${ids.toSet().join(',')})',
    );
    final byId = {
      for (final row in result) row['id'] as int: TarotCardModel.fromMap(row),
    };
    return [
      for (final id in ids)
        if (byId[id] != null) byId[id]!,
    ];
  }

  /// Các lá đã rút của một lượt đơn cùng chiều xuôi/ngược của ĐÚNG lá
  /// đó, kể cả khi vài lá đã không còn trong bảng.
  Future<({List<TarotCardModel> cards, List<bool> reversed})> getDrawnCards(
      TarotReadingModel reading) async {
    if (reading.cardsSnapshot.isNotEmpty) {
      return (
        cards: List<TarotCardModel>.of(reading.cardsSnapshot),
        reversed: [
          for (var i = 0; i < reading.cardsSnapshot.length; i++)
            i < reading.isReversedList.length && reading.isReversedList[i],
        ],
      );
    }
    return _drawnCards(await instance.database, reading);
  }

  Future<({List<TarotCardModel> cards, List<bool> reversed})> _drawnCards(
      DatabaseExecutor db, TarotReadingModel reading) async {
    final byId = {
      for (final c in await _cardsByIds(db, reading.cardIds)) c.id: c,
    };
    final cards = <TarotCardModel>[];
    final reversed = <bool>[];
    for (var i = 0; i < reading.cardIds.length; i++) {
      final card = byId[reading.cardIds[i]];
      if (card == null) continue;
      cards.add(card);
      reversed
          .add(i < reading.isReversedList.length && reading.isReversedList[i]);
    }
    return (cards: cards, reversed: reversed);
  }

  Future<int> updateCard(TarotCardModel card) {
    return _userWrite((db) async {
      return await db.update(
        'TarotCards',
        {...card.toMap(), 'updated_at': _stamp()},
        where: 'id = ?',
        whereArgs: [card.id],
      );
    });
  }

  /// Thêm MỘT lá mới vào bộ bài đã có (kho bộ bài → xem chi tiết
  /// bộ → nút +). toMap() bỏ id null nên id tự tăng.
  Future<int> insertCard(TarotCardModel card) {
    return _userWrite((db) async {
      final now = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
      return await db.insert('TarotCards', {
        ...card.toMap(),
        'sync_id': '${card.name}~$now',
        'updated_at': _stamp(),
      });
    });
  }

  // ================= TarotReading Operations =================
  Future<int> insertReading(TarotReadingModel reading) {
    return _userWrite((db) async {
      return await db
          .insert('TarotReadings', {...reading.toMap(), 'owner': ownerSub});
    });
  }

  Future<List<TarotReadingModel>> getReadings() async {
    final db = await instance.database;
    // Theo ngày: lượt tải từ tài khoản về có id mới nhưng ngày cũ.
    final result = await db.query('TarotReadings',
        where: _visibleWhere,
        whereArgs: _visibleArgs,
        orderBy: 'date DESC, id DESC');
    return result.map((json) => TarotReadingModel.fromMap(json)).toList();
  }

  Future<int> deleteReading(int id) {
    return _userWrite((db) async {
      return await db.transaction((txn) async {
        final rows = await txn.query('TarotReadings',
            columns: ['name', 'date', 'owner'], where: 'id = ?', whereArgs: [id]);
        if (rows.isEmpty) return 0;
        await _markDeleted(txn, 'reading',
            readingSyncKey('${rows.first['name']}', '${rows.first['date']}'),
            rows.first['owner'] as String?);
        return await txn
            .delete('TarotReadings', where: 'id = ?', whereArgs: [id]);
      });
    });
  }

  // ================= Ảnh lá người dùng tự thêm =================
  Future<void> saveCardImage(
      String key, Uint8List full, Uint8List small) async {
    final db = await instance.database;
    await db.insert(
      'CardImages',
      {'image_key': key, 'full_data': full, 'small_data': small},
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
  }

  Future<Uint8List?> getCardImage(String key, {bool small = false}) async {
    final db = await instance.database;
    final column = small ? 'small_data' : 'full_data';
    final rows = await db.query('CardImages',
        columns: [column], where: 'image_key = ?', whereArgs: [key]);
    return rows.isEmpty ? null : rows.first[column] as Uint8List?;
  }

  /// Lá có ảnh là đường dẫn tệp trên máy (kiểu lưu cũ, trước v7).
  Future<List<TarotCardModel>> getCardsWithFileImages() async {
    final db = await instance.database;
    final rows = await db.query('TarotCards',
        where: "image_path LIKE '/%' OR image_path LIKE '_:\\%'");
    return rows.map(TarotCardModel.fromMap).toList();
  }
}
