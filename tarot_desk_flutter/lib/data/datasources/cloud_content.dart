import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:sqflite/sqflite.dart';

import 'database_helper.dart';

/// Kết quả nhập dữ liệu tài khoản vào máy.
class CloudImportResult {
  /// Id (trong máy) của các bộ bài vừa được thêm mới.
  final List<int> newDeckIds = <int>[];

  /// Có gì trong máy vừa thay đổi không (để vẽ lại màn hình).
  bool changed = false;
}

/// Ghép dữ liệu trong máy với gói dữ liệu của tài khoản.
///
/// Mỗi lần đồng bộ: [importInto] nhập phần tài khoản có mà máy chưa
/// có, rồi [buildPayload] dựng lại gói từ máy. Nhờ vậy gói mới luôn
/// chứa cả hai bên và chạy lại bao nhiêu lần cũng ra cùng kết quả.
///
/// - Không bao giờ xóa dữ liệu trong máy. Mục đã xóa ở một máy được
///   ghi dấu trong `deleted`: nó rời khỏi tài khoản và không tải về
///   lại, còn máy khác đang giữ thì vẫn giữ.
/// - Bộ bài và lá bài sửa ở hai nơi: bản sửa sau thắng.
/// - Id trong gói được đánh lại từ đầu, không phải id của máy nào, nên
///   hai máy có cùng dữ liệu dựng ra gói giống hệt nhau.
/// - App bản cũ vẫn đọc được gói này (cùng tên trường như trước).
class CloudContent {
  /// Máy chủ giữ mỗi tài khoản trong một ô dữ liệu tối đa 2 MB, nên
  /// chừa lề; ảnh lá là phần bị bớt trước khi gói quá lớn.
  static const int maxPayloadBytes = 1800000;

  /// Ảnh lá người dùng tự thêm được lưu trong DB, đường dẫn trong lá
  /// chỉ là `userimg:<mã>`.
  static const String userImagePrefix = 'userimg:';

  static const List<String> _contentFields = [
    'version', 'decks', 'cards', 'readings', 'texts', 'images', 'deleted',
  ];

  /// Đường dẫn ảnh dùng được ở máy khác không. Tệp trên máy và `blob:`
  /// của trình duyệt thì không.
  static bool isPortableImage(String path) =>
      path.startsWith('http://') ||
      path.startsWith('https://') ||
      path.startsWith('assets/') ||
      path.startsWith(userImagePrefix);

  static String _portable(Object? path) {
    final text = '${path ?? ''}'.trim();
    return isPortableImage(text) ? text : '';
  }

  // ------------------------------------------------------------------
  // Tài khoản -> máy
  // ------------------------------------------------------------------

