import 'dart:async';
import 'dart:math';
import 'dart:ui'; // Cần thiết cho PointerDeviceKind và kéo thả bằng chuột
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';
import '../../core/display_labels.dart';
import '../../core/responsive.dart';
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
import '../widgets/tarot_card_image.dart';

/// Màn hình Trải bài Tarot — bố cục mobile-first (Android là chính),
/// thích ứng cho iPad (tablet) và PC (desktop).
///
/// Luồng bố cục (không còn Stack/Positioned chắp vá):
///   nền bàn + lớp phủ tối (scrim) -> lá bài lớn ở giữa (tỉ lệ 5:8)
///   -> panel giải nghĩa ở dưới (phone) hoặc bên cạnh (tablet/desktop),
///   không chồng lên nhau -> khay bài đã rút ở dưới cùng (section riêng).
/// Panel chọn bài là một section riêng (dạng bottom-sheet) thay thế
/// vùng chính, không đè lên khay bài.
///
/// PC (desktop): bàn là MỘT ẢNH CẢNH (HyperFrames-style —
/// tranh vẽ phối cảnh góc nhìn thứ nhất, KHÔNG phải engine 3D thời
/// gian thực). Mỗi cảnh là một ảnh toàn khung 1920x1280 — bàn gỗ +
/// khăn + đồ decor + xấp bài vẽ sẵn trong cùng một ảnh, đúng ảnh
/// đã duyệt (xem _sceneImageAsset). KHÔNG còn lớp gỗ riêng, lớp
/// khăn cắt riêng, lớp decor riêng — cả ba đã nằm trong ảnh cảnh.
/// Đổi hình nền là đổi cả ảnh cảnh (BoxFit.cover, toàn bộ viewport).
/// Xấp bài là vùng chạm vô hình trên xấp vẽ trong cảnh (xem
/// deckRectForScene + CardStackWidget).
/// Trên bàn KHÔNG còn lá nào: bàn chỉ là không gian (gỗ, khăn,
/// phụ kiện, xấp bài ở góc). Lá đang đọc HIỆN TRÊN MÀN HÌNH —
/// lá lớn 150 rộng + panel giải nghĩa ngay bên cạnh, ở giữa-phía
/// trước: đó là lá vừa rút hoặc lá được chọn từ khay. Khay dưới
/// chứa TOÀN BỘ các lá đã rút, cao cố định 176 (PC) kể cả khi
/// chưa rút lá nào (không co giãn làm bàn nhảy khung hình).
/// Hoạt ảnh (HyperFrames + nghiên cứu hoạt ảnh mượt 2026-11-20):
/// rút bài = MỘT tween duy nhất, chỉ transform (dịch + scale),
/// easeOutCubic 500ms, đáp xuống đứng yên hẳn; đổi lá: lá mới
/// lên sân từ dưới, lá cũ xuống khay (trượt + mờ, 250ms vào /
/// 150ms ra); tranh bàn lớn nạp trước + lá bay bọc
/// RepaintBoundary. Phone/tablet giữ bản đơn giản đã có.
///
/// Bám sát mặt bàn: khăn vẽ thẳng trên bàn rồi tách nền (bóng tiếp
/// xúc vẽ sẵn trong ảnh), phụ kiện là ảnh cắt trong suốt + bóng
/// tiếp xúc vẽ bằng code. Khay PC: lá 100 rộng, cao 176.
class NewReadingScreen extends StatefulWidget {
  const NewReadingScreen({Key? key}) : super(key: key);

  @override
  State<NewReadingScreen> createState() => _NewReadingScreenState();
}

