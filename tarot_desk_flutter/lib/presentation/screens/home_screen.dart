import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/constants/tarot_symbols.dart';
import '../../core/guide_dialog.dart';
import '../../core/guide_view.dart';
import '../../core/responsive.dart';
import '../../core/tarot_router_api.dart';
import '../../core/update_service.dart';
import '../../data/datasources/preferences_service.dart';
import '../../data/models/tarot_card.dart';
import '../../logic/auth_provider.dart';
import '../../logic/deck_provider.dart';
import '../../logic/reading_provider.dart';
import '../../logic/settings_provider.dart';
import 'book_service_screen.dart';
import 'book_store_screen.dart';
import '../widgets/glass_panel.dart';
import '../widgets/localized_card_text.dart';
import '../widgets/localized_content_text.dart';
import '../widgets/smoke_particle_effect.dart';
import '../widgets/tarot_card_image.dart';
import '../widgets/twinkling_title.dart';

/// Màn hình chính TarotDesk (Giao diện Tiếng Việt Tinh gọn)
///
/// Bố cục mobile-first, Android là chính:
/// - Điện thoại (<600dp): 1 cột, lá bài hero lớn ở trên, 1 CTA chính,
///   2 action phụ, thẻ bộ bài, footer lịch sử gọn.
/// - iPad / tablet (600–1024dp): 2 cột — hero bên trái, bộ bài + CTA +
///   action phụ bên phải, căn giữa tối đa 720dp.
/// - PC / desktop (>1024dp): KHÔNG còn cột 1080 căn giữa. Dùng trọn chiều
///   rộng màn hình: hero gọn bên trái, bộ bài + CTA + action phụ bên phải,
///   nền bàn gỗ (cùng thế giới bàn trải bài góc nhìn thứ nhất), chữ và lá
///   bài thu nhỏ cho gọn ở 4K. Hero desktop 160 rộng (bằng cỡ lá bài trên
///   bàn), tiêu đề 24, CTA cao 40.
class HomeScreen extends StatefulWidget {
  const HomeScreen({Key? key}) : super(key: key);

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  // Lá ngày đổi theo ngày: nếu app mở xuyên đêm qua 0h thì lá phải
  // đổi theo ngày mới mà không cần tải lại trang — hẹn giờ kiểm tra
  // mỗi phút, ngày đổi thì build lại (tính lại _dailyCard).
  Timer? _dayRolloverTimer;
  int _dailyCardDay = -1;