  static Future<CloudImportResult> importInto(
    Database db,
    String owner,
    Map<String, dynamic> cloud,
  ) async {
    final result = CloudImportResult();
    await db.transaction((txn) async {
      await _claimUnowned(txn, owner);
      await _importImages(txn, cloud, result);

      final texts = _asMap(cloud['texts']);
      final deleted = await _deletedKeys(txn, owner, cloud);

      // ---- Bộ bài ----
      final localDecks = await _ownDecks(txn, owner);
      final localKeys = DatabaseHelper.deckSyncKeys(localDecks);
      final localIdByKey = {for (final e in localKeys.entries) e.value: e.key};
      final localDeckById = {for (final d in localDecks) d['id'] as int: d};
      final cloudDecks = _rowsWithId(cloud['decks']);
      final cloudDeckKeys = _cloudDeckKeys(cloudDecks);
      final deckIdMap = <int, int>{}; // id trong gói -> id trong máy
      for (final deck in cloudDecks) {
        final cloudId = deck['id'] as int;
        final key = cloudDeckKeys[cloudId]!;
        final localId = localIdByKey[key];
        if (localId != null) {
          deckIdMap[cloudId] = localId;
          final local = localDeckById[localId]!;
          if (_newer(deck['updated_at'], local['updated_at'])) {
            await txn.update(
              'TarotDecks',
              {'name': '${deck['name']}', 'updated_at': deck['updated_at']},
              where: 'id = ?',
              whereArgs: [localId],
            );
            result.changed = true;
          }
          continue;
        }
        if (deleted.decks.contains(key)) continue;
        final newId = await txn.insert('TarotDecks', {
          'name': '${deck['name'] ?? ''}',
          'created_date': DatabaseHelper.dateKey(
              '${deck['created_date'] ?? DateTime.now().toIso8601String()}'),
          'owner': key == 'base' ? null : owner,
          'updated_at': deck['updated_at'],
        });
        deckIdMap[cloudId] = newId;
        result.newDeckIds.add(newId);
        result.changed = true;
      }

      // ---- Lá bài ----
      final cloudCards = _rowsWithId(cloud['cards']);
      final cloudCardById = {for (final c in cloudCards) c['id'] as int: c};
      final cardIdMap = <int, int>{};
      final localCardsByDeck = <int, Map<String, Map<String, Object?>>>{};
      final seenNames = <String, int>{};
      for (final card in cloudCards) {
        final deckId = deckIdMap[card['deck_id']];
        if (deckId == null) continue;
        final localCards = localCardsByDeck[deckId] ??= {
          for (final row in await txn.query('TarotCards',
              where: 'deck_id = ?', whereArgs: [deckId]))
            '${row['sync_id']}': row,
        };
        // Gói của app bản cũ chưa có sync_id: ghép theo tên như trước.
        var syncId = card['sync_id'] as String?;
        if (syncId == null) {
          final name = '${card['name']}';
          final n = seenNames.update('$deckId|$name', (v) => v + 1,
              ifAbsent: () => 1);
          syncId = n == 1 ? name : '$name#$n';
        }
        final values = <String, Object?>{
          'name': '${card['name'] ?? ''}',
          'meaning': '${card['meaning'] ?? ''}',
          'updated_at': card['updated_at'],
        };
        final image = _portable(card['image_path']);
        final local = localCards[syncId];
        if (local != null) {
          cardIdMap[card['id'] as int] = local['id'] as int;
          if (_newer(card['updated_at'], local['updated_at'])) {
            if (image.isNotEmpty) values['image_path'] = image;
            await txn.update('TarotCards', values,
                where: 'id = ?', whereArgs: [local['id']]);
            result.changed = true;
          }
          continue;
        }
        final row = {
          ...values,
          'deck_id': deckId,
          'image_path': image,
          'sync_id': syncId,
        };
        final newId = await txn.insert('TarotCards', row);
        localCards[syncId] = {...row, 'id': newId};
        cardIdMap[card['id'] as int] = newId;
        result.changed = true;
      }

      // ---- Lượt trải bài ----
      final localReadings = {
        for (final r in await _ownReadings(txn, owner))
          DatabaseHelper.readingSyncKey('${r['name']}', '${r['date']}'): r,
      };
      for (final raw in _asMapList(cloud['readings'])) {
        if (DateTime.tryParse('${raw['date']}') == null) continue;
        final key = DatabaseHelper.readingSyncKey(
            '${raw['name'] ?? ''}', '${raw['date']}');
        if (deleted.readings.contains(key)) continue;
        final cardsJson = _expandCards(raw['cards_json'], texts);
        final roundsJson = _expandRounds(raw['rounds_json'], texts);
        final local = localReadings[key];
        if (local != null) {
          // App bản cũ tải về làm rơi tên bộ và các lượt xáo: bù lại.
          final fill = <String, Object?>{
            if (_blank(local['deck_name']) && !_blank(raw['deck_name']))
              'deck_name': raw['deck_name'],
            if (_blank(local['rounds_json']) && roundsJson != null)
              'rounds_json': roundsJson,
            if (_blank(local['cards_json']) && cardsJson != null) ...{
              'cards_json': cardsJson,
              'is_reversed_list': jsonEncode(_list(raw['is_reversed_list'])),
            },
          };
          if (fill.isNotEmpty) {
            await txn.update('TarotReadings', fill,
                where: 'id = ?', whereArgs: [local['id']]);
            result.changed = true;
          }
          continue;
        }

        final cloudCardIds = _list(raw['card_ids']);
        final reversed =
            _list(raw['is_reversed_list']).map((v) => v == true).toList();
        var snapshot = cardsJson;
        var keptReversed = reversed;
        final isShared = !_blank(raw['deck_key']);
        if (snapshot == null && !isShared) {
          // Gói cũ chỉ có id lá: chụp lại lá theo đúng thứ tự đã rút.
          final cards = <Map<String, Object?>>[];
          keptReversed = <bool>[];
          for (var i = 0; i < cloudCardIds.length; i++) {
            final card = cloudCardById[cloudCardIds[i]];
            if (card == null) continue;
            cards.add({
              if (cardIdMap[card['id']] != null) 'id': cardIdMap[card['id']],
              'deck_id': 0,
              'name': '${card['name'] ?? ''}',
              'meaning': '${card['meaning'] ?? ''}',
              'image_path': _portable(card['image_path']),
            });
            keptReversed.add(i < reversed.length && reversed[i]);
          }
          if (cards.isNotEmpty) snapshot = jsonEncode(cards);
        }
        final row = <String, Object?>{
          'deck_id': isShared ? 0 : (deckIdMap[raw['deck_id']] ?? 0),
          'name': '${raw['name'] ?? ''}',
          'date': DatabaseHelper.dateKey('${raw['date']}'),
          'card_ids': jsonEncode([
            for (final id in cloudCardIds)
              if (cardIdMap[id] != null) cardIdMap[id],
          ]),
          'is_reversed_list': jsonEncode(keptReversed),
          'deck_key': _blank(raw['deck_key']) ? null : raw['deck_key'],
          'deck_name': _blank(raw['deck_name']) ? null : raw['deck_name'],
          'cards_json': snapshot,
          'rounds_json': roundsJson,
          'owner': owner,
        };
        final id = await txn.insert('TarotReadings', row);
        localReadings[key] = {...row, 'id': id};
        result.changed = true;
      }
    });
    return result;
  }

