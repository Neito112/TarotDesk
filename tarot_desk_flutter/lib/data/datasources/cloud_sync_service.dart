import 'dart:async';

import 'tarotdesk_api_service.dart';
import '../../core/translation_service.dart';
import '../../logic/auth_provider.dart';
import 'cloud_content.dart';
import 'database_helper.dart';
import '../models/tarot_card.dart';
import '../models/tarot_deck.dart';
import '../../logic/settings_provider.dart';
import '../../logic/deck_provider.dart';

/// What one content sync did.
class CloudSyncResult {
  const CloudSyncResult({required this.localChanged, required this.uploaded});

  /// Something from the account was added to (or updated in) the local
  /// database, so screens showing decks or history must reload.
  final bool localChanged;

  /// The account copy was out of date and has been replaced.
  final bool uploaded;
}

/// Syncs the user's decks, cards, readings and own card images with the
/// TarotDesk cloud store (the Worker backend, one JSON record per
/// Google account).
///
/// The local sqflite database stays the working store. Every sync goes
/// both ways: what the account has and this device lacks is imported,
/// then the merged result is written back when it differs (see
/// [CloudContent] for the merge rules). Local data is NEVER deleted. A
/// failed network/API call throws a [TarotdeskApiException]; the next
/// sync starts over from the local database, so nothing is lost.
class CloudSyncService {
  final AuthProvider auth;

  /// The Worker API client (tests pass their own).
  final TarotdeskApiService _api;

  /// The account record is read, changed and written back as a whole, so
  /// two writers in this app must never overlap: each waits for the
  /// previous one. Shared by all instances.
  static Future<void> _lock = Future<void>.value();

  static Future<T> _exclusive<T>(Future<T> Function() action) {
    final result = _lock.then((_) => action());
    _lock = result.then<void>((_) {}, onError: (_) {});
    return result;
  }

  /// Resolves the active system language code ('vi' / 'en' / 'zh' /
  /// 'ko' / 'ja') — normally `() => settings.language.code`,
  /// wired by the caller (see `main.dart` providers). When unset
  /// the normaliser assumes Vietnamese, which makes warming a
  /// no-op for the seeded base deck and harmless otherwise.
  final String Function()? targetLanguageCode;

  /// Lazily built normaliser: shares this service's API client
  /// and reads the session token fresh from [auth] on every
  /// call, so it never stores a token.
  TranslationService? _translator;
  TranslationService get _translationService => _translator ??=
      TranslationService(
        _api,
        sessionToken: () => auth.sessionToken,
        targetLanguageCode: () => targetLanguageCode?.call() ?? 'vi',
        userSub: () => auth.user?.sub,
      );

  CloudSyncService(this.auth, {this.targetLanguageCode, TarotdeskApiService? api})
      : _api = api ?? TarotdeskApiService();

  String _sessionToken() {
    final token = auth.sessionToken;
    if (token == null || token.isEmpty) {
      throw TarotdeskApiException('unauthorized', 'Not logged in');
    }
    return token;
  }

  /// Two-way content sync for the signed-in account. Safe to run at any
  /// time and any number of times.
  Future<CloudSyncResult> syncContent() => _exclusive(() async {
        final token = _sessionToken();
        final owner = auth.user?.sub ?? '';
        if (owner.isEmpty) {
          throw const TarotdeskApiException('unauthorized', 'Not logged in');
        }
        final cloud = await _api.getData(token);
        final db = await DatabaseHelper.instance.database;
        final imported = await CloudContent.importInto(db, owner, cloud);
        final payload = await CloudContent.buildPayload(db, owner, cloud);
        final upload = !CloudContent.sameContent(payload, cloud);
        if (upload) await _api.saveData(token, payload);
        if (imported.newDeckIds.isNotEmpty) {
          unawaited(_prepareTranslations(imported.newDeckIds));
        }
        return CloudSyncResult(
            localChanged: imported.changed, uploaded: upload);
      });

  /// NORMALISATION (i18n): warm the translation cache for decks that
  /// just arrived, and store their translations permanently for all UI
  /// languages (see TranslationService). The stored source text is never
  /// rewritten. Best-effort: a failure changes nothing here.
  Future<void> _prepareTranslations(List<int> deckIds) async {
    try {
      final db = DatabaseHelper.instance;
      final target = targetLanguageCode?.call() ?? 'vi';
      for (final deck in await db.getDecks()) {
        if (!deckIds.contains(deck.id)) continue;
        final cards = await db.getCardsByDeckId(deck.id!);
        if (cards.isEmpty) continue;
        final sourceLang = detectDeckLanguage(deck.name, cards);
        await _translationService.warmCache(
          cards,
          deckName: deck.name,
          sourceLang: sourceLang,
          targetLang: target,
        );
        await _translationService.storeDeckTranslations(
          cards,
          deckId: deck.id,
          deckName: deck.name,
          sourceLang: sourceLang,
        );
      }
    } catch (_) {}
  }

