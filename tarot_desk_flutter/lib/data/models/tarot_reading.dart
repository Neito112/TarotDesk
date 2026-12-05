import 'dart:convert';

import 'tarot_card.dart';

/// Một lượt xáo/bốc trong 1 phiên trải bài (mục 3 — "nhiều lượt").
/// Mỗi lượt = các lá đã bốc cho 1 câu hỏi + câu hỏi đó + xuôi/ngược.
/// Lưu dưới dạng JSON trong cột `rounds_json` của TarotReadings.
/// Lá trong lượt là ẢNH CHỤP đầy đủ (tên + nghĩa + ảnh, deckId 0,
/// giữ nguyên id local nếu có) nên lượt đọc lại được mà không cần
/// tra bảng TarotCards — dùng được cho cả bộ local lẫn bộ chung.
class ReadingRound {
  final String question;
  final DateTime date;
  final List<TarotCardModel> cards;
  final List<bool> isReversed;

  ReadingRound({
    required this.question,
    required this.date,
    required this.cards,
    required this.isReversed,
  });

  Map<String, dynamic> toMap() {
    return {
      'question': question,
      'date': date.toIso8601String(),
      'cards': cards.map((c) => c.toMap()).toList(),
      'is_reversed': isReversed,
    };
  }

  factory ReadingRound.fromMap(Map<String, dynamic> map) {
    final cardsRaw = map['cards'];
    final cards = <TarotCardModel>[];
    if (cardsRaw is List) {
      for (final raw in cardsRaw) {
        if (raw is Map) {
          try {
            cards.add(TarotCardModel.fromMap(Map<String, dynamic>.from(raw)));
          } catch (_) {
            // 1 lá hỏng trong JSON thì bỏ lá đó, không vỡ cả lượt.
          }
        }
      }
    }
    final revRaw = map['is_reversed'];
    final reversed = <bool>[];
    if (revRaw is List) {
      for (final v in revRaw) {
        if (v is bool) reversed.add(v);
      }
    }
    while (reversed.length < cards.length) {
      reversed.add(false);
    }
    return ReadingRound(
      question: map['question'] as String? ?? '',
      date: DateTime.tryParse(map['date'] as String? ?? '') ?? DateTime.now(),
      cards: cards,
      isReversed: reversed,
    );
  }
}

/// Model đại diện cho một lượt bói/trải bài Tarot
class TarotReadingModel {
  final int? id;
  final int deckId;
  final String name;
  final DateTime date;
  final List<int> cardIds;
  final List<bool> isReversedList;
  // Bộ chung (server): khóa server của bộ (null = bộ local).
  // deckId = 0 khi không có id local (bộ chung).
  final String? deckKey;
  // Tên bộ bài lúc lưu (để Lịch sử hiện đúng tên dù bộ đã xóa).
  final String? deckName;
  // Ảnh chụp các lá đã bốc (bộ chung, 1 lượt): đầy đủ tên + nghĩa
  // + ảnh, để xem lại không cần tra bảng TarotCards. Bộ local
  // (1 lượt) để rỗng — dùng cardIds như cũ.
  final List<TarotCardModel> cardsSnapshot;
  // Nhiều lượt xáo trong 1 phiên (rỗng = phiên 1 lượt, dùng
  // cardIds/cardsSnapshot như cũ).
  final List<ReadingRound> rounds;

  TarotReadingModel({
    this.id,
    required this.deckId,
    required this.name,
    required this.date,
    required this.cardIds,
    required this.isReversedList,
    this.deckKey,
    this.deckName,
    this.cardsSnapshot = const [],
    this.rounds = const [],
  });

  bool get isSharedDeck => deckKey != null && deckKey!.isNotEmpty;
  bool get hasRounds => rounds.isNotEmpty;

  /// Tổng số lá trong lượt (mọi lượt cộng lại, hoặc lượt đơn).
  int get totalCardCount {
    if (rounds.isNotEmpty) {
      var n = 0;
      for (final r in rounds) {
        n += r.cards.length;
      }
      return n;
    }
    if (cardsSnapshot.isNotEmpty) return cardsSnapshot.length;
    return cardIds.length;
  }