  // ------------------------------------------------------------------
  // Máy -> tài khoản
  // ------------------------------------------------------------------

  /// Gói dữ liệu mới, dựng từ [cloud] vừa nhập và dữ liệu trong máy.
  /// Giữ nguyên các trường khác của [cloud] (tùy chọn, bộ đang chọn).
  static Future<Map<String, dynamic>> buildPayload(
    DatabaseExecutor db,
    String owner,
    Map<String, dynamic> cloud,
  ) async {
    final deleted = await _deletedKeys(db, owner, cloud);
    final texts = <String, String>{};
    final imageKeys = <String>{};

    String textRef(Object? text) {
      final value = '${text ?? ''}';
      final ref =
          't${sha1.convert(utf8.encode(value)).toString().substring(0, 20)}';
      texts[ref] = value;
      return ref;
    }

    String imageOf(Object? path) {
      final value = _portable(path);
      if (value.startsWith(userImagePrefix)) {
        imageKeys.add(value.substring(userImagePrefix.length));
      }
      return value;
    }

    // Lá chụp trong lượt trải bài: nghĩa lá để riêng ở `texts`, dùng
    // chung cho mọi lượt, nếu không vài chục lượt đã đầy gói.
    Map<String, Object?> compactCard(Map card) => {
          'deck_id': 0,
          'name': '${card['name'] ?? ''}',
          'image_path': imageOf(card['image_path']),
          'text': textRef(card['meaning']),
        };

    // ---- Bộ bài ----
    final deckRows = await _ownDecks(db, owner);
    final deckKeys = DatabaseHelper.deckSyncKeys(deckRows);
    final keptDecks = deckRows
        .where((d) => !deleted.decks.contains(deckKeys[d['id']]))
        .toList()
      ..sort((a, b) => deckKeys[a['id']]!.compareTo(deckKeys[b['id']]!));
    final cloudDeckKeyById = _cloudDeckKeys(_rowsWithId(cloud['decks']));
    final cloudCardOrder = <String, int>{};
    for (final card in _rowsWithId(cloud['cards'])) {
      cloudCardOrder.putIfAbsent(
          '${cloudDeckKeyById[card['deck_id']]}|${card['sync_id'] ?? card['name']}',
          () => cloudCardOrder.length);
    }

    final decks = <Map<String, Object?>>[];
    final cards = <Map<String, Object?>>[];
    final payloadDeckId = <int, int>{};
    final payloadCardId = <int, int>{};
    final localCard = <int, Map<String, Object?>>{};
    for (final deck in keptDecks) {
      final localId = deck['id'] as int;
      final key = deckKeys[localId]!;
      final deckId = payloadDeckId[localId] = decks.length + 1;
      decks.add({
        'id': deckId,
        'sync_key': key,
        'name': deck['name'],
        // Bộ có sẵn được tạo lúc cài app, mỗi máy một giờ khác nhau.
        'created_date': key == 'base'
            ? _baseCreatedDate(cloud) ?? deck['created_date']
            : DatabaseHelper.dateKey('${deck['created_date']}'),
        if (deck['updated_at'] != null) 'updated_at': deck['updated_at'],
      });
      final rows = [
        ...await db.query('TarotCards',
            where: 'deck_id = ?', whereArgs: [localId], orderBy: 'id')
      ];
      int order(Map<String, Object?> row) =>
          cloudCardOrder['$key|${row['sync_id']}'] ?? 1 << 30;
      rows.sort((a, b) {
        final byCloud = order(a).compareTo(order(b));
        return byCloud != 0
            ? byCloud
            : (a['id'] as int).compareTo(b['id'] as int);
      });
      for (final row in rows) {
        localCard[row['id'] as int] = row;
        final cardId = payloadCardId[row['id'] as int] = cards.length + 1;
        cards.add({
          'id': cardId,
          'deck_id': deckId,
          'name': row['name'],
          'meaning': row['meaning'],
          'image_path': imageOf(row['image_path']),
          'sync_id': row['sync_id'],
          if (row['updated_at'] != null) 'updated_at': row['updated_at'],
        });
      }
    }

    // ---- Lượt trải bài ----
    final readings = <String, Map<String, Object?>>{};
    for (final row in await _ownReadings(db, owner)) {
      final key =
          DatabaseHelper.readingSyncKey('${row['name']}', '${row['date']}');
      if (deleted.readings.contains(key) || readings.containsKey(key)) continue;
      final isShared = !_blank(row['deck_key']);
      final ids = _list(row['card_ids']);
      var reversed =
          _list(row['is_reversed_list']).map((v) => v == true).toList();
      var snapshot = _decodeList(row['cards_json']);
      if (snapshot.isEmpty && !isShared) {
        final kept = <bool>[];
        for (var i = 0; i < ids.length; i++) {
          final card = localCard[ids[i]];
          if (card == null) continue;
          snapshot.add(card);
          kept.add(i < reversed.length && reversed[i]);
        }
        reversed = kept;
      }
      final cardIds = [
        for (final id in ids)
          if (payloadCardId[id] != null) payloadCardId[id],
      ];
      readings[key] = {
        'deck_id': isShared ? 0 : (payloadDeckId[row['deck_id']] ?? 0),
        'name': row['name'],
        'date': DatabaseHelper.dateKey('${row['date']}'),
        'card_ids': jsonEncode(cardIds),
        'is_reversed_list': jsonEncode(reversed),
        if (isShared) 'deck_key': row['deck_key'],
        if (!_blank(row['deck_name'])) 'deck_name': row['deck_name'],
        if (snapshot.isNotEmpty)
          'cards_json': jsonEncode(snapshot.map(compactCard).toList()),
        if (!_blank(row['rounds_json']))
          'rounds_json': jsonEncode([
            for (final round in _decodeList(row['rounds_json']))
              {
                ...round,
                'cards': [
                  for (final card in _asMapList(round['cards']))
                    compactCard(card),
                ],
              },
          ]),
      };
    }
    final readingKeys = readings.keys.toList()
      ..sort((a, b) {
        final byDate =
            '${readings[a]!['date']}'.compareTo('${readings[b]!['date']}');
        return byDate != 0 ? byDate : a.compareTo(b);
      });

    final payload = <String, dynamic>{
      ...cloud,
      'version': 2,
      'exportedAt': DateTime.now().toIso8601String(),
      'decks': decks,
      'cards': cards,
      'readings': [for (final key in readingKeys) readings[key]],
      'texts': texts,
      'deleted': {
        'decks': deleted.deckStamps,
        'readings': deleted.readingStamps,
      },
      'images': const <String, String>{},
    };
    payload['images'] = await _pickImages(
        db, imageKeys, _asMap(cloud['images']),
        maxPayloadBytes - utf8.encode(jsonEncode(payload)).length);
    return payload;
  }