  static final DateTime _epoch = DateTime.fromMillisecondsSinceEpoch(0);

  static DateTime _parseUpdatedAt(dynamic value) {
    if (value is String) {
      final parsed = DateTime.tryParse(value);
      if (parsed != null) return parsed;
    }
    return _epoch;
  }

  static DateTime? _parseDateTime(dynamic value) {
    if (value is String) return DateTime.tryParse(value);
    return null;
  }

  Future<void> _postUsageState(String token, Map<String, dynamic> base, Map<String, dynamic> preferences, Map<String, dynamic>? selectedDeck) async {
    final map = Map<String, dynamic>.from(base);
    map['preferences'] = preferences;
    if (selectedDeck != null) map['selectedDeck'] = selectedDeck;
    await _api.saveData(token, map);
  }

  Future<void> uploadUsageState({required Map<String, dynamic> preferences, required Map<String, dynamic>? selectedDeck}) async {
    try {
      await _exclusive(() async {
        final token = _sessionToken();
        final base = await _api.getData(token);
        await _postUsageState(token, base, preferences, selectedDeck);
      });
    } catch (_) {}
  }

  Future<void> syncUsageState({required SettingsProvider settings, required DeckProvider deck}) async {
    try {
      await _exclusive(() => _syncUsageState(settings, deck));
    } catch (_) {}
  }

  Future<void> _syncUsageState(SettingsProvider settings, DeckProvider deck) async {
      final token = _sessionToken();
      final cloud = await _api.getData(token);
      var needUpload = false;
      final cloudPrefs = cloud['preferences'];
      if (cloudPrefs is Map<String, dynamic>) {
        final cloudAt = _parseUpdatedAt(cloudPrefs['updatedAt']);
        final localAt = settings.userPrefs.updatedAt;
        if (cloudAt.isAfter(localAt)) {
          settings.applyCloudPreferences(cloudPrefs);
        } else if (localAt.isAfter(cloudAt)) {
          needUpload = true;
        }
      } else {
        needUpload = true;
      }
      final cloudSel = cloud['selectedDeck'];
      final localSel = await deck.currentSelectionMap();
      if (cloudSel is Map<String, dynamic>) {
        final cloudAt = _parseUpdatedAt(cloudSel['updatedAt']);
        final localAt = _parseUpdatedAt(localSel?['updatedAt']);
        if (cloudAt.isAfter(localAt)) {
          await _applyCloudSelection(token, deck, cloudSel);
        } else if (localAt.isAfter(cloudAt)) {
          needUpload = true;
        }
      } else if (localSel != null) {
        needUpload = true;
      }
      if (needUpload) {
        await _postUsageState(token, cloud, settings.userPrefs.toMap(), await deck.currentSelectionMap());
      }
  }

  Future<void> _applyCloudSelection(String token, DeckProvider deck, Map<String, dynamic> sel) async {
    final type = sel['type'] as String?;
    final cloudAt = _parseUpdatedAt(sel['updatedAt']);
    if (type == 'shared') {
      final key = sel['key'] as String?;
      if (key == null || key.isEmpty) return;
      final entries = await _api.listSharedDecks(token);
      Map<String, dynamic>? match;
      for (final entry in entries) {
        if ((entry['id']?.toString() ?? '') == key) {
          match = entry;
          break;
        }
      }
      if (match == null) return;
      final deckRaw = match['deck'];
      final deckModel = deckRaw is Map ? _tryParseDeck(Map<String, dynamic>.from(deckRaw)) : null;
      final cards = _parseSharedCards(match);
      if (deckModel == null || cards == null || cards.isEmpty) return;
      await deck.applySharedSelection(deckKey: key, deck: deckModel, cards: cards, updatedAt: cloudAt);
    } else if (type == 'local') {
      final name = sel['name'] as String?;
      final created = _parseDateTime(sel['created_date']);
      if (name == null || name.isEmpty || created == null) return;
      await deck.applyLocalSelection(name: name, createdDate: created, updatedAt: cloudAt);
    }
  }

  List<TarotCardModel>? _parseSharedCards(Map<String, dynamic> entry) {
    final raw = entry['cards'];
    if (raw is! List) return null;
    final cards = <TarotCardModel>[];
    for (final item in raw) {
      if (item is! Map) return null;
      final cardMap = Map<String, dynamic>.from(item);
      cardMap.remove('id');
      cardMap['deck_id'] = 0;
      final card = _tryParseCard(cardMap);
      if (card == null) return null;
      cards.add(card);
    }
    return cards;
  }

  TarotDeckModel? _tryParseDeck(Map<String, dynamic> map) {
    try {
      return TarotDeckModel.fromMap(map);
    } catch (_) {
      return null;
    }
  }

  TarotCardModel? _tryParseCard(Map<String, dynamic> map) {
    try {
      return TarotCardModel.fromMap(map);
    } catch (_) {
      return null;
    }
  }
}
