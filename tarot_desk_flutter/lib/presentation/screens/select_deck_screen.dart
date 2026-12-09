import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/responsive.dart';
import '../../core/tarot_router_api.dart';
import '../../core/translation_service.dart';
import '../../data/datasources/database_helper.dart';
import '../../data/datasources/tarotdesk_api_service.dart';
import '../../data/models/tarot_card.dart';
import '../../data/models/tarot_deck.dart';
import '../../logic/auth_provider.dart';
import '../../logic/deck_provider.dart';
import '../../logic/settings_provider.dart';
import '../widgets/glass_panel.dart';
import '../widgets/smoke_particle_effect.dart';
import '../widgets/tarot_card_image.dart';
import '../widgets/localized_card_text.dart';
import '../widgets/localized_content_text.dart';

/// Màn hình chọn & quản lý danh sách bộ bài Tarot (KHO BỘ BÀI).
/// Điện thoại (Android, chính): lưới 2 cột, thumbnail lá bài 5:8.
/// iPad: 3 cột. PC: 4 cột, mật độ gọn (PC 4K), nội dung căn giữa theo
/// Responsive.maxContentWidth. Thumbnail luôn 5:8 như lá bài trên bàn
/// trải (bàn gỗ + khăn lớn + decor ảnh), trạng thái đã chọn rõ ràng:
/// viền vàng + nền vàng nhạt + huy hiệu check + chữ "Đang chọn".
/// Bấm vào một bộ bài → mở chi tiết bộ ở CHẾ ĐỘ QUẢN LÝ (đổi tên,
/// thêm/sửa lá) — khác với "Bộ bài hiện tại" ở Trang chủ (chỉ xem).
/// Nút PC gọn: hàng thao tác cao 32, nút xóa cao 36.
/// THỨ TỰ MỤC: "Bộ bài chung" Ở TRÊN, "Bộ bài của tôi" Ở DƯỚI.
/// Bộ bài cơ bản (id=1, deck_key 'base') LÀ bộ bài chung — nó hiện
/// trong mục chung (đầu mục, từ dữ liệu local) Y NHƯ THẺ BỘ BÀI CŨ
/// (lưới + ảnh bìa + ngày tạo + "Đang chọn", bấm vào mở chi tiết để
/// sửa nội dung lá), cùng các bộ chung từ server (chỉ xem + sao chép
/// về kho của mình); mục "Bộ bài của tôi" chỉ gồm các bộ do người
/// dùng tạo/sao chép nên mặc định TRỐNG.
/// Mỗi bộ bài của mình có thêm nút gửi lên server để chờ duyệt.
/// Mỗi nhóm có một tiêu đề mục màu vàng + số lượng, cùng kiểu với
/// tiêu đề nhóm bài ("Ẩn Chính (Major Arcana)") trong panel chọn lá
/// ở màn trải bài: "Bộ bài chung (n)" trên danh sách chung (số lượng
/// chỉ hiện khi đã tải xong danh sách chung), "Bộ bài của tôi (n)"
/// trên lưới của mình.
class SelectDeckScreen extends StatelessWidget {
  const SelectDeckScreen({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final theme = settings.currentThemeData;
    final deckProvider = context.watch<DeckProvider>();
    final isDesktop = Responsive.isDesktop(context);
    // "Bộ bài của tôi" chỉ gồm các bộ do người dùng tạo/sao chép.
    // Bộ bài cơ bản (id=1, deck_key 'base') LÀ bộ bài chung nên không
    // nằm trong mục này — mặc định mục này TRỐNG.
    final myDecks = deckProvider.decks.where((d) => d.id != 1).toList();

    return Scaffold(
      backgroundColor: theme.backgroundColor,
      appBar: AppBar(
        toolbarHeight: isDesktop ? 48 : null,
        title: Text(
          settings.tr('selectDeck.title'),
          style: TextStyle(fontSize: isDesktop ? 16 : 20),
        ),
        backgroundColor: Colors.transparent,
        foregroundColor: theme.primaryColor,
        elevation: 0,
      ),
      body: SmokeParticleEffect(
        enableSmoke: settings.userPrefs.enableSmokeParticles,
        child: SafeArea(
          child: ResponsiveCenter(
            padding: EdgeInsets.all(isDesktop ? 12 : 16),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Mục chung Ở TRÊN: bộ bài cơ bản + các bộ chung từ server.
                  const _SharedDecksSection(),
                  const SizedBox(height: 24),
                  // Mục của tôi Ở DƯỚI, mặc định trống.
                  if (deckProvider.decks.isEmpty)
                    Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.auto_stories,
                            color: theme.secondaryTextColor,
                            size: isDesktop ? 44 : 56,
                          ),
                          const SizedBox(height: 16),
                          Text(
                            settings.tr('selectDeck.emptyState'),
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: theme.secondaryTextColor,
                              fontSize: isDesktop ? 14 : 15,
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _SectionHeader(
                          label: settings
                              .tr('library.myTitle')
                              .replaceAll('{count}', '${myDecks.length}'),
                        ),
                        const SizedBox(height: 8),
                        if (myDecks.isEmpty)
                          Text(
                            settings.tr('library.myEmpty'),
                            style: TextStyle(
                              color: theme.secondaryTextColor,
                              fontSize: isDesktop ? 13 : 14,
                            ),
                          )
                        else
                          GridView.builder(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            itemCount: myDecks.length,
                            gridDelegate:
                                SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: Responsive.gridColumns(
                                    context,
                                  ),
                                  crossAxisSpacing: isDesktop ? 10 : 12,
                                  mainAxisSpacing: isDesktop ? 10 : 12,
                                  childAspectRatio: isDesktop ? 0.53 : 0.44,
                                ),
                            itemBuilder: (context, index) {
                              final deck = myDecks[index];
                              final isSelected =
                                  deckProvider.selectedDeck?.id == deck.id;
                              return _DeckCard(
                                deck: deck,
                                isSelected: isSelected,
                                theme: theme,
                                isDesktop: isDesktop,
                                onSelect: () => deckProvider.selectDeck(deck),
                                onDelete: () => _confirmDelete(
                                  context,
                                  deckProvider,
                                  deck.id!,
                                  deck.name,
                                ),
                                onOpen: () {
                                  tarotPush(context, '/deck/detail/${deck.id}');
                                },
                              );
                            },
                          ),
                      ],
                    ),
                  // Khoảng trống cuối để FAB không che mất mục cuối.
                  const SizedBox(height: 80),
                ],
              ),
            ),
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: theme.primaryColor,
        foregroundColor: Colors.black,
        extendedPadding: EdgeInsets.symmetric(horizontal: isDesktop ? 12 : 16),
        icon: Icon(Icons.add, size: isDesktop ? 20 : 24),
        label: Text(
          settings.tr('selectDeck.addNewDeck'),
          style: TextStyle(fontSize: isDesktop ? 13 : 14),
        ),
        onPressed: () {
          tarotPush(context, '/library/add');
        },
      ),
    );
  }

  Future<void> _confirmDelete(
    BuildContext context,
    DeckProvider deckProvider,
    int deckId,
    String deckName,
  ) async {
    final settings = context.read<SettingsProvider>();
    final theme = settings.currentThemeData;
    final isDesktop = Responsive.isDesktop(context);
    // Nút PC gọn: cao 36 thay vì 48.
    final buttonHeight = isDesktop ? 36.0 : 48.0;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: theme.backgroundColor,
        title: Text(settings.tr('selectDeck.deleteTitle')),
        content: Text.rich(
          TextSpan(
            children: templateWithLocalizedName(
              template: settings.tr('selectDeck.deleteConfirm'),
              placeholder: '{name}',
              nameWidget: LocalizedDeckName.fromName(name: deckName),
            ),
          ),
        ),
        actions: [
          TextButton(
            style: TextButton.styleFrom(minimumSize: Size(88, buttonHeight)),
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(settings.tr('common.cancel')),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.redAccent,
              minimumSize: Size(88, buttonHeight),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              settings.tr('common.delete'),
              style: TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await deckProvider.deleteDeck(deckId);
    }
  }
}