  /// Hai gói có cùng nội dung người dùng không (bỏ qua giờ xuất).
  static bool sameContent(Map<String, dynamic> a, Map<String, dynamic> b) =>
      _contentFields.every((field) => _deepEquals(a[field], b[field]));

  // ------------------------------------------------------------------
  // Phần phụ
  // ------------------------------------------------------------------

  /// Dữ liệu tạo lúc chưa đăng nhập thuộc về tài khoản đăng nhập đầu
  /// tiên sau đó. Bộ bài có sẵn thì mọi tài khoản trên máy dùng chung.
  static Future<void> _claimUnowned(DatabaseExecutor db, String owner) async {
    final rows = await db.query('TarotDecks');
    final keys = DatabaseHelper.deckSyncKeys(rows);
    for (final row in rows) {
      if (row['owner'] != null || keys[row['id']] == 'base') continue;
      await db.update('TarotDecks', {'owner': owner},
          where: 'id = ?', whereArgs: [row['id']]);
    }
    for (final table in const ['TarotReadings', 'SyncDeleted']) {
      await db.update(table, {'owner': owner}, where: 'owner IS NULL');
    }
  }

  static Future<List<Map<String, Object?>>> _ownDecks(
          DatabaseExecutor db, String owner) =>
      db.query('TarotDecks',
          where: 'owner IS NULL OR owner = ?', whereArgs: [owner]);