  /// Chặn pop-up hướng dẫn hiện quá một lần trong một lần mount
  /// của HomeScreen: bật ngay khi [_maybeShowGuidePopup] chạy lần
  /// đầu, dù cờ cài đặt có cho hiện hay không.
  bool _guidePopupShown = false;
  bool _updateCheckDone = false;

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
                'assets/images/neito-logo-n-transparent.png',
                width: 48,
                height: 48,
                fit: BoxFit.contain,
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
          value: 'https://github.com/Neito112/TarotDesk/releases/latest/download/TarotDesk-Android.apk',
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
                Icon(Icons.chevron_right, color: secondaryTextColor, size: 18),
              ],
            ),
          ),
        ),
        PopupMenuItem<String>(
          height: 56,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          mouseCursor: SystemMouseCursors.click,
          value: 'https://github.com/Neito112/TarotDesk/releases/latest/download/TarotDesk-Windows-Setup.exe',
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
                Icon(Icons.chevron_right, color: secondaryTextColor, size: 18),
              ],
            ),
          ),
        ),
      ],
      ),
    );
  }

  /// Hiện tiến trình tải trong app; tải lỗi hoặc SHA lệch thì báo lỗi,
  /// không cài. Trả true khi Android đã mở trình cài hệ thống;
  /// Windows app tự đóng để installer im lặng thay file và mở lại app.
  Future<bool> _downloadAndInstallUpdate(UpdateInfo info) async {
    final progress = ValueNotifier<UpdateDownloadProgress?>(null);
    final errorText = ValueNotifier<String?>(null);
    var started = false;
    var succeeded = false;

    Future<void> run(BuildContext dialogContext) async {
      errorText.value = null;
      progress.value = null;
      try {
        await downloadAndInstallUpdate(
          info,
          onProgress: (value) => progress.value = value,
        );
        succeeded = true;
        if (dialogContext.mounted) Navigator.of(dialogContext).pop();
      } on UpdateInstallException catch (error) {
        errorText.value = error.message;
      } catch (error) {
        errorText.value = 'Không cập nhật được: $error';
      }
    }

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        if (!started) {
          started = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (dialogContext.mounted) unawaited(run(dialogContext));
          });
        }
        return AlertDialog(
          title: const Text('Đang cập nhật TarotDesk'),
          content: ValueListenableBuilder<String?>(
            valueListenable: errorText,
            builder: (context, error, _) {
              if (error != null) {
                return Text(
                  '$error\n\nChưa cài bản mới. Bạn có thể thử lại, hoặc đóng để lần mở app sau tự kiểm tra lại.',
                );
              }
              return ValueListenableBuilder<UpdateDownloadProgress?>(
                valueListenable: progress,
                builder: (context, value, _) {
                  final fraction = value?.fraction;
                  final percent = fraction == null
                      ? null
                      : (fraction * 100).round();
                  final receivedMb = value == null
                      ? '0.0'
                      : (value.receivedBytes / 1048576).toStringAsFixed(1);
                  final totalMb = value?.totalBytes == null
                      ? null
                      : (value!.totalBytes! / 1048576).toStringAsFixed(1);
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      LinearProgressIndicator(value: fraction),
                      const SizedBox(height: 12),
                      Text(
                        percent == null
                            ? 'Đang tải trong app… $receivedMb MB'
                            : 'Đang tải trong app… $percent% ($receivedMb/$totalMb MB)',
                      ),
                      const SizedBox(height: 8),
                      Text(
                        isWindowsUpdatePlatform
                            ? 'Tải xong app sẽ kiểm SHA-256, cài im lặng, đóng lại và tự mở lại.'
                            : 'Tải xong app sẽ kiểm SHA-256 rồi mở trình cài đặt Android để bạn bấm Cài đặt.',
                      ),
                    ],
                  );
                },
              );
            },
          ),
          actions: [
            ValueListenableBuilder<String?>(
              valueListenable: errorText,
              builder: (context, error, _) {
                if (error == null) return const SizedBox.shrink();
                return Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.of(dialogContext).pop(),
                      child: const Text('Đóng'),
                    ),
                    FilledButton(
                      onPressed: () {
                        unawaited(run(dialogContext));
                      },
                      child: const Text('Thử lại'),
                    ),
                  ],
                );
              },
            ),
          ],
        );
      },
    );
    progress.dispose();
    errorText.dispose();
    return succeeded;
  }

  void _scheduleUpdateCheck() {
    // Chỉ app native Android/Windows mới tự cập nhật trong app; web bỏ qua.
    // Không ghi nhớ 'Để sau': lần mở app sau vẫn tự kiểm tra lại.
    if (!supportsInAppUpdate || _updateCheckDone) return;
    _updateCheckDone = true;
    Future<void>.delayed(const Duration(seconds: 3), () async {
      final info = await checkForUpdate();
      if (!mounted || info == null) return;
      final mandatory = info.isMandatoryFor(APP_BUILD);
      if (!mounted) return;
      await _showUpdateDialog(info, mandatory: mandatory);
    });
  }

  Future<void> _showUpdateDialog(
    UpdateInfo info, {
    required bool mandatory,
  }) async {
    final url = info.urlForPlatform(Theme.of(context).platform);
    if (url == null) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: !mandatory,
      builder: (dialogContext) {
        final versionText = info.version.isEmpty ? APP_VERSION : info.version;
        return AlertDialog(
          title: const Text('Có bản mới'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Phiên bản ' +
                    versionText +
                    ' (build ' +
                    info.build.toString() +
                    ') đã sẵn sàng. ' +
                    (isWindowsUpdatePlatform
                        ? 'App sẽ tự tải trong app, kiểm SHA-256, cài im lặng, đóng lại và tự mở lại sau khi cài xong.'
                        : 'App sẽ tự tải trong app, kiểm SHA-256 rồi mở trình cài đặt Android để bạn bấm Cài đặt một lần.'),
              ),
              if (info.notes.trim().isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(info.notes.trim()),
              ],
              if (mandatory) ...[
                const SizedBox(height: 12),
                const Text(
                  'Bản hiện tại đã quá cũ, bạn cần cập nhật để tiếp tục.',
                ),
              ],
            ],
          ),
          actions: [
            if (!mandatory)
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text('Để sau'),
              ),
            FilledButton(
              onPressed: () async {
                final installed = await _downloadAndInstallUpdate(info);
                if (installed && dialogContext.mounted) {
                  Navigator.of(dialogContext).pop();
                }
              },
              child: const Text('Cập nhật ngay'),
            ),
          ],
        );
      },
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
      _scheduleUpdateCheck();
    });
  }

  @override
  void dispose() {
    _dayRolloverTimer?.cancel();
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
                    color: Colors.black,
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
    final isDesktop = Responsive.isDesktop(context);

    return Scaffold(
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: BoxDecoration(
          image: DecorationImage(
            // Desktop: nền bàn gỗ trơn — cùng thế giới bàn trải bài góc
            // nhìn thứ nhất với màn Trải bài mới. Điện thoại/tablet giữ
            // nền sao như cũ.
            image: AssetImage(
              isDesktop
                  ? 'assets/images/table_bare_wood.png'
                  : 'assets/images/tarot_main_background.jpg',
            ),
            fit: BoxFit.cover,
          ),
        ),
        child: Container(
          // Lớp tối để chữ đọc được trên nền gỗ; đậm hơn ở trên cùng.
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                theme.backgroundColor.withOpacity(isDesktop ? 0.82 : 0.55),
                theme.backgroundColor.withOpacity(isDesktop ? 0.72 : 0.45),
              ],
            ),
          ),
          child: SmokeParticleEffect(
            enableSmoke: settings.userPrefs.enableSmokeParticles,
            child: SafeArea(
              child: isDesktop
                  ? _buildDesktopBody(
                      context,
                      theme,
                      settings,
                      deckProvider,
                      readingProvider,
                      dailyCard,
                    )
                  : ResponsiveCenter(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16.0,
                        vertical: 12.0,
                      ),
                      child: SingleChildScrollView(
                        physics: const BouncingScrollPhysics(),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _buildHeader(context, theme, settings),
                            const SizedBox(height: 20),
                            if (Responsive.isPhone(context))
                              _buildPhoneLayout(
                                context,
                                theme,
                                settings,
                                deckProvider,
                                dailyCard,
                              )
                            else
                              _buildWideLayout(
                                context,
                                theme,
                                settings,
                                deckProvider,
                                dailyCard,
                              ),
                            const SizedBox(height: 16),
                            _buildHistoryFooter(
                              context,
                              theme,
                              settings,
                              readingProvider,
                            ),
                            const SizedBox(height: 8),
                          ],
                        ),
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }

  /// Thân trang desktop: dùng trọn chiều rộng, không bọc ResponsiveCenter.
  Widget _buildDesktopBody(
    BuildContext context,
    dynamic theme,
    SettingsProvider settings,
    DeckProvider deckProvider,
    ReadingProvider readingProvider,
    TarotCardModel? dailyCard,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 56.0, vertical: 20.0),
      child: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildHeader(context, theme, settings, compact: true),
            const SizedBox(height: 28),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Hero gọn bên trái, cố định chiều rộng.
                SizedBox(
                  width: 300,
                  child: _buildHeroCard(
                    context,
                    theme,
                    settings,
                    dailyCard,
                    heroWidth: 160,
                    nameFontSize: 16,
                  ),
                ),
                const SizedBox(width: 48),
                // Bộ bài + CTA + action phụ bên phải, dùng hết chiều rộng.
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildDeckCard(context, theme, settings, deckProvider),
                      const SizedBox(height: 14),
                      _buildPrimaryCta(context, theme, settings, compact: true),
                      const SizedBox(height: 12),
                      _buildSecondaryActions(
                        context,
                        theme,
                        settings,
                        horizontal: true,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),
            // Vạch vàng mảnh ngăn với footer lịch sử.
            Container(height: 1, color: theme.primaryColor.withOpacity(0.25)),
            const SizedBox(height: 12),
            _buildHistoryFooter(context, theme, settings, readingProvider),
            const SizedBox(height: 8),
          ],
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
                  width: symbolSize,
                  height: symbolSize,
                  fit: BoxFit.contain,
                ),
                SizedBox(width: phone ? 6 : 8),
                settings.userPrefs.enableTwinklingText
                    ? TwinklingTitle(
                        text: 'TarotDesk',
                        fontSize: titleSize,
                        primaryColor: theme.primaryColor,
                      )
                    : Text(
                        'TarotDesk',
                        style: TextStyle(
                          fontSize: titleSize,
                          fontWeight: FontWeight.bold,
                          color: theme.primaryColor,
                        ),
                      ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 4),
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

  Widget _buildPhoneLayout(
    BuildContext context,
    dynamic theme,
    SettingsProvider settings,
    DeckProvider deckProvider,
    TarotCardModel? dailyCard,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildHeroCard(context, theme, settings, dailyCard),
        const SizedBox(height: 20),
        _buildPrimaryCta(context, theme, settings),
        const SizedBox(height: 12),
        _buildDeckCard(context, theme, settings, deckProvider),
        const SizedBox(height: 12),
        _buildSecondaryActions(context, theme, settings),
      ],
    );
  }

  Widget _buildWideLayout(
    BuildContext context,
    dynamic theme,
    SettingsProvider settings,
    DeckProvider deckProvider,
    TarotCardModel? dailyCard,
  ) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 5,
          child: _buildHeroCard(context, theme, settings, dailyCard),
        ),
        const SizedBox(width: 24),
        Expanded(
          flex: 6,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildDeckCard(context, theme, settings, deckProvider),
              const SizedBox(height: 16),
              _buildPrimaryCta(context, theme, settings),
              const SizedBox(height: 12),
              _buildSecondaryActions(context, theme, settings),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildHeroCard(
    BuildContext context,
    dynamic theme,
    SettingsProvider settings,
    TarotCardModel? dailyCard, {
    double? heroWidth,
    double nameFontSize = 18,
  }) {
    final width = heroWidth ?? Responsive.cardWidth(context);
    final height = width * 8 / 5;

    return Column(
      children: [
        Text(
          settings.tr('home.dailyCardTitle'),
          style: TextStyle(
            color: theme.secondaryTextColor,
            fontSize: 12,
            fontWeight: FontWeight.w600,
            letterSpacing: 1.2,
          ),
        ),
        const SizedBox(height: 12),
        GestureDetector(
          // Ấn vào lá ngày: hiện NỘI DUNG lá (ảnh + tên + ý nghĩa),
          // KHÔNG vào trải bài. Muốn trải bài thì bấm nút
          // "Trải bài mới" (CTA chính) — nút đó mới bắt đầu lượt trải.
          onTap: dailyCard == null
              ? null
              : () => _showDailyCardDetail(context, dailyCard, theme),
          child: Container(
            width: width,
            height: height,
            decoration: BoxDecoration(
              // Nền đen: ảnh lá 7:12 hiện trọn (contain) trong khung 5:8.
              color: Colors.black,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: theme.primaryColor, width: 2),
              boxShadow: [
                BoxShadow(
                  color: theme.primaryColor.withOpacity(0.35),
                  blurRadius: 20,
                  spreadRadius: 2,
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: dailyCard == null
                  ? Container(
                      color: theme.cardBackgroundColor,
                      child: Center(
                        child: Icon(
                          Icons.auto_stories,
                          color: theme.primaryColor,
                          size: 40,
                        ),
                      ),
                    )
                  : TarotCardImage(
                      card: dailyCard,
                      width: width,
                      height: height,
                      fit: BoxFit.contain,
                    ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        // Tên lá dài (VD "XII. Người Treo Ngược (The Hanged Man)")
        // cho xuống 2 dòng thay vì cắt "..." — trước đây maxLines 1
        // nên tên bị cắt ngay cả ở màn hình rộng, càng tệ trên điện thoại.
        dailyCard == null
            ? Text(
                settings.tr('home.noDeckSelected'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: theme.textColor,
                  fontSize: nameFontSize,
                  fontWeight: FontWeight.bold,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              )
            : LocalizedCardName(
                card: dailyCard,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: theme.textColor,
                  fontSize: nameFontSize,
                  fontWeight: FontWeight.bold,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
        if (dailyCard != null && dailyCard.keywordsUp.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            dailyCard.keywordsUp,
            textAlign: TextAlign.center,
            style: TextStyle(color: theme.secondaryTextColor, fontSize: 13),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ],
    );
  }

  Widget _buildPrimaryCta(
    BuildContext context,
    dynamic theme,
    SettingsProvider settings, {
    bool compact = false,
  }) {
    // PC gọn: nút cao 40 thay vì 48, chữ 14, icon 20.
    final height = compact ? 40.0 : 56.0;
    return SizedBox(
      height: height,
      child: ElevatedButton.icon(
        onPressed: () => _startNewReading(context),
        icon: Icon(Icons.auto_awesome, size: compact ? 20 : 22),
        label: Text(
          settings.tr('home.newReading'),
          style: TextStyle(
            fontSize: compact ? 14 : 17,
            fontWeight: FontWeight.bold,
          ),
        ),
        style: ElevatedButton.styleFrom(
          backgroundColor: theme.primaryColor,
          // Chữ tối trên nền vàng: dùng màu nền của theme đang chọn.
          foregroundColor: theme.backgroundColor,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ),
    );
  }

  Widget _buildSecondaryActions(
    BuildContext context,
    dynamic theme,
    SettingsProvider settings, {
    bool horizontal = false,
  }) {
    final khoBoBai = _buildMenuCard(
      context,
      title: settings.tr('home.deckLibrary'),
      icon: Icons.auto_stories,
      color: theme.accentColor,
      onTap: () {
        tarotPush(context, '/library');
      },
    );
    final traiBaiCu = _buildMenuCard(
      context,
      title: settings.tr('home.pastReadings'),
      icon: Icons.history_edu,
      color: theme.primaryColor,
      onTap: () {
        tarotPush(context, '/history');
      },
    );
    if (horizontal) {
      return Row(
        children: [
          Expanded(child: khoBoBai),
          const SizedBox(width: 12),
          Expanded(child: traiBaiCu),
        ],
      );
    }
    return Column(children: [khoBoBai, const SizedBox(height: 12), traiBaiCu]);
  }

  Widget _buildDeckCard(
    BuildContext context,
    dynamic theme,
    SettingsProvider settings,
    DeckProvider deckProvider,
  ) {
    final cardCount = deckProvider.currentDeckCards.length;
    return GestureDetector(
      onTap: () {
        // §61: "Bộ bài hiện tại": mở kho để ĐỔI bộ bài. Trước đây
        // mở chi tiết bộ ở chế độ xem bằng route
        // /deck/detail/${deck.id}/view — nhưng bộ chung (§59)
        // không có id local nên route thành /deck/detail/null/view,
        // router không khớp, bấm không có tác dụng gì. Mở kho thì
        // đổi được cả bộ local lẫn bộ chung.
        tarotPush(context, '/library');
      },
      child: GlassPanel(
        blurAmount: settings.userPrefs.enableGlassmorphism ? 12 : 0,
        backgroundColor: theme.cardBackgroundColor,
        borderColor: theme.glassBorderColor,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: [
            Icon(Icons.auto_stories, color: theme.primaryColor, size: 30),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    settings.tr('home.currentDeck'),
                    style: TextStyle(
                      color: theme.secondaryTextColor,
                      fontSize: 11,
                    ),
                  ),
                  const SizedBox(height: 2),
                  deckProvider.selectedDeck == null
                      ? Text(
                          settings.tr('home.noDeckSelected'),
                          style: TextStyle(
                            color: theme.textColor,
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        )
                      : LocalizedDeckName(
                          deck: deckProvider.selectedDeck!,
                          style: TextStyle(
                            color: theme.textColor,
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                  if (cardCount > 0) ...[
                    const SizedBox(height: 2),
                    Text(
                      settings
                          .tr('home.cardCount')
                          .replaceAll('{n}', '$cardCount'),
                      style: TextStyle(
                        color: theme.secondaryTextColor,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Icon(
              Icons.chevron_right,
              color: theme.secondaryTextColor,
              size: 18,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHistoryFooter(
    BuildContext context,
    dynamic theme,
    SettingsProvider settings,
    ReadingProvider readingProvider,
  ) {
    if (readingProvider.readingsHistory.isEmpty) {
      return const SizedBox.shrink();
    }
    final count = readingProvider.readingsHistory.length;
    return GestureDetector(
      onTap: () {
        tarotPush(context, '/history');
      },
      child: GlassPanel(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        backgroundColor: theme.cardBackgroundColor,
        borderColor: theme.glassBorderColor,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Row(
                children: [
                  Icon(
                    Icons.bookmark_added,
                    color: theme.accentColor,
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text.rich(
                      TextSpan(
                        children: templateWithLocalizedName(
                          template: settings
                              .tr('home.historyFooter')
                              .replaceAll('{count}', '$count'),
                          placeholder: '{name}',
                          nameWidget: LocalizedReadingName(
                            name: readingProvider.readingsHistory.first.name,
                            style: TextStyle(
                              color: theme.secondaryTextColor,
                              fontSize: 12,
                            ),
                          ),
                          style: TextStyle(
                            color: theme.secondaryTextColor,
                            fontSize: 12,
                          ),
                        ),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.chevron_right,
              color: theme.secondaryTextColor,
              size: 18,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMenuCard(
    BuildContext context, {
    required String title,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    final settings = context.watch<SettingsProvider>();
    final theme = settings.currentThemeData;
    // PC gọn: đệm dọc 12 thay vì 16, icon 20, chữ 14.
    final isDesktop = Responsive.isDesktop(context);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: GlassPanel(
        blurAmount: settings.userPrefs.enableGlassmorphism ? 10 : 0,
        backgroundColor: theme.cardBackgroundColor,
        borderColor: theme.glassBorderColor,
        padding: EdgeInsets.symmetric(
          horizontal: 14,
          vertical: isDesktop ? 12 : 16,
        ),
        child: Row(
          children: [
            Container(
              padding: EdgeInsets.all(isDesktop ? 8 : 10),
              decoration: BoxDecoration(
                color: color.withOpacity(0.15),
                shape: BoxShape.circle,
                border: Border.all(color: color.withOpacity(0.3)),
              ),
              child: Icon(icon, color: color, size: isDesktop ? 20 : 22),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  color: theme.textColor,
                  fontSize: isDesktop ? 14 : 15,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            Icon(
              Icons.arrow_forward_ios,
              color: theme.secondaryTextColor,
              size: 14,
            ),
          ],
        ),
      ),
    );
  }
}