/// Tiêu đề mục màu vàng, cùng kiểu với tên nhóm bài trong panel chọn
/// lá ở màn trải bài ("Ẩn Chính (Major Arcana)": chữ vàng đậm 15,
/// đệm dọc 4 — xem _buildSelectionPanel trong new_reading_screen).
/// Dùng cho cả hai nhóm của kho: bộ bài của mình và bộ bài chung.
/// Không có chip lọc: bộ bài không có trường loại/nguồn để lọc
/// (TarotDeckModel chỉ có id, tên, ngày tạo), nên chỉ có tiêu đề.
class _SectionHeader extends StatelessWidget {
  final String label;

  const _SectionHeader({required this.label});

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final theme = settings.currentThemeData;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4.0),
      child: Text(
        label,
        style: TextStyle(
          color: theme.primaryColor,
          fontWeight: FontWeight.bold,
          fontSize: 15,
        ),
      ),
    );
  }
}

class _DeckCard extends StatelessWidget {
  final dynamic deck;
  final bool isSelected;
  final dynamic theme;
  final bool isDesktop;
  final VoidCallback onSelect;
  final VoidCallback onDelete;
  final VoidCallback onOpen;
  // Bộ chung (bộ cơ bản): ẩn nút gửi lên server + nút xoá — chỉ
  // còn nút Chọn (bấm vào thẻ vẫn mở chi tiết để sửa nội dung lá).
  final bool showManageActions;

