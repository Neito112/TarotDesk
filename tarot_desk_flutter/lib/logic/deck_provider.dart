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
    _isLoading = false;
    notifyListeners();
  }

  Future<void> fetchCardsForSelectedDeck() async {
    if (_selectedDeck == null || _selectedDeck!.id == null) {
      _currentDeckCards = [];
      notifyListeners();
      return;
    }
    _currentDeckCards =
        await DatabaseHelper.instance.getCardsByDeck(_selectedDeck!.id!);
    notifyListeners();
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

  Future<void> createDeck(String deckName, String description) async {
    final newDeck = TarotDeckModel(name: deckName, createdDate: DateTime.now());
    await DatabaseHelper.instance.createDeck(newDeck);
    await fetchDecks();
  }

  Future<void> createFullDeckWithCards(
      String deckName, String description, List<TarotCardModel> cards) async {
    final newDeck = TarotDeckModel(name: deckName, createdDate: DateTime.now());
    final deckId = await DatabaseHelper.instance.createDeck(newDeck);
    for (final card in cards) {
      await DatabaseHelper.instance.createCard(
        card.copyWith(deckId: deckId),
      );
    }
    await fetchDecks();
    final createdDeck =
        _decks.firstWhere((deck) => deck.id == deckId, orElse: () => newDeck);
    selectDeck(createdDeck);
  }

  Future<void> deleteDeck(int deckId) async {
    await DatabaseHelper.instance.deleteDeck(deckId);
    if (_selectedDeck?.id == deckId) {
      _selectedDeck = null;
      _currentDeckCards = [];
    }
    await fetchDecks();
  }

  Future<void> addCardToDeck(TarotCardModel card) async {
    await DatabaseHelper.instance.createCard(card);
    if (_selectedDeck?.id == card.deckId) {
      await fetchCardsForSelectedDeck();
    }
  }

  /// Khôi phục lựa chọn bộ chung đã lưu (§59): đọc khóa server đã
  /// lưu rồi hỏi server lấy lại deck + cards (dùng cache từ lần
  /// chọn trước nếu server chưa có thay đổi).
  Future<void> restoreSharedSelection() async {
    await _restoreSharedSelection();
  }

  /// Chọn một bộ chung làm bộ đang dùng (§59). Không ghi DB local;
  /// chỉ lưu khóa server + snapshot deck/cards vào SharedPreferences
  /// để lần mở app sau khôi phục ngay không cần mạng.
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

  Future<void> _saveSharedSelection(
      String deckKey, TarotDeckModel deck, List<TarotCardModel> cards) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_sharedSelectionKey, jsonEncode({
        'key': deckKey,
        'deck': deck.toMap(),
        'cards': cards.map((card) => card.toMap()).toList(),
      }));
    } catch (_) {}
  }

  Future<void> _clearSharedSelection() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_sharedSelectionKey);
    } catch (_) {}
  }

  Future<void> _restoreSharedSelection() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_sharedSelectionKey);
      if (raw == null || raw.isEmpty) return;
      final data = jsonDecode(raw);
      if (data is! Map<String, dynamic>) return;
      final key = data['key'] as String?;
      final deckRaw = data['deck'];
      final cardsRaw = data['cards'];
      if (key == null ||
          key.isEmpty ||
          deckRaw is! Map<String, dynamic> ||
          cardsRaw is! List) {
        return;
      }
      final deck = TarotDeckModel.fromMap(deckRaw);
      final cards = <TarotCardModel>[];
      for (final item in cardsRaw) {
        if (item is! Map<String, dynamic>) return;
        cards.add(TarotCardModel.fromMap(item));
      }
      _selectedDeck = deck;
      _currentDeckCards = cards;
      _selectedSharedKey = key;
      notifyListeners();
    } catch (_) {}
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
      if (d.name == name && d.createdDate.toIso8601String() == createdDate.toIso8601String()) {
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
