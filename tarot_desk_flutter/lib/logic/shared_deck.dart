import 'dart:math';
import '../data/datasources/tarotdesk_api_service.dart';
import '../data/models/tarot_card.dart';
import '../data/models/tarot_deck.dart';
import 'deck_provider.dart';

/// Đọc một bộ chung do máy chủ trả về. Kho bộ bài và thao tác kéo ngang ở
/// trang chủ cùng dùng.

TarotDeckModel parseSharedDeck(Map<String, dynamic> entry) {
  final deckRaw = entry['deck'];
  if (deckRaw is! Map) {
    throw TarotdeskApiException('server', 'Shared deck has the wrong shape');
  }
  try {
    return TarotDeckModel.fromMap(Map<String, dynamic>.from(deckRaw));
  } catch (_) {
    throw TarotdeskApiException('server', 'Shared deck has an invalid deck');
  }
}

List<TarotCardModel> parseSharedCards(Map<String, dynamic> entry) {
  final cardsRaw = entry['cards'];
  if (cardsRaw is! List) {
    throw TarotdeskApiException('server', 'Shared deck has the wrong shape');
  }
  final cards = <TarotCardModel>[];
  for (final rawCard in cardsRaw) {
    if (rawCard is! Map) {
      throw TarotdeskApiException(
        'server',
        'Shared deck has an invalid card',
      );
    }
    final cardMap = Map<String, dynamic>.from(rawCard);
    // Shared decks must not carry local ids; the caller re-assigns
    // deck_id on insert, so it is 0 here by definition.
    cardMap.remove('id');
    cardMap['deck_id'] = 0;
    try {
      cards.add(TarotCardModel.fromMap(cardMap));
    } catch (_) {
      throw TarotdeskApiException(
        'server',
        'Shared deck has an invalid card',
      );
    }
  }
  return cards;
}

/// Khóa server của một bộ chung (entry['id'] = submission id =
/// deck_key) — dùng để so khớp bộ chung đang chọn (§59).
String sharedDeckKey(Map<String, dynamic> entry) {
  final id = entry['id'];
  return id?.toString() ?? '';
}

/// Kéo ngang ở trang chủ: chuyển sang bộ kế tiếp ([step] = 1) hoặc bộ trước
/// (-1), vòng qua các bộ trong máy rồi tới các bộ chung [shared]. Trả về false
/// nếu chỉ có một bộ.
Future<bool> selectNeighbourDeck(
    DeckProvider provider, List<Map<String, dynamic>> shared, int step) async {
  final decks = provider.decks;
  final total = decks.length + shared.length;
  if (total < 2) return false;
  final key = provider.selectedSharedKey;
  final current = key != null
      ? decks.length + shared.indexWhere((e) => sharedDeckKey(e) == key)
      : decks.indexWhere((d) => d.id == provider.selectedDeck?.id);
  final next = (max(current, 0) + step) % total;
  if (next < decks.length) {
    provider.selectDeck(decks[next]);
  } else {
    final entry = shared[next - decks.length];
    await provider.selectSharedDeck(
      deckKey: sharedDeckKey(entry),
      deck: parseSharedDeck(entry),
      cards: parseSharedCards(entry),
    );
  }
  return true;
}
