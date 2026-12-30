import 'dart:async';
import 'dart:math';
import 'dart:ui'; // Cần thiết cho PointerDeviceKind và kéo thả bằng chuột
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';
import '../../core/display_labels.dart';
import '../../core/responsive.dart'; import '../../core/tarot_router_api.dart';
import '../../core/translation_service.dart';
import '../../data/models/tarot_card.dart';
import '../../data/models/tarot_reading.dart';
import '../../data/models/user_preferences.dart';
import '../../logic/deck_provider.dart';
import '../../logic/reading_provider.dart';
import '../../logic/settings_provider.dart';
import '../widgets/glass_panel.dart';
import '../widgets/localized_card_text.dart';
import '../widgets/localized_content_text.dart';
import '../widgets/mystic_music_player.dart';
import '../widgets/smoke_particle_effect.dart';
import '../widgets/floating_card.dart';
import '../widgets/table_kit.dart';
import '../widgets/tarot_card_image.dart';

/// Màn hình Trải bài (layout v19).
///
/// Từ trên xuống: thanh tiêu đề trong suốt, rồi mặt bàn gồm xấp bài, lá đang
/// đọc và khung nghĩa, rồi khay các lá đã rút trải hết bề ngang.
/// - Máy tính, máy tính bảng: ba thứ trên bàn nằm cùng một hàng.
/// - Điện thoại: xấp bài và lá ở trên, khung nghĩa ở dưới.
/// - Khay chỉ hiện khi đã rút lá hoặc có lượt xáo cũ.
/// - Bảng chọn lá thay chỗ mặt bàn khi mở, không đè lên khay.
///
/// Một lá chỉ ở đúng một nơi: lá đang đọc không có trong khay.
/// Cỡ lá trong khay ([_trayCardHeight]) là cỡ chủ app đã chốt 30/12/2026.
class NewReadingScreen extends StatefulWidget {
  const NewReadingScreen({Key? key}) : super(key: key);

  @override
  State<NewReadingScreen> createState() => _NewReadingScreenState();
}

class _NewReadingScreenState extends State<NewReadingScreen> {
  // Lá đang được đọc (panel giải nghĩa bên phải hiện nội dung của
  // lá này). -1 = chưa chọn lá nào, chỉ nhìn bàn.
  int _selectedCardIndex = -1;
  final List<ReadingRound> _closedRounds = [];
  
  bool _showSelectionPanel = false; // Trạng thái mở khay chọn bài từ xấp bài
  TarotSuit _selectedSuit = TarotSuit.major; // Nhóm bài được chọn mặc định ban đầu là Ẩn Chính
  String? _lastDrawnId; // Lá vừa rút: bay từ xấp bài vào vị trí đọc trên màn hình (desktop) / bay lên (phone)
  String? _lastTraySelectedId; // Lá vừa chọn từ khay: bay từ khay lên sân khấu (mục 5).
  // Bay về khay 2 pha (mục 5): `from` đo được ngay (lá còn trên sân khấu),
  // `to` chỉ đo được SAU rebuild (lá đã về khay, ô khay đã build). Giữa 2
  // pha, ô khay của lá ẩn đi (xem isFlyingToTray) để không thấy lá hiện
  // trong khay trước khi flight bắt đầu.
  TarotCardModel? _pendingFlightCard;
  Rect? _pendingFlightFrom;
  /// §70.1a: vị trí tap-down trên lá sân khấu (để _collectStageCard biết
  /// tap đó có rơi lên nút × không — nếu có thì bỏ qua, để × tự xử lý).
  Offset? _cardTapDownPosition;

  /// §70.1a: key để đo rect nút × sân khấu (desktop + mobile dùng chung
  /// — chỉ 1 sân khấu tồn tại tại 1 thời điểm).
final Map<String, GlobalKey> _stageXKeys = {}; // §70.1a2: key × theo khóa lá (như _stageCardKeys) — key chung trùng trong lúc AnimatedSwitcher chuyển lá.
  GlobalKey _stageXKeyFor(TarotCardModel card) => _stageXKeys.putIfAbsent(_cardKey(card), () => GlobalKey());
  bool _tableArtPrecached = false; // Tranh bàn (gỗ/khăn/decor) đã nạp trước chưa.
  // WIRING (V2 display path): id bộ bài đã nạp bản dịch vĩnh viễn
  // (để không nạp lại mỗi lần didChangeDependencies chạy).
  int? _preloadedDeckId;
  // Thanh cuộn của panel giải nghĩa (luôn hiện để thấy còn nội dung).
  final ScrollController _meaningScrollController = ScrollController();

  // Nhạc huyền bí (YouTube): controller + bài đang phát + ô nhập link.
  // Player YoutubePlayer nằm trong hộp 1×1 ở góc trên-trái của Stack
  // thân màn hình (giữ trong cây để nhạc chạy nền khi đóng panel
  // nhạc) — KHÔNG dùng Offstage vì iframe YouTube trong Offstage
  // không gắn được vào DOM trên Flutter web (làm trống cả thân màn
  // hình và lệnh phát không tới được). Nhạc KHÔNG tự phát khi mở
  // màn (autoPlay: false) — người dùng chạm một bài (hoặc nút phát)
  // mới phát, đúng luật autoplay của trình duyệt (phát tiếng phải
  // sau cử chỉ của người dùng).
  late final YoutubePlayerController _musicController =
      YoutubePlayerController.fromVideoId(
    videoId: kMysticTracks[0].videoId,
    autoPlay: false,
    params: const YoutubePlayerParams(
      showControls: false,
      showFullscreenButton: false,
      mute: false,
    ),
  );
  int _musicTrackIndex = 0; // -1 = đang phát link YouTube tự nhập
  String _musicTitle = kMysticTracks[0].title;
  final TextEditingController _ytLinkController = TextEditingController();
  double _musicVolume = 80; // 0..100

  // Bay về khay: lá rời sân khấu bay LIỀN MẠCH về đúng vị trí của
  // nó trong khay (không ngắt cảnh, không mờ dần rồi hiện). Một
  // flight tại một thời điểm. Lá trong khay ẩn đi trong lúc bay rồi
  // hiện lại đúng lúc đáp xuống (cùng rect nên không thấy nhảy).
  // Chỉ chạy trên desktop (sân khấu + khay cùng trong body PC);
  // phone giữ trượt xuống + mờ dần như cũ.
  final GlobalKey _flightLayerKey = GlobalKey(); final GlobalKey _trayContainerKey = GlobalKey();
  // Key sân khấu theo khóa lá (§63: _cardKey — không dùng id lá:
  // lá bộ chung không có id (null) nên mọi lá chung một key null,
  // trùng GlobalKey trong khay. Không dùng một GlobalKey chung:
  // trong lúc AnimatedSwitcher chuyển lá, lá cũ + lá mới cùng
  // nằm trong cây — một key chung là trùng key, Flutter báo lỗi).
  final Map<String, GlobalKey> _stageCardKeys = {};
  final Map<String, GlobalKey> _trayItemKeys = {};
  _TrayFlight? _trayFlight;

  /// Lá đang hiển thị trên sân khấu (null = chưa rút lá nào).
  TarotCardModel? _currentStageCard() {
    final drawnCards = context.read<ReadingProvider>().drawnCards;
    if (drawnCards.isEmpty ||
        _selectedCardIndex < 0 ||
        _selectedCardIndex >= drawnCards.length) {
      return null;
    }
    return drawnCards[_selectedCardIndex];
  }

  /// Rect của một widget (theo key) đổi sang tọa độ của lớp bay
  /// (Stack bọc body desktop). Null = widget chưa build / không
  /// đo được (lá trong khay bị cuộn ra ngoài) → bỏ flight.
  Rect? _rectInFlightLayer(GlobalKey key) {
    final ctx = key.currentContext;
    final layerCtx = _flightLayerKey.currentContext;
    if (ctx == null || layerCtx == null) return null;
    final box = ctx.findRenderObject() as RenderBox?;
    final layerBox = layerCtx.findRenderObject() as RenderBox?;
    if (box == null || layerBox == null || !box.hasSize) return null;
    final topLeft =
        layerBox.globalToLocal(box.localToGlobal(Offset.zero));
    return topLeft & box.size;
  }

