import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../data/datasources/database_helper.dart';
import '../data/models/tarot_card.dart';
import '../data/models/tarot_deck.dart';

class DeckProvider extends ChangeNotifier {
  List<TarotDeckModel> _decks = [];
  List<TarotCardModel> _currentDeckCards = [];
  TarotDeckModel? _selectedDeck;
  bool _isLoading = false;

  /// Bộ chung (server) đang được dùng trực tiếp (§59) — không có
  /// trong DB local nên model của nó có id null. Khi đang dùng bộ
  /// chung thì [_selectedDeck] chính là nó.
  String? _selectedSharedKey;

  List<TarotDeckModel> get decks => _decks;
  List<TarotCardModel> get currentDeckCards => _currentDeckCards;
  TarotDeckModel? get selectedDeck => _selectedDeck;
  bool get isLoading => _isLoading;

  /// Khóa server của bộ chung đang dùng, null khi đang dùng bộ local.
  String? get selectedSharedKey => _selectedSharedKey;

  /// Khóa lưu lựa chọn bộ chung trong SharedPreferences (§59).
  static const String _sharedSelectionKey =
      'tarotdesk_selected_shared_deck';
  Future<void> Function()? onSelectionChanged;
  static const String _selectionStateKey = 'tarotdesk_selection_state';

  Future<void> fetchDecks() async {
    _isLoading = true;
    notifyListeners();

    _decks = await DatabaseHelper.instance.getDecks();
    if (_decks.isNotEmpty && _selectedDeck == null) {
      // Khôi phục lựa chọn bộ chung đã lưu (§59) trước khi về mặc
      // định là bộ local mới nhất.
      final restored = await _restoreSharedSelection();
      if (!restored) {
        _selectedDeck = _decks.first;
        await fetchCardsForSelectedDeck();
      }
    }

    _isLoading = false;
    notifyListeners();
  }

  /// Đọc lại từ DB sau khi đồng bộ hoặc đổi tài khoản. Giữ bộ đang
  /// chọn nếu tài khoản này vẫn thấy nó, không thì về bộ mới nhất.
  Future<void> reload() async {
    _decks = await DatabaseHelper.instance.getDecks();
    final selected = _selectedDeck;
    if (selected != null && _selectedSharedKey == null) {
      _selectedDeck = _decks
          .cast<TarotDeckModel?>()
          .firstWhere((d) => d!.id == selected.id, orElse: () => null);
    }
    if (_selectedDeck == null) {
      _currentDeckCards = [];
      await fetchDecks();
    } else {
      await fetchCardsForSelectedDeck();
      notifyListeners();
    }
  }

  void selectDeck(TarotDeckModel deck) async {
    _selectedDeck = deck;
    _selectedSharedKey = null;
    notifyListeners();
    await _clearSharedSelection();
    await _saveSelectionState();
    await fetchCardsForSelectedDeck();
    _notifySelectionChanged();
  }

  /// Chọn một bộ chung làm bộ đang dùng — dùng TRỰC TIẾP dữ liệu
  /// server, KHÔNG sao chép về kho local (§59: sao chép làm bộ
  /// chung "chui xuống" mục Bộ bài của tôi). Lựa chọn được lưu để
  /// tải lại vẫn giữ nguyên.
  Future<void> selectSharedDeck({
    required String deckKey,
    required TarotDeckModel deck,
    required List<TarotCardModel> cards,
  }) async {
    _selectedDeck = deck;
    _currentDeckCards = cards;
    _selectedSharedKey = deckKey;
    notifyListeners();
    await _saveSharedSelection(deckKey, deck, cards);
    await _saveSelectionState();
    _notifySelectionChanged();
  }

  Future<void> fetchCardsForSelectedDeck() async {
    if (_selectedDeck == null || _selectedDeck!.id == null) return;
    _currentDeckCards = await DatabaseHelper.instance.getCardsByDeckId(_selectedDeck!.id!);
    notifyListeners();
  }

  /// Tạo trọn bộ bài mới cùng danh sách lá bài đi kèm
  Future<void> createFullDeckWithCards(String deckName, List<TarotCardModel> cards) async {
    _isLoading = true;
    notifyListeners();

    final newDeck = TarotDeckModel(name: deckName, createdDate: DateTime.now());
    final newDeckId = await DatabaseHelper.instance.insertFullDeckWithCards(newDeck, cards);

    await fetchDecks();

    // Chọn ngay bộ bài vừa tạo
    final createdDeck = _decks.firstWhere((d) => d.id == newDeckId, orElse: () => newDeck);
    selectDeck(createdDeck);

    _isLoading = false;
    notifyListeners();
  }

  Future<void> deleteDeck(int id) async {
    await DatabaseHelper.instance.deleteDeck(id);
    if (_selectedDeck?.id == id) {
      _selectedDeck = null;
      _currentDeckCards = [];
    }
    await fetchDecks();
  }

  Future<void> updateDeckName(int deckId, String newName) async {
    final index = _decks.indexWhere((d) => d.id == deckId);
    if (index == -1) return;

    final deck = _decks[index];
    final updatedDeck = TarotDeckModel(
      id: deck.id,
      name: newName,
      createdDate: deck.createdDate,
    );

    await DatabaseHelper.instance.updateDeck(updatedDeck);

    if (_selectedDeck?.id == deckId) {
      _selectedDeck = updatedDeck;
    }

    await fetchDecks();
  }