  const _DeckCard({
    required this.deck,
    required this.isSelected,
    required this.theme,
    required this.isDesktop,
    required this.onSelect,
    required this.onDelete,
    required this.onOpen,
    this.showManageActions = true,
  });

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    // Chiều cao vùng thao tác: 48dp trên điện thoại, gọn 32dp trên PC 4K.
    final actionHeight = isDesktop ? 32.0 : 48.0;
    return GlassPanel(
      backgroundColor: isSelected
          ? theme.primaryColor.withOpacity(0.2)
          : theme.cardBackgroundColor,
      borderColor: isSelected ? theme.primaryColor : theme.glassBorderColor,
      padding: EdgeInsets.all(isDesktop ? 10 : 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GestureDetector(
            onTap: onOpen,
            child: Stack(
              children: [
                _DeckThumbnail(deckId: deck.id!, theme: theme),
                if (isSelected)
                  Positioned(
                    top: 6,
                    right: 6,
                    child: Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: theme.primaryColor,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.45),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.check,
                        color: Colors.black,
                        size: 18,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          GestureDetector(
            onTap: onOpen,
            behavior: HitTestBehavior.opaque,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LocalizedDeckName(
                  deck: deck,
                  style: TextStyle(
                    color: theme.textColor,
                    fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                    fontSize: isDesktop ? 13 : 15,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Text(
                  settings
                      .tr('selectDeck.createdDate')
                      .replaceAll(
                        '{date}',
                        '${deck.createdDate.day}/${deck.createdDate.month}/${deck.createdDate.year}',
                      ),
                  style: TextStyle(
                    color: theme.secondaryTextColor,
                    fontSize: isDesktop ? 11 : 12,
                  ),
                ),
              ],
            ),
          ),
          const Spacer(),
          SizedBox(
            height: actionHeight,
            child: isSelected
                ? Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.check_circle,
                        color: theme.primaryColor,
                        size: isDesktop ? 20 : 24,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        settings.tr('selectDeck.currentlySelected'),
                        style: TextStyle(
                          color: theme.primaryColor,
                          fontSize: isDesktop ? 13 : 14,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  )
                : Row(
                    children: [
                      Expanded(
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: theme.primaryColor,
                            foregroundColor: Colors.black,
                            minimumSize: Size.fromHeight(actionHeight),
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            textStyle: TextStyle(fontSize: isDesktop ? 13 : 14),
                          ),
                          onPressed: onSelect,
                          child: Text(settings.tr('selectDeck.select')),
                        ),
                      ),
                      if (showManageActions) const SizedBox(width: 8),
                      if (showManageActions)
                        _SubmitDeckButton(
                          deck: deck,
                          theme: theme,
                          isDesktop: isDesktop,
                        ),
                      if (showManageActions) const SizedBox(width: 4),
                      if (showManageActions)
                        SizedBox(
                          width: 56,
                          height: actionHeight,
                          child: TextButton(
                            style: TextButton.styleFrom(
                              foregroundColor: Colors.redAccent,
                              padding: EdgeInsets.zero,
                              textStyle: TextStyle(
                                fontSize: isDesktop ? 12 : 13,
                              ),
                            ),
                            onPressed: onDelete,
                            child: Text(settings.tr('common.delete')),
                          ),
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _DeckThumbnail extends StatefulWidget {
  final int deckId;
  final dynamic theme;

  const _DeckThumbnail({required this.deckId, required this.theme});

  @override
  State<_DeckThumbnail> createState() => _DeckThumbnailState();
}

class _DeckThumbnailState extends State<_DeckThumbnail> {
  TarotCardModel? _firstCard;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _loadFirstCard();
  }

  Future<void> _loadFirstCard() async {
    final cards = await DatabaseHelper.instance.getCardsByDeckId(widget.deckId);
    if (mounted) {
      setState(() {
        _firstCard = cards.isNotEmpty ? cards.first : null;
        _loaded = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    // Thumbnail lá bài luôn tỉ lệ 5:8 như lá bài trên bàn trải.
    // Ảnh lá hiện trọn (contain, nền đen) — ảnh gốc 7:12, cover
    // cắt mất đầu/cuối tranh.
    return AspectRatio(
      aspectRatio: 5 / 8,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Container(
          color: Colors.black,
          child: !_loaded
              ? const Center(
                  child: SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                )
              : _firstCard != null
              ? SizedBox.expand(
                  child: TarotCardImage(card: _firstCard!, fit: BoxFit.contain),
                )
              : Icon(
                  Icons.auto_stories,
                  color: widget.theme.primaryColor,
                  size: 28,
                ),
        ),
      ),
    );
  }
}

/// Mục "Bộ bài chung" từ server, hiện dưới lưới bộ bài của mình.
/// Chỉ xem + sao chép về kho của mình, không sửa được bộ bài chung.
/// Khách (chưa đăng nhập) vẫn xem được; chỉ gửi bài mới cần đăng nhập.
class _SharedDecksSection extends StatefulWidget {
  const _SharedDecksSection();

  @override
  State<_SharedDecksSection> createState() => _SharedDecksSectionState();
}

class _SharedDecksSectionState extends State<_SharedDecksSection> {
  // One Worker entry: {"id","name","deck":{...},"cards":[...]}.
  // Guests (null session token) can still browse: the Worker allows
  // public reads of the shared library.
  List<Map<String, dynamic>>? _decks;
  String? _error;
  bool _isLoading = true;
  // Bộ bài cơ bản (id=1, deck_key 'base') LÀ bộ bài chung — hiện đầu
  // mục chung từ dữ liệu local, cùng các bộ chung từ server. Hiển
  // thị y như thẻ bộ bài cũ (lưới + ảnh bìa + "Đang chọn").
  TarotDeckModel? _basicDeck;

  @override
  void initState() {
    super.initState();
    _loadBasicDeck();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final auth = context.read<AuthProvider>();
      final decks = await TarotdeskApiService().listSharedDeckMetas(
        auth.sessionToken,
      );
      if (!mounted) return;
      setState(() {
        _decks = decks;
        _isLoading = false;
      });
      _precacheCovers(decks);
    } on TarotdeskApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _isLoading = false;
      });
    }
  }

  void _precacheCovers(List<Map<String, dynamic>> decks) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      for (final entry in decks) {
        final cover = entry['cover_image'];
        if (cover == null || (cover as String).isEmpty) continue;
        final url = cover;
        if (url is String &&
            (url.startsWith('http://') || url.startsWith('https://'))) {
          precacheImage(NetworkImage(url), context).catchError((_) {});
        }
      }
    });
  }

  /// Bộ bài cơ bản (id=1) từ dữ liệu local — nó LÀ bộ bài chung
  /// (deck_key 'base', bản dịch owner 'shared'), nên hiện đầu mục
  /// chung thay vì nằm trong "Bộ bài của tôi". Nạp riêng, không chờ
  /// mạng, để mục chung có nội dung ngay cả khi server chậm.
  Future<void> _loadBasicDeck() async {
    final decks = await DatabaseHelper.instance.getDecks();
    final basic = decks.where((d) => d.id == 1).toList();
    if (basic.isEmpty) return;
    if (!mounted) return;
    setState(() {
      _basicDeck = basic.first;
    });
  }

  Future<void> _openSharedDeck(Map<String, dynamic> entry) async {
    final settings = context.read<SettingsProvider>();
    final auth = context.read<AuthProvider>();
    try {
      final fullList = await TarotdeskApiService().listSharedDecks(
        auth.sessionToken,
      );
      final fullEntry = fullList.firstWhere(
        (e) => e['id'] == entry['id'],
        orElse: () => <String, dynamic>{},
      );
      if (fullEntry.isEmpty) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(settings.tr('library.loadFailed'))),
        );
        return;
      }
      final deck = _parseSharedDeck(fullEntry);
      final cards = _parseSharedCards(fullEntry);
      if (!mounted) return;
      // WIRING (V2 display path): nạp bản dịch vĩnh viễn đã lưu
      // của bộ bài chung này (ngôn ngữ hiện tại) TRƯỚC khi hiện
      // hộp xem trước, để các lá trong hộp vẽ từ bản đã lưu thay
      // vì dịch theo yêu cầu từng lá. Dùng id máy chủ của bộ bài
      // (entry['id']) — Worker tự đổi ra deck_key. Chờ có giới
      // hạn (timeout ngắn trong service); bộ chưa có bản dịch lưu
      // sẵn hoặc Worker chậm thì các lá dịch theo yêu cầu như
      // trước. Công khai nên khách chưa đăng nhập cũng nạp được.
      final sharedId = entry['id']?.toString();
      if (sharedId != null && sharedId.isNotEmpty) {
        await context.read<TranslationService>().preloadDeckTranslations(
          sharedId: sharedId,
          cards: cards,
          deckName: deck.name,
        );
      }
      if (!mounted) return;
      await _showSharedDeckDialog(deck, cards);
    } on TarotdeskApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${settings.tr('library.loadFailed')} ${e.message}'),
        ),
      );
    }
  }

  TarotDeckModel _parseSharedDeck(Map<String, dynamic> entry) {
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

  List<TarotCardModel> _parseSharedCards(Map<String, dynamic> entry) {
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
  String _entryDeckKey(Map<String, dynamic> entry) {
    final id = entry['id'];
    return id?.toString() ?? '';
  }

  /// Tên bộ chung trong một entry server (để hiện trong hộp xác
  /// nhận xóa, §60).
  String _entryDeckName(Map<String, dynamic> entry) {
    final deck = entry['deck'];
    if (deck is Map) {
      final name = deck['name'];
      if (name is String && name.isNotEmpty) return name;
    }
    final name = entry['name'];
    return name is String ? name : '';
  }

  /// §59: chọn một bộ chung làm bộ đang dùng — dùng TRỰC TIẾP bộ
  /// server, KHÔNG sao chép về kho local nữa (sao chép làm bộ chung
  /// "chui xuống" mục Bộ bài của tôi — lỗi user báo 2026-11-29).
  /// Chỉ bấm Sao chép trong hộp xem (§49) mới tạo bản sao trong kho.
  /// Lựa chọn được lưu (deck_key + toàn bộ deck/cards) nên tải lại
  /// vẫn giữ nguyên. Không báo gì khi chọn xong: thẻ tự đổi thành
  /// "Đang chọn". Chống bấm đúp.
  bool _isSelecting = false;

  Future<void> _selectSharedDeck(Map<String, dynamic> entry) async {
    if (_isSelecting) return;
    final settings = context.read<SettingsProvider>();
    final deckProvider = context.read<DeckProvider>();
    final auth = context.read<AuthProvider>();
    _isSelecting = true;
    try {
      final fullList = await TarotdeskApiService().listSharedDecks(
        auth.sessionToken,
      );
      final fullEntry = fullList.firstWhere(
        (e) => e['id'] == entry['id'],
        orElse: () => <String, dynamic>{},
      );
      if (fullEntry.isEmpty) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(settings.tr('library.loadFailed'))),
        );
        return;
      }
      final deck = _parseSharedDeck(fullEntry);
      final cards = _parseSharedCards(fullEntry);
      final deckKey = _entryDeckKey(fullEntry);
      if (deckKey.isEmpty) {
        throw TarotdeskApiException('server', 'Shared deck has no id');
      }
      await deckProvider.selectSharedDeck(
        deckKey: deckKey,
        deck: deck,
        cards: cards,
      );
    } on TarotdeskApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${settings.tr('library.loadFailed')} ${e.message}'),
        ),
      );
    } finally {
      _isSelecting = false;
    }
  }

  /// §60: xóa một bộ chung khỏi kho chung — CHỈ admin (nút thùng
  /// rác trên thẻ; màn duyệt §60 không còn mục Kho bài chung nữa).
  /// Worker cũng chặn ở server (chỉ email admin). Hỏi xác nhận
  /// trước; xóa xong tải lại danh sách; nếu bộ vừa xóa đang được
  /// dùng thì về lại bộ cơ bản.
  bool _isDeleting = false;

  Future<void> _deleteSharedDeck(Map<String, dynamic> entry) async {
    if (_isDeleting) return;
    final settings = context.read<SettingsProvider>();
    final theme = settings.currentThemeData;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.black.withOpacity(0.94),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: theme.primaryColor.withOpacity(0.5),
            width: 1,
          ),
        ),
        title: Text(
          settings.tr('admin.deleteTitle'),
          style: TextStyle(color: theme.primaryColor),
        ),
        content: Text.rich(
          TextSpan(
            children: templateWithLocalizedName(
              template: settings.tr('admin.deleteConfirm'),
              placeholder: '{name}',
              nameWidget: LocalizedDeckName.fromName(
                name: _entryDeckName(entry),
                style: const TextStyle(color: Colors.white, height: 1.6),
              ),
              style: const TextStyle(color: Colors.white, height: 1.6),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(settings.tr('common.cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(
              settings.tr('common.delete'),
              style: TextStyle(color: Colors.red.shade300),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final id = _entryDeckKey(entry);
    if (id.isEmpty) return;
    final token = context.read<AuthProvider>().sessionToken;
    if (token == null || token.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(settings.tr('library.loginRequired'))),
      );
      return;
    }
    _isDeleting = true;
    try {
      await TarotdeskApiService().deleteSharedDeck(token, id);
      if (!mounted) return;
      final deckProvider = context.read<DeckProvider>();
      if (deckProvider.selectedSharedKey == id && _basicDeck != null) {
        deckProvider.selectDeck(_basicDeck!);
      }
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(settings.tr('admin.deleted'))));
    } on TarotdeskApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.toString())));
    } finally {
      _isDeleting = false;
    }
  }

  /// Sao chép một bộ chung về kho local rồi chọn bản sao làm bộ
  /// đang dùng — CHỈ dùng cho nút Sao chép trong hộp xem (§49).
  /// Nút Chọn trên thẻ (§59) dùng trực tiếp bộ server, không qua
  /// đây nữa. Trả về bản sao đã chọn, null nếu chưa tạo được.
  Future<TarotDeckModel?> _copyAndSelectSharedDeck(
    TarotDeckModel deck,
    List<TarotCardModel> cards,
  ) async {
    final deckProvider = context.read<DeckProvider>();
    // Bộ bài mới hoàn toàn: id mới, lá bài gán lại deck_id khi insert
    // (insertFullDeckWithCards tự gán deck_id thật cho từng lá).
    final newDeck = TarotDeckModel(
      name: deck.name,
      createdDate: DateTime.now(),
    );
    final newCards = cards
        .map(
          (c) => TarotCardModel(
            deckId: 0,
            name: c.name,
            meaning: c.meaning,
            imagePath: c.imagePath,
          ),
        )
        .toList();
    await DatabaseHelper.instance.insertFullDeckWithCards(newDeck, newCards);
    await deckProvider.fetchDecks();
    if (!mounted) return null;
    if (deckProvider.decks.isEmpty) return null;
    final created = deckProvider.decks.firstWhere(
      (d) => d.name == deck.name,
      orElse: () => deckProvider.decks.first,
    );
    deckProvider.selectDeck(created);
    return created;
  }

  /// §49: hộp xem bộ bài chung giờ hiện LƯỚI CÁC LÁ (ảnh + tên)
  /// thay cho danh sách tên chữ thuần trước đây — bấm một lá để
  /// xem ảnh lớn + ý nghĩa đầy đủ. Trước đây hộp này chỉ vẽ
  /// ListView tên lá (LocalizedCardName), không ảnh, không ý
  /// nghĩa, nên người xem không biết bộ bài thật sự gồm những gì.
  /// Nút "Sao chép về bộ bài của tôi" giữ nguyên (trả về true để
  /// sao chép bộ bài về kho local như trước).
  Future<void> _showSharedDeckDialog(
    TarotDeckModel deck,
    List<TarotCardModel> cards,
  ) async {
    final settings = context.read<SettingsProvider>();
    final theme = settings.currentThemeData;
    final deckProvider = context.read<DeckProvider>();
    final isDesktop = Responsive.isDesktop(context);
    final copy = await showDialog<bool>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: EdgeInsets.symmetric(
          horizontal: isDesktop ? 24 : 16,
          vertical: 24,
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: isDesktop ? 720 : 560,
            maxHeight: MediaQuery.of(ctx).size.height * 0.85,
          ),
          child: GlassPanel(
            backgroundColor: theme.backgroundColor,
            borderColor: theme.primaryColor,
            borderRadius: BorderRadius.circular(20),
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: LocalizedDeckName(
                          deck: deck,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: theme.textColor,
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close, color: Colors.white70),
                        onPressed: () => Navigator.pop(ctx, false),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    settings
                        .tr('library.cardCount')
                        .replaceAll('{count}', '${cards.length}'),
                    style: TextStyle(color: theme.secondaryTextColor),
                  ),
                  const SizedBox(height: 12),
                  if (cards.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 24),
                      child: Text(
                        settings.tr('admin.previewEmpty'),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: theme.secondaryTextColor,
                          fontSize: 14,
                          height: 1.6,
                        ),
                      ),
                    )
                  else
                    Expanded(
                      child: GridView.builder(
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: isDesktop
                              ? 5
                              : (Responsive.isTablet(context) ? 4 : 3),
                          childAspectRatio: 0.62,
                          crossAxisSpacing: 10,
                          mainAxisSpacing: 10,
                        ),
                        itemCount: cards.length,
                        itemBuilder: (context, index) {
                          final card = cards[index];
                          return GestureDetector(
                            onTap: () => _showSharedCardDetail(card),
                            child: GlassPanel(
                              padding: EdgeInsets.zero,
                              backgroundColor: theme.cardBackgroundColor,
                              borderColor: theme.glassBorderColor,
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(12),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Expanded(
                                      // Ảnh lá hiện trọn (contain) — ảnh gốc 7:12, cover cắt mất tên lá.
                                      child: TarotCardImage(
                                        card: card,
                                        fit: BoxFit.contain,
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 4,
                                        horizontal: 2,
                                      ),
                                      color: Colors.black87,
                                      child: LocalizedCardName(
                                        card: card,
                                        textAlign: TextAlign.center,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: theme.textColor,
                                          fontSize: 10,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: Text(
                          settings.tr('common.close'),
                          style: TextStyle(color: theme.primaryColor),
                        ),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: theme.primaryColor,
                          foregroundColor: Colors.black,
                        ),
                        onPressed: () => Navigator.pop(ctx, true),
                        child: Text(settings.tr('library.copyDeck')),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    if (copy != true) return;
    try {
      final created = await _copyAndSelectSharedDeck(deck, cards);
      if (!mounted || created == null) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(settings.tr('library.copySuccess'))),
      );
    } on TarotdeskApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${settings.tr('library.copyFailed')} ${e.message}'),
        ),
      );
    }
  }

  /// §49: một lá trong hộp xem bộ bài chung, chỉ đọc — ảnh lớn +
  /// tên + ý nghĩa đầy đủ. Không nút Sửa: bộ bài chung không phải
  /// dữ liệu local của người xem, muốn sửa thì sao chép về kho
  /// của mình rồi sửa bản sao.
  void _showSharedCardDetail(TarotCardModel card) {
    final settings = context.read<SettingsProvider>();
    final theme = settings.currentThemeData;
    final isDesktop = Responsive.isDesktop(context);
    showDialog(
      context: context,
      builder: (dialogContext) {
        return Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: EdgeInsets.symmetric(
            horizontal: isDesktop ? 24 : 16,
            vertical: 24,
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: isDesktop ? 420 : 560),
            child: GlassPanel(
              backgroundColor: theme.backgroundColor,
              borderColor: theme.primaryColor,
              borderRadius: BorderRadius.circular(20),
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.auto_stories, color: theme.primaryColor),
                            const SizedBox(width: 8),
                            Text(
                              settings.tr('deckDetail.cardDetailTitle'),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                        IconButton(
                          icon: const Icon(Icons.close, color: Colors.white70),
                          onPressed: () => Navigator.pop(dialogContext),
                        ),
                      ],
                    ),
                    const Divider(color: Colors.white24, height: 16),
                    Container(
                      width: isDesktop ? 96 : 110,
                      height: isDesktop ? 160 : 180,
                      decoration: BoxDecoration(
                        color: Colors.black,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: theme.primaryColor,
                          width: 1.5,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.4),
                            blurRadius: 8,
                            spreadRadius: 1,
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: TarotCardImage(card: card, fit: BoxFit.contain),
                      ),
                    ),
                    const SizedBox(height: 16),
                    card.name.isNotEmpty
                        ? LocalizedCardName(
                            card: card,
                            style: TextStyle(
                              color: theme.primaryColor,
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          )
                        : Text(
                            settings.tr('deckDetail.unnamedCard'),
                            style: TextStyle(
                              color: theme.primaryColor,
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                    const SizedBox(height: 12),
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxHeight:
                            MediaQuery.of(dialogContext).size.height * 0.4,
                      ),
                      child: SingleChildScrollView(
                        child: SelectionArea(
                          child: card.meaning.isNotEmpty
                              ? LocalizedCardMeaning(
                                  card: card,
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 13,
                                    height: 1.5,
                                  ),
                                )
                              : Text(
                                  settings.tr('deckDetail.noMeaning'),
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 13,
                                    height: 1.5,
                                  ),
                                ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: () => Navigator.pop(dialogContext),
                        child: Text(
                          settings.tr('common.close'),
                          style: TextStyle(color: theme.primaryColor),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final theme = settings.currentThemeData;
    final deckProvider = context.watch<DeckProvider>();
    final isDesktop = Responsive.isDesktop(context);
    // Tổng số bộ chung = bộ cơ bản (local) + các bộ từ server.
    final sharedCount = (_basicDeck != null ? 1 : 0) + (_decks?.length ?? 0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Cùng kiểu tiêu đề mục vàng như nhóm "Bộ bài của tôi" phía
        // dưới. Số lượng chỉ hiện khi đã tải xong (đang tải / lỗi /
        // rỗng thì chưa biết có bao nhiêu bộ).
        _SectionHeader(
          label: _decks == null
              ? settings.tr('library.sharedTitle')
              : '${settings.tr('library.sharedTitle')} ($sharedCount)',
        ),
        const SizedBox(height: 8),
        // Bộ bài cơ bản (local, deck_key 'base') — đầu mục chung,
        // hiển thị Y NHƯ THẺ BỘ BÀI CŨ (lưới + ảnh bìa + ngày tạo +
        // "Đang chọn"), bấm vào mở chi tiết để sửa nội dung lá.
        // Ẩn nút gửi lên server + nút xoá (bộ chung có sẵn).
        // §55: TẤT CẢ bộ chung trong MỘT lưới duy nhất — bộ cơ bản
        // (local) + các bộ từ server xếp hàng cạnh nhau như các thẻ.
        // Trước đây bộ cơ bản là thẻ lớn duy nhất còn các bộ server
        // chỉ là dòng chữ (ListTile) ở dưới, nên bộ mới (vd.
        // Marseille) trông như một dòng ghi chú thay vì một bộ bài.
        // Bộ cơ bản hiện ngay từ local (không chờ mạng); các bộ
        // server nối vào cùng lưới khi tải xong.
        if (_basicDeck != null || (_decks != null && _decks!.isNotEmpty))
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: (_basicDeck != null ? 1 : 0) + (_decks?.length ?? 0),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: Responsive.gridColumns(context),
              crossAxisSpacing: isDesktop ? 10 : 12,
              mainAxisSpacing: isDesktop ? 10 : 12,
              childAspectRatio: isDesktop ? 0.53 : 0.44,
            ),
            itemBuilder: (context, index) {
              // Ô đầu: bộ bài cơ bản (local) — thẻ cũ, bấm mở chi tiết.
              if (_basicDeck != null && index == 0) {
                final deck = _basicDeck!;
                final isSelected = deckProvider.selectedDeck?.id == deck.id;
                return _DeckCard(
                  deck: deck,
                  isSelected: isSelected,
                  theme: theme,
                  isDesktop: isDesktop,
                  showManageActions: false,
                  onSelect: () => deckProvider.selectDeck(deck),
                  onDelete: () {},
                  onOpen: () {
                    tarotPush(context, '/deck/detail/${deck.id}');
                  },
                );
              }
              // Các ô sau: bộ chung từ server — thẻ có nút Chọn (§56)
              // + nút Xem mở hộp xem trước (§49).
              final serverIndex = _basicDeck != null ? index - 1 : index;
              final info = _decks![serverIndex];
              // Đang chọn = khóa server của bộ chung này khớp bộ
              // chung đang dùng (§59: chọn trực tiếp nên so bằng
              // khóa, không so bằng tên nữa — tên có thể trùng với
              // bản sao cũ trong kho).
              final isSelected =
                  deckProvider.selectedSharedKey == _entryDeckKey(info);
              return _SharedDeckCard(
                entry: info,
                theme: theme,
                isDesktop: isDesktop,
                isSelected: isSelected,
                onSelect: () => _selectSharedDeck(info),
                onOpen: () => _openSharedDeck(info),
                // §60: nút xóa bộ chung chỉ admin mới thấy.
                isAdmin: context.watch<AuthProvider>().isAdmin,
                onDelete: () => _deleteSharedDeck(info),
              );
            },
          ),
        if (_isLoading)
          const Center(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: CircularProgressIndicator(),
            ),
          ),
        if (_error != null)
          Row(
            children: [
              Expanded(
                child: Text(
                  _error!,
                  style: TextStyle(
                    color: theme.secondaryTextColor,
                    fontSize: isDesktop ? 13 : 14,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              TextButton(
                onPressed: _load,
                child: Text(settings.tr('library.retry')),
              ),
            ],
          ),
        if (!_isLoading &&
            _error == null &&
            _basicDeck == null &&
            (_decks == null || _decks!.isEmpty))
          Text(
            settings.tr('library.sharedEmpty'),
            style: TextStyle(
              color: theme.secondaryTextColor,
              fontSize: isDesktop ? 13 : 14,
            ),
          ),
      ],
    );
  }
}

/// Thẻ bộ bài chung từ server — hiển thị Y NHƯ thẻ bộ bài cơ bản
/// (khung kính + ảnh bìa 5:8 + tên + số lá + nút thao tác), để các
/// bộ chung xếp hàng cạnh nhau trong cùng một lưới (§55).
/// Ảnh bìa lấy từ lá đầu tiên của bộ (dữ liệu server, không qua
/// kho local — _DeckThumbnail chỉ đọc được kho local nên không
/// dùng được cho bộ server). Bấm vào thẻ (hoặc nút Xem) → mở hộp
/// xem bộ chung (§49: lưới lá + sao chép về kho của mình).
/// Nút Chọn (§56, §58): một nút duy nhất toàn chiều rộng như thẻ
/// bộ cơ bản — bấm là dùng được ngay (trong kho đã có bản sao cùng
/// tên thì chọn luôn bản đó, chưa có thì sao chép về kho local rồi
/// chọn bản sao). Bấm vào bìa/tên vẫn mở hộp xem (§49). Không có
/// nút Xoá: bộ chung là dữ liệu server, chỉ admin xoá được ở màn
/// duyệt. Nút tích trên bìa của §57 đã bỏ (§58): thẻ chung dùng
/// đúng mẫu có sẵn của thẻ bộ cơ bản, không chế thêm.
class _SharedDeckCard extends StatelessWidget {
  final Map<String, dynamic> entry;
  final dynamic theme;
  final bool isDesktop;
  final bool isSelected;
  final VoidCallback onSelect;
  final VoidCallback onOpen;

  /// §60: chỉ admin mới thấy nút xóa (Worker cũng chặn ở server).
  final bool isAdmin;
  final VoidCallback? onDelete;

  const _SharedDeckCard({
    required this.entry,
    required this.theme,
    required this.isDesktop,
    required this.isSelected,
    required this.onSelect,
    required this.onOpen,
    this.isAdmin = false,
    this.onDelete,
  });

  String _name() {
    final deck = entry['deck'];
    if (deck is Map) {
      final name = deck['name'];
      if (name is String && name.isNotEmpty) return name;
    }
    final name = entry['name'];
    return name is String ? name : '';
  }

  int _cardCount() {
    return (entry['card_count'] as num?)?.toInt() ?? 0;
  }

  /// Ảnh bìa của bộ — từ `cover_image` trong metadata (image_path
  /// của lá đầu tiên, do server trả). Chỉ tạo model giả để
  /// `TarotCardImage` vẽ (cùng loader/proxy như trước); không parse
  /// cả bộ — hộp xem (§49) mới parse đủ khi mở.
  TarotCardModel? _firstCard() {
    // Besançon: bìa Junon (II, chỉ Besançon có) để phân biệt với Marseille.
    final deckName = "${entry["name"] ?? ""} ${entry["deck_key"] ?? ""}"
        .toLowerCase();
    if (deckName.contains("besan")) {
      return TarotCardModel.fromMap({
        "deck_id": 0,
        "image_path": "https://tarotdesk-oauth.thewolverineking.workers.dev/img?u=https%3A%2F%2Fupload.wikimedia.org%2Fwikipedia%2Fcommons%2Fthumb%2F9%2F97%2FT1_Tarot.png%2F500px-T1_Tarot.png",
      });
    }
    final cover = entry['cover_image'];
    if (cover is! String || cover.isEmpty) return null;
    return TarotCardModel.fromMap({'deck_id': 0, 'image_path': cover});
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final actionHeight = isDesktop ? 32.0 : 48.0;
    final firstCard = _firstCard();
    return GlassPanel(
      backgroundColor: theme.cardBackgroundColor,
      borderColor: theme.glassBorderColor,
      padding: EdgeInsets.all(isDesktop ? 10 : 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GestureDetector(
            onTap: onOpen,
            child: Stack(
              children: [
                AspectRatio(
                  aspectRatio: 5 / 8,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      color: Colors.black,
                      child: firstCard != null
                          ? SizedBox.expand(
                              child: TarotCardImage(
                                card: firstCard,
                                fit: BoxFit.contain,
                              ),
                            )
                          : Icon(
                              Icons.auto_stories,
                              color: theme.primaryColor,
                              size: 28,
                            ),
                    ),
                  ),
                ),
                // §58: dấu tích trên bìa chỉ khi đã chọn — y hệt
                // thẻ bộ cơ bản (chỉ báo, không bấm được). Nút
                // tích trên bìa của §57 đã bỏ theo ý user.
                if (isSelected)
                  Positioned(
                    top: 6,
                    right: 6,
                    child: Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: theme.primaryColor,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.45),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.check,
                        color: Colors.black,
                        size: 18,
                      ),
                    ),
                  ),
                // §60: nút xóa bộ chung, CHỈ admin mới thấy (góc
                // trái bìa, đối xứng với dấu tích góc phải).
                if (isAdmin && onDelete != null)
                  Positioned(
                    top: 6,
                    left: 6,
                    child: GestureDetector(
                      onTap: onDelete,
                      child: Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: Colors.black.withOpacity(0.55),
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.45),
                              blurRadius: 6,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Icon(
                          Icons.delete_outline,
                          color: Colors.red.shade300,
                          size: 18,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          GestureDetector(
            onTap: onOpen,
            behavior: HitTestBehavior.opaque,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LocalizedDeckName.fromName(
                  name: _name(),
                  style: TextStyle(
                    color: theme.textColor,
                    fontWeight: FontWeight.w600,
                    fontSize: isDesktop ? 13 : 15,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Text(
                  settings
                      .tr('library.cardCount')
                      .replaceAll('{count}', '${_cardCount()}'),
                  style: TextStyle(
                    color: theme.secondaryTextColor,
                    fontSize: isDesktop ? 11 : 12,
                  ),
                ),
              ],
            ),
          ),
          const Spacer(),
          SizedBox(
            height: actionHeight,
            child: isSelected
                ? Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.check_circle,
                        color: theme.primaryColor,
                        size: isDesktop ? 20 : 24,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        settings.tr('selectDeck.currentlySelected'),
                        style: TextStyle(
                          color: theme.primaryColor,
                          fontSize: isDesktop ? 13 : 14,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  )
                : ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: theme.primaryColor,
                      foregroundColor: Colors.black,
                      minimumSize: Size.fromHeight(actionHeight),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      textStyle: TextStyle(fontSize: isDesktop ? 13 : 14),
                    ),
                    onPressed: onSelect,
                    child: Text(settings.tr('selectDeck.select')),
                  ),
          ),
        ],
      ),
    );
  }
}