/// MÔ HÌNH MÀN HÌNH ĐỌC BÀI (không phải UI giả tạo):
/// - Trên bàn KHÔNG còn lá nào: bàn chỉ là không gian (gỗ, khăn,
///   phụ kiện, xấp bài ở góc). Lá đang đọc HIỆN TRÊN MÀN HÌNH —
///   lá lớn 150 rộng + panel giải nghĩa ngay bên cạnh, ở
///   giữa-phía trước: đó là lá vừa rút hoặc lá được chọn từ khay.
/// - Khay dưới chứa TOÀN BỘ các lá đã rút (cùng thứ tự). Chạm vào
///   một lá trong khay là chọn nó để đọc trên màn hình.
/// - Hoạt ảnh (HyperFrames + nghiên cứu hoạt ảnh mượt 2026-11-20):
///   rút bài = MỘT tween duy nhất (dịch + scale, easeOutCubic
///   500ms — power3.out, bắt đầu nhanh đuôi dài đáp mềm, không
///   nảy); đổi lá: lá mới LÊN sân từ dưới, lá cũ BAY VỀ KHAY
///   (về đúng vị trí của nó trong khay, một tween dịch + scale,
///   easeOutCubic 500ms, liền mạch, tuyệt đối không ngắt cảnh —
///   lá trong khay ẩn đi trong lúc bay, hiện lại đúng lúc đáp;
///   nếu đo rect không được thì giữ trượt xuống + mờ dần);
///   khay cao CỐ ĐỊNH (không co giãn làm bàn nhảy khung hình);
///   không đo layout khi bay, không hai hoạt ảnh cùng lúc trên
///   cùng một thuộc tính; tranh bàn lớn nạp trước (precacheImage)
///   + lá bay bọc RepaintBoundary để không vẽ lại cả bàn theo
///   từng khung hình.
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
  TarotCardModel? _collectingCard; // Mobile: lá đang thu xuống (tween 600ms rồi mới dọn sân khấu).
  Offset? _deckTapDownPosition; // §70.1: vị trí chạm xuống của tap gần nhất lên xấp bài (desktop) — để kiểm có rơi lên sân khấu không.
  /// §70.1a: vị trí tap-down trên lá sân khấu (để _collectStageCard biết
  /// tap đó có rơi lên nút × không — nếu có thì bỏ qua, để × tự xử lý).
  Offset? _cardTapDownPosition;

  /// §70.1a: con trỏ chạm xuống có nằm trong nút × sân khấu không
  /// (tap hợp lệ của × phải bắt đầu VÀ kết thúc trong nút).
  bool _stageXDownInside = false;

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
  final GlobalKey _flightLayerKey = GlobalKey();
  final GlobalKey _stageRowKey = GlobalKey(); // §70.1: đo rect hàng sân khấu (lá + panel) để chặn tap xấp bài đè lên nó.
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
      final to = trayKey == null ? null : _rectInFlightLayer(trayKey);
      if (to == null) {
        // Ô khay bị cuộn ra ngoài / không đo được → bỏ flight, lá hiện
        // lại trong khay như cũ (cần 1 setState để bỏ trạng thái ẩn).
        setState(() {});
        return;
      }
      setState(() {
        _trayFlight = _TrayFlight(card: outgoing, from: pendingFrom, to: to);
      });
    });
  }

    bool _isPointOnStage(Offset globalPoint) {
      final box = _stageRowKey.currentContext?.findRenderObject() as RenderBox?;
      if (box == null || !box.hasSize) return false;
      final rect = box.localToGlobal(Offset.zero) & box.size;
      return rect.inflate(16).contains(globalPoint);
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
  void dispose() {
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

  // Chiều rộng lá bài đang chọn theo từng loại thiết bị (tỉ lệ 5:8).
  // PC 4K: 150 (gọn, không phải 240). Tablet ở giữa: 200. Phone giữ 180.
  double _activeCardWidth(BuildContext context) {
    if (Responsive.isDesktop(context)) return 150;
    if (Responsive.isTablet(context)) return 200;
    return 150;
  }

  double _meaningFontSize() => _isDesktop ? 14.0 : (_isPhone ? 13.0 : 15.0);
  double _cardNameFontSize() => _isDesktop ? 17.0 : (_isPhone ? 17.0 : 19.0);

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
      _collectingCard = null;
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
  void _collectStageCard() {
    // §70.1a: tap rơi lên nút × thì KHÔNG thu lá — để × tự xử lý
    // (tránh × xóa + lá thu cùng chạy khi cả 2 detector cùng trúng).
    final down = _cardTapDownPosition;
    _cardTapDownPosition = null;
    if (down != null && _isPointOnStageX(down)) return;
    final outgoing = _currentStageCard();
    if (outgoing == null) return;
    if (_collectingCard != null) return; // Đang thu dở (mobile) thì bỏ qua.
    if (_isDesktop) {
      _beginTrayFlight(outgoing);
      setState(() {
        _selectedCardIndex = -1;
        _lastDrawnId = null;
        _lastTraySelectedId = null;
      });
    } else {
      // Mobile: không có flight layer — giữ lá lại 600ms để chạy tween
      // thu xuống (xem _buildMainInteractiveLayout) rồi mới dọn sân khấu.
      setState(() {
        _collectingCard = outgoing;
      });
    }
  }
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
      _collectingCard = null;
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
      backgroundColor: theme.backgroundColor,
      appBar: AppBar(
        toolbarHeight: _isDesktop ? 44 : null,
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
                    color: theme.primaryColor,
                    fontWeight: FontWeight.bold,
                    fontSize: _isDesktop ? 15 : 16,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Icon(Icons.edit, size: _isDesktop ? 15 : 18, color: theme.primaryColor),
            ],
          ),
        ),
        backgroundColor: theme.backgroundColor,
        foregroundColor: theme.primaryColor,
        elevation: 0,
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
            icon: const Icon(Icons.delete_sweep),
            tooltip: settings.tr('reading.clearCards'),
        onPressed: () => _clearTable(readingProvider),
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
      body: Stack(
        children: [
          Positioned.fill(
            child: SmokeParticleEffect(
        enableSmoke: settings.userPrefs.enableSmokeParticles,
        child: _buildTableBackground(
          prefs,
          // PC 4K: bàn chiếm toàn bộ viewport, KHÔNG bọc ResponsiveCenter
          // (không giới hạn 1080). Phone/tablet giữ bản đơn giản đã có.
          _isDesktop ? _buildDesktopBody(deckCards, readingProvider, theme) : SafeArea(
            child: ResponsiveCenter(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Column(
                children: [
                  // Vùng chính: chọn bài hoặc xem lá bài + giải nghĩa.
                  Expanded(
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 300),
                      transitionBuilder: (child, animation) {
                        return FadeTransition(
                          opacity: animation,
                          child: SlideTransition(
                            position: Tween<Offset>(
                              begin: const Offset(0.0, 0.04),
                              end: Offset.zero,
                            ).animate(CurvedAnimation(parent: animation, curve: Curves.easeInOut)),
                            child: child,
                          ),
                        );
                      },
                      child: _showSelectionPanel
                          ? _buildSelectionPanelWithEsc(deckCards, readingProvider, theme)
                          : _buildMainInteractiveLayout(drawnCards, readingProvider, theme),
                    ),
                  ),

                  const SizedBox(height: 12),

                  // Khay bài đã rút ở dưới cùng — section riêng, không
                  // bị panel giải nghĩa hay lá bài che khuất.
                  
                  if (_closedRounds.isNotEmpty) _buildRoundsStrip(theme),
                  if (_closedRounds.isNotEmpty) const SizedBox(height: 8),
                  _buildBottomTray(drawnCards, readingProvider, theme),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
    // Player nhạc YouTube: KHÔNG dùng Offstage — trên Flutter web,
    // HtmlElementView (iframe YouTube) nằm trong Offstage không gắn
    // được vào DOM nên widget YoutubePlayer lỗi ngay lúc build,
    // làm CẢ THÂN màn hình trải bài trống (chỉ còn AppBar) và lệnh
    // phát không tới được iframe (trạng thái không bao giờ thành
    // "đang phát", nút vẫn ▶, nốt nhạc không vàng). Thay vào đó
    // giữ player trong cây với kích thước 1×1 ở góc trên-trái
    // (gần như vô hình) để iframe được tạo và nhạc chạy nền khi
    // đóng panel nhạc.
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

  /// Thân màn hình riêng cho PC: bàn trải bài chiếm toàn bộ chiều
  /// rộng, khay ở dưới cùng. Không ResponsiveCenter.
  /// Bọc trong Stack (lớp bay) để lá rời sân khấu bay về khay ngay
  /// trên lớp này — Positioned theo tọa độ của Stack.
  Widget _buildDesktopBody(List<TarotCardModel> deckCards,
      ReadingProvider readingProvider, dynamic theme) {
    final settings = context.watch<SettingsProvider>();
    final drawnCards = readingProvider.drawnCards;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Stack(
          key: _flightLayerKey,
          children: [
            Column(
              // §47: stretch — panel/bàn luôn chiếm đủ chiều rộng khả
              // dụng, không để GridView tính cột theo chiều rộng lớn
              // hơn vùng hiển thị rồi bị cắt lá ở mép phải khi
              // toàn màn hình ngang.
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Align(
                  alignment: Alignment.centerRight,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          drawnCardsCountText(settings),
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              color: theme.secondaryTextColor, fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 300),
                    child: _showSelectionPanel
                        ? Center(
                          // §70 mục 2: panel đã ôm khít nội dung (Column min) nên căn
                          // giữa vùng bàn — nền bàn lộ đều trên/dưới panel thay vì
                          // panel kéo dài hết vùng bàn với 1 đống trống bên trong.
                          child: _buildSelectionPanelWithEsc(deckCards, readingProvider, theme),
                        )
                        : _buildDesktopTable(drawnCards, readingProvider, theme),
                  ),
                ),
                const SizedBox(height: 8),
                
                if (_closedRounds.isNotEmpty) _buildRoundsStrip(theme),
                if (_closedRounds.isNotEmpty) const SizedBox(height: 8),
                _buildBottomTray(drawnCards, readingProvider, theme),
              ],
            ),
            // Lá bay về khay: phủ lên trên, không chặn chạm.
            if (_trayFlight != null) _buildTrayFlightOverlay(theme),
          ],
        ),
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
              child: _cardFrame(flight.card, theme, flight.from.width),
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

  /// Bàn trải bài góc nhìn thứ nhất trên PC (HyperFrames, các lớp
  /// trong CÙNG Stack này): nền gỗ trống ở dưới, khăn là ảnh cắt
  /// trong suốt toàn khung (đặt trong _buildTableBackground, khớp
  /// pixel với nền gỗ) ở giữa, phụ kiện là ảnh cắt
  /// TRONG SUỐT đặt theo tọa độ cố định trên mép xa của bàn (đổi
  /// được) với bóng tiếp xúc vẽ bằng code, xấp bài ở góc trên-trái.
  /// Trên bàn KHÔNG còn lá nào: bàn chỉ là không gian. Lá đang
  /// đọc HIỆN TRÊN MÀN HÌNH (lá lớn 150 rộng + panel giải nghĩa
  /// ngay bên cạnh, ở giữa-phía trước) — đó là lá vừa rút hoặc
  /// lá được chọn từ khay. Khay dưới chứa TOÀN BỘ các lá đã rút.
  Widget _buildDesktopTable(List<TarotCardModel> drawnCards,
      ReadingProvider readingProvider, dynamic theme) {
    final activeCard = drawnCards.isNotEmpty &&
            _selectedCardIndex >= 0 &&
            _selectedCardIndex < drawnCards.length
        ? drawnCards[_selectedCardIndex]
        : null;
    final prefs = context.read<SettingsProvider>().userPrefs;

    return Stack(
      children: [
        // Chưa rút lá nào: gợi ý ở giữa bàn. Đã rút thì bàn chỉ
        // còn không gian (không còn lá nào nằm trên bàn nữa).
        if (drawnCards.isEmpty)
          Positioned.fill(
            child: _buildDesktopEmptyHint(theme),
          ),
        // Đã rút lá nhưng sân khấu đang trống (đã thu hết lá xuống
        // khay): gợi ý chạm vào lá trong khay để xem lại, hoặc
        // chạm xấp bài để rút thêm — bàn không trống trơn khó hiểu.
        if (activeCard == null && drawnCards.isNotEmpty)
          Positioned.fill(
            child: _buildDesktopEmptyHint(theme, hasDrawnCards: true),
          ),
        // Xấp bài = VÙNG CHẠM VÔ HÌNH (§46): xấp bài đã vẽ sẵn
        // trong ảnh cảnh (bàn + khăn + decor + xấp trong một ảnh).
        // CardStackWidget giờ chỉ là một GestureDetector trong suốt
        // — vị trí + kích cỡ hộp chạm tính ở đây từ deckRectForScene
        // + phép cover (xem _paintingCoverTransform), khớp đúng xấp
        // vẽ trong cảnh đang chọn. Chạm vào xấp vẽ thì mở khay chọn
        // bài để rút. KHÔNG còn khung xấp vẽ bằng code, KHÔNG còn
        // ảnh mặt lưng riêng, KHÔNG còn nhãn "Xấp bài" (§57). Khi
        // co kéo màn hình, bàn to ra/nhỏ lại thì vùng chạm cũng to
        // ra/nhỏ lại theo đúng tỉ lệ đó, vị trí tương quan với bàn
        // không đổi — như dán cứng lên mặt bàn.
        Positioned.fill(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final t = _paintingCoverTransform(
                  constraints.maxWidth, constraints.maxHeight);
              final rect = deckRectForScene(prefs.clothStyle);
              final left = rect.left * 1920 * t.scale + t.dx;
              final top = rect.top * 1280 * t.scale + t.dy;
              final boxW = rect.width * 1920 * t.scale;
              final boxH = rect.height * 1280 * t.scale;
              return Stack(
                children: [
                  Positioned(
                    left: left,
                    top: top,
                    child: CardStackWidget(

                      onTapDown: (details) {
                      _deckTapDownPosition = details.globalPosition;
                      },
  onTap: () {
    final tapPos = _deckTapDownPosition;
    _deckTapDownPosition = null;
    // §70.1: tap rơi lên vùng sân khấu (lá/panel/×) thì
    // KHÔNG mở panel — lá/× tự xử lý tap đó.
    if (tapPos != null && _isPointOnStage(tapPos)) return;
    setState(() {
      _showSelectionPanel = true;
    });
    },
                    theme: theme,
                    tapSize: Size(boxW, boxH),
             ),
                  ),
                ],
              );
            },
          ),
        ),
        // Lá đang đọc HIỆN TRÊN MÀN HÌNH: lá lớn 170 rộng ở
        // giữa-phía trước, panel giải nghĩa ngay BÊN CẠNH nó.
        // Đổi lá: lá MỚI lên sân từ dưới, lá CŨ THU XUỐNG KHAY
        // (trượt xuống + nhỏ dần + mờ dần, liền mạch — xem
        // _trayFlight; switcher không vẽ lá cũ nữa để không hiện
        // hai bản). Sân chỉ giữ một lá tại một thời điểm, và lá
        // trên sân KHÔNG hiện trong khay (bảo toàn số lượng lá).
        // Ấn vào lá trên sân: thu lá xuống khay (xem
        // _collectStageCard). Lá vừa rút thì bay từ xấp bài
        // (tween riêng), không trượt thêm (hai chuyển động cùng
        // lúc trên cùng một lá = giật). Vào 250ms / ra 150ms
        // (ra ngắn hơn ~40%). Nếu đo rect để bay về khay không
        // được (lá trong khay bị cuộn ra ngoài) thì giữ hiệu ứng
        // cũ: lá cũ trượt xuống + mờ dần.
        if (activeCard != null)
          Positioned.fill(
            child: LayoutBuilder(
              builder: (context, constraints) {
                // Nâng đáy sân khấu lên 10% chiều cao bàn để lá
                // + panel nằm hẳn trên khăn mà không chạm hàng
                // decor ở mép xa (14% đã để lá chạm đế quả cầu).
                return Align(
                  alignment: Alignment.bottomCenter,
                  child: Padding(
                    padding: EdgeInsets.only(
                        bottom: constraints.maxHeight * 0.10),
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 250),
                      reverseDuration:
                          const Duration(milliseconds: 150),
                      // Mặc định của AnimatedSwitcher là linear
                      // (nhìn máy móc) — đặt rõ: vào easeOut, ra
                      // easeIn, theo nghiên cứu hoạt ảnh mượt.
                      switchInCurve: Curves.easeOut,
                      switchOutCurve: Curves.easeIn,
                      transitionBuilder: (child, animation) {
                        // Lá ra mà đang bay (hoặc đang chờ bay) về khay: switcher
                        // KHÔNG vẽ nó nữa (lớp bay vẽ nó rồi) — không hiện hai bản
                        // của cùng một lá.
                        final isIncoming = child.key ==
                              ValueKey('stage-${_cardKey(activeCard)}');
                    final isOutgoingFlying = (_trayFlight != null &&
                                                      child.key == ValueKey('stage-${_cardKey(_trayFlight!.card)}')) ||
                  (_pendingFlightCard != null &&
                       child.key == ValueKey('stage-${_cardKey(_pendingFlightCard!)}'));
                if (!isIncoming && isOutgoingFlying) {
                  return const SizedBox.shrink();
                }
                        // Lá vào (animation 0→1): trượt LÊN từ
                        // dưới (offset 0.25 → 0). Lá ra (animation
                        // 1→0): CÙNG tween đó chạy ngược nên trượt
                        // XUỐNG (0 → 0.25) + mờ dần. Lá vừa rút
                        // (bay từ xấp bài bằng tween riêng) thì
                        // không trượt thêm, chỉ mờ. Lá ra còn NHỎ
                        // DẦN (1.0 → 0.55) để đọc rõ là "thu xuống
                        // khay" chứ không phải biến mất; lá vào giữ
                        // nguyên cỡ.
                        // Lá đang bay vào bằng tween riêng (rút từ xấp / chọn từ khay)
                        // thì switcher chỉ mờ, không trượt thêm — hai chuyển động cùng
                        // lúc trên cùng một lá = giật.
                        final isFlyingIn = isIncoming &&
                              (_cardKey(activeCard) == _lastDrawnId ||
                                   _cardKey(activeCard) == _lastTraySelectedId);
                final slide = isFlyingIn
                      ? Tween<Offset>(begin: Offset.zero, end: Offset.zero)
                  : Tween<Offset>(
                    begin: const Offset(0, 0.25),
                    end: Offset.zero);
                        final scale = isIncoming
                            ? Tween<double>(begin: 1.0, end: 1.0)
                            : Tween<double>(begin: 0.55, end: 1.0);
                        return FadeTransition(
                          opacity: animation,
                          child: SlideTransition(
                            position: slide.animate(animation),
                            child: ScaleTransition(
                              scale: scale.animate(animation),
                              child: child,
                            ),
                          ),
                        );
                      },
                      child: _buildDesktopStage(activeCard, theme),
                    ),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }

  /// Lá đang đọc HIỆN TRÊN MÀN HÌNH (PC): lá lớn 190 rộng + panel
  /// giải nghĩa ngay bên cạnh (500 rộng — khung văn bản lớn để đọc
  /// thoải mái, hiện nhiều chữ cùng lúc), căn giữa phía trước bàn. Đây là lá HIỂN THỊ để
  /// đọc (phần tử màn hình), KHÔNG phải vật nằm trên mặt bàn — nên
  /// lá đứng thẳng facing màn hình, không nghiêng theo điểm tụ của
  /// bàn. Trên bàn không còn lá nào. Ấn vào lá: thu lá xuống khay
  /// (bảo toàn số lượng lá — lá trên sân không hiện trong khay).
  Widget _buildDesktopStage(TarotCardModel activeCard, dynamic theme) {
    const stageCardWidth = 190.0;
    final stageCardHeight = stageCardWidth * 8 / 5;
    return Center(
      key: ValueKey('stage-${_cardKey(activeCard)}'),
      child: Row(
        key: _stageRowKey,
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildDesktopStageCard(activeCard, theme, stageCardWidth),
          const SizedBox(width: 16),
          // Panel giải nghĩa ngay bên cạnh lá lớn, cao bằng lá + 24.
          SizedBox(
            width: 500,
            height: stageCardHeight + 24,
            child: _buildDesktopMeaningPanel(activeCard, theme),
          ),
        ],
      ),
    );
  }

  /// Lá lớn trên màn hình PC: 150 rộng, viền vàng + glow, đứng
  /// thẳng (lá hiển thị để đọc, không nằm trên bàn). Lá vừa rút
  /// bay từ xấp bài (góc trên-trái) vào vị trí này trong 500ms:
  /// MỘT tween duy nhất, chỉ transform (dịch + scale), ease
  /// easeOutCubic (power3.out — nghiên cứu tổng hợp: bắt đầu
  /// nhanh, đuôi dài đáp mềm, không nảy) — không còn easeOutBack
  /// (nảy quá đà = giật) và không đo layout khi bay. Lá bọc
  /// RepaintBoundary để bàn/khay không vẽ lại theo từng khung
  /// hình bay. Đáp xuống là đứng yên hẳn, không còn chuyển
  /// động nào nữa.
  Widget _buildDesktopStageCard(
      TarotCardModel activeCard, dynamic theme, double width) {
    final settings = context.watch<SettingsProvider>();
    final isNew = _cardKey(activeCard) == _lastDrawnId;
    final tile = RepaintBoundary(
      child: SizedBox(
        // Key riêng theo khóa lá để đo rect lá trên sân khấu (điểm
        // đi của flight về khay). Dùng key theo khóa lá (không dùng
        // một key chung) vì lá cũ + lá mới cùng nằm trong cây
        // trong lúc AnimatedSwitcher chuyển lá.
        key: _stageCardKeys.putIfAbsent(_cardKey(activeCard), () => GlobalKey()),
        width: width,
        height: width * 8 / 5,
        child: _cardFrame(activeCard, theme, width),
      ),
    );
    final Widget animated;
    final isFromTray = _cardKey(activeCard) == _lastTraySelectedId;
    if (!isNew && !isFromTray) {
      animated = tile;
    } else {
      // Hoạt ảnh bay vào sân khấu — MỘT tween, chỉ transform (dịch +
      // scale), easeInOutCubic 800ms ("từ từ", xem §0): lá vừa rút bay
      // từ hướng xấp bài (trên-trái), lá chọn từ khay bay từ dưới lên
      // (hướng khay). Đáp mềm, không nảy. Không đo layout khi bay.
      final fromOffset = isNew ? const Offset(-360, -240) : const Offset(0, 280);
      animated = TweenAnimationBuilder<double>(
        key: ValueKey('flyin-${_cardKey(activeCard)}'),
        tween: Tween<double>(begin: 0.0, end: 1.0),
        duration: const Duration(milliseconds: 800),
        curve: Curves.easeInOutCubic,
        builder: (context, v, child) {
          return Transform.translate(
            offset: Offset(fromOffset.dx * (1 - v), fromOffset.dy * (1 - v)),
            child: Transform.scale(scale: 0.6 + 0.4 * v, child: child),
            );
        },
        child: tile,
            );
    }
    // Ấn vào lá trên sân khấu: thu lá xuống khay (bảo toàn số
    // lượng lá — một lá chỉ ở đúng một nơi). Tooltip hiện khi
    // rê chuột qua lá.
    // §70 mục 3: nút × đỏ HIỆN LUÔN ở góc trên-phải lá sân khấu
    // (quyết của user — không giấu sau long-press); bấm × thì xóa
    // lá đó (dùng lại _deleteTrayCard).
    // §70 mục 4: lá lơ lửng + bụi tiên — FloatingStageCard bọc NGOÀI
    // cả Stack (lá + ×) để × bay cùng lá, không lệch góc; bọc ngoài
    // hoạt ảnh rút (animated) — lá mới bay vào chờ 800ms (§0) rồi
    // mới lơ lửng, lá đã đứng sân từ trước lơ lửng ngay.
    return Tooltip(
      message: settings.tr('reading.tapToCollect'),
      child: GestureDetector(
        onTapDown: (details) {
            _cardTapDownPosition = details.globalPosition;
        },
          onTap: _collectStageCard,
        child: FloatingStageCard(
          key: ValueKey('float-${_cardKey(activeCard)}'),
          startDelay: (isNew || isFromTray)
          ? const Duration(milliseconds: 800)
          : Duration.zero,
        dustColor: theme.primaryColor,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              animated,
              Positioned(
                top: -10,
                right: -10,
                child: Listener(
                  key: _stageXKeyFor(activeCard),
                  // §70.1a: × dùng Listener thay GestureDetector — Listener
                  // nhận sự kiện chạm trực tiếp (không qua gesture arena)
                  // nên tap lên × luôn chạy xóa, không bị xấp/lá nuốt mất.
                  // Chỉ xóa khi tap bắt đầu VÀ kết thúc trong nút.
                  onPointerDown: (details) {
                    final box = _stageXKeyFor(activeCard).currentContext?.findRenderObject() as RenderBox?;
                    _stageXDownInside = box != null &&
                        box.hasSize &&
                      box.size.contains(box.globalToLocal(details.position));
                  },
                  onPointerUp: (details) {
                    final wasInside = _stageXDownInside;
                    _stageXDownInside = false;
                    if (!wasInside) return;
                    final box = _stageXKeyFor(activeCard).currentContext?.findRenderObject() as RenderBox?;
                    if (box == null || !box.hasSize) return;
                    if (!box.size.contains(box.globalToLocal(details.position))) return;
                    _deleteStageCard(activeCard);
                  },
                  onPointerCancel: (_) {
                    _stageXDownInside = false;
                  },
                  child: Tooltip(
                    message: settings.tr('reading.deleteCard'),
                    child: Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: Colors.red,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 1.5),
                        ),
                      child: const Icon(Icons.close, color: Colors.white, size: 20),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
  }
  

  Widget _buildDesktopEmptyHint(dynamic theme, {bool hasDrawnCards = false}) {
    final settings = context.watch<SettingsProvider>();
    // Ô gợi ý đặt ở TÂM TẤM KHĂN (phân số tranh 0.5, 0.55),
    // không phải tâm màn hình — bám theo tranh khi co kéo
    // (xem _paintingCoverTransform). Nhờ đó ô nằm giữa khăn,
    // không đè lên lư hương ở mép xa.
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final h = constraints.maxHeight;
        final t = _paintingCoverTransform(w, h);
        final cx = 0.5 * 1920 * t.scale + t.dx;
        final cy = 0.55 * 1280 * t.scale + t.dy;
        final align = Alignment(
          (cx - w / 2) / (w / 2),
          (cy - h / 2) / (h / 2),
        );
        return Align(
          alignment: align,
          child: GlassPanel(
            backgroundColor: Colors.black.withOpacity(0.55),
            borderColor: theme.primaryColor.withOpacity(0.3),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.auto_awesome, color: Colors.amberAccent, size: 22),
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 40,
                    child: ElevatedButton.icon(
                      onPressed: () {
                        setState(() {
                          _showSelectionPanel = true;
                        });
                      },
                      icon: const Icon(Icons.style, size: 18),
                      label: Text(settings.tr('reading.selectCard'),
                          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: theme.primaryColor,
                        foregroundColor: Colors.black87,
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20)),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    hasDrawnCards
                        ? settings.tr('reading.emptyHintCollected')
                        : settings.tr('reading.emptyHintDesktop'),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        color: Colors.white, fontSize: 13, height: 1.5),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  /// Panel giải nghĩa gọn trên PC: tên lá + nội dung. Lá đang
  /// chọn hiện trên màn hình; panel chỉ hiện nội dung của lá
  /// đang chọn (xem _buildDesktopTable).
  Widget _buildDesktopMeaningPanel(TarotCardModel activeCard, dynamic theme) {
    return GlassPanel(
      backgroundColor: Colors.black.withOpacity(0.72),
      borderColor: theme.primaryColor.withOpacity(0.5),
      child: Padding(
        padding: const EdgeInsets.all(12.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LocalizedCardName(
              card: activeCard,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: theme.primaryColor,
                fontSize: 17,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: Scrollbar(
                controller: _meaningScrollController,
                thumbVisibility: true,
                child: SingleChildScrollView(
                  controller: _meaningScrollController,
                  padding: const EdgeInsets.only(right: 16.0),
                  child: SelectionArea(
                    child: LocalizedCardMeaning(
                      card: activeCard,
                      style: const TextStyle(
                          color: Colors.white, fontSize: 14, height: 1.6),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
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

  /// Vùng chính: lá bài lớn ở giữa + panel giải nghĩa bên dưới (phone)
  /// hoặc bên cạnh (tablet/desktop). Kéo một lá từ khay lên đây để xem.
  Widget _buildMainInteractiveLayout(
    List<TarotCardModel> drawnCards,
    ReadingProvider readingProvider,
    dynamic theme,
  ) {
    final activeCard = drawnCards.isNotEmpty &&
            _selectedCardIndex >= 0 &&
            _selectedCardIndex < drawnCards.length
        ? drawnCards[_selectedCardIndex]
        : null;

    if (activeCard == null) return _buildEmptyTable(theme);
    final layout = _buildActiveCardLayout(activeCard, theme);
    // §70 mục 5 (mobile): lá đang thu xuống thì chìm dần về phía khay
    // (600ms) rồi mới dọn sân khấu — không biến mất tức thì như trước.
    // Desktop không đi đường này (dùng flight overlay đo rect).
    if (_collectingCard != null && _isSameCard(_collectingCard!, activeCard)) {
      final collecting = _collectingCard!;
      return TweenAnimationBuilder<double>(
        key: ValueKey('collect-${_cardKey(activeCard)}'),
        tween: Tween<double>(begin: 0.0, end: 1.0),
        duration: const Duration(milliseconds: 600),
        curve: Curves.easeInCubic,
        onEnd: () {
          if (mounted &&
                  _collectingCard != null &&
              _isSameCard(_collectingCard!, collecting)) {
        setState(() {
          _selectedCardIndex = -1;
          _lastDrawnId = null;
          _lastTraySelectedId = null;
          _collectingCard = null;
        });
          }
        },
        builder: (context, v, child) => Opacity(
          opacity: 1.0 - v,
          child: Transform.translate(
            offset: Offset(0, 100 * v),
            child: Transform.scale(
              scale: 1.0 - 0.3 * v,
              child: child,
            ),
          ),
        ),
        child: layout,
      );
    }
    return layout;
  }

  /// Khi chưa chọn lá bài nào: xấp bài ở giữa, nút chọn rõ ràng,
  /// hướng dẫn ngắn gọn — không còn lá bài bay đè lên khung chữ.
  Widget _buildEmptyTable(dynamic theme) {
    final settings = context.watch<SettingsProvider>();
    return Center(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CardStackWidget(
              onTap: () {
                setState(() {
                  _showSelectionPanel = true;
                });
              },
              theme: theme,
            ),
            const SizedBox(height: 20),
            SizedBox(
              height: 48,
              child: ElevatedButton.icon(
                onPressed: () {
                  setState(() {
                    _showSelectionPanel = true;
                  });
                },
                icon: const Icon(Icons.style, size: 20),
                label: Text(
                  settings.tr('reading.selectCard'),
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: theme.primaryColor,
                  foregroundColor: Colors.black87,
                  padding: const EdgeInsets.symmetric(horizontal: 28),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                ),
              ),
            ),
            const SizedBox(height: 20),
            GlassPanel(
              backgroundColor: Colors.black.withOpacity(0.55),
              borderColor: theme.primaryColor.withOpacity(0.3),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 20.0, horizontal: 16.0),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.auto_awesome, color: Colors.amberAccent, size: 28),
                    const SizedBox(height: 12),
                    Text(
                      settings.tr('reading.emptyHintPhone'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        height: 1.6,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Lá bài lớn + panel giải nghĩa. Phone: xếp dọc. Tablet/desktop:
  /// lá bài bên trái, giải nghĩa bên phải, cùng một chiều cao.
  Widget _buildActiveCardLayout(TarotCardModel activeCard, dynamic theme) {
    final cardWidth = _activeCardWidth(context);
    final cardHeight = cardWidth * 8 / 5; // Tỉ lệ lá Tarot 5:8.
    final cardWidget = _buildActiveCard(activeCard, theme, cardWidth);
    final meaningPanel = _buildMeaningPanel(activeCard, theme);

    if (Responsive.isPhone(context)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(child: cardWidget),
          const SizedBox(height: 16),
          Expanded(child: meaningPanel),
        ],
      );
    }

    return SizedBox(
      height: cardHeight,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          cardWidget,
          const SizedBox(width: 24),
          Expanded(child: meaningPanel),
        ],
      ),
    );
  }

  /// Lá bài đang chọn (phone/tablet): vào bằng animation bay lên.
  /// Ấn vào lá: thu lá xuống khay (bảo toàn số lượng lá — lá trên
  /// sân không hiện trong khay). Ấn vào lá trong khay: lá đó lên sân.
  Widget _buildActiveCard(TarotCardModel activeCard, dynamic theme, double cardWidth) {
    final settings = context.watch<SettingsProvider>();
    final cardHeight = cardWidth * 8 / 5;
    // Ấn vào lá trên sân khấu: thu lá xuống khay (bảo toàn số
    // lượng lá — một lá chỉ ở đúng một nơi).
    // §70 mục 3: nút × đỏ HIỆN LUÔN ở góc trên-phải lá sân khấu.
    // §70 mục 4: lơ lửng + bụi tiên (bọc ngoài cả Stack để × bay cùng lá).
    return Tooltip(
      message: settings.tr('reading.tapToCollect'),
      child: GestureDetector(
        onTapDown: (details) {
            _cardTapDownPosition = details.globalPosition;
        },
          onTap: _collectStageCard,
        child: FloatingStageCard(
          key: ValueKey('float-${_cardKey(activeCard)}'),
          // Mobile: mọi lần đổi lá đều chạy lại animation bay lên
          // 800ms nên luôn chờ 800ms rồi mới lơ lửng.
          startDelay: const Duration(milliseconds: 800),
          dustColor: theme.primaryColor,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              TweenAnimationBuilder<double>(
                key: ValueKey(_cardKey(activeCard)),
                tween: Tween<double>(begin: 0.0, end: 1.0),
                duration: const Duration(milliseconds: 800),
                curve: Curves.easeInOutCubic,
                builder: (context, animValue, child) {
                  return Transform.translate(
                    offset: Offset(0, 120 * (1.0 - animValue)),
                    child: Transform.scale(
                      scale: 0.6 + (0.4 * animValue),
                      child: child,
                      ),
                    );
                },
                child: RepaintBoundary(
                  child: SizedBox(
                    width: cardWidth,
                    height: cardHeight,
                    child: _cardFrame(activeCard, theme, cardWidth),
                    ),
                  ),
                ),
              Positioned(
                top: -10,
                right: -10,
                child: Listener(
                  key: _stageXKeyFor(activeCard),
                  // §70.1a: × dùng Listener thay GestureDetector — Listener
                  // nhận sự kiện chạm trực tiếp (không qua gesture arena)
                  // nên tap lên × luôn chạy xóa, không bị xấp/lá nuốt mất.
                  // Chỉ xóa khi tap bắt đầu VÀ kết thúc trong nút.
                  onPointerDown: (details) {
                    final box = _stageXKeyFor(activeCard).currentContext?.findRenderObject() as RenderBox?;
                    _stageXDownInside = box != null &&
                          box.hasSize &&
                          box.size.contains(box.globalToLocal(details.position));
                  },
                  onPointerUp: (details) {
                    final wasInside = _stageXDownInside;
                    _stageXDownInside = false;
                    if (!wasInside) return;
                    final box = _stageXKeyFor(activeCard).currentContext?.findRenderObject() as RenderBox?;
                    if (box == null || !box.hasSize) return;
                    if (!box.size.contains(box.globalToLocal(details.position))) return;
                    _deleteStageCard(activeCard);
                  },
                  onPointerCancel: (_) {_stageXDownInside = false;
                                       },
                  child: Tooltip(
                    message: settings.tr('reading.deleteCard'),
                    child: Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: Colors.red,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 1.5),
                        ),
                      child: const Icon(Icons.close, color: Colors.white, size: 20),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
  }
  
  /// (BoxFit.contain, nền đen) vì ảnh gốc 7:12 hẹp hơn khung 5:8
  /// — cover cắt mất đầu/cuối tranh và chữ tên lá ở chân lá.
  Widget _cardFrame(TarotCardModel card, dynamic theme, double cardWidth) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.black,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: theme.primaryColor, width: 2),
        boxShadow: [
          // Bóng đổ xuống-phải lên mặt khăn (ánh sáng từ trên-trái):
          // lá bài "nằm" trên bàn thay vì lơ lửng phát sáng.
          BoxShadow(
            color: Colors.black.withOpacity(0.55),
            blurRadius: 14,
            spreadRadius: 1,
            offset: const Offset(8, 14),
          ),
          BoxShadow(
            color: theme.primaryColor.withOpacity(0.6),
            blurRadius: 16,
            spreadRadius: 2,
          )
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: TarotCardImage(card: card, fit: BoxFit.contain),
      ),
    );
  }

  /// Panel giải nghĩa: tên lá bài + nội dung cuộn được. Lá đang
  /// đọc hiện trên sân khấu (không nằm trong khay — bảo toàn số
  /// lượng lá) — panel chỉ hiện nội dung của lá đó.
  /// PC: chữ 14pt, tên 17pt. Phone giữ 15pt / 20pt như cũ.
  Widget _buildMeaningPanel(TarotCardModel activeCard, dynamic theme) {
    return GlassPanel(
      backgroundColor: Colors.black.withOpacity(0.65),
      borderColor: theme.primaryColor.withOpacity(0.5),
      child: Padding(
        padding: EdgeInsets.all(_isDesktop ? 12.0 : 16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LocalizedCardName(
              card: activeCard,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: theme.primaryColor,
                fontSize: _cardNameFontSize(),
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: SingleChildScrollView(
                child: SelectionArea(
                  child: LocalizedCardMeaning(
                    card: activeCard,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: _meaningFontSize(),
                      height: 1.6,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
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

  /// Khay bài đã rút ở dưới cùng — section riêng, cao CỐ ĐỊNH
  /// 124dp phone, 104dp tablet, 176dp PC 4K (kể cả khi chưa rút
  /// lá nào: khay là vật cố định trên bàn, không co giãn — co
  /// giãn khay làm cả bàn nhảy lên/xuống một khung hình = giật).
  /// Lá trong khay TO gần bằng lá trên màn hình: PC 100 rộng,
  /// tỉ lệ 5:8, xem rõ mặt lá. Khay chứa TOÀN BỘ các lá đã rút
  /// (cùng thứ tự rút); chạm vào một lá trong khay là chọn nó
  /// để đọc trên màn hình. Kéo thả một lá từ khay chọn bài
  /// xuống đây là rút lá đó.
  /// Khay bài đã rút — BẢO TOÀN SỐ LƯỢNG LÁ: lá đang trên sân khấu
  /// KHÔNG hiện trong khay (một lá chỉ ở đúng một nơi tại một thời
  /// điểm). Khay chỉ hiện các lá đã rút mà không đang trên sân khấu.
  /// Ấn vào lá trong khay: lá đó lên sân khấu (rời khay), lá đang
  /// trên sân khấu (nếu có) thu xuống khay. Ấn vào lá trên sân khấu:
  /// lá đó thu xuống khay (xem _collectStageCard).
  Widget _buildBottomTray(List<TarotCardModel> drawnCards, ReadingProvider readingProvider, dynamic theme) {
    final settings = context.watch<SettingsProvider>();
    // Cao cố định — không đổi theo số lá (xem doc ở trên).
    final trayHeight = _isDesktop ? 176.0 : (_isPhone ? 124.0 : 104.0);
    final trayThumbWidth = _isDesktop ? 100.0 : 64.0;
    if (drawnCards.isEmpty) {
      return Container(
        height: trayHeight,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          // Nền tối riêng của khay: lá trong khay không còn nổi
          // lơ lửng trên viền gỗ — khay là một vật riêng, nhìn rõ.
          color: Colors.black.withOpacity(0.55),
          border: Border(top: BorderSide(color: theme.glassBorderColor, width: 0.5)),
        ),
        child: Text(
          settings.tr('reading.trayEmpty'),
          style: TextStyle(color: theme.secondaryTextColor, fontSize: _isDesktop ? 12 : 13),
        ),
      );
    }

    // Chỉ các lá KHÔNG trên sân khấu mới hiện trong khay.
    final trayIndices = <int>[];
    for (var i = 0; i < drawnCards.length; i++) {
      if (i != _selectedCardIndex) trayIndices.add(i);
    }

    return Container(
      height: trayHeight,
      padding: const EdgeInsets.symmetric(vertical: 4),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.55),
        border: Border(top: BorderSide(color: theme.glassBorderColor, width: 0.5)),
      ),
    child: Row(children: [Expanded(child: DragTarget<TarotCardModel>(
        onWillAccept: (data) => data != null,
        onAccept: (data) {
          // Kéo thả 1 lá bài mới từ khay chọn bài xuống: rút lá đó
          // (lên sân khấu — không hiện trong khay khi đang đọc).
          _drawCardModel(data);
        },
        builder: (context, candidateData, rejectedData) {
          final isHovered = candidateData.isNotEmpty;
          return Container(
            color: isHovered ? theme.primaryColor.withOpacity(0.08) : Colors.transparent,
            child: ScrollConfiguration(
              behavior: MouseDragScrollBehavior(), // Hỗ trợ kéo chuột để trượt ngang mượt mà
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                physics: const AlwaysScrollableScrollPhysics(),
                itemCount: trayIndices.length,
          itemBuilder: (context, index) {
            final drawnIndex = trayIndices[index];
            final card = drawnCards[drawnIndex];
            return GestureDetector(
              onTap: () => _selectCard(drawnIndex),
              child: _buildBottomTrayItem(card, theme, trayThumbWidth, drawnIndex),
              );
          },
              ),
            ),
          );
        },
    ),
                                   ),
                          _buildTrayActions(theme, readingProvider),
                          ],
               ),
    );
  }

  Widget _buildTrayActions(dynamic theme, ReadingProvider readingProvider) {
    final settings = context.read<SettingsProvider>();
    return Container(
      decoration: BoxDecoration(
        border: Border(
          left: BorderSide(color: theme.glassBorderColor, width: 0.5),
          ),
        ),
      padding: const EdgeInsets.symmetric(horizontal:  8),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          _buildTrayActionButton(
            theme,
            icon: Icons.delete_sweep,
            label: settings.tr('reading.clearAllCards'),
            onPressed: () => _clearTable(readingProvider),
            ),
          const SizedBox(height: 8),
          _buildTrayActionButton(
            theme,
            icon: Icons.shuffle,
            label: settings.tr('reading.reshuffle'),
            onPressed: () => _reshuffle(readingProvider),
            ),
          ],
        ),
      );
  }

  Widget _buildTrayActionButton(
    dynamic theme, {
      required IconData icon,
      required String label,
      required VoidCallback onPressed,
    }) {
    return SizedBox(
      width: 116,
      height: _isDesktop ? 48 : 40,
      child: OutlinedButton.icon(
        onPressed: onPressed,
        icon: Icon(icon, size: 18, color: theme.primaryColor),
        label: Text(
          label,
          style: TextStyle(
            color: Colors.white,
            fontSize: _isDesktop ? 13 : 12,
            ),
          overflow: TextOverflow.ellipsis,
          ),
        style: OutlinedButton.styleFrom(
          side: BorderSide(color: theme.primaryColor.withOpacity(0.6)),
          backgroundColor: Colors.black.withOpacity(0.45),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
            ),
          ),
        ),
      );
  }

/// Khay phụ: dải chip các lượt đã lưu, nằm ngay trên khay (chỉ hiện khi có lượt đã lưu).
  /// Bấm 1 chip → dialog xem lại lượt đó (các lá + xuôi/ngược).
  Widget _buildRoundsStrip(dynamic theme) {
      final settings = context.watch<SettingsProvider>();
      return SizedBox(
            height: 36,
            child: ListView.builder(
                    scrollDirection: Axis.horizontal,
                    itemCount: _closedRounds.length,
                    itemBuilder: (context, index) {
                              final round = _closedRounds[index];
                              final label = round.question.isNotEmpty
                                            ? round.question
                                            : '${settings.tr('reading.roundDefault')} ${index + 1}';
                              return Padding(
                                          padding: const EdgeInsets.only(right: 8),
                                          child: ActionChip(
                                                        label: Text(
                                                                        '$label • ${round.cards.length} ${settings.tr('reading.cardUnit')}',
                                                                        style: const TextStyle(color: Colors.white, fontSize: 12),
                                                                      ),
                                                        backgroundColor: Colors.black.withOpacity(0.55),
                                                        side: BorderSide(color: theme.primaryColor.withOpacity(0.6)),
                                                        onPressed: () => _showRoundDialog(context, index),
                                                      ),
                                        );
                    },
                  ),
          );
  }

  /// Xem lại 1 lượt đã lưu: dialog liệt kê các lá của lượt đó (ảnh + tên + xuôi/ngược).
  /// §70 mục 1: dialog ôm khít nội dung — rộng cố định 440px (không dùng
  /// double.maxFinite: nó kéo dialog rộng bằng cả màn hình), cao ôm nội
  /// dung nhờ shrinkWrap, lượt nhiều lá thì cuộn trong cap 62% màn hình.
  void _showRoundDialog(BuildContext context, int roundIndex) {
      if (roundIndex < 0 || roundIndex >= _closedRounds.length) return;
      final round = _closedRounds[roundIndex];
      final settings = context.read<SettingsProvider>();
      final theme = settings.currentThemeData;
      final label = round.question.isNotEmpty
              ? round.question
              : '${settings.tr('reading.roundDefault')} ${roundIndex + 1}';
      showDialog(
            context: context,
            builder: (context) {
              final dialogWidth =
                min(440.0, MediaQuery.of(context).size.width - 96);
                    return AlertDialog(
                              backgroundColor: theme.backgroundColor,
                              title: Text(label, style: TextStyle(color: theme.textColor)),
                              content: SizedBox(
                                width: dialogWidth,
                                child: ConstrainedBox(
                                          constraints: BoxConstraints(
                                          maxHeight: MediaQuery.of(context).size.height * 0.62,
                                            ),
                                  child: ListView.builder(
                                                        shrinkWrap: true,
                                                        itemCount: round.cards.length,
                                                        itemBuilder: (context, i) {
                                                                        final card = round.cards[i];
                                                                        final reversed =
                                                                                            i < round.isReversed.length && round.isReversed[i];
                                                                        return ListTile(
                                                                                          leading: SizedBox(
                                                                                                              width: 36,
                                                                                                              height: 58,
                                                                                                              child: TarotCardImage(card: card, fit: BoxFit.contain),
                                                                                                            ),
                                                                                          title: Text(card.name,
                                                                                                                          style: TextStyle(color: theme.textColor)),
                                                                                          subtitle: reversed
                                                                                              ? Text(settings.tr('reading.reversed'),
                                                                                                                             style: TextStyle(color: theme.primaryColor))
                                                                                              : null,
                                                                                        );
                                                        },
                                                      ),
                                        ),
                              ),
                              actions: [
                                          TextButton(
                                                        onPressed: () => Navigator.pop(context),
                                                        child: Text(settings.tr('common.close'),
                                                                                    style: TextStyle(color: theme.primaryColor))
                                                      ),
                                        ],
                            );
            },
          );
  }
  
                                /// Thumbnail lá bài trong khay: PC 100 rộng (gần bằng lá trên
  /// bàn), phone/tablet 64 rộng, tỉ lệ 5:8. Ảnh lá hiện TRỌN
  /// (contain, nền đen) — ảnh gốc 7:12, cover cắt mất tên lá.
  /// Mỗi ô có key riêng (theo id lá) để đo rect làm điểm đến của
/// flight về khay; ô đang bay về thì ẩn đi, hiện lại đúng lúc
  /// lá đáp xuống (cùng rect nên không thấy ngắt cảnh). Khay KHÔNG
  /// có lá nào được chọn (lá trên sân khấu không nằm trong khay) nên
  /// mọi ô đều dùng viền thường, không viền vàng.
  Widget _buildBottomTrayItem(
      TarotCardModel card, dynamic theme, double width, int drawnIndex) {
    // Mỗi lá trong khay có display list riêng: đổi lá chọn /
    // cuộn khay không vẽ lại các lá còn lại.
    final isFlyingToTray = (_trayFlight != null && _isSameCard(_trayFlight!.card, card)) ||
          (_pendingFlightCard != null && _isSameCard(_pendingFlightCard!, card));
    final settings = context.read<SettingsProvider>();
    return RepaintBoundary(
      key: _trayItemKeys.putIfAbsent(_cardKey(card), () => GlobalKey()),
      child: Opacity(
        opacity: isFlyingToTray ? 0.0 : 1.0,
        child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: width,
        margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        decoration: BoxDecoration(
          // Nền đen cho contain: hai viền đen mỏng hai bên lá.
          // §47: bo góc 8/6→4/4 như lưới chọn bài — góc bo không
          // cắt mất chữ ở góc ảnh (vd chữ J của JUSTICE).
          color: Colors.black,
          borderRadius: BorderRadius.circular(4),
          border: Border.all(
            color: theme.glassBorderColor,
            width: 1,
          ),
        ),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: AspectRatio(
            aspectRatio: 5 / 8,
            child: TarotCardImage(card: card, fit: BoxFit.contain),
          ),
        ),
          // §70 mục 3: nút × HIỆN LUÔN ở góc trên-phải mỗi lá trong
            // khay (quyết của user 2026-12-06 — không giấu sau long-press).
            // Bấm × thì xóa lá đó; bấm thường vào lá vẫn chọn lên sân khấu.
            Positioned(
              top: -8,
              right: -8,
              child: GestureDetector(
                onTap: () => _deleteTrayCard(drawnIndex),
                child: Tooltip(
                  message: settings.tr('reading.deleteCard'),
                  child: Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: Colors.red,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 1.5),
                      ),
                    child: const Icon(Icons.close, size: 18, color: Colors.white),
                    ),
                  ),
                ),
              ),
        ],
          ),
        ),
      ),
    );
  }

  /// Nền bàn là MỘT ẢNH CẢNH (§46, "hệ chọn hình nền"): mỗi cảnh
  /// là một ảnh toàn khung 1920x1280 — bàn gỗ + khăn + đồ decor +
  /// xấp bài vẽ sẵn trong cùng một ảnh, đúng ảnh đã duyệt (xem
  /// _sceneImageAsset). KHÔNG còn lớp gỗ riêng, lớp khăn cắt riêng,
  /// lớp decor riêng — cả ba đã nằm trong ảnh cảnh. Trên bàn không
  /// còn lá nào — lá đang đọc hiện trên màn hình (xem
  /// _buildDesktopStage). Chỉ một vệt tối nhẹ sát mép dưới (sau khay
  /// bài). Tắt "Hiện mặt bàn" thì tranh tắt, nền đen. Đổi cảnh thì
  /// cross-fade ngay (AnimatedSwitcher, chỉ mờ, không scale).
  /// `clothStyle` trong prefs giờ CHỌN CẢNH (giữ nguyên tên key và
  /// giá trị đã lưu — 5 cảnh trùng tên 5 khăn cũ).
  Widget _buildTableBackground(UserPreferencesModel prefs, Widget child) {
    return Container(
      width: double.infinity,
      height: double.infinity,
      decoration: prefs.showTable
          ? BoxDecoration(
              image: DecorationImage(
                image: AssetImage(_sceneImageAsset(prefs.clothStyle)),
                fit: BoxFit.cover,
              ),
            )
          : const BoxDecoration(
              color: Colors.black87, // Hiển thị màu đen tối giản nếu tắt lớp Mặt Bàn
            ),
      child: Stack(
        children: [
          // Đổi cảnh: cross-fade giữa hai ảnh cảnh (chỉ mờ, không
          // scale — scale sẽ làm lệch khớp với xấp bài trong lúc
          // chuyển). Ảnh cảnh là DecorationImage của Container nên
          // không AnimatedSwitcher được trực tiếp; đổi cảnh làm
          // Container vẽ lại ảnh mới — hiệu ứng mờ dần do Image
          // tự fade khi asset đổi (gaplessPlayback giữ ảnh cũ tới
          // khi ảnh mới sẵn sàng, không nhấp nháy).
          // Lớp phủ tối: KHÔNG làm tối cả bức tranh — chỉ một vệt
          // tối nhẹ ở sát mép dưới (phía sau khay bài), cho MỌI
          // thiết bị. Tranh giữ nguyên độ sáng và màu. Panel giải
          // nghĩa đã có nền đen 0.72 riêng.
          Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: [0.0, 0.78, 1.0],
                colors: [
                  Color(0x00000000),
                  Color(0x00000000),
                  Color(0x66000000),
                ],
              ),
            ),
          ),

          // Nội dung của ứng dụng
          child,
        ],
      ),
    );
  }

  /// Ảnh cảnh (hình nền) theo kiểu đã chọn (§46): MỘT ảnh toàn
  /// khung 1920x1280 cho mỗi cảnh — bàn gỗ + khăn + đồ decor +
  /// xấp bài vẽ sẵn trong cùng một ảnh, đúng ảnh đã duyệt.
  String _sceneImageAsset(String clothStyle) {
    switch (clothStyle) {
      case 'Nhung Xanh Rừng':
        return 'assets/images/scene_green.jpg';
      case 'Linen Be':
        return 'assets/images/scene_beige.jpg';
      case 'Nhung Đỏ Rượu':
        return 'assets/images/scene_burgundy.jpg';
      case 'Nhung Xanh Đêm':
        return 'assets/images/scene_blue.jpg';
      case 'Nhung Xanh Ngọc':
      default:
        return 'assets/images/scene_teal.jpg';
    }
  }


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
/// Phép biến đổi BoxFit.cover của tranh cảnh gốc (1920x1280)
/// trong một khung w x h — ĐÚNG phép mà nền cảnh (DecorationImage)
/// đang dùng. Trả về tỉ lệ scale và độ dời (dx, dy) để đổi một
/// điểm phân số của tranh sang tọa độ widget:
/// x = fx*1920*scale + dx, y = fy*1280*scale + dy.
/// Dùng phép này thì xấp bài + ô gợi ý luôn bám đúng mặt bàn khi
/// co kéo màn hình (tỉ lệ khung hình đổi → tranh bị cắt khác đi,
/// vật dời theo đúng tỉ lệ đó), thay vì neo cứng vào góc/khung
/// màn hình rồi rơi ra ngoài bàn.
/// Hàm top-level (§46) để CardStackWidget (StatelessWidget riêng)
/// cũng gọi được.
({double scale, double dx, double dy}) _paintingCoverTransform(
    double w, double h) {
  const pw = 1920.0;
  const ph = 1280.0;
  final scale = w / pw > h / ph ? w / pw : h / ph;
  final dx = (w - pw * scale) / 2;
  final dy = (h - ph * scale) / 2;
  return (scale: scale, dx: dx, dy: dy);
}

/// Vùng chạm của xấp bài vẽ trong cảnh (§46): hộp bao quanh xấp
/// bài (lá trên cùng + mép giấy kem) trong từng cảnh, đo bằng mắt
/// từ đúng ảnh cảnh đã duyệt (1920x1280) rồi đổi sang phân số
/// tranh — xem DECK_RECTS.md. Chạm vào vùng này = rút bài.
/// Mép dưới của hộp teal cắt ngắn 10px so với đáy xấp thật để
/// hộp không đè lên đầu cụm thạch anh.
Rect deckRectForScene(String clothStyle) {
  switch (clothStyle) {
    case 'Nhung Xanh Rừng':
      return const Rect.fromLTWH(0.2917, 0.2734, 0.1771, 0.2305);
    case 'Linen Be':
      return const Rect.fromLTWH(0.2760, 0.2852, 0.2318, 0.2031);
    case 'Nhung Đỏ Rượu':
      return const Rect.fromLTWH(0.2396, 0.2617, 0.2578, 0.2422);
    case 'Nhung Xanh Đêm':
      return const Rect.fromLTWH(0.2370, 0.2773, 0.2813, 0.2266);
    case 'Nhung Xanh Ngọc':
    default:
      return const Rect.fromLTWH(0.2396, 0.2500, 0.2031, 0.2422);
  }
}

/// Một chuyến bay về khay: lá nào, bay từ rect nào (sân khấu) về
/// rect nào (ô của nó trong khay). Rect tính theo tọa độ của lớp
/// bay (Stack bọc body desktop).
class _TrayFlight {
  final TarotCardModel card;
  final Rect from;
  final Rect to;
  const _TrayFlight({required this.card, required this.from, required this.to});
}

/// Xấp bài đã vẽ sẵn trong ảnh cảnh (bàn + khăn + decor + xấp
/// trong một ảnh) nên widget này KHÔNG vẽ gì cả: nó chỉ là một
/// GestureDetector trong suốt đúng vị trí + kích cỡ của xấp vẽ
/// trong cảnh đang chọn (xem deckRectForScene). Chạm vào xấp vẽ
/// = rút bài (onTap mở khay chọn bài, giữ nguyên logic rút bài
/// cũ). KHÔNG còn khung xấp vẽ bằng code, KHÔNG còn ảnh mặt lưng
/// riêng, KHÔNG còn nhãn "Xấp bài" (§57: chữ thừa trên mặt bàn).
/// Dùng trong hai chỗ: _buildDesktopTable (đặt trên bàn, neo theo
/// phép cover của tranh) và _buildEmptyTable (phone, đặt giữa màn
/// hình — hộp chạm vẫn theo đúng tỉ lệ cảnh, chỉ không neo vị trí).
class CardStackWidget extends StatelessWidget {
  final VoidCallback onTap;
  /// §70.1: báo vị trí chạm xuống (tọa độ toàn màn hình) cho bên gọi,
  /// để bên gọi kiểm tap có rơi lên sân khấu không. Null = không cần.
  final ValueChanged<TapDownDetails>? onTapDown;
  final dynamic theme;

  /// Kích cỡ hộp chạm (px widget). Desktop: _buildDesktopTable tính
  /// từ deckRectForScene + phép cover rồi truyền vào — hộp chạm
  /// khớp đúng xấp vẽ trong cảnh. Null: dùng cỡ mặc định theo
  /// thiết bị (phone: _buildEmptyTable, hộp chạm ở giữa màn hình).
  final Size? tapSize;

  const CardStackWidget({Key? key, required this.onTap, required this.theme, this.tapSize, this.onTapDown})
      : super(key: key);

  @override
  Widget build(BuildContext context) {
    // Cỡ hộp chạm mặc định = cỡ xấp bài cũ (rộng × 8/5): PC 96,
    // tablet 108, phone 84. Chỉ dùng khi không truyền tapSize.
    final size = tapSize ??
        (Responsive.isDesktop(context)
            ? const Size(96, 153.6)
            : Responsive.isTablet(context)
                ? const Size(108, 172.8)
                : const Size(84, 134.4));
    // Chỉ còn hộp chạm trong suốt đúng vị trí + cỡ xấp vẽ trong
    // cảnh. Không vẽ gì — xấp bài đã nằm trong ảnh cảnh phía dưới.
    // Nhãn "Xấp bài" đã bỏ (§57): chữ thừa trên mặt bàn.
    return GestureDetector(
        onTapDown: onTapDown,
      onTap: onTap,
      child: Container(
        width: size.width,
        height: size.height,
        color: Colors.transparent,
      ),
    );
  }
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