  static Future<List<Map<String, Object?>>> _ownReadings(
          DatabaseExecutor db, String owner) =>
      db.query('TarotReadings',
          where: 'owner IS NULL OR owner = ?',
          whereArgs: [owner],
          orderBy: 'id');

  static Future<_Deleted> _deletedKeys(DatabaseExecutor db, String owner,
      Map<String, dynamic> cloud) async {
    final cloudDeleted = _asMap(cloud['deleted']);
    final out = _Deleted(
      Map.of(_asMap(cloudDeleted['decks'])),
      Map.of(_asMap(cloudDeleted['readings'])),
    );
    final rows = await db
        .query('SyncDeleted', where: 'owner = ?', whereArgs: [owner]);
    for (final row in rows) {
      final stamps =
          row['kind'] == 'deck' ? out.deckStamps : out.readingStamps;
      stamps.putIfAbsent('${row['item_key']}', () => row['deleted_at']);
    }
    return out;
  }

  static Future<void> _importImages(DatabaseExecutor db,
      Map<String, dynamic> cloud, CloudImportResult result) async {
    final images = _asMap(cloud['images']);
    if (images.isEmpty) return;
    final have = {
      for (final row in await db.query('CardImages', columns: ['image_key']))
        '${row['image_key']}',
    };
    for (final entry in images.entries) {
      if (have.contains(entry.key) || entry.value is! String) continue;
      try {
        final bytes = base64Decode(entry.value as String);
        await db.insert('CardImages', {
          'image_key': entry.key,
          'full_data': bytes,
          'small_data': bytes,
        });
        result.changed = true;
      } on FormatException {
        // Một ảnh hỏng thì bỏ ảnh đó, không dừng cả lần đồng bộ.
      }
    }
  }