/// Nút gửi một bộ bài của mình lên server (chờ admin duyệt).
/// Trạng thái đang gửi: hiện spinner nhỏ, nút bị vô hiệu hoá.
class _SubmitDeckButton extends StatefulWidget {
  final dynamic deck;
  final dynamic theme;
  final bool isDesktop;

  const _SubmitDeckButton({
    required this.deck,
    required this.theme,
    required this.isDesktop,
  });

  @override
  State<_SubmitDeckButton> createState() => _SubmitDeckButtonState();
}

class _SubmitDeckButtonState extends State<_SubmitDeckButton> {
  bool _isSubmitting = false;

  Future<void> _submit() async {
    if (_isSubmitting) return;
    final settings = context.read<SettingsProvider>();
    final auth = context.read<AuthProvider>();
    final sessionToken = auth.sessionToken;
    if (sessionToken == null || sessionToken.isEmpty) {
      // Guests cannot submit: readable error, no crash.
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(settings.tr('library.loginRequired'))),
      );
      return;
    }
    setState(() => _isSubmitting = true);
    try {
      final cards = await DatabaseHelper.instance.getCardsByDeckId(
        widget.deck.id!,
      );
      // Shared files must not carry local ids, so `id` is stripped
      // from the deck map and from every card map before sending.
      final deckMap = (widget.deck as TarotDeckModel).toMap()..remove('id');
      final cardMaps = cards.map((card) => card.toMap()..remove('id')).toList();
      final submissionId = await TarotdeskApiService().submitDeck(
        sessionToken,
        <String, dynamic>{'deck': deckMap, 'cards': cardMaps},
      );
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: settings.currentThemeData.backgroundColor,
          title: Text(settings.tr('library.submitSuccess')),
          content: SelectableText(submissionId),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(settings.tr('common.close')),
            ),
          ],
        ),
      );
    } on TarotdeskApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${settings.tr('library.submitFailed')} ${e.message}'),
        ),
      );
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.read<SettingsProvider>();
    return IconButton(
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 36, minHeight: 32),
      iconSize: widget.isDesktop ? 20 : 22,
      color: widget.theme.primaryColor,
      tooltip: settings.tr('library.submitDeck'),
      onPressed: _isSubmitting ? null : _submit,
      icon: _isSubmitting
          ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.cloud_upload_outlined),
    );
  }
}
