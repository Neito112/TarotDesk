import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/app_platform.dart';
import '../../core/guide_dialog.dart';
import '../../core/responsive.dart';
import '../../core/tarot_router_api.dart';
import '../../data/datasources/preferences_service.dart';
import '../../data/datasources/tarotdesk_api_service.dart';
import '../../data/models/tarot_card.dart';
import '../../logic/auth_provider.dart';
import '../../logic/deck_provider.dart';
import '../../logic/reading_provider.dart';
import '../../logic/settings_provider.dart';
import '../../logic/shared_deck.dart';
import 'book_service_screen.dart';
import 'book_store_screen.dart';
import '../widgets/localized_card_text.dart';
import '../widgets/localized_content_text.dart';
import '../widgets/smoke_particle_effect.dart';
import '../widgets/table_kit.dart';
import '../widgets/tarot_card_image.dart';
import '../widgets/twinkling_title.dart';

/// Trang chủ (layout v19): một cột giữa bàn, từ trên xuống là lá bài hôm nay
/// mở sẵn giữa hai lá úp, tên và nghĩa lá, bộ bài đang dùng, hàng nút. Kéo
/// ngang trên lá để đổi bộ bài. Mọi cỡ màn dùng chung bố cục này.
class HomeScreen extends StatefulWidget {
  const HomeScreen({Key? key}) : super(key: key);

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with SingleTickerProviderStateMixin {
  double _dragX = 0;
  late final AnimationController _spring = AnimationController(vsync: this, duration: const Duration(milliseconds: 420));
  Animation<double>? _springAnim;
  void _onSpringTick() { if (mounted && _springAnim != null) setState(() => _dragX = _springAnim!.value); }
  // Lá ngày đổi theo ngày: nếu app mở xuyên đêm qua 0h thì lá phải
  // đổi theo ngày mới mà không cần tải lại trang — hẹn giờ kiểm tra
  // mỗi phút, ngày đổi thì build lại (tính lại _dailyCard).
  Timer? _dayRolloverTimer;
  int _dailyCardDay = -1;

  /// Chặn pop-up hướng dẫn hiện quá một lần trong một lần mount
  /// của HomeScreen: bật ngay khi [_maybeShowGuidePopup] chạy lần
  /// đầu, dù cờ cài đặt có cho hiện hay không.
  bool _guidePopupShown = false;
  final ScrollController _meaningScroll = ScrollController();

  Future<void> _openDownloadLink(String url) async {
    final uri = Uri.parse(url);
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Widget _buildBookServiceLogo(
    BuildContext context,
    SettingsProvider settings,
  ) {
    final label = settings.tr('bookService.title');
    return Tooltip(
      message: label,
      child: Semantics(
        button: true,
        label: label,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _showBookMenu(context, settings),
            child: SizedBox(
              width: 48,
              height: 48,
              child: Image.asset(
                'assets/images/neito-logo-n-transparent.webp',
                errorBuilder: (context, error, stackTrace) => const Center(
                    child: Text('N',
                        style: TextStyle(
                            color: Color(0xFFE50914),
                            fontSize: 36,
                            fontWeight: FontWeight.w900))),
                width: 48,
                height: 48,
                fit: BoxFit.cover,
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Ấn logo N đỏ mở thẳng bảng giữa màn hình gồm 3 thẻ dịch vụ:
  /// thiết kế sách vật lý.
  void _showBookMenu(BuildContext context, SettingsProvider settings) {
    final theme = settings.currentThemeData;
    final size = MediaQuery.of(context).size;
    showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog(
        insetPadding: EdgeInsets.symmetric(
          horizontal: size.width < 640 ? 16 : 40,
          vertical: size.height < 640 ? 16 : 32,
        ),
        backgroundColor: theme.backgroundColor,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 560,
            maxHeight: size.height * 0.92,
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        settings.tr('bookService.title'),
                        style: TextStyle(
                          color: theme.textColor,
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                        softWrap: true,
                      ),
                    ),
                    IconButton(
                      tooltip: settings.tr('common.close'),
                      constraints: const BoxConstraints.tightFor(
                        width: 48,
                        height: 48,
                      ),
                      onPressed: () => Navigator.of(dialogContext).pop(),
                      icon: Icon(Icons.close, color: theme.textColor),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                _bookServiceCard(
                  theme: theme,
                  icon: Icons.storefront,
                  title: StoreStrings.of(settings, 'store.title'),
                  subtitle: 'Sách đã Việt hoá, xem bìa và trang mẫu',
                  onTap: () {
                    Navigator.of(dialogContext).pop();
                    _showCenteredBookPanel(const BookStoreScreen());
                  },
                ),
                const SizedBox(height: 12),
                _bookServiceCard(
                  theme: theme,
                  icon: Icons.translate,
                  title: settings.tr('bookService.translation'),
                  subtitle: 'Gửi file sách, nhận bản dịch tiếng Việt',
                  onTap: () {
                    Navigator.of(dialogContext).pop();
                    _showCenteredBookPanel(
                      const BookServiceScreen(
                        initialRequestType: 'translation',
                      ),
                    );
                  },
                ),
                const SizedBox(height: 12),
                _bookServiceCard(
                  theme: theme,
                  icon: Icons.auto_stories,
                  title: settings.tr('bookService.physicalDesign'),
                  subtitle: 'Gửi nội dung, thiết kế bản sách in',
                  onTap: () {
                    Navigator.of(dialogContext).pop();
                    _showCenteredBookPanel(
                      const BookServiceScreen(
                        initialRequestType: 'physical_design',
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Một thẻ dịch vụ: icon + tên + 1 dòng mô tả, cùng cỡ, đệm đều.
  Widget _bookServiceCard({
    required dynamic theme,
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        height: 108,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: theme.cardBackgroundColor,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: theme.primaryColor.withOpacity(0.35),
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: theme.primaryColor.withOpacity(0.15),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: theme.primaryColor, size: 24),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      color: theme.textColor,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                    softWrap: true,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    style: TextStyle(
                      color: theme.secondaryTextColor,
                      fontSize: 13,
                    ),
                    softWrap: true,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Icon(
              Icons.chevron_right,
              color: theme.secondaryTextColor,
              size: 20,
            ),
          ],
        ),
      ),
    );
  }

  /// Panel sách tarot hiện chính giữa màn hình như hộp thoại trung tâm.
  void _showCenteredBookPanel(Widget child) {
    final size = MediaQuery.of(context).size;
    showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (dialogContext) => Dialog(
        insetPadding: EdgeInsets.symmetric(
          horizontal: size.width < 640 ? 16 : 40,
          vertical: size.height < 640 ? 12 : 32,
        ),
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 980,
            maxHeight: size.height * 0.92,
          ),
          child: child,
        ),
      ),
    );
  }

  Widget _buildDownloadMenu(
    Color primaryColor,
    Color backgroundColor,
    Color textColor,
    Color secondaryTextColor, {
    bool compact = false,
  }) {
    return SizedBox(
      width: compact ? 40 : 48,
      height: 48,
      child: PopupMenuButton<String>(
        tooltip: 'Tải app',
        position: PopupMenuPosition.under,
        color: backgroundColor,
        surfaceTintColor: Colors.transparent,
        elevation: 8,
        shadowColor: Colors.black.withOpacity(0.45),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: primaryColor.withOpacity(0.35)),
        ),
        constraints: const BoxConstraints(minWidth: 240, maxWidth: 280),
        icon: Icon(Icons.download_rounded, color: primaryColor, size: 24),
        onSelected: (url) => _openDownloadLink(url),
        itemBuilder: (context) => [
          PopupMenuItem<String>(
            height: 56,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            mouseCursor: SystemMouseCursors.click,
            value:
                'https://github.com/Neito112/TarotDesk/releases/latest/download/TarotDesk-Android.apk',
            child: SizedBox(
              width: 252,
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: primaryColor.withOpacity(0.15),
                      shape: BoxShape.circle,
                      border: Border.all(color: primaryColor.withOpacity(0.3)),
                    ),
                    child: Icon(Icons.android, color: primaryColor, size: 20),
                  ),
                  SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      'Android — APK',
                      style: TextStyle(
                        color: textColor,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(Icons.chevron_right,
                      color: secondaryTextColor, size: 18),
                ],
              ),
            ),
          ),
          PopupMenuItem<String>(
            height: 56,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            mouseCursor: SystemMouseCursors.click,
            value:
                'https://github.com/Neito112/TarotDesk/releases/latest/download/TarotDesk-Windows-Setup.exe',
            child: SizedBox(
              width: 252,
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: primaryColor.withOpacity(0.15),
                      shape: BoxShape.circle,
                      border: Border.all(color: primaryColor.withOpacity(0.3)),
                    ),
                    child: Icon(
                      Icons.desktop_windows,
                      color: primaryColor,
                      size: 20,
                    ),
                  ),
                  SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      'Windows — File cài đặt EXE',
                      style: TextStyle(
                        color: textColor,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(Icons.chevron_right,
                      color: secondaryTextColor, size: 18),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Seed ổn định cho khách (không đăng nhập): một UUID lưu trong
  /// SharedPreferences, tạo một lần duy nhất ở lần chạy đầu tiên và
  /// không bao giờ tạo lại trừ khi người dùng xóa dữ liệu app. Nhờ
  /// đó lá ngày của khách ổn định cả ngày, đổi lúc 0h, và khác nhau
  /// giữa các thiết bị.
  static const String _guestSeedKey = 'tarotdesk_guest_device_seed';
  String? _guestSeed;

  static int _dayIndex(DateTime d) =>
      d.difference(DateTime(d.year, 1, 1)).inDays;

  @override
  void initState() {
    super.initState();
    _spring.addListener(_onSpringTick);
    _dailyCardDay = _dayIndex(DateTime.now());
    _ensureGuestSeed();
    _dayRolloverTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      final today = _dayIndex(DateTime.now());
      if (today != _dailyCardDay && mounted) {
        setState(() => _dailyCardDay = today);
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<DeckProvider>().fetchDecks();
      context.read<ReadingProvider>().fetchReadingsHistory();
      _maybeShowGuidePopup();
    });
  }

  @override
  void dispose() {
    _spring.removeListener(_onSpringTick);
    _spring.dispose();
    _dayRolloverTimer?.cancel();
    _meaningScroll.dispose();
    super.dispose();
  }

  /// Đọc / tạo seed thiết bị cho khách. Chỉ đọc-ghi SharedPreferences,
  /// không bao giờ ném lỗi ra ngoài: lỗi lưu trữ thì _guestSeed giữ
  /// null và lá ngày dùng seed tạm 'guest:pending' (xem [_dailyCardSeed]).
  Future<void> _ensureGuestSeed() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      var seed = prefs.getString(_guestSeedKey);
      if (seed == null || seed.isEmpty) {
        final random = Random.secure();
        seed = List<int>.generate(
          16,
          (_) => random.nextInt(256),
        ).map((b) => b.toRadixString(16).padLeft(2, '0')).join();
        await prefs.setString(_guestSeedKey, seed);
      }
      if (mounted && seed != _guestSeed) {
        setState(() => _guestSeed = seed);
      } else {
        _guestSeed = seed;
      }
    } catch (_) {
      // Lưu trữ lỗi: giữ _guestSeed == null, lá ngày dùng seed tạm.
    }
  }

  /// FNV-1a 32-bit — hàm băm xác định, phân bố đều, không phụ thuộc
  /// platform (không dùng Object.hashCode / Random không seed, vì
  /// chúng không ổn định giữa các lần chạy / nền tảng).
  static int _fnv1a32(String input) {
    var hash = 0x811c9dc5; // offset basis
    for (final byte in input.codeUnits) {
      hash ^= byte;
      hash = (hash * 0x01000193) & 0xFFFFFFFF; // prime, giữ 32-bit
    }
    return hash;
  }

  /// Seed cho lá ngày của tài khoản hiện tại.
  ///
  /// - Đã đăng nhập: `'account:<sub>'` — `sub` là Google account id
  ///   ổn định của [AuthProvider.user] (không đổi khi đổi email);
  ///   nếu `sub` trống thì dùng email. KHÔNG dùng session token làm
  ///   seed: token xoay vòng / bị thu hồi, lá ngày sẽ đổi giữa ngày.
  /// - Khách / chưa có identity (đang loading, token hết hạn, lỗi
  ///   khôi phục session): dùng seed thiết bị `'guest:<uuid>'`;
  ///   nếu seed thiết bị chưa tải xong thì tạm dùng
  ///   `'guest:pending'` — lá vẫn hiện, không crash, và đổi sang lá
  ///   đúng ngay khi seed tải xong (setState trong [_ensureGuestSeed]).
  String _dailyCardSeed(AuthProvider auth) {
    final user = auth.user;
    if (auth.isLoggedIn && user != null) {
      final id = user.sub.isNotEmpty ? user.sub : user.email;
      if (id.isNotEmpty) return 'account:$id';
    }
    return 'guest:${_guestSeed ?? 'pending'}';
  }

  /// Lá ngày: băm (seed tài khoản/thiết bị + ngày đầy đủ) rồi lấy
  /// modulo số lá. Cùng tài khoản + cùng ngày => cùng lá cả ngày;
  /// khác tài khoản (hoặc khác thiết bị khách) + cùng ngày => lá
  /// khác nhau; qua 0h (ngày đổi) => lá đổi (timer 1 phút đã có
  /// sẵn ở [initState] sẽ build lại). Danh sách rỗng => null như cũ.
  TarotCardModel? _dailyCard(List<TarotCardModel> cards, String seed) {
    if (cards.isEmpty) return null;
    final now = DateTime.now();
    final dateKey =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    final index = _fnv1a32('$seed|$dateKey') % cards.length;
    return cards[index];
  }

  void _startNewReading(BuildContext context) {
    final deckProvider = context.read<DeckProvider>();
    final readingProvider = context.read<ReadingProvider>();
    final settings = context.read<SettingsProvider>();
    if (deckProvider.currentDeckCards.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(settings.tr('home.selectCardsFirst'))),
      );
      return;
    }
    readingProvider.startManualReading(settings.tr('home.newReadingSession'));
    tarotPush(context, '/reading/new');
  }

  /// Nội dung lá bài hôm nay: ảnh lớn + tên + toàn bộ ý nghĩa
  /// (cuộn được). Mở bằng hộp thoại — bấm ngoài hoặc nút Đóng để
  /// tắt, không vào trải bài, không đổi lá ngày.
  void _showDailyCardDetail(
    BuildContext context,
    TarotCardModel card,
    dynamic theme,
  ) {
    final width = Responsive.isPhone(context) ? 180.0 : 200.0;
    final settings = context.read<SettingsProvider>();
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor: Colors.black.withOpacity(0.94),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(
              color: theme.primaryColor.withOpacity(0.5),
              width: 1,
            ),
          ),
          title: LocalizedCardName(
            card: card,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: theme.primaryColor,
              fontSize: 17,
              fontWeight: FontWeight.bold,
            ),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: width,
                  height: width * 8 / 5,
                  decoration: BoxDecoration(
                    color: theme.cardBackgroundColor,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: theme.primaryColor, width: 2),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: TarotCardImage(card: card, fit: BoxFit.contain),
                  ),
                ),
                const SizedBox(height: 12),
                SelectionArea(
                  child: LocalizedCardMeaning(
                    card: card,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      height: 1.6,
                    ),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(settings.tr('common.close')),
            ),
          ],
        );
      },
    );
  }

  /// Pop-up hướng dẫn sử dụng: hiện MỘT LẦN duy nhất ở lần mount
  /// đầu tiên của HomeScreen sau khi vào app — đăng nhập Google,
  /// tải lại trang với session đã lưu, hoặc vào bằng khách
  /// ("Dùng offline"). Không hiện lại khi đi lại trong app: Home
  /// chỉ mount lại khi quay về từ màn khác qua pop (không tạo
  /// HomeScreen mới), và cờ [_guidePopupShown] chặn lần gọi thứ
  /// hai trong cùng một mount.
  ///
  /// Đọc thẳng từ SharedPreferences thay vì provider: hàm
  /// [SettingsProvider.initSettings] chạy bất đồng bộ (fire-and-
  /// forget) nên lúc Home mount xong, cờ trong bộ nhớ có thể chưa
  /// tải xong — đọc một lần trực tiếp là cách tránh race này.
  /// Không bao giờ ném lỗi ra ngoài: lỗi lưu trữ thì pop-up chỉ
  /// đơn giản là không hiện, màn chính vẫn chạy bình thường.
  Future<void> _maybeShowGuidePopup() async {
    try {
      if (!mounted || _guidePopupShown) return;
      _guidePopupShown = true;
      final prefs = await PreferencesService().loadPreferences();
      if (!mounted || !prefs.showGuidePopup) return;
      await showGuideDialog(context);
    } catch (_) {
      // Lỗi lưu trữ: bỏ qua, không làm hỏng màn chính.
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final theme = settings.currentThemeData;
    final deckProvider = context.watch<DeckProvider>();
    final readingProvider = context.watch<ReadingProvider>();
    // Watch AuthProvider để lá ngày đổi ngay khi tài khoản đổi
    // (đăng nhập / đăng xuất / liên kết Google) mà không cần reload.
    final dailyCard = _dailyCard(
      deckProvider.currentDeckCards,
      _dailyCardSeed(context.watch<AuthProvider>()),
    );
    final prefs = settings.userPrefs;
    final phone = Responsive.isPhone(context);

    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          TableScene(cloth: prefs.clothStyle, show: prefs.showTable),
          SmokeParticleEffect(
            enableSmoke: prefs.enableSmokeParticles,
            child: SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1200),
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                        phone ? 18 : 28, phone ? 12 : 18, phone ? 18 : 28, 14),
                    child: Column(
                      children: [
                        _buildHeader(context, theme, settings, compact: !phone),
                        Expanded(
                          child: LayoutBuilder(
                            builder: (context, c) => SingleChildScrollView(
                              child: ConstrainedBox(
                                constraints:
                                    BoxConstraints(minHeight: c.maxHeight),
                                child: _buildCentre(context, theme, settings,
                                    deckProvider, readingProvider, dailyCard),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          GoldFrame(color: theme.primaryColor),
        ],
      ),
    );
  }

  /// Cột giữa: lá ngày, nghĩa, bộ bài đang dùng, hàng nút, lượt gần nhất.
  Widget _buildCentre(
    BuildContext context,
    dynamic theme,
    SettingsProvider settings,
    DeckProvider deckProvider,
    ReadingProvider readingProvider,
    TarotCardModel? card,
  ) {
    final phone = Responsive.isPhone(context);
    final screen = MediaQuery.sizeOf(context);
    final cardH =
        (screen.height * (phone ? 0.34 : 0.43) - (screen.height < 720 ? 50 : 0))
            .clamp(160.0, 500.0)
            .toDouble();
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        ArcText(
          settings.tr('home.dailyCardTitle'),
          style: TextStyle(
              fontFamily: kTableFont, fontSize: 14, color: theme.primaryColor),
        ),
        _buildFan(context, theme, settings, deckProvider, card, cardH),
        SizedBox(height: phone ? 12 : 16),
        card == null
            ? Text(settings.tr('home.noDeckSelected'),
                textAlign: TextAlign.center, style: _nameStyle(phone))
            : LocalizedCardName(
                card: card,
                textAlign: TextAlign.center,
                style: _nameStyle(phone),
                maxLines: 2,
              ),
        if (card != null) ...[
          const SizedBox(height: 8),
          _buildDailyMeaning(context, theme, card, phone),
        ],
        SizedBox(height: phone ? 6 : 8),
        _buildDeckLine(context, theme, settings, deckProvider),
        SizedBox(height: phone ? 6 : 8),
        _buildActions(context, theme, settings, phone),
        if (readingProvider.readingsHistory.isNotEmpty)
          _buildHistoryLine(context, theme, settings, readingProvider),
      ],
    );
  }

  TextStyle _nameStyle(bool phone) => TextStyle(
      fontFamily: kTableFont,
      color: const Color(0xFFF3EAD9),
      fontSize: phone ? 21 : 25,
      height: 1.25,
      shadows: const [Shadow(color: Colors.black, blurRadius: 10)]);

  /// Lá ngày mở sẵn giữa hai lá úp. Chạm vào lá thì xem đủ nghĩa, kéo ngang
  /// thì đổi bộ bài.
  Widget _buildFan(
    BuildContext context,
    dynamic theme,
    SettingsProvider settings,
    DeckProvider deckProvider,
    TarotCardModel? card,
    double height,
  ) {
    final backH = height * 0.84;
    // Lá úp giữ màu thật, chỉ phủ bóng về phía sau lá chính.
    Widget back(int side) => Transform.translate(
          offset: Offset(side * height * 0.4, height * 0.02),
          child: Transform.rotate(
            angle: side * 0.09,
            child: CardShell(
              height: backH,
              child: Container(
                foregroundDecoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  border:
                      Border.all(color: const Color(0x66A99BC4), width: 0.8),
                  gradient: LinearGradient(
                    begin:
                        side < 0 ? Alignment.centerLeft : Alignment.centerRight,
                    end:
                        side < 0 ? Alignment.centerRight : Alignment.centerLeft,
                    colors: [
                      side < 0
                          ? const Color(0x1FFFB45A)
                          : const Color(0x265A7BFF),
                      const Color(0xA6000000),
                    ],
                  ),
                ),
                child: DeckBack(
                    imageUrl: deckProvider.selectedDeck?.backImageUrl,
                    height: backH),
              ),
            ),
          ),
        );
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onHorizontalDragStart: (_) => _spring.stop(),
      onHorizontalDragUpdate: (d) =>
          setState(() => _dragX = (_dragX + d.delta.dx).clamp(-220.0, 220.0)),
      onHorizontalDragEnd: (d) {
        final v = d.primaryVelocity ?? 0;
        final step = _dragX < -64 || v < -320
            ? 1
            : (_dragX > 64 || v > 320 ? -1 : 0);
        if (step != 0) _swipeDeck(step);
        final from = _dragX;
        _springAnim = Tween<double>(begin: from, end: 0).animate(
            CurvedAnimation(parent: _spring, curve: Curves.elasticOut));
        _spring
          ..reset()
          ..forward();

      },
      onHorizontalDragCancel: () => setState(() => _dragX = 0),
      child: SizedBox(
        width: double.infinity,
        height: height + 8,
        child: Stack(
          alignment: Alignment.center,
          clipBehavior: Clip.none,
          children: [
            back(-1),
            back(1),
            Transform(
              alignment: Alignment.center,
              transform: Matrix4.identity()
                ..setEntry(3, 2, 0.0012)
                ..translate(_dragX, 0.0)
                ..rotateY((_dragX / 220).clamp(-1.0, 1.0) * 0.55),
              child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 350),
              transitionBuilder: (child, anim) => AnimatedBuilder(
                animation: anim,
                builder: (context, c) => Transform(
                  alignment: Alignment.center,
                  transform: Matrix4.identity()
                    ..setEntry(3, 2, 0.0012)
                    ..rotateY((1 - anim.value) * 1.35),
                  child: Opacity(opacity: anim.value.clamp(0.0, 1.0), child: c),
                ),
                child: child,
              ),
              child: card == null
                  ? CardShell(
                      key: const ValueKey('trong'),
                      height: height,
                      child: DeckBack(height: height))
                  : MouseRegion(
                      key: ValueKey('${card.name}|${card.imagePath}'),
                      cursor: SystemMouseCursors.click,
                      child: GestureDetector(
                        onTap: () => _showDailyCardDetail(context, card, theme),
                        child: CardFrame(card: card, height: height),
                      ),
                    ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  bool _swiping = false;

  /// Đổi sang bộ kế bên. Không tải được bộ chung thì vẫn xoay trong các bộ
  /// có sẵn trong máy.
  Future<void> _swipeDeck(int step) async {
    if (_swiping) return;
    _swiping = true;
    final provider = context.read<DeckProvider>();
    final token = context.read<AuthProvider>().sessionToken;
    try {
      var shared = <Map<String, dynamic>>[];
      try {
        shared = await TarotdeskApiService().listSharedDecks(token);
      } catch (_) {}
      await selectNeighbourDeck(provider, shared, step);
    } catch (_) {
      // Bộ chung hỏng dữ liệu: giữ nguyên bộ đang dùng.
    } finally {
      _swiping = false;
    }
  }

  Widget _buildDailyMeaning(
      BuildContext context, dynamic theme, TarotCardModel card, bool phone) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 600),
      child: GestureDetector(
        onTap: () => _showDailyCardDetail(context, card, theme),
        child: Container(
          height: MediaQuery.sizeOf(context).height < 720
              ? 96
              : (phone ? 142 : 124),
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(20, 12, 4, 0),
          decoration: BoxDecoration(
            color: const Color(0xD9150B22),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: theme.primaryColor.withOpacity(0.28)),
          ),
          child: FadingScroll(
            controller: _meaningScroll,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (card.keywordsUp.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text(card.keywordsUp,
                        style: TextStyle(
                            fontFamily: kTableFont,
                            color: theme.primaryColor,
                            fontSize: 15)),
                  ),
                LocalizedCardMeaning(
                  card: card,
                  style: TextStyle(
                      fontFamily: kTableFont,
                      color: const Color(0xFFEDE4EE),
                      fontSize: phone ? 15 : 16,
                      height: 1.5),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Bộ bài đang dùng, một dòng chữ không khung. Chạm vào thì mở kho.
  Widget _buildDeckLine(BuildContext context, dynamic theme,
      SettingsProvider settings, DeckProvider deckProvider) {
    const soft = TextStyle(
        fontFamily: kTableFont,
        color: Color(0xFFCDBFD2),
        fontSize: 13.5,
        shadows: [Shadow(color: Colors.black, blurRadius: 8)]);
    final deck = deckProvider.selectedDeck;
    final name = TextStyle(
        fontFamily: kTableFont,
        fontStyle: FontStyle.italic,
        color: theme.primaryColor,
        fontSize: 18,
        shadows: const [Shadow(color: Colors.black, blurRadius: 8)]);
    final count = deckProvider.currentDeckCards.length;
    final phone = Responsive.isPhone(context);
    final current = InkWell(
      onTap: () => tarotPush(context, '/library'),
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!phone) ...[
              Text(settings.tr('home.currentDeck'), style: soft),
              const SizedBox(width: 8),
            ],
            deck == null
                ? Text(settings.tr('home.noDeckSelected'), style: name)
                : LocalizedDeckName(deck: deck, style: name, maxLines: 1),
            if (count > 0) ...[
              const SizedBox(width: 8),
              Text(settings.tr('home.cardCount').replaceAll('{n}', '$count'),
                  style: soft),
            ],
          ],
        ),
      ),
    );
    final hint = Text('‹  ${settings.tr('home.swipeDeck')}  ›', style: soft);
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: phone
          ? Column(children: [current, hint])
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [current, const SizedBox(width: 14), hint]),
    );
  }

  Widget _buildActions(BuildContext context, dynamic theme,
      SettingsProvider settings, bool phone) {
    TextStyle label(FontWeight w) =>
        TextStyle(fontFamily: kTableFont, fontSize: 15, fontWeight: w);
    Widget quiet(String key, IconData icon, String route) => SizedBox(
          height: 48,
          child: OutlinedButton.icon(
            onPressed: () => tarotPush(context, route),
            icon: Icon(icon, size: 17, color: theme.primaryColor),
            label: Text(settings.tr(key),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: label(FontWeight.w400)),
            style: OutlinedButton.styleFrom(
              foregroundColor: const Color(0xFFF3EAD9),
              backgroundColor: const Color(0xCC150B22),
              side: BorderSide(color: theme.primaryColor.withOpacity(0.42)),
              padding: const EdgeInsets.symmetric(horizontal: 20),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(24)),
            ),
          ),
        );
    final library = quiet('home.deckLibrary', Icons.style_outlined, '/library');
    final past = quiet('home.pastReadings', Icons.history, '/history');
    final start = SizedBox(
      height: 48,
      child: ElevatedButton.icon(
        onPressed: () => _startNewReading(context),
        icon: const Icon(Icons.auto_awesome, size: 17),
        label:
            Text(settings.tr('home.newReading'), style: label(FontWeight.w600)),
        style: ElevatedButton.styleFrom(
          backgroundColor: theme.primaryColor,
          foregroundColor: const Color(0xFF1C1226),
          elevation: 6,
          padding: const EdgeInsets.symmetric(horizontal: 28),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        ),
      ),
    );
    if (phone) {
      return Column(children: [
        Row(children: [
          Expanded(child: library),
          const SizedBox(width: 10),
          Expanded(child: past),
        ]),
        const SizedBox(height: 10),
        SizedBox(width: double.infinity, child: start),
      ]);
    }
    return Wrap(
        spacing: 12,
        runSpacing: 10,
        alignment: WrapAlignment.center,
        children: [library, past, start]);
  }

  Widget _buildHistoryLine(BuildContext context, dynamic theme,
      SettingsProvider settings, ReadingProvider readingProvider) {
    const style = TextStyle(
        fontFamily: kTableFont, color: Color(0xFFCDBFD2), fontSize: 13);
    final history = readingProvider.readingsHistory;
    return InkWell(
      onTap: () => tarotPush(context, '/history'),
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Text.rich(
          TextSpan(
            children: templateWithLocalizedName(
              template: settings
                  .tr('home.historyFooter')
                  .replaceAll('{count}', '${history.length}'),
              placeholder: '{name}',
              nameWidget:
                  LocalizedReadingName(name: history.first.name, style: style),
              style: style,
            ),
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );
  }

  Widget _buildHeader(
    BuildContext context,
    dynamic theme,
    SettingsProvider settings, {
    bool compact = false,
  }) {
    // Điện thoại 360-430px: thu nhỏ biểu tượng + tên app + nút phụ,
    // logo N đỏ giữ nguyên 48px, luôn hiện và bấm được, không bị
    // đẩy tràn khỏi màn hình hay bị nút khác che.
    final phone = MediaQuery.of(context).size.width < 600;
    final titleSize = compact ? 24.0 : (phone ? 20.0 : 32.0);
    final symbolSize = compact ? 48.0 : (phone ? 38.0 : 60.0);
    final iconSize = phone ? 22.0 : 24.0;
    final buttonWidth = phone ? 40.0 : 48.0;
    Widget iconButton({
      required IconData icon,
      required String tooltip,
      required VoidCallback onPressed,
    }) {
      return IconButton(
        icon: Icon(icon, color: theme.primaryColor, size: iconSize),
        tooltip: tooltip,
        constraints: BoxConstraints.tightFor(
          width: buttonWidth,
          height: 48,
        ),
        padding: EdgeInsets.zero,
        onPressed: onPressed,
      );
    }

    return Row(
      children: [
        Expanded(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Image.asset(
                  'assets/images/tarotdesk_logo_cutout.webp',
                  errorBuilder: (context, error, stackTrace) => Icon(
                      Icons.style,
                      color: theme.primaryColor,
                      size: symbolSize),
                  width: symbolSize,
                  height: symbolSize,
                  fit: BoxFit.contain,
                ),
                SizedBox(width: phone ? 6 : 8),
                settings.userPrefs.enableTwinklingText
                    ? TwinklingTitle(
                        fontSize: titleSize,
                        primaryColor: theme.primaryColor,
                      )
                    : Text.rich(
                        tarotDeskWordmark(theme.primaryColor, titleSize)),
              ],
            ),
          ),
        ),
        const SizedBox(width: 4),
        if (shouldShowAppDownloadMenu)
          _buildDownloadMenu(
            theme.primaryColor,
            theme.backgroundColor,
            theme.textColor,
            theme.secondaryTextColor,
            compact: phone,
          ),
        iconButton(
          icon: Icons.info_outline,
          tooltip: settings.tr('home.guideTooltip'),
          onPressed: () {
            showGuideDialog(context);
          },
        ),
        if (context.watch<AuthProvider>().isAdmin)
          iconButton(
            icon: Icons.admin_panel_settings,
            tooltip: settings.tr('home.adminTooltip'),
            onPressed: () {
              tarotPush(context, '/admin');
            },
          ),
        iconButton(
          icon: Icons.settings,
          tooltip: settings.tr('home.settingsTooltip'),
          onPressed: () {
            tarotPush(context, '/settings');
          },
        ),
        SizedBox(width: phone ? 2 : 8),
        _buildBookServiceLogo(context, settings),
      ],
    );
  }
}