  /// Ảnh gửi kèm trong giới hạn [budget] byte: giữ ảnh tài khoản đã có
  /// trước, còn chỗ mới thêm ảnh từ máy.
  static Future<Map<String, String>> _pickImages(
      DatabaseExecutor db,
      Set<String> keys,
      Map<String, dynamic> cloudImages,
      int budget) async {
    final picked = <String, String>{};
    var left = budget;
    void add(String key, String data) {
      final cost = data.length + key.length + 6;
      if (cost > left) return;
      left -= cost;
      picked[key] = data;
    }

    final sorted = keys.toList()..sort();
    for (final key in sorted) {
      final data = cloudImages[key];
      if (data is String) add(key, data);
    }
    for (final key in sorted) {
      if (picked.containsKey(key)) continue;
      final rows = await db.query('CardImages',
          columns: ['small_data'], where: 'image_key = ?', whereArgs: [key]);
      if (rows.isEmpty) continue;
      add(key, base64Encode(rows.first['small_data'] as Uint8List));
    }
    return picked;
  }

  static Map<int, String> _cloudDeckKeys(List<Map<String, dynamic>> decks) {
    final fallback = DatabaseHelper.deckSyncKeys(decks);
    return {
      for (final d in decks)
        d['id'] as int: d['sync_key'] as String? ?? fallback[d['id']]!,
    };
  }

  static Object? _baseCreatedDate(Map<String, dynamic> cloud) {
    final decks = _rowsWithId(cloud['decks']);
    final keys = _cloudDeckKeys(decks);
    for (final d in decks) {
      if (keys[d['id']] == 'base') return d['created_date'];
    }
    return null;
  }

  static String? _expandCards(Object? raw, Map<String, dynamic> texts) {
    final cards = _decodeList(raw);
    if (cards.isEmpty) return null;
    return jsonEncode(cards.map((c) => _expandCard(c, texts)).toList());
  }

  static String? _expandRounds(Object? raw, Map<String, dynamic> texts) {
    final rounds = _decodeList(raw);
    if (rounds.isEmpty) return null;
    return jsonEncode([
      for (final round in rounds)
        {
          ...round,
          'cards': [
            for (final card in _asMapList(round['cards']))
              _expandCard(card, texts),
          ],
        },
    ]);
  }

  static Map<String, dynamic> _expandCard(
          Map<String, dynamic> card, Map<String, dynamic> texts) =>
      {
        'deck_id': 0,
        'name': card['name'] ?? '',
        'meaning': card['meaning'] ?? texts[card['text']] ?? '',
        'image_path': _portable(card['image_path']),
      };

  static bool _newer(Object? a, Object? b) =>
      '${a ?? ''}'.compareTo('${b ?? ''}') > 0;

  static bool _blank(Object? value) =>
      value == null || (value is String && (value.isEmpty || value == '[]'));

  static List<dynamic> _list(Object? raw) {
    if (raw is List) return raw;
    if (raw is! String || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      return decoded is List ? decoded : const [];
    } on FormatException {
      return const [];
    }
  }

  static List<Map<String, dynamic>> _decodeList(Object? raw) =>
      _asMapList(_list(raw));

  static List<Map<String, dynamic>> _asMapList(Object? raw) => [
        if (raw is List)
          for (final item in raw)
            if (item is Map) Map<String, dynamic>.from(item),
      ];

  static List<Map<String, dynamic>> _rowsWithId(Object? raw) =>
      _asMapList(raw).where((row) => row['id'] is int).toList();

  static Map<String, dynamic> _asMap(Object? raw) =>
      raw is Map ? Map<String, dynamic>.from(raw) : <String, dynamic>{};

  static bool _deepEquals(Object? a, Object? b) {
    if (a is Map && b is Map) {
      return a.length == b.length &&
          a.keys.every((k) => b.containsKey(k) && _deepEquals(a[k], b[k]));
    }
    if (a is List && b is List) {
      if (a.length != b.length) return false;
      for (var i = 0; i < a.length; i++) {
        if (!_deepEquals(a[i], b[i])) return false;
      }
      return true;
    }
    return a == b;
  }
}

/// Khóa và giờ của các mục đã xóa.
class _Deleted {
  _Deleted(this.deckStamps, this.readingStamps);
  final Map<String, dynamic> deckStamps;
  final Map<String, dynamic> readingStamps;
  Set<String> get decks => deckStamps.keys.toSet();
  Set<String> get readings => readingStamps.keys.toSet();
}