  /// Lưu lựa chọn bộ chung (khóa + toàn bộ deck/cards) để tải lại
  /// vẫn giữ nguyên, không cần gọi mạng (§59).
  Future<void> _saveSharedSelection(
    String deckKey,
    TarotDeckModel deck,
    List<TarotCardModel> cards,
  ) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonString = jsonEncode({
        'deck_key': deckKey,
        'deck': deck.toMap(),
        'cards': cards.map((c) => c.toMap()).toList(),
      });
      await prefs.setString(_sharedSelectionKey, jsonString);
    } catch (_) {}
  }

  Future<void> _clearSharedSelection() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_sharedSelectionKey);
    } catch (_) {}
  }

  /// Đọc lựa chọn bộ chung đã lưu và đặt làm bộ đang dùng. Trả về
  /// true nếu khôi phục được, false nếu không có gì lưu / dữ liệu
  /// hỏng (bản lưu hỏng thì xóa luôn).
  Future<bool> _restoreSharedSelection() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonString = prefs.getString(_sharedSelectionKey);
      if (jsonString == null || jsonString.isEmpty) return false;
      final decoded = jsonDecode(jsonString);
      if (decoded is! Map<String, dynamic>) return false;
      final deckKey = decoded['deck_key'] as String?;
      final deckMap = decoded['deck'];
      final cardsRaw = decoded['cards'];
      if (deckKey == null ||
          deckKey.isEmpty ||
          deckMap is! Map ||
          cardsRaw is! List) {
        await prefs.remove(_sharedSelectionKey);
        return false;
      }
      final deck =
          TarotDeckModel.fromMap(Map<String, dynamic>.from(deckMap));
      final cards = <TarotCardModel>[];
      for (final raw in cardsRaw) {
        if (raw is Map) {
          cards.add(
              TarotCardModel.fromMap(Map<String, dynamic>.from(raw)));
        }
      }
      if (cards.isEmpty) {
        await prefs.remove(_sharedSelectionKey);
        return false;
      }
      _selectedDeck = deck;
      _currentDeckCards = cards;
      _selectedSharedKey = deckKey;
      return true;
    } catch (_) {
      return false;
    }
  }

  Map<String, dynamic> _selectionMapWith(DateTime at) {
    final atStr = at.toIso8601String();
    if (_selectedSharedKey != null && _selectedSharedKey!.isNotEmpty) {
      return {'type': 'shared', 'key': _selectedSharedKey, 'updatedAt': atStr};
    }
    final deck = _selectedDeck;
    if (deck != null) {
      return {'type': 'local', 'name': deck.name, 'created_date': deck.createdDate.toIso8601String(), 'updatedAt': atStr};
    }
    return {'type': 'none', 'updatedAt': atStr};
  }

  Future<void> _saveSelectionState({DateTime? updatedAt}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_selectionStateKey, jsonEncode(_selectionMapWith(updatedAt ?? DateTime.now())));
    } catch (_) {}
  }

  Future<Map<String, dynamic>?> currentSelectionMap() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_selectionStateKey);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          if (decoded['type'] == 'none') return null;
          return decoded;
        }
      }
    } catch (_) {}
    final at = DateTime.fromMillisecondsSinceEpoch(0).toIso8601String();
    if (_selectedSharedKey != null && _selectedSharedKey!.isNotEmpty) {
      return {'type': 'shared', 'key': _selectedSharedKey, 'updatedAt': at};
    }
    final deck = _selectedDeck;
    if (deck != null) {
      return {'type': 'local', 'name': deck.name, 'created_date': deck.createdDate.toIso8601String(), 'updatedAt': at};
    }
    return null;
  }

  void _notifySelectionChanged() {
    final cb = onSelectionChanged;
    if (cb != null) unawaited(cb().catchError((_) {}));
  }

  Future<void> applySharedSelection({required String deckKey, required TarotDeckModel deck, required List<TarotCardModel> cards, DateTime? updatedAt}) async {
    _selectedDeck = deck;
    _currentDeckCards = cards;
    _selectedSharedKey = deckKey;
    notifyListeners();
    await _saveSharedSelection(deckKey, deck, cards);
    await _saveSelectionState(updatedAt: updatedAt);
  }

  Future<void> applyLocalSelection({required String name, required DateTime createdDate, DateTime? updatedAt}) async {
    if (_decks.isEmpty) {
      _decks = await DatabaseHelper.instance.getDecks();
    }
    TarotDeckModel? match;
    for (final d in _decks) {
      // Bộ có sẵn được tạo lúc cài app nên mỗi máy một giờ khác nhau.
      final sameDeck = name == DatabaseHelper.baseDeckName ||
          DatabaseHelper.dateKey(d.createdDate.toIso8601String()) ==
              DatabaseHelper.dateKey(createdDate.toIso8601String());
      if (d.name == name && sameDeck) {
        match = d;
        break;
      }
    }
    if (match == null) return;
    _selectedDeck = match;
    _selectedSharedKey = null;
    notifyListeners();
    await _clearSharedSelection();
    await _saveSelectionState(updatedAt: updatedAt);
    await fetchCardsForSelectedDeck();
  }
}