  /// Bắt đầu flight về khay cho lá `outgoing` (đang trên sân khấu).
  /// PHẢI gọi ngay trước 1 setState làm lá rời sân khấu (đổi lá / thu lá);
  /// không gọi độc lập (post-frame callback đo `to` sau rebuild đó).
  /// `from` đo ngay (rect sân khấu còn trong cây); `to` đo trong
  /// post-frame callback (lá đã về khay, ô khay đã build). Nếu đo không
  /// được bên nào thì bỏ flight, giữ hiệu ứng cũ (switcher / hiện ngay).
  void _beginTrayFlight(TarotCardModel outgoing) {
    final stageKey = _stageCardKeys[_cardKey(outgoing)];
    final from = stageKey == null ? null : _rectInFlightLayer(stageKey);
    if (from == null) return; // Không đo được điểm đi → giữ hiệu ứng cũ.
    _pendingFlightCard = outgoing;
    _pendingFlightFrom = from;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final pendingCard = _pendingFlightCard;
      final pendingFrom = _pendingFlightFrom;
      _pendingFlightCard = null;
      _pendingFlightFrom = null;
      if (pendingCard == null || pendingFrom == null) return;
      if (!_isSameCard(pendingCard, outgoing)) return; // Đã có flight mới hơn.
      final trayKey = _trayItemKeys[_cardKey(outgoing)];
      var to = trayKey == null ? null : _rectInFlightLayer(trayKey); if (to == null) { final trayRect = _rectInFlightLayer(_trayContainerKey); if (trayRect != null) { final h = _trayCardHeight(context); to = Rect.fromLTWH(trayRect.left + 8, trayRect.top + CornerX.inset, h * from.width / from.height, h); } }
      if (to == null) {
        // Ô khay bị cuộn ra ngoài / không đo được → bỏ flight, lá hiện
        // lại trong khay như cũ (cần 1 setState để bỏ trạng thái ẩn).
        setState(() {});
        return;
      }
      setState(() {
        _trayFlight = _TrayFlight(card: outgoing, from: pendingFrom, to: to!);
      });
    });
  }

  /// §70.1a: điểm chạm (tọa độ global) có rơi lên nút × sân khấu không.
  /// Dùng rect thật của nút × (đo qua _stageXKey), nới 4px cho dễ bấm.
  bool _isPointOnStageX(Offset globalPoint) {
        final card = _currentStageCard();
    if (card == null) return false;
    final key = _stageXKeys[_cardKey(card)];
    if (key == null) return false;
    final box = key.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return false;
    final rect = box.localToGlobal(Offset.zero) & box.size;
    return rect.inflate(4).contains(globalPoint);
  }
  @override
  void initState() { super.initState(); BackLayers.register(_closeTopLayerForBack); } bool _closeTopLayerForBack() { if (!mounted || !(ModalRoute.of(context)?.isCurrent ?? true)) return false; if (_showSelectionPanel) { setState(() => _showSelectionPanel = false); return true; } if (_currentStageCard() != null) { _collectStageCard(); return true; } return false; } void _reopenRoundToTray(int roundIndex) { if (roundIndex < 0 || roundIndex >= _closedRounds.length) return; final provider = context.read<ReadingProvider>(); final currentCards = List<TarotCardModel>.of(provider.drawnCards); final currentReversed = List<bool>.of(provider.isReversedStates); final round = _closedRounds[roundIndex]; setState(() { _closedRounds.removeAt(roundIndex); if (currentCards.isNotEmpty) _closedRounds.add(ReadingRound(question: 'Lượt ${_closedRounds.length + 1}', date: DateTime.now(), cards: currentCards, isReversed: currentReversed)); _selectedCardIndex = -1; _showSelectionPanel = false; _trayFlight = null; }); provider.startManualReading(provider.currentReadingTitle); for (var i = 0; i < round.cards.length; i++) { provider.addCardToReading(round.cards[i], isReversed: i < round.isReversed.length && round.isReversed[i]); } } void dispose() { BackLayers.unregister(_closeTopLayerForBack);
    _meaningScrollController.dispose();
    _musicController.close();
    _ytLinkController.dispose();
    super.dispose();
  }

  // Mật độ gọn cho PC 4K: mọi thứ nhỏ lại, bàn chiếm toàn bộ khung hình.
  bool get _isDesktop => Responsive.isDesktop(context);
  bool get _isPhone => Responsive.isPhone(context);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Nạp trước tranh bàn LỚN (gỗ 2.6MB, khăn 1.3MB, decor) để
    // giải mã + đưa lên GPU TRƯỚC khung hình đầu tiên, không phải
    // giữa hoạt ảnh rút bài (giải mã giữa chuyến bay = giật).
    // Chỉ nạp 1 lần; tranh lá bài đã ấm sẵn qua lưới chọn bài.
    if (!_tableArtPrecached) {
      _tableArtPrecached = true;
      for (final asset in const [
        'assets/images/scene_teal.jpg',
        'assets/images/scene_green.jpg',
        'assets/images/scene_beige.jpg',
        'assets/images/scene_burgundy.jpg',
        'assets/images/scene_blue.jpg',
      ]) {
        precacheImage(AssetImage(asset), context);
      }
    }
    // WIRING (V2 display path): nạp bản dịch vĩnh viễn đã lưu của
    // bộ bài đang trải (ngôn ngữ hiện tại) để các lá vẽ từ bản đã
    // lưu thay vì dịch theo yêu cầu từng lá. Chỉ nạp một lần cho
    // mỗi bộ bài; nếu lá chưa tải xong (danh sách rỗng) thì để lần
    // didChangeDependencies sau (khi DeckProvider báo lá đã tải)
    // nạp lại. Nạp nền, không chặn màn hình — bàn phải hiện ngay;
    // bản đã lưu sẽ kịp cho các lá rút/chọn sau đó và cho lần mở
    // sau. (Khác deck_detail — ở đó chờ trước khi hiện lưới vì
    // lưới là toàn bộ nội dung màn hình.) Khách chưa đăng nhập
    // vẫn nạp được bộ bài cơ bản (dữ liệu chung, công khai).
    final deckProvider = context.read<DeckProvider>();
    final deck = deckProvider.selectedDeck;
    final deckCards = deckProvider.currentDeckCards;
    if (deck?.id != null &&
        deckCards.isNotEmpty &&
        _preloadedDeckId != deck!.id) {
      _preloadedDeckId = deck.id;
      unawaited(context.read<TranslationService>().preloadLocalDeck(
            deckId: deck.id,
            deckName: deck.name,
            cards: deckCards,
          ));
    }
  }

  /// Chiều cao một lá trong khay. Cỡ này chủ app đã thử và chốt.
  double _trayCardHeight(BuildContext context) {
    final h = MediaQuery.sizeOf(context).height;
    if (_isDesktop) return (h * 0.196).clamp(120.0, 216.0);
    // Máy tính bảng, hoặc điện thoại xoay ngang: màn thấp thì khay thấp theo.
    return min(_isPhone ? 128.0 : 140.0, h * 0.3);
  }

  /// Chọn một lá để đọc: lá hiện trên màn hình (lá lớn + panel
  /// giải nghĩa ngay bên cạnh). Dùng chung cho chạm vào lá trong
  /// khay và (phone) chạm vào lá đang xem. BẢO TOÀN SỐ LƯỢNG LÁ:
  /// lá được chọn RỜI KHAY lên sân khấu, lá đang trên sân khấu
  /// (nếu có) THU XUỐNG KHAY — một lá chỉ ở đúng một nơi tại một
  /// thời điểm, không bao giờ hiện cả hai chỗ cùng lúc.
  /// §70 mục 5: lá cũ bay chậm về khay (_beginTrayFlight), lá mới
  /// bay chậm từ khay lên sân khấu (_lastTraySelectedId, 800ms).
  void _selectCard(int index) {
    final drawnCards = context.read<ReadingProvider>().drawnCards;
    if (index < 0 || index >= drawnCards.length) return;
    if (index == _selectedCardIndex) return; // Đang đọc lá này rồi.
    final outgoing = _currentStageCard();
    if (outgoing != null) _beginTrayFlight(outgoing);
    final selectedKey = _cardKey(drawnCards[index]);
    setState(() {
      _selectedCardIndex = index;
      _showSelectionPanel = false;
      _lastDrawnId = null; // Hết trạng thái "vừa rút".
      _lastTraySelectedId = selectedKey;
    });
    // Sau 800ms (hết bay vào), bỏ dấu "vừa chọn từ khay" để lá không
    // chạy lại hoạt ảnh khi màn hình build lại (đổi khăn...).
    Future.delayed(const Duration(milliseconds: 800), () {
      if (mounted && _lastTraySelectedId == selectedKey) {
        setState(() => _lastTraySelectedId = null);
      }
    });
  }
  /// Thu lá đang trên sân khấu xuống khay: ấn vào hình ảnh lá bài
  /// đang hiện giữa màn hình thì lá đó thu xuống khay, sân khấu
  /// trống (không còn lá nào đang đọc). Lá đó sau đó hiện trong
  /// khay — ấn vào nó trong khay thì nó lại lên sân khấu.
  /// Không làm gì nếu sân khấu đang trống.
  /// §70 mục 5: thu lá = bay chậm về khay (800ms, _beginTrayFlight),
  /// không còn biến mất tức thì như trước.
  void _collectStageCard({bool fromClose = false}) {
    // §70.1a: tap rơi lên nút × thì KHÔNG thu lá — để × tự xử lý
    // (tránh × xóa + lá thu cùng chạy khi cả 2 detector cùng trúng).
    final down = _cardTapDownPosition;
    _cardTapDownPosition = null;
    if (!fromClose && down != null && _isPointOnStageX(down)) return; // X đóng chi tiết (fromClose) thì thu lá về khay, không xóa lá
    final outgoing = _currentStageCard();
    if (outgoing == null) return;
    _beginTrayFlight(outgoing); setState(() { _selectedCardIndex = -1; _lastDrawnId = null; _lastTraySelectedId = null; }); }
  void _clearTable(ReadingProvider readingProvider, {bool openPicker = false}) {
    readingProvider.startManualReading(readingProvider.currentReadingTitle);
    setState(() {
      _selectedCardIndex = -1;
      _showSelectionPanel = openPicker;
      _lastDrawnId = null;
    });
  }

  void _reshuffle(ReadingProvider readingProvider) {
    final drawnCards = readingProvider.drawnCards;
    if (drawnCards.isEmpty) return;
    final settings = context.read<SettingsProvider>();
    _closedRounds.add(ReadingRound(
      question: '${settings.tr('reading.roundDefault')} ${_closedRounds.length + 1}',
      date: DateTime.now(),
      cards: List.from(drawnCards),
      isReversed: List.from(readingProvider.isReversedStates),
      ));
    _clearTable(readingProvider, openPicker: true);
  }

  List<ReadingRound>? _buildRoundsForSave() {
    if (_closedRounds.isEmpty) return null;
    final rounds = List<ReadingRound>.from(_closedRounds);
    final readingProvider = context.read<ReadingProvider>();
    final settings = context.read<SettingsProvider>();
    final drawnCards = readingProvider.drawnCards;
    if (drawnCards.isNotEmpty) {
      rounds.add(ReadingRound(
        question: '${settings.tr('reading.roundDefault')} ${rounds.length + 1}',
        date: DateTime.now(),
        cards: List.from(drawnCards),
        isReversed: List.from(readingProvider.isReversedStates),
        ));
    }
    return rounds;
  }

  /// §70.1a: xóa lá đang hiển thị trên sân khấu — tìm index THEO KHÓA LÁ
  /// lúc bấm (không dùng _selectedCardIndex thô: index đó có thể lệch
  /// sau rút từ panel). Không tìm thấy lá thì không làm gì.
  void _deleteStageCard(TarotCardModel card) {
    final drawnCards = context.read<ReadingProvider>().drawnCards;
    final index = drawnCards.indexWhere((dc) => _isSameCard(dc, card));
    if (index < 0) return;
    _deleteTrayCard(index);
  }

  void _deleteTrayCard(int drawnIndex) {
    final drawnCards = context.read<ReadingProvider>().drawnCards;
    if (drawnIndex < 0 || drawnIndex >= drawnCards.length) return;
    final deletedKey = _cardKey(drawnCards[drawnIndex]);
    setState(() {
      if (drawnIndex == _selectedCardIndex) {
        _selectedCardIndex = drawnCards.length > 1
              ? (drawnIndex < drawnCards.length - 1 ? drawnIndex : drawnIndex - 1)
      : -1;
      } else if (drawnIndex < _selectedCardIndex) {
        _selectedCardIndex = -1;
      }
    if (_lastDrawnId == deletedKey) _lastDrawnId = null;
      _trayItemKeys.remove(deletedKey);
      _stageCardKeys.remove(deletedKey);
    });
    context.read<ReadingProvider>().removeCardFromReading(drawnIndex);
  }

  /// Khóa định danh một lá bài trong màn trải (§63): lá local có
  /// id DB (duy nhất), lá bộ chung (§59) không có id (null) nên
  /// dùng tên + ảnh — duy nhất trong một bộ. So sánh bằng id trực
  /// tiếp (`dc.id == card.id`) làm mọi lá bộ chung đều "trùng"
  /// nhau (null == null): chỉ rút được 1 lá rồi cả khay chọn mờ
  /// hết, và mọi lá chung một GlobalKey (key null) trong khay.
  String _cardKey(TarotCardModel card) =>
      card.id != null ? 'id:${card.id}' : 'name:${card.name}|${card.imagePath}';

  /// Hai lá có phải cùng một lá không (theo _cardKey).
  bool _isSameCard(TarotCardModel a, TarotCardModel b) =>
      _cardKey(a) == _cardKey(b);

  /// Rút một lá từ bộ bài: lá hiện lên sân khấu (lá đang đọc) và
  /// KHÔNG hiện trong khay (bảo toàn số lượng lá — một lá chỉ ở
  /// đúng một nơi). Lá đang trên sân khấu (nếu có) THU XUỐNG KHAY
  /// rồi lá mới bay từ xấp bài vào sân. Trả về false nếu lá đã rút rồi.
  bool _drawCardModel(TarotCardModel card) {
    final readingProvider = context.read<ReadingProvider>();
    if (readingProvider.drawnCards.any((dc) => _isSameCard(dc, card))) {
      return false;
    }
    final outgoing = _currentStageCard();
    if (outgoing != null) _beginTrayFlight(outgoing);
    readingProvider.addCardToReading(card);
    setState(() {
      _lastDrawnId = _cardKey(card);
      _selectedCardIndex = readingProvider.drawnCards.length - 1;
    });
    // Sau khi hoạt ảnh rút xong (~800ms), bỏ dấu "vừa rút" để lá
    // không chạy lại hoạt ảnh khi màn hình build lại (đổi khăn...).
    final drawnId = _cardKey(card);
    Future.delayed(const Duration(milliseconds: 800), () {
      if (mounted && _lastDrawnId == drawnId) {
        setState(() => _lastDrawnId = null);
      }
    });
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final theme = settings.currentThemeData;
    final readingProvider = context.watch<ReadingProvider>();
    final deckProvider = context.watch<DeckProvider>();

    final drawnCards = readingProvider.drawnCards;
    final deckCards = deckProvider.currentDeckCards;
    final prefs = settings.userPrefs;

    return Scaffold(
      backgroundColor: Colors.transparent,
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        centerTitle: true,
        title: GestureDetector(
          onTap: () => _showEditTitleDialog(context, readingProvider),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: LocalizedReadingName(
                  name: readingProvider.currentReadingTitle,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: const Color(0xFFF3EAD9),
                    fontFamily: kTableFont,
                    fontWeight: FontWeight.w400,
                    fontSize: _isPhone ? 19 : 25,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Icon(Icons.edit, size: 15, color: theme.primaryColor),
            ],
          ),
        ),
        backgroundColor: Colors.transparent,
        foregroundColor: theme.primaryColor,
        elevation: 0,
        scrolledUnderElevation: 0,
        actions: [
          // Nhạc huyền bí: mở panel chọn bài / nhập link YouTube.
          // Nốt nhạc vàng khi đang phát, vàng nhạt khi dừng.
          YoutubeValueBuilder(
            controller: _musicController,
            builder: (context, value) {
              final playing =
                  value.playerState == PlayerState.playing;
              return IconButton(
                icon: Icon(
                  Icons.music_note,
                  color: playing ? Colors.amber : theme.primaryColor,
                ),
                tooltip: playing
                    ? settings.tr('reading.musicPlaying')
                    : settings.tr('reading.music'),
                onPressed: () => _openMusicSheet(context, theme),
              );
            },
          ),
          // Đổi bàn / khăn / đồ decor ngay trong lúc trải bài.
          IconButton(
            icon: const Icon(Icons.tune),
            tooltip: settings.tr('reading.changeTable'),
            onPressed: () => _showTableSettingsDialog(context),
          ),
          IconButton(
            icon: const Icon(Icons.save),
            tooltip: settings.tr('reading.saveReading'),
        onPressed: () async {
          if (readingProvider.drawnCards.isEmpty && _closedRounds.isEmpty) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(settings.tr('reading.saveNeedsCard'))),
              );
            return;
          }
          final sharedKey = deckProvider.selectedSharedKey;
          final deckName = deckProvider.selectedDeck?.name;
          await readingProvider.saveCurrentReading(
            deckId: deckProvider.selectedDeck?.id,
            deckKey: sharedKey,
            deckName: deckName,
            rounds: _buildRoundsForSave(),
            );
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(settings.tr('reading.savedToHistory'))),
              );
          }
        },
          ),
        ],
      ),
      body: Stack(key: _flightLayerKey,
        children: [
          Positioned.fill(
            child: _buildTableBackground(prefs, SmokeParticleEffect(enableSmoke: settings.userPrefs.enableSmokeParticles, child:
          SafeArea(
            bottom: false,
            child: Column(
              children: [
                Expanded(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 300),
                    child: _showSelectionPanel
                        ? Center(
                            child: ConstrainedBox(
                              constraints: BoxConstraints(
                                  maxWidth: _isDesktop ? 1280 : 720),
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                                child: _buildSelectionPanelWithEsc(
                                    deckCards, readingProvider, theme),
                              ),
                            ),
                          )
                        : _buildTable(theme),
                  ),
                ),
                _buildTray(drawnCards, readingProvider, theme),
              ],
            ),
          ),
        ),
      ),
    ),
    Positioned.fill(child: GoldFrame(color: theme.primaryColor)),
    // Player nhạc YouTube: KHÔNG dùng Offstage — trên Flutter web,
    // HtmlElementView (iframe YouTube) nằm trong Offstage không gắn
    // được vào DOM nên widget YoutubePlayer lỗi ngay lúc build,
    // làm CẢ THÂN màn hình trải bài trống (chỉ còn AppBar) và lệnh
    // phát không tới được iframe (trạng thái không bao giờ thành
    // "đang phát", nút vẫn ▶, nốt nhạc không vàng). Thay vào đó
    // giữ player trong cây với kích thước 1×1 ở góc trên-trái
    // (gần như vô hình) để iframe được tạo và nhạc chạy nền khi
    // đóng panel nhạc.
    if (_trayFlight != null) _buildTrayFlightOverlay(theme),
          Positioned(
      left: 0,
      top: 0,
      child: SizedBox(
        width: 1,
        height: 1,
        child: YoutubePlayer(
          controller: _musicController,
          aspectRatio: 16 / 9,
        ),
      ),
    ),
  ],
      ),
    );
  }

  /// Lớp bay về khay: lá rời sân khấu bay từ rect sân khấu về
  /// đúng rect ô của nó trong khay, MỘT tween duy nhất, chỉ
  /// transform (dịch + scale, easeOutCubic 500ms — cùng nhịp với
  /// flight rút bài), đáp xuống là đứng yên. Không đo layout khi
  /// bay, không hai hoạt ảnh cùng lúc trên cùng một thuộc tính.
  /// Lá trong khay ẩn đi trong lúc bay, hiện lại đúng lúc đáp
  /// (cùng rect) nên không thấy ngắt cảnh.
  Widget _buildTrayFlightOverlay(dynamic theme) {
    final flight = _trayFlight!;
    final toScale = flight.to.width / flight.from.width;
    final dx = flight.to.left - flight.from.left;
    final dy = flight.to.top - flight.from.top;
    return Positioned(
      left: flight.from.left,
      top: flight.from.top,
      width: flight.from.width,
      height: flight.from.height,
      child: IgnorePointer(
        child: TweenAnimationBuilder<double>(
          tween: Tween<double>(begin: 0.0, end: 1.0),
          duration: const Duration(milliseconds: 800),
          curve: Curves.easeInOutCubic,
          onEnd: () {
            if (mounted && _trayFlight == flight) {
              setState(() => _trayFlight = null);
            }
          },
          builder: (context, v, child) {
            return Transform(
              alignment: Alignment.topLeft,
              transform: Matrix4.identity()
                ..translate(dx * v, dy * v)
                ..scale(1 + (toScale - 1) * v),
              child: child,
            );
          },
          child: RepaintBoundary(
            child: SizedBox(
              width: flight.from.width,
              height: flight.from.height,
              child: CardFrame(
                  card: flight.card, height: flight.from.height),
            ),
          ),
        ),
      ),
    );
  }

  String drawnCardsCountText(SettingsProvider settings) {
    final n = context.read<ReadingProvider>().drawnCards.length;
    return n == 0
        ? settings.tr('reading.noCardsDrawn')
        : settings.tr('reading.drawnCount').replaceAll('{n}', '$n');
  }

  /// Mặt bàn: xấp bài, lá đang đọc, khung nghĩa. Chưa có lá đang đọc thì là
  /// xấp bài to kèm một câu mời rút.
  Widget _buildTable(dynamic theme) {
    final settings = context.watch<SettingsProvider>();
    final active = _currentStageCard();
    final back = context.watch<DeckProvider>().selectedDeck?.backImageUrl;
    void openPicker() => setState(() => _showSelectionPanel = true);

    return LayoutBuilder(builder: (context, c) {
      final phone = _isPhone;
      if (active == null) {
        final pile = DeckPile(
          height: min(phone ? 250.0 : 400.0, c.maxHeight * 0.62),
          imageUrl: back,
          tooltip: settings.tr('reading.selectCard'),
          onTap: openPicker,
        );
        return Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Flex(
              direction: phone ? Axis.vertical : Axis.horizontal,
              mainAxisSize: MainAxisSize.min,
              children: [
                pile,
                SizedBox(width: 44, height: phone ? 28 : 0),
                _buildInvite(theme, openPicker),
              ],
            ),
          ),
        );
      }

      // Chừa 14px cho nhịp nổi của lá và 10px cho nút × ở góc.
      final cardH = phone
          ? (c.maxHeight * 0.47).clamp(130.0, 300.0)
          : max(
              110.0,
              min(min(620.0, c.maxHeight - 38),
                  c.maxWidth * (_isDesktop ? 0.42 : 0.44)));
      final pile = DeckPile(
        height: phone ? cardH * 0.62 : min(400.0, cardH * 0.72),
        imageUrl: back,
        tooltip: settings.tr('reading.selectCard'),
        onTap: openPicker,
      );
      final card = _buildStageSwitcher(active, theme, cardH);
      final panel = _buildMeaningPanel(active, theme);

      if (phone) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 2, 16, 10),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [pile, const SizedBox(width: 26), card],
              ),
              const SizedBox(height: 8),
              Expanded(child: SizedBox(width: double.infinity, child: panel)),
            ],
          ),
        );
      }
      final gap = _isDesktop ? 48.0 : 24.0;
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              pile,
              SizedBox(width: gap),
              card,
              SizedBox(width: gap - 12),
              Flexible(
                child: ConstrainedBox(
                  constraints:
                      BoxConstraints(maxWidth: 560, maxHeight: cardH),
                  child: panel,
                ),
              ),
            ],
          ),
        ),
      );
    });
  }

  /// Nút vàng và một câu hướng dẫn, đặt cạnh xấp bài khi bàn đang trống.
  Widget _buildInvite(dynamic theme, VoidCallback onTap) {
    final settings = context.watch<SettingsProvider>();
    final hasDrawn = context.watch<ReadingProvider>().drawnCards.isNotEmpty;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 300),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment:
            _isPhone ? CrossAxisAlignment.center : CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: 48,
            child: ElevatedButton.icon(
              onPressed: onTap,
              icon: const Icon(Icons.auto_awesome, size: 17),
              label: Text(settings.tr('reading.selectCard'),
                  style: const TextStyle(
                      fontFamily: kTableFont,
                      fontSize: 16,
                      fontWeight: FontWeight.w600)),
              style: ElevatedButton.styleFrom(
                backgroundColor: theme.primaryColor,
                foregroundColor: const Color(0xFF1C1226),
                padding: const EdgeInsets.symmetric(horizontal: 26),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(24)),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            settings.tr(hasDrawn
                ? 'reading.emptyHintCollected'
                : 'reading.emptyHintDesktop'),
            textAlign: _isPhone ? TextAlign.center : TextAlign.start,
            style: const TextStyle(
                color: Color(0xFFE9DFE9),
                fontFamily: kTableFont,
                fontSize: 15,
                height: 1.55,
                shadows: [Shadow(color: Colors.black, blurRadius: 8)]),
          ),
        ],
      ),
    );
  }

  /// Đổi lá: lá mới lên bàn, lá cũ bay về khay (lớp bay vẽ nó, xem
  /// [_buildTrayFlightOverlay]) nên ở đây không vẽ lá cũ nữa.
  Widget _buildStageSwitcher(
      TarotCardModel activeCard, dynamic theme, double height) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 250),
      reverseDuration: const Duration(milliseconds: 150),
      switchInCurve: Curves.easeOut,
      switchOutCurve: Curves.easeIn,
      transitionBuilder: (child, animation) {
        final incoming =
            child.key == ValueKey('stage-${_cardKey(activeCard)}');
        final flying = _trayFlight?.card ?? _pendingFlightCard;
        if (!incoming &&
            flying != null &&
            child.key == ValueKey('stage-${_cardKey(flying)}')) {
          return const SizedBox.shrink();
        }
        return FadeTransition(opacity: animation, child: child);
      },
      child: KeyedSubtree(
        key: ValueKey('stage-${_cardKey(activeCard)}'),
        child: _buildStageCard(activeCard, theme, height),
      ),
    );
  }

  /// Lá đang đọc. Lá vừa rút bay từ phía xấp bài, lá chọn từ khay bay từ
  /// dưới lên: một chuyển động duy nhất, 800ms. Chạm vào lá thì thu về khay.
  Widget _buildStageCard(
      TarotCardModel activeCard, dynamic theme, double height) {
    final settings = context.watch<SettingsProvider>();
    final isNew = _cardKey(activeCard) == _lastDrawnId;
    final isFromTray = _cardKey(activeCard) == _lastTraySelectedId;
    Widget tile = RepaintBoundary(
      child: SizedBox(
        // Khóa riêng theo lá để đo chỗ xuất phát khi lá bay về khay.
        key: _stageCardKeys.putIfAbsent(_cardKey(activeCard), () => GlobalKey()),
        child: CardFrame(card: activeCard, height: height),
      ),
    );
    if (isNew || isFromTray) {
      final from = isNew ? const Offset(-300, -40) : const Offset(0, 260);
      tile = TweenAnimationBuilder<double>(
        key: ValueKey('flyin-${_cardKey(activeCard)}'),
        tween: Tween<double>(begin: 0.0, end: 1.0),
        duration: const Duration(milliseconds: 800),
        curve: Curves.easeInOutCubic,
        builder: (context, v, child) => Transform.translate(
          offset: from * (1 - v),
          child: Transform.scale(scale: 0.6 + 0.4 * v, child: child),
        ),
        child: tile,
      );
    }
    return Tooltip(
      message: settings.tr('reading.tapToCollect'),
      child: GestureDetector(
        onTapDown: (details) => _cardTapDownPosition = details.globalPosition,
        onTap: _collectStageCard,
        child: FloatingStageCard(
          key: ValueKey('float-${_cardKey(activeCard)}'),
          startDelay: isNew || isFromTray
              ? const Duration(milliseconds: 800)
              : Duration.zero,
          dustColor: theme.primaryColor,
          child: Stack(
            children: [
              Padding(
                  padding: const EdgeInsets.fromLTRB(
                      0, CornerX.inset, CornerX.inset, 0),
                  child: tile),
              Positioned(
                top: 0,
                right: 0,
                child: CornerX(
                  key: _stageXKeyFor(activeCard),
                  size: 24,
                  onTap: () => _collectStageCard(fromClose: true),
                  onLongPress: () => _deleteStageCard(activeCard),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Khung nghĩa: cao theo nội dung, dài quá thì cuộn bên trong, dòng cuối mờ
  /// dần để thấy là còn nữa.
  Widget _buildMeaningPanel(TarotCardModel activeCard, dynamic theme) {
    return GlassPanel(
      backgroundColor: const Color(0xE8150B22),
      borderColor: theme.primaryColor.withOpacity(0.28),
      borderRadius: BorderRadius.circular(10),
      padding: EdgeInsets.fromLTRB(
          _isPhone ? 16 : 24, _isPhone ? 12 : 20, 8, 0),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: LocalizedCardName(
              card: activeCard,
              style: TextStyle(
                color: const Color(0xFFF3EAD9),
                fontFamily: kTableFont,
                fontSize: _isPhone ? 20 : 24,
                height: 1.25,
              ),
            ),
          ),
          const SizedBox(height: 10),
          Flexible(
            child: FadingScroll(
              controller: _meaningScrollController,
              child: SelectionArea(
                child: LocalizedCardMeaning(
                  card: activeCard,
                  style: TextStyle(
                      color: const Color(0xFFEDE4EE),
                      fontFamily: kTableFont,
                      fontSize: _isPhone ? 15 : 16,
                      height: 1.55),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Mở panel nhạc huyền bí (bottom sheet): bài đang phát + phát/dừng,
  /// âm lượng, danh sách 5 bài có sẵn, ô nhập link YouTube để phát nhạc.
  /// Panel là một route riêng (bottom sheet) nên nó giữ state hiện
  /// tại của riêng nó (bài đang chọn, âm lượng) và báo về màn hình
  /// qua callback để đổi bài / đổi âm lượng thật trên controller.
  void _openMusicSheet(BuildContext context, dynamic theme) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return MysticMusicSheet(
          controller: _musicController,
          tracks: kMysticTracks,
          currentIndex: _musicTrackIndex,
          currentTitle: _musicTitle,
          volume: _musicVolume,
          linkController: _ytLinkController,
          onSelectTrack: (index) {
            final track = kMysticTracks[index];
            _musicController.loadVideoById(videoId: track.videoId);
            setState(() {
              _musicTrackIndex = index;
              _musicTitle = track.title;
            });
          },
          onPlayCustom: (videoId, title) {
            _musicController.loadVideoById(videoId: videoId);
            setState(() {
              _musicTrackIndex = -1;
              _musicTitle = title;
            });
          },
          onVolumeChanged: (v) {
            _musicController.setVolume(v.round());
            setState(() => _musicVolume = v);
          },
        );
      },
    );
  }

  /// Dialog đổi bàn / khăn / decor ngay trong lúc trải bài (PC + phone).
  /// Bố cục: hai cột trên desktop (trái: bàn + khăn, phải:
  /// decor + lớp hiển thị), một cột trên phone; chọn bằng chip
  /// nhìn (không còn dropdown) cho nhanh; danh sách dùng chung
  /// hằng số trong UserPreferencesModel (không hard-code riêng
  /// nữa) để không lệch với màn Cài đặt.
  ///
  /// Nội dung dialog VẼ LẠI theo SettingsProvider (Consumer trong
  /// builder của showDialog): trước đây các cột chip/toggle được
  /// dựng MỘT LẦN từ `prefs` chụp lúc mở dialog, còn builder
  /// không watch provider, nên chạm chọn gì cũng không đổi trạng
  /// thái hiển thị trong dialog (chip không tick, toggle không
  /// gạt, đổi ngôn ngữ/theme lúc dialog mở cũng không cập nhật)
  /// — chỉ mở lại dialog mới thấy đúng. Bàn phía sau thì vẫn đổi
  /// ngay vì màn hình chính có watch, nên dialog trông như "chọn
  /// mà không ăn".
  ///
  /// Chỉ 5 cảnh CÓ ẢNH VẼ mới được chọn ở đây (§46): mỗi cảnh là
  /// một ảnh toàn khung (bàn + khăn + decor + xấp bài vẽ sẵn).
  /// Danh sách gốc trong UserPreferencesModel giữ nguyên (không
  /// đổi tên giá trị đã lưu — `cloth_style` giờ chọn cảnh).
/// Chip labels for the table / cloth / decor option ids shown in
/// the in-reading table dialog use the shared mapping in
/// `core/display_labels.dart` (Worker A) — see `optionLabel` below.
/// The option ids themselves ('Gỗ Sồi', 'Nhung Xanh Ngọc', …) are STORED
/// values and are never changed; only the chip LABEL is localized.
/// Selection, callbacks and stored values compare against the raw
/// id, never the label.

  void _showTableSettingsDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (dialogContext) {
        return Consumer<SettingsProvider>(
          builder: (context, settings, _) {
            final theme = settings.currentThemeData;
            final prefs = settings.userPrefs;
            final isDesktop = Responsive.isDesktop(context);

            Widget sectionTitle(String title) => Text(title,
                style: TextStyle(
                    color: theme.primaryColor,
                    fontWeight: FontWeight.bold,
                    fontSize: 13));

            // Localized chip label cho tên cảnh, qua mapping dùng
            // chung trong `core/display_labels.dart` (cloth.* — tên
            // cảnh trùng tên 5 khăn cũ). Trả về id gốc nếu không
            // biết key, đúng như trước.
            String optionLabel(String opt) {
              final key = clothDisplayKey(opt);
              return key == opt ? opt : settings.tr(key);
            }


            Widget optionChips({
              required List<String> options,
              required String selected,
              required ValueChanged<String> onSelected,
            }) {
              return Wrap(
                spacing: 6,
                runSpacing: 6,
                children: options.map((opt) {
                  final isSelected = opt == selected;
                  return ChoiceChip(
                    label: Text(optionLabel(opt),
                        style: TextStyle(
                            color: isSelected
                                ? Colors.black
                                : theme.textColor,
                            fontSize: 12,
                            fontWeight: isSelected
                                ? FontWeight.bold
                                : FontWeight.normal)),
                    selected: isSelected,
                    selectedColor: theme.primaryColor,
                    backgroundColor: Colors.white10,
                    side: BorderSide(
                        color: isSelected
                            ? theme.primaryColor
                            : theme.glassBorderColor),
                    visualDensity: VisualDensity.compact,
                    onSelected: (_) => onSelected(opt),
                  );
                }).toList(),
              );
            }


            Widget layerSwitch({
              required String title,
              required bool value,
              required ValueChanged<bool> onChanged,
            }) {
              return SwitchListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                visualDensity: VisualDensity.compact,
                title: Text(title,
                    style:
                        TextStyle(color: theme.textColor, fontSize: 13)),
                value: value,
                activeColor: theme.primaryColor,
                onChanged: onChanged,
              );
            }

            // CHỌN HÌNH NỀN (§46): mỗi cảnh là MỘT ảnh toàn khung —
            // bàn gỗ + khăn + đồ decor + xấp bài vẽ sẵn trong một ảnh,
            // đúng ảnh đã duyệt. `clothStyle` trong prefs giờ CHỌN
            // CẢNH (giữ nguyên tên key và 5 giá trị đã lưu). Đổi ở
            // đây đổi ngay hình nền (ảnh mới vẽ lại toàn khung).
            final scenePicker = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                sectionTitle(settings.tr('reading.background')),
                const SizedBox(height: 6),
                optionChips(
                  options: UserPreferencesModel.clothStyles,
                  selected: prefs.clothStyle,
                  onSelected: (v) => settings.setClothStyle(v),
                ),
                const SizedBox(height: 4),
                Text(
                  settings.tr('reading.sceneNote'),
                  style: TextStyle(
                      color: theme.secondaryTextColor,
                      fontSize: 11,
                      height: 1.4),
                ),
              ],
            );

            // Lớp hiển thị: chỉ còn công tắc "Hiện mặt bàn" (tắt thì
            // nền đen). Khăn và decor đã vẽ sẵn trong ảnh cảnh nên
            // không còn công tắc riêng cho chúng nữa.
            final layersSection = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                sectionTitle(settings.tr('reading.showLayers')),
                layerSwitch(
                  title: settings.tr('reading.showTable'),
                  value: prefs.showTable,
                  onChanged: (v) => settings.toggleTable(v),
                ),
              ],
            );


            return AlertDialog(
              // scrollable: true để nút "Xong" (actions) luôn nằm
              // ngoài vùng cuộn và chạm được, kể cả khi viewport
              // thấp (điện thoại xoay ngang, cửa sổ PC lùn).
              scrollable: true,
              backgroundColor: theme.backgroundColor,
              title: Text(settings.tr('reading.changeTableTitle'),
                  style:
                      TextStyle(color: theme.textColor, fontSize: 16)),
              content: SizedBox(
                width: isDesktop ? 560 : 340,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // PC: bàn là MỘT ẢNH CẢNH — bàn gỗ + khăn + đồ
                    // decor + xấp bài vẽ sẵn trong cùng một ảnh, đúng
                    // ảnh đã duyệt. Đổi hình nền ở đây đổi ngay trên
                    // bàn. Chạm vào xấp bài vẽ trong cảnh để rút bài.
                    if (isDesktop)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Text(
                          settings.tr('reading.desktopTableIntro'),
                          style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 12,
                              height: 1.5),
                        ),
                      ),
                    scenePicker,
                    const SizedBox(height: 16),
                    layersSection,
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: Text(settings.tr('common.done'),
                      style: TextStyle(color: theme.primaryColor)),
                ),
              ],
            );
          },
        );
      },
    );
  }

  /// Khay chọn lá bài: section riêng dạng bottom-sheet — có tay kéo,
  /// tiêu đề + nút đóng 48dp, chip chọn nhóm bài, lưới bài.
  /// Khay chọn bài + ESC: khi khay đang mở, ESC đóng khay (lớp trong
  /// cùng) thay vì thoát cả màn trải bài. Focus autofocus để phím
  /// ESC tới được khay ngay khi nó mở; đóng khay thì Focus biến mất
  /// và phím ESC lại tới được màn hình (thoát màn).
  Widget _buildSelectionPanelWithEsc(List<TarotCardModel> deckCards, ReadingProvider readingProvider, dynamic theme) {
    return Focus(
      autofocus: true,
      onKeyEvent: (node, event) {
        if (event is KeyDownEvent &&
            event.logicalKey == LogicalKeyboardKey.escape) {
          setState(() {
            _showSelectionPanel = false;
          });
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: _buildSelectionPanel(deckCards, readingProvider, theme),
    );
  }

  Widget _buildSelectionPanel(List<TarotCardModel> deckCards, ReadingProvider readingProvider, dynamic theme) {
    final settings = context.watch<SettingsProvider>();
    // Phân loại các lá bài theo Suit
    final List<TarotCardModel> activeCards;
    String suitLabel = '';
    switch (_selectedSuit) {
      case TarotSuit.major:
        activeCards = deckCards.where((c) => _getCardSuit(c) == TarotSuit.major).toList();
        suitLabel = settings.tr('reading.suitMajorLabel');
        break;
      case TarotSuit.cups:
        activeCards = deckCards.where((c) => _getCardSuit(c) == TarotSuit.cups).toList();
        suitLabel = settings.tr('reading.suitCupsLabel');
        break;
      case TarotSuit.wands:
        activeCards = deckCards.where((c) => _getCardSuit(c) == TarotSuit.wands).toList();
        suitLabel = settings.tr('reading.suitWandsLabel');
        break;
      case TarotSuit.swords:
        activeCards = deckCards.where((c) => _getCardSuit(c) == TarotSuit.swords).toList();
        suitLabel = settings.tr('reading.suitSwordsLabel');
        break;
      case TarotSuit.pentacles:
        activeCards = deckCards.where((c) => _getCardSuit(c) == TarotSuit.pentacles).toList();
        suitLabel = settings.tr('reading.suitPentaclesLabel');
        break;
    }
return GlassPanel(
      backgroundColor: Colors.black.withOpacity(0.7),
      borderColor: theme.primaryColor.withOpacity(0.3),
      child: Padding(
        padding: const EdgeInsets.all(12.0),
        child: LayoutBuilder(
          builder: (context, constraints) {
            // §70 mục 2 (desktop): tính extent từ chiều cao TỐI ĐA (cap =
            // chiều cao vùng bàn − đầu panel), rồi đặt lưới cao ĐÚNG bằng
            // chiều cao nội dung ở extent đó → panel ôm khít, không thừa.
            // Phone/tablet: giữ nguyên Expanded + cuộn (nhiều hàng, cần
            // chiều cao đầy đủ ) — không ôm nội dung.
            final isDesktop = Responsive.isDesktop(context);
            double? desktopExtent;
            double? desktopGridHeight;
            if (isDesktop) {
              final gridMaxHeight =
                constraints.maxHeight - _kSelectionPanelHeaderHeight;
              desktopExtent = _desktopCardExtent(
                availableWidth: constraints.maxWidth,
                availableHeight: gridMaxHeight,
                cardCount: activeCards.length,
              );
              final contentHeight = _desktopGridContentHeight(
                extent: desktopExtent,
                maxWidth: constraints.maxWidth,
                cardCount: activeCards.length,
              );
              desktopGridHeight = contentHeight <= gridMaxHeight
                ? contentHeight
                : gridMaxHeight; // Kẹp ở 90 mà vẫn vượt cap → giữ cap + cuộn.
            }
            return Column(
          mainAxisSize:
              isDesktop ? MainAxisSize.min : MainAxisSize.max,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Tay kéo của bottom-sheet
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.white38,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 8),
            // Tiêu đề + nút đóng
            Row(
              children: [
                Expanded(
                  child: Text(
                    settings.tr('reading.selectCard'),
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 18,
                    ),
                  ),
                ),
                // Nút đóng gọn (IconButton mặc định 48×48 ăn mất
                // chiều cao của lưới — thu về 32×32 để 2 hàng lá hiện trọn).
                IconButton(
                  icon: const Icon(Icons.close, color: Colors.white70, size: 20),
                  iconSize: 20,
                  padding: EdgeInsets.zero,
                  constraints:
                      const BoxConstraints.tightFor(width: 32, height: 32),
                  tooltip: settings.tr('reading.closeSelectionPanel'),
                  onPressed: () {
                    setState(() {
                      _showSelectionPanel = false;
                    });
                  },
                ),
              ],
            ),

            // NÚT ĐỔI NHÓM BÀI: Dãy Chip đổi nhóm bài cuộn ngang mượt mà
            _buildSuitSelector(theme),

            const SizedBox(height: 8),

            // Tên nhóm bài hiện hành
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4.0),
              child: Text(
                suitLabel,
                style: TextStyle(color: theme.primaryColor, fontWeight: FontWeight.bold, fontSize: 15),
              ),
            ),

// Lưới bài: desktop ôm khít nội dung, phone/tablet giữ Expanded.
if (isDesktop)
SizedBox(
  height: desktopGridHeight,
              child: AnimatedSwitcher(
                key: ValueKey(_selectedSuit),
                duration: const Duration(milliseconds: 250),
                child: _buildCardGrid(
                  activeCards,
                  readingProvider,
                  theme,
                  desktopExtent: desktopExtent,
                  ),
              ),
            )
            else
            Expanded(
              child: AnimatedSwitcher(
                key: ValueKey(_selectedSuit),
                duration: const Duration(milliseconds: 250),
                child: _buildCardGrid(activeCards, readingProvider, theme),
                ),
              ),
          ],
        );
          },
),
  ),
  );
  }

  /// Bộ chọn nhóm bài gồm các chip nằm ngang
  Widget _buildSuitSelector(dynamic theme) {
    final settings = context.watch<SettingsProvider>();
    return ScrollConfiguration(
      behavior: MouseDragScrollBehavior(), // Tương tác trượt ngang bằng chuột/ngón tay
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            _buildSuitChip(TarotSuit.major, settings.tr('reading.suitMajor'), theme),
            _buildSuitChip(TarotSuit.cups, settings.tr('reading.suitCups'), theme),
            _buildSuitChip(TarotSuit.wands, settings.tr('reading.suitWands'), theme),
            _buildSuitChip(TarotSuit.swords, settings.tr('reading.suitSwords'), theme),
            _buildSuitChip(TarotSuit.pentacles, settings.tr('reading.suitPentacles'), theme),
          ],
        ),
      ),
    );
  }

  /// Chip riêng cho từng nhóm bài. Phone giữ 48dp; PC gọn 38dp, chữ 12.
  Widget _buildSuitChip(TarotSuit suit, String label, dynamic theme) {
    final isSelected = _selectedSuit == suit;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4.0),
      child: SizedBox(
        height: _isPhone ? 48 : 38,
        child: Center(
          child: ChoiceChip(
            label: Text(label),
            selected: isSelected,
            onSelected: (val) {
              if (val) {
                setState(() {
                  _selectedSuit = suit;
                });
              }
            },
            selectedColor: theme.primaryColor,
            backgroundColor: Colors.black38,
            labelStyle: TextStyle(
              color: isSelected ? Colors.black87 : Colors.white,
              fontWeight: FontWeight.bold,
              fontSize: _isDesktop ? 12 : 13,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(
                color: isSelected ? theme.primaryColor : theme.glassBorderColor,
                width: 0.5,
              ),
            ),
          ),
        ),
      ),
    );
  }