  /// Lá đầu tiên để hiện ở tile Lịch sử (null = dùng đường cũ getCardsByIds).
  TarotCardModel? get firstCard {
    if (rounds.isNotEmpty && rounds.first.cards.isNotEmpty) {
      return rounds.first.cards.first;
    }
    if (cardsSnapshot.isNotEmpty) return cardsSnapshot.first;
    return null;
  }

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'deck_id': deckId,
      'name': name,
      'date': date.toIso8601String(),
      'card_ids': jsonEncode(cardIds),
      'is_reversed_list': jsonEncode(isReversedList),
      if (deckKey != null && deckKey!.isNotEmpty) 'deck_key': deckKey,
      if (deckName != null && deckName!.isNotEmpty) 'deck_name': deckName,
      if (cardsSnapshot.isNotEmpty)
        'cards_json': jsonEncode(cardsSnapshot.map((c) => c.toMap()).toList()),
      if (rounds.isNotEmpty)
        'rounds_json': jsonEncode(rounds.map((r) => r.toMap()).toList()),
    };
  }

  factory TarotReadingModel.fromMap(Map<String, dynamic> map) {
    final cardIdsRaw = map['card_ids'];
    List<int> parsedCardIds = [];
    if (cardIdsRaw is String) {
      try {
        final decoded = jsonDecode(cardIdsRaw);
        if (decoded is List) {
          parsedCardIds = decoded.map((e) => (e as num).toInt()).toList();
        }
      } catch (_) {}
    } else if (cardIdsRaw is List) {
      parsedCardIds = cardIdsRaw.map((e) => (e as num).toInt()).toList();
    }

    final isReversedRaw = map['is_reversed_list'];
    List<bool> parsedReversed = [];
    if (isReversedRaw is String) {
      try {
        final decoded = jsonDecode(isReversedRaw);
        if (decoded is List) {
          parsedReversed = decoded.map((e) => e == true).toList();
        }
      } catch (_) {}
    } else if (isReversedRaw is List) {
      parsedReversed = isReversedRaw.map((e) => e == true).toList();
    }
    while (parsedReversed.length < parsedCardIds.length) {
      parsedReversed.add(false);
    }

    final cardsJsonRaw = map['cards_json'];
    final parsedSnapshot = <TarotCardModel>[];
    if (cardsJsonRaw is String && cardsJsonRaw.isNotEmpty) {
      try {
        final decoded = jsonDecode(cardsJsonRaw);
        if (decoded is List) {
          for (final raw in decoded) {
            if (raw is Map) {
              try {
                parsedSnapshot
                    .add(TarotCardModel.fromMap(Map<String, dynamic>.from(raw)));
              } catch (_) {}
            }
          }
        }
      } catch (_) {}
    }

    final roundsJsonRaw = map['rounds_json'];
    final parsedRounds = <ReadingRound>[];
    if (roundsJsonRaw is String && roundsJsonRaw.isNotEmpty) {
      try {
        final decoded = jsonDecode(roundsJsonRaw);
        if (decoded is List) {
          for (final raw in decoded) {
            if (raw is Map) {
              try {
                parsedRounds
                    .add(ReadingRound.fromMap(Map<String, dynamic>.from(raw)));
              } catch (_) {}
            }
          }
        }
      } catch (_) {}
    }

    return TarotReadingModel(
      id: map['id'] as int?,
      deckId: map['deck_id'] as int? ?? 0,
      name: map['name'] as String? ?? '',
      date: DateTime.tryParse(map['date'] as String? ?? '') ?? DateTime.now(),
      cardIds: parsedCardIds,
      isReversedList: parsedReversed,
      deckKey: map['deck_key'] as String?,
      deckName: map['deck_name'] as String?,
      cardsSnapshot: parsedSnapshot,
      rounds: parsedRounds,
    );
  }
}