/// Chiều cao phần đầu panel chọn lá (desktop) — TẤT CẢ đều là kích thước 
  /// cố định trong code nên cộng được chính xác, không cần đo runtime:
  /// Padding panel 12+12 = 24; tay kéo 4 + khe 8 = 12; hàng tiêu đề 32
  /// (nút đóng 32×32 là con cao nhất); chip nhóm 38; khe 8; nhãn nhóm
  /// 8 (padding dọc) + ~21 (chữ 15px) = 29. Tổng = 143.
  /// Nếu đổi bất kỳ kích thước nào ở trên thì CỘNG LẠI hằng này — sai
  /// ±3px vẫn chìm trong biên an toàn 2 khe (12px) của _desktopCardExtent.

  static const double _kSelectionPanelHeaderHeight = 143.0;

  /// Chiều cao nội dung lưới desktop ở một extent cho trước.
  /// Dùng công thức SỐ CỘT CỦA DELEGATE (floor((W+spacing)/(extent+spacing)))
  /// để khớp đúng số cột render thật — _desktopCardExtent chọn extent bằng
  /// công thức thận trọng hơn (W/(max+spacing)) nên hai bên có thể lệch
  /// 1 cột ở biên; tính chiều cao nội dung thì phải dùng công thức của
  /// delegate, nếu không SizedBox sẽ cao hơn/thấp hơn lưới thật vài px.
  double _desktopGridContentHeight({
    required double extent,
    required double maxWidth,
    required int cardCount,
  }) {
    const double spacing = 6.0;
    const double aspectRatio = 0.625; // 5:8
    if (cardCount <= 0) return 0;
    var cols = ((maxWidth + spacing) / (extent + spacing)).floor();
    if (cols < 1) cols = 1;
    final tileW = (maxWidth - (cols - 1) * spacing) / cols;
    final rows = (cardCount / cols).ceil();
    return rows * (tileW / aspectRatio) + (rows - 1) * spacing;
  }
  
  /// Tính maxCrossAxisExtent cho lưới desktop để toàn bộ hàng lá vừa khít
  /// chiều cao còn lại (không cắt, không cần cuộn) — mục 5.
  /// - Rộng lá tối đa 150 (như cũ), tối thiểu 90 (nhỏ hơn thì cho cuộn như cũ).
  /// - Công thức: số cột ở cỡ tối đa → số hàng → chiều cao cần.
  ///   Nếu vượt chiều cao còn lại thì co rộng lá theo tỉ lệ để vừa.
  /// - Trừ 2 khe (12px) làm biên an toàn: rộng lá thật của delegate có thể
  ///   vượt maxCrossAxisExtent ~1 khe (do delegate chia đều phần dư chiều rộng
  ///   cho các cột), nên phải chừa biên kẻo vẫn cắt vài px ở đáy.
  double _desktopCardExtent({
      required double availableWidth,
      required double availableHeight,
      required int cardCount,
  }) {
      const double spacing = 6.0;
      const double aspectRatio = 0.625; // 5:8
      const double maxExtent = 150.0;
      const double minExtent = 90.0;
      if (cardCount <= 0 || !availableHeight.isFinite || availableHeight <= 0) {
            return maxExtent;
      }
      // Số cột ở cỡ tối đa (cùng cách tính của SliverGridDelegateWithMaxCrossAxisExtent).
      var cols = (availableWidth / (maxExtent + spacing)).floor();
      if (cols < 1) cols = 1;
      // Rộng lá thật ở cỡ tối đa (delegate chia đều phần dư chiều rộng).
      final tileW = (availableWidth - (cols - 1) * spacing) / cols;
      // Số hàng + chiều cao lưới cần.
      final rows = (cardCount / cols).ceil();
      final needH = rows * (tileW / aspectRatio) + (rows - 1) * spacing;
      if (needH <= availableHeight) return maxExtent;
      // Co: rộng lá để `rows` hàng vừa đúng chiều cao còn lại,
      // trừ 2 khe làm biên an toàn (xem ghi chú ở trên).
      final wFit =
              ((availableHeight - (rows - 1) * spacing) * aspectRatio / rows) -
                  2 * spacing;
      return wFit.clamp(minExtent, maxExtent);
  }
  /// Lưới bài: phone 4 cột, tablet 5 cột, desktop 12 cột (gọn ở 4K),
  /// tỉ lệ 5:8. Desktop 12 cột để 2 hàng lá hiện trọn trong panel:
  /// 10 cột thì lá cao ~200px, 2 hàng ~407px, vượt chiều cao lưới
  /// (~400px) nên hàng 2 bị cắt ở đáy; 12 cột thì lá ~164px,
  /// 2 hàng ~336px, vừa thoải mái (nhóm Ẩn Chính 22 lá cũng vừa
  /// hết trong 2 hàng).
  /// §47: khe giữa các lá 8→6 (ngang + dọc) để lưới có biên an toàn,
  /// không chạm sát mép panel rồi cắt lá cuối hàng khi toàn màn
  /// hình ngang; bo góc lá 8/7→4/4 để góc bo không cắt mất chữ ở
  /// góc ảnh (vd chữ J của JUSTICE ở góc dưới-trái).
  /// Desktop dùng MaxCrossAxisExtent (tối đa ~150px/lá) thay cho
  /// số cột cố định — lưới tự tính số cột theo chiều rộng thật
  /// nhận được, không bao giờ tràn ngang dù cửa sổ rộng bao nhiêu.

  /// §69 (mục 5): desktop TỰ CO lá theo chiều cao thật còn lại —
  /// LayoutBuilder lấy chiều cao còn lại của lưới; nếu 2 hàng lá ở cỡ
  /// 150px vượt chiều cao thì giảm maxCrossAxisExtent theo tỉ lệ để
  /// toàn bộ hàng vừa khít, không cắt, không cần cuộn. Rộng lá tối
  /// thiểu 90px — nhỏ hơn thì giữ 90px và cho cuộn như cũ.
  Widget _buildCardGrid(List<TarotCardModel> cards, ReadingProvider readingProvider, dynamic theme, { double? desktopExtent, }) {
      return LayoutBuilder(
            builder: (context, constraints) {
                    final SliverGridDelegate gridDelegate;
                    bool desktopFits = false;
              if (Responsive.isDesktop(context)) {
                              final extent = desktopExtent ??
                                _desktopCardExtent(
                                          availableWidth: constraints.maxWidth,
                                          availableHeight: constraints.maxHeight,
                                          cardCount: cards.length,
                                        );
                              desktopFits = _desktopGridContentHeight(
                                extent: extent,
                                maxWidth: constraints.maxWidth,
                                cardCount: cards.length,
                              ) <=
                                constraints.maxHeight + 0.5;
                gridDelegate = SliverGridDelegateWithMaxCrossAxisExtent(
                                          maxCrossAxisExtent: extent,
        childAspectRatio: 0.625, // 5:8
        crossAxisSpacing: 6,
        mainAxisSpacing: 6,
      );
    } else {
      gridDelegate = SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: Responsive.isTablet(context) ? 5 : 4,
        childAspectRatio: 0.625, // 5:8
        crossAxisSpacing: 6,
        mainAxisSpacing: 6,
      );
    }
    return ScrollConfiguration(
      behavior: MouseDragScrollBehavior(),
      child: GridView.builder(
        key: ValueKey(cards.hashCode),
        physics: desktopFits
        ? const NeverScrollableScrollPhysics()
        : const AlwaysScrollableScrollPhysics(),
        gridDelegate: gridDelegate,
        itemCount: cards.length,
        itemBuilder: (context, index) {
          final card = cards[index];
          final isAlreadyDrawn = readingProvider.drawnCards.any((dc) => _isSameCard(dc, card));

          final cardItemWidget = Opacity(
            opacity: isAlreadyDrawn ? 0.35 : 1.0,
            child: Container(
              decoration: BoxDecoration(
                // Nền đen: ảnh lá 7:12 hiện trọn (contain) trong ô 5:8.
                color: Colors.black,
                borderRadius: BorderRadius.circular(4),
                border: Border.all(
                  color: isAlreadyDrawn ? Colors.white24 : theme.glassBorderColor,
                  width: 1,
                ),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: TarotCardImage(card: card, fit: BoxFit.contain),
              ),
            ),
          );

          if (isAlreadyDrawn) {
            return cardItemWidget;
          }

          // Cho phép bốc bài và kéo thả trực tiếp lá bài xuống khay lịch sử
          return Draggable<TarotCardModel>(
            data: card,
            feedback: Material(
              color: Colors.transparent,
              child: Container(
                width: 64,
                height: 102,
                decoration: BoxDecoration(
                  color: Colors.black,
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: theme.primaryColor, width: 2),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: TarotCardImage(card: card, fit: BoxFit.contain),
                ),
              ),
            ),
            childWhenDragging: Opacity(opacity: 0.35, child: cardItemWidget),
            child: GestureDetector(
              onTap: () {
                if (_drawCardModel(card)) {
                  setState(() {
                    _showSelectionPanel = false; // Đóng khay để lá bài bay vào khung trên bàn, hiện giải nghĩa
                  });
                }
              },
              child: cardItemWidget,
            ),
          );
        },
      ),
    );
            },
          );
  }

  /// Khay các lá đã rút: một dải trải hết bề ngang ở đáy màn. Hàng mỏng phía
  /// trên có số lá, các lượt xáo cũ và hai nút phụ; dưới là dãy lá kéo ngang.
  /// Chưa có gì thì không hiện khay.
  Widget _buildTray(List<TarotCardModel> drawnCards,
      ReadingProvider readingProvider, dynamic theme) {
    final hasCards = drawnCards.isNotEmpty;
    if (!hasCards && _closedRounds.isEmpty) return const SizedBox.shrink();
    final settings = context.watch<SettingsProvider>();
    final media = MediaQuery.of(context);
    final side = max(_isPhone ? 16.0 : 28.0, (media.size.width - 1360) / 2);
    final cardHeight = _trayCardHeight(context);
    // Lá đang đọc nằm trên bàn, không lặp lại trong khay.
    final inTray = [
      for (var i = 0; i < drawnCards.length; i++)
        if (i != _selectedCardIndex) i
    ];
    final rounds = _closedRounds.isEmpty ? null : _buildRoundsStrip(theme);

    return Container(
      padding: EdgeInsets.only(bottom: max(14.0, media.padding.bottom + 6)),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x990C0615), Color(0xE60C0615)],
        ),
        border: Border(
            top: BorderSide(
                color: theme.primaryColor.withOpacity(0.3), width: 0.8)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.symmetric(horizontal: side),
            child: SizedBox(
              height: _isDesktop ? 36 : 44,
              child: Row(
                children: [
                  if (hasCards)
                    Text(
                      settings
                          .tr('reading.drawnCount')
                          .replaceAll('{n}', '${drawnCards.length}'),
                      style: const TextStyle(
                          color: Color(0xFFF3EAD9),
                          fontFamily: kTableFont,
                          fontSize: 14),
                    ),
                  const SizedBox(width: 18),
                  Expanded(
                      child: _isPhone && hasCards
                          ? const SizedBox.shrink()
                          : rounds ?? const SizedBox.shrink()),
                  if (hasCards) ...[
                    _trayAction(Icons.shuffle, settings.tr('reading.reshuffle'),
                        () => _reshuffle(readingProvider)),
                    _trayAction(
                        Icons.delete_outline,
                        settings.tr('reading.clearAllCards'),
                        () => _clearTable(readingProvider)),
                  ],
                ],
              ),
            ),
          ),
          // Điện thoại hẹp: các lượt cũ xuống một hàng riêng.
          if (_isPhone && hasCards && rounds != null)
            Padding(
              padding: EdgeInsets.symmetric(horizontal: side),
              child: SizedBox(height: 34, child: rounds),
            ),
          if (hasCards)
            DragTarget<TarotCardModel>(
              onAcceptWithDetails: (details) => _drawCardModel(details.data),
              builder: (context, candidates, _) => Container(
                // Điểm đến dự phòng khi ô của lá đang bị cuộn ra ngoài.
                key: _trayContainerKey,
                height: cardHeight + CornerX.inset + 12,
                color: candidates.isEmpty
                    ? null
                    : theme.primaryColor.withOpacity(0.08),
                child: ScrollConfiguration(
                  behavior: MouseDragScrollBehavior(),
                  child: ListView.builder(
                    scrollDirection: Axis.horizontal,
                    padding: EdgeInsets.only(left: side, right: side - 10),
                    itemCount: inTray.length,
                    itemBuilder: (context, i) => _buildTrayItem(
                        drawnCards[inTray[i]], inTray[i], cardHeight),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// Nút phụ trong khay: chỉ biểu tượng và chữ nhạt, không viền không nền,
  /// để mắt thấy lá trước. Vùng bấm vẫn cao hết hàng.
  Widget _trayAction(IconData icon, String label, VoidCallback onPressed) {
    const color = Color(0xFFC9BACF);
    return TextButton.icon(
      onPressed: onPressed,
      icon: Icon(icon, size: 16, color: color),
      label: Text(label,
          style: const TextStyle(
              color: color,
              fontFamily: kTableFont,
              fontSize: 13,
              fontWeight: FontWeight.w400)),
      style: TextButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        minimumSize: const Size(0, 44),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
    );
  }

  /// Các lượt đã xáo: chữ vàng kéo ngang, bấm một lượt thì các lá của lượt đó
  /// mở lại vào khay.
  Widget _buildRoundsStrip(dynamic theme) {
    final settings = context.watch<SettingsProvider>();
    return ScrollConfiguration(
      behavior: MouseDragScrollBehavior(),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: _closedRounds.length,
        separatorBuilder: (_, __) => const SizedBox(width: 6),
        itemBuilder: (context, index) {
          final round = _closedRounds[index];
          final label = round.question.isNotEmpty
              ? round.question
              : '${settings.tr('reading.roundDefault')} ${index + 1}';
          return TextButton(
            onPressed: () => _reopenRoundToTray(index),
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              minimumSize: const Size(0, 34),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: Text(
              '$label • ${round.cards.length} ${settings.tr('reading.cardUnit')}',
              style: TextStyle(
                  color: theme.primaryColor,
                  fontFamily: kTableFont,
                  fontSize: 13,
                  fontWeight: FontWeight.w400),
            ),
          );
        },
      ),
    );
  }

  /// Một lá trong khay. Chạm vào lá thì lá lên bàn; nút × luôn hiện ở góc
  /// (quyết của chủ app 06/12/2026) thì bỏ hẳn lá đó.
  Widget _buildTrayItem(TarotCardModel card, int drawnIndex, double height) {
    // Lá đang bay về đây thì ẩn tới lúc đáp, để không thấy hai bản.
    final flying = _trayFlight?.card ?? _pendingFlightCard;
    final hidden = flying != null && _isSameCard(flying, card);
    return Opacity(
      opacity: hidden ? 0 : 1,
      child: Stack(
        children: [
          Padding(
            padding:
                const EdgeInsets.fromLTRB(0, CornerX.inset, CornerX.inset, 12),
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                onTap: () => _selectCard(drawnIndex),
                child: RepaintBoundary(
                  key: _trayItemKeys.putIfAbsent(
                      _cardKey(card), () => GlobalKey()),
                  child: CardFrame(card: card, height: height, small: true),
                ),
              ),
            ),
          ),
          Positioned(
            top: 0,
            right: 0,
            child: CornerX(
              tooltip: context.read<SettingsProvider>().tr('reading.deleteCard'),
              onTap: () => _deleteTrayCard(drawnIndex),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTableBackground(UserPreferencesModel prefs, Widget child) =>
      Stack(
        fit: StackFit.expand,
        children: [
          TableScene(cloth: prefs.clothStyle, show: prefs.showTable),
          child,
        ],
      );

  void _showEditTitleDialog(BuildContext context, ReadingProvider readingProvider) {
    final controller = TextEditingController(text: readingProvider.currentReadingTitle);
    showDialog(
      context: context,
      builder: (context) {
        final settings = context.watch<SettingsProvider>();
        final theme = settings.currentThemeData;
        return AlertDialog(
          backgroundColor: theme.backgroundColor, // Sửa lỗi bị hòa vào text nền bằng cách dùng nền đục
          title: Text(settings.tr('reading.renameReading'), style: TextStyle(color: theme.textColor)),
          content: TextField(
            controller: controller,
            style: TextStyle(color: theme.textColor),
            decoration: InputDecoration(
              hintText: settings.tr('reading.renameHint'),
              hintStyle: TextStyle(color: theme.secondaryTextColor),
              enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: theme.primaryColor)),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(settings.tr('common.cancel'), style: TextStyle(color: theme.secondaryTextColor)),
            ),
            TextButton(
              onPressed: () {
                readingProvider.updateTitle(controller.text);
                Navigator.pop(context);
              },
              child: Text(settings.tr('common.save'), style: TextStyle(color: theme.primaryColor)),
            ),
          ],
        );
      },
    );
  }
}

/// Widget mô phỏng Xấp bài Tarot úp rực rỡ (tỉ lệ 5:8, theo breakpoint).
/// Một chuyến bay về khay: lá nào, bay từ rect nào (sân khấu) về
/// rect nào (ô của nó trong khay). Rect tính theo tọa độ của lớp
/// bay (Stack bọc body desktop).
class _TrayFlight {
  final TarotCardModel card;
  final Rect from;
  final Rect to;
  const _TrayFlight({required this.card, required this.from, required this.to});
}

/// Custom ScrollBehavior hỗ trợ kéo cuộn bằng chuột trên Web & Desktop
class MouseDragScrollBehavior extends MaterialScrollBehavior {
  @override
  Set<PointerDeviceKind> get dragDevices => {
        PointerDeviceKind.touch,
        PointerDeviceKind.mouse,
        PointerDeviceKind.trackpad,
      };
}

enum TarotSuit { major, wands, cups, swords, pentacles }

TarotSuit _getCardSuit(TarotCardModel card) {
  // §70.1b: xét TÊN LÁ trước (token chất trong tên) — tên là dữ liệu
// đáng tin nhất; URL ảnh chỉ là dự phòng. Trước đây regex soi cả URL
// nên tên file chứa ký tự Latin-1 (%C3 từ é/à) khớp nhầm c\d+ và
// dồn hết Etteilla vào khay Cốc; Mười Kiếm Marseille cũng rơi nhầm
// Cốc vì imagePath khớp c\d+.
final words = card.name.toLowerCase().split(RegExp(r'[^a-zà-ỹ0-9]+')).where((w) => w.isNotEmpty).toSet();
                                    if (words.intersection({'wand', 'wands', 'gậy'}).isNotEmpty) { return TarotSuit.wands; }
                                    if (words.intersection({'sword', 'swords', 'kiếm'}).isNotEmpty) { return TarotSuit.swords; }
                                    if (words.intersection({'cup', 'cups', 'cốc'}).isNotEmpty) { return TarotSuit.cups; }
                                    if (words.intersection({'coin', 'coins', 'pentacle','pentacles', 'xu', 'tiền'}).isNotEmpty) { return TarotSuit.pentacles; }
                                    // Dự phòng: regex chỉ soi TÊN FILE (phần sau dấu / cuối), không soi
                                    // cả URL — tránh thư mục hash (/c/cN/) khớp nhầm.
                                      final fileName = Uri.decodeFull(card.imagePath.toLowerCase().split('/').last);
                                                                                if (RegExp(r'm\d+').hasMatch(fileName)) return TarotSuit.major;
                                                                                if (RegExp(r'w\d+').hasMatch(fileName)) return TarotSuit.wands;
                                                                                if (RegExp(r'c\d+').hasMatch(fileName)) return TarotSuit.cups;
                                                                                if (RegExp(r's\d+').hasMatch(fileName)) return TarotSuit.swords;
                                                                                if (RegExp(r'p\d+').hasMatch(fileName)) return TarotSuit.pentacles;
                                                                                return TarotSuit.major;}
