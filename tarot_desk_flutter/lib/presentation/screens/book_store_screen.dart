import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/datasources/tarotdesk_api_service.dart';
import '../../logic/auth_provider.dart'; import '../../logic/settings_provider.dart';
import '../widgets/simple_request_form.dart';

/// Bìa thật bản Việt hoá đội soạn (trích trang 1 sách hoàn thiện).
const fountainBookCoverUrl =
    'https://neito112.github.io/TarotDesk/images/fountain-book-cover-vi.jpg';

/// Trang mẫu thật trích từ sách Fountain hoàn thiện (Bìa, Lời nói đầu,
/// The Fool, The Magician, The Star).
const fountainPreviewPages = <List<String>>[
  ['Bìa sách', fountainBookCoverUrl],
  [
    'Lời nói đầu',
    'https://neito112.github.io/TarotDesk/images/fountain-preview-loi-noi-dau.jpg'
  ],
  [
    'The Fool',
    'https://neito112.github.io/TarotDesk/images/fountain-preview-the-fool.jpg'
  ],
  [
    'The Magician',
    'https://neito112.github.io/TarotDesk/images/fountain-preview-the-magician.jpg'
  ],
  [
    'The Star',
    'https://neito112.github.io/TarotDesk/images/fountain-preview-the-star.jpg'
  ],
];

bool _isFountain(Map<String, dynamic> b) =>
    storeField(b, ['title']).toLowerCase().contains('fountain');

String _coverFor(Map<String, dynamic> b) {
  if (_isFountain(b)) return fountainBookCoverUrl;
  return storeField(b, ['cover_url', 'coverUrl', 'image_url', 'imageUrl']);
}

/// Cửa hàng sách thật: lưới kệ sách (desktop nhiều cột, điện thoại
/// 390/360 hai cột, hẹp hơn một cột), tìm kiếm, lọc định dạng, sắp xếp.
/// Thẻ bìa thật; ấn thẻ mở chi tiết bìa lớn + lời nói đầu/trang mẫu thật
/// + đặt yêu cầu một khung, tải file mọi định dạng. Chỉ sách thật đang
/// hiển thị từ máy chủ: không sách mẫu, không bịa, không dữ liệu thử.
/// Hiện tại đúng một cuốn Fountain đã dịch.
class BookStoreScreen extends StatefulWidget {
  const BookStoreScreen({super.key});
  @override
  State<BookStoreScreen> createState() => _BookStoreScreenState();
}

class _BookStoreScreenState extends State<BookStoreScreen> {
  late Future<List<Map<String, dynamic>>> _books;
  String _query = '';
  String _formatFilter = 'all';
  String _sort = 'featured';
  Map<String, dynamic>? _selectedBook;
  final _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _books = TarotdeskApiService().listStoreBooks(context.read<AuthProvider>().token);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _retry() =>
      setState(() => _books = TarotdeskApiService().listStoreBooks(context.read<AuthProvider>().token));

  bool _matchesFormat(Map<String, dynamic> b) {
    if (_formatFilter == 'all') return true;
    final f = storeField(b, ['format']).toLowerCase();
    final isBoth = f == 'both' || f.contains('both');
    switch (_formatFilter) {
      case 'pdf':
        return isBoth || f.contains('pdf');
      case 'print':
        return isBoth ||
            f.contains('print') ||
            f.contains('physical') ||
            f.contains('paper');
      case 'digital':
        return isBoth ||
            f.isEmpty ||
            f.contains('digital') ||
            f.contains('ebook') ||
            f.contains('pdf');
      case 'both':
        return isBoth;
      default:
        return true;
    }
  }

  List<Map<String, dynamic>> _visibleBooks(
      List<Map<String, dynamic>> books) {
    final q = _query.trim().toLowerCase();
    final list = books.where((b) {
      if (!_matchesFormat(b)) return false;
      if (q.isEmpty) return true;
      final haystack = [
        storeField(b, ['title']),
        storeField(b, ['author']),
        storeField(b, ['translator']),
        storeField(b, ['description']),
        storeField(b, ['format']),
      ].join(' ').toLowerCase();
      return haystack.contains(q);
    }).toList();
    num price(Map<String, dynamic> b) =>
        storeNumber(b, ['price_vnd', 'price']);
    switch (_sort) {
      case 'titleAsc':
        list.sort((a, b) => storeField(a, ['title'])
            .toLowerCase()
            .compareTo(storeField(b, ['title']).toLowerCase()));
        break;
      case 'authorAsc':
        list.sort((a, b) => storeField(a, ['author'])
            .toLowerCase()
            .compareTo(storeField(b, ['author']).toLowerCase()));
        break;
      case 'priceAsc':
        list.sort((a, b) {
          final pa = price(a);
          final pb = price(b);
          if (pa <= 0 && pb <= 0) return 0;
          if (pa <= 0) return 1;
          if (pb <= 0) return -1;
          return pa.compareTo(pb);
        });
        break;
      case 'priceDesc':
        list.sort((a, b) {
          final pa = price(a);
          final pb = price(b);
          if (pa <= 0 && pb <= 0) return 0;
          if (pa <= 0) return 1;
          if (pb <= 0) return -1;
          return pb.compareTo(pa);
        });
        break;
    }
    return list;
  }

  void _clearFilters() {
    setState(() {
      _query = '';
      _formatFilter = 'all';
      _sort = 'featured';
      _searchController.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    String t(String key) => StoreStrings.of(settings, key);
    final selected = _selectedBook;
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 40),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1280),
              child: selected != null
                  ? _detail(context, settings, selected)
                  : _shelf(context, settings, t),
            ),
          ),
        ),
      ),
    );
  }

  Widget _shelf(BuildContext context, SettingsProvider settings,
      String Function(String) t) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(t('store.headline'), style: theme.textTheme.headlineMedium),
        const SizedBox(height: 8),
        Text(t('store.intro'), style: theme.textTheme.bodyLarge),
        const SizedBox(height: 20),
        TextField(
          controller: _searchController,
          onChanged: (value) => setState(() => _query = value),
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.search),
            hintText: t('store.searchHint'),
            border: const OutlineInputBorder(),
            suffixIcon: _query.isEmpty
                ? null
                : IconButton(
                    icon: const Icon(Icons.clear),
                    onPressed: () {
                      _searchController.clear();
                      setState(() => _query = '');
                    },
                  ),
          ),
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, constraints) {
            final fieldWidth = constraints.maxWidth < 560
                ? (constraints.maxWidth - 12) / 2
                : 260.0;
            return Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                SizedBox(
                  width: fieldWidth,
                  child: DropdownButtonFormField<String>(
                    value: _formatFilter,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: t('store.format'),
                      border: const OutlineInputBorder(),
                    ),
                    items: [
                      DropdownMenuItem(
                          value: 'all', child: Text(t('store.allFormats'))),
                      DropdownMenuItem(
                          value: 'pdf', child: Text(t('store.formatPdf'))),
                      DropdownMenuItem(
                          value: 'print',
                          child: Text(t('store.formatPrint'))),
                      DropdownMenuItem(
                          value: 'digital',
                          child: Text(t('store.formatDigital'))),
                      DropdownMenuItem(
                          value: 'both', child: Text(t('store.formatBoth'))),
                    ],
                    onChanged: (value) =>
                        setState(() => _formatFilter = value ?? 'all'),
                  ),
                ),
                SizedBox(
                  width: fieldWidth,
                  child: DropdownButtonFormField<String>(
                    value: _sort,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: t('store.sort'),
                      border: const OutlineInputBorder(),
                    ),
                    items: [
                      DropdownMenuItem(
                          value: 'featured',
                          child: Text(t('store.sortFeatured'))),
                      DropdownMenuItem(
                          value: 'titleAsc',
                          child: Text(t('store.sortTitle'))),
                      DropdownMenuItem(
                          value: 'authorAsc',
                          child: Text(t('store.sortAuthor'))),
                      DropdownMenuItem(
                          value: 'priceAsc',
                          child: Text(t('store.sortPriceAsc'))),
                      DropdownMenuItem(
                          value: 'priceDesc',
                          child: Text(t('store.sortPriceDesc'))),
                    ],
                    onChanged: (value) =>
                        setState(() => _sort = value ?? 'featured'),
                  ),
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 20),
        FutureBuilder<List<Map<String, dynamic>>>(
          future: _books,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(
                child: Padding(
                  padding: EdgeInsets.all(40),
                  child: CircularProgressIndicator(),
                ),
              );
            }
            if (snapshot.hasError) {
              return _messageCard(
                context,
                icon: Icons.cloud_off,
                text: '${t('store.loadFailed')}\n${snapshot.error}',
                actionLabel: t('store.retry'),
                onAction: _retry,
              );
            }
            final rawBooks = snapshot.data ?? const [];
            // Chỉ sách thật đang hiển thị; sách ẩn/thử không lên kệ.
            final books = rawBooks.where(storeVisible).toList();
            if (books.isEmpty) {
              return _messageCard(context,
                  icon: Icons.menu_book, text: t('store.empty'));
            }
            final visible = _visibleBooks(books);
            if (visible.isEmpty) {
              return _messageCard(
                context,
                icon: Icons.search_off,
                text: t('store.noResults'),
                actionLabel: t('store.clearFilters'),
                onAction: _clearFilters,
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${visible.length} ${t('store.booksCount')}',
                    style: theme.textTheme.titleSmall),
                const SizedBox(height: 12),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final width = constraints.maxWidth;
                    // Desktop nhiều cột; điện thoại 390/360 hai cột;
                    // hẹp hơn một cột.
                    final columns = width >= 1100
                        ? 5
                        : width >= 860
                            ? 4
                            : width >= 640
                                ? 3
                                : width >= 340
                                    ? 2
                                    : 1;
                    const spacing = 16.0;
                    final cardWidth =
                        (width - spacing * (columns - 1)) / columns;
                    final cardHeight = cardWidth / 0.72 + 132;
                    return GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      gridDelegate:
                          SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: columns,
                        mainAxisExtent: cardHeight,
                        crossAxisSpacing: spacing,
                        mainAxisSpacing: spacing,
                      ),
                      itemCount: visible.length,
                      itemBuilder: (context, index) =>
                          _shelfCard(context, settings, visible[index]),
                    );
                  },
                ),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _shelfCard(BuildContext context, SettingsProvider settings,
      Map<String, dynamic> b) {
    final theme = Theme.of(context);
    String t(String key) => StoreStrings.of(settings, key);
    final title = storeField(b, ['title']);
    final author = storeField(b, ['author']);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => setState(() => _selectedBook = b),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(
              aspectRatio: 0.72,
              child: _coverImage(context, b),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title.isEmpty ? t('store.untitled') : title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium,
                  ),
                  if (author.isNotEmpty)
                    Text(
                      author,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall,
                    ),
                  const SizedBox(height: 6),
                  Text(
                    storePriceLabel(settings, b),
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: theme.colorScheme.primary,
                    ),
                  ),
                  Text(
                    storeFormatLabel(settings, b),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _detail(BuildContext context, SettingsProvider settings,
      Map<String, dynamic> b) {
    final theme = Theme.of(context);
    String t(String key) => StoreStrings.of(settings, key);
    final title = storeField(b, ['title']);
    final author = storeField(b, ['author']);
    final translator = storeField(b, ['translator']);
    final description = storeField(b, ['description']);
    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title.isEmpty ? t('store.untitled') : title,
            style: theme.textTheme.headlineSmall),
        const SizedBox(height: 8),
        if (author.isNotEmpty)
          Text('${t('store.author')}: $author',
              style: theme.textTheme.bodyLarge),
        if (translator.isNotEmpty)
          Text('${t('store.translator')}: $translator',
              style: theme.textTheme.bodyLarge),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            Chip(label: Text(storeFormatLabel(settings, b))),
            if (storeField(b, ['language']).isNotEmpty)
              Chip(label: Text(storeField(b, ['language']))),
            if (storeNumber(b, ['pages']) > 0)
              Chip(label: Text('${b['pages']} ${t('store.pages')}')),
          ],
        ),
        const SizedBox(height: 16),
        Text(
          storePriceLabel(settings, b),
          style: theme.textTheme.headlineSmall?.copyWith(
            color: theme.colorScheme.primary,
          ),
        ),
        if (description.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text(description, style: theme.textTheme.bodyLarge),
        ],
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextButton.icon(
          onPressed: () => setState(() => _selectedBook = null),
          icon: const Icon(Icons.arrow_back),
          label: Text(t('store.backToShelf')),
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, constraints) {
            final cover = ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 340),
              child: AspectRatio(
                aspectRatio: 0.72,
                child: InkWell(
                  onTap: () => _openPreview(
                      context, _coverFor(b), title, t('store.close')),
                  child: _coverImage(context, b),
                ),
              ),
            );
            if (constraints.maxWidth < 720) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [cover, const SizedBox(height: 20), info],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                cover,
                const SizedBox(width: 28),
                Expanded(child: info),
              ],
            );
          },
        ),
        if (_isFountain(b)) ...[
          const SizedBox(height: 24),
          Text(t('store.previewTitle'),
              style: theme.textTheme.titleMedium),
          const SizedBox(height: 4),
          Text(t('store.previewHint'), style: theme.textTheme.bodySmall),
          const SizedBox(height: 12),
          _previewStrip(context, settings),
        ],
        const SizedBox(height: 28),
        Text(t('store.orderTitle'), style: theme.textTheme.titleLarge),
        const SizedBox(height: 12),
        // Đặt yêu cầu đúng một khung; form tải file mọi định dạng.
        SimpleRequestForm(
          key: ValueKey('store-${b['id']}'),
          requestType: 'store_order',
          bookId: b['id'],
          placeholder: t('store.orderHint'),
          submitLabel: t('store.orderSubmit'),
          sentTitle: t('store.sentTitle'),
          sentBody: t('store.sentBody'),
          closeLabel: t('store.close'),
        ),
      ],
    );
  }

  Widget _messageCard(
    BuildContext context, {
    required IconData icon,
    required String text,
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          children: [
            Icon(icon, size: 40),
            const SizedBox(height: 12),
            Text(text, textAlign: TextAlign.center),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 16),
              FilledButton(onPressed: onAction, child: Text(actionLabel)),
            ],
          ],
        ),
      ),
    );
  }

  Widget _coverImage(BuildContext context, Map<String, dynamic> b) {
    final url = _coverFor(b);
    final theme = Theme.of(context);
    if (url.isEmpty) {
      return Container(
        color: theme.colorScheme.surfaceContainerHighest,
        alignment: Alignment.center,
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.menu_book, size: 44),
            const SizedBox(height: 8),
            Text(
              storeField(b, ['title']),
              textAlign: TextAlign.center,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      );
    }
    return Container(
      color: theme.colorScheme.surfaceContainerHighest,
      child: Image.network(
        url, cacheWidth: 900,
        fit: BoxFit.contain,
        errorBuilder: (_, __, ___) => Container(
          color: theme.colorScheme.surfaceContainerHighest,
          alignment: Alignment.center,
          child: const Icon(Icons.broken_image, size: 40),
        ),
        loadingBuilder: (context, child, progress) => progress == null
            ? child
            : const Center(child: CircularProgressIndicator()),
      ),
    );
  }

  Widget _previewStrip(BuildContext context, SettingsProvider settings) {
    String t(String key) => StoreStrings.of(settings, key);
    return SizedBox(
      height: 190,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: fountainPreviewPages.length,
        separatorBuilder: (_, __) => const SizedBox(width: 12),
        itemBuilder: (context, index) {
          final page = fountainPreviewPages[index];
          return Column(
            children: [
              Expanded(
                child: InkWell(
                  onTap: () =>
                      _openPreview(context, page[1], page[0], t('store.close')),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.network(
                      page[1],
                      width: 118, cacheWidth: 354,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Container(
                        width: 118,
                        color: Theme.of(context)
                            .colorScheme
                            .surfaceContainerHighest,
                        child: const Icon(Icons.broken_image),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(page[0], style: Theme.of(context).textTheme.bodySmall),
            ],
          );
        },
      ),
    );
  }
}

void _openPreview(
    BuildContext context, String url, String title, String closeLabel) {
  if (url.isEmpty) return;
  showDialog<void>(
    context: context,
    builder: (dialogContext) => Dialog(
      insetPadding: const EdgeInsets.all(16),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 720,
          maxHeight: MediaQuery.of(dialogContext).size.height * 0.88,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
              trailing: IconButton(
                tooltip: closeLabel,
                onPressed: () => Navigator.pop(dialogContext),
                icon: const Icon(Icons.close),
              ),
            ),
            Flexible(
              child: InteractiveViewer(
                minScale: 0.8,
                maxScale: 4,
                child: Image.network(url, cacheWidth: 900, fit: BoxFit.contain),
              ),
            ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    ),
  );
}

/// Chuỗi cửa hàng sách 3 ngôn ngữ (Admin dùng chung).
class StoreStrings {
  static String of(SettingsProvider settings, String key) {
    final lang = settings.language;
    return _all[key]?[lang] ?? _all[key]?['vi'] ?? _all[key]?['en'] ?? '—'; // không bao giờ lộ khóa i18n ra giao diện
  }

  static const _all = <String, Map<String, String>>{ 'store.addBook': {'vi': 'Thêm sách', 'en': 'Add book', 'zh': '新增書籍'}, 'store.editBook': {'vi': 'Sửa sách', 'en': 'Edit book', 'zh': '編輯書籍'}, 'store.stock': {'vi': 'Tồn kho', 'en': 'Stock', 'zh': '庫存'}, 'store.visible': {'vi': 'Đang hiển thị', 'en': 'Visible', 'zh': '顯示中'}, 'store.hidden': {'vi': 'Đang ẩn', 'en': 'Hidden', 'zh': '已隱藏'}, 'store.orders': {'vi': 'Đơn đặt sách', 'en': 'Book orders', 'zh': '書籍訂單'}, 'store.noOrders': {'vi': 'Chưa có đơn nào.', 'en': 'No orders yet.', 'zh': '尚無訂單。'}, 'store.orderCode': {'vi': 'Mã đơn', 'en': 'Order code', 'zh': '訂單編號'}, 'store.price': {'vi': 'Giá (VNĐ)', 'en': 'Price (VND)', 'zh': '價格 (VND)'}, 'store.coverUrl': {'vi': 'Ảnh bìa (URL)', 'en': 'Cover image (URL)', 'zh': '封面圖片 (URL)'}, 'store.previewUrl': {'vi': 'Đọc thử (URL)', 'en': 'Preview (URL)', 'zh': '試讀 (URL)'}, 'store.description': {'vi': 'Mô tả', 'en': 'Description', 'zh': '描述'}, 'store.save': {'vi': 'Lưu sách', 'en': 'Save book', 'zh': '儲存書籍'},
    'store.title': {'vi': 'Cửa hàng sách', 'en': 'Book store', 'zh': '书店'}, 'store.headline': {
      'vi': 'Cửa hàng sách',
      'en': 'Book store',
      'zh': '书店'
    },
    'store.intro': {
      'vi': 'Sách tarot đã dịch của đội TarotDesk.',
      'en': 'Translated tarot books from the TarotDesk team.',
      'zh': 'TarotDesk 团队翻译的塔罗书籍。'
    },
    'store.empty': {
      'vi': 'Kệ sách chưa có cuốn nào.',
      'en': 'No books are on the shelf yet.',
      'zh': '书架上还没有书。'
    },
    'store.loadFailed': {
      'vi': 'Không tải được cửa hàng sách.',
      'en': 'Could not load the book store.',
      'zh': '无法加载书店。'
    },
    'store.retry': {'vi': 'Thử lại', 'en': 'Retry', 'zh': '重试'},
    'store.untitled': {'vi': 'Chưa có tên', 'en': 'Untitled', 'zh': '无标题'},
    'store.negotiable': {
      'vi': 'Giá liên hệ',
      'en': 'Price on request',
      'zh': '价格面议'
    },
    'store.author': {'vi': 'Tác giả', 'en': 'Author', 'zh': '作者'},
    'store.translator': {'vi': 'Dịch giả', 'en': 'Translator', 'zh': '译者'},
    'store.pages': {'vi': 'trang', 'en': 'pages', 'zh': '页'},
    'store.format': {'vi': 'Định dạng', 'en': 'Format', 'zh': '格式'},
    'store.formatPdf': {'vi': 'Bản PDF', 'en': 'PDF edition', 'zh': 'PDF 版'},
    'store.formatPrint': {
      'vi': 'Sách in vật lý',
      'en': 'Printed book',
      'zh': '纸质书'
    },
    'store.formatDigital': {'vi': 'Bản số', 'en': 'Digital edition', 'zh': '电子版'},
    'store.formatBoth': {
      'vi': 'Bản số + sách in',
      'en': 'Digital + printed',
      'zh': '电子版 + 纸质书'
    },
    'store.previewTitle': {
      'vi': 'Lời nói đầu và trang mẫu',
      'en': 'Foreword and sample pages',
      'zh': '前言与样页'
    },
    'store.previewHint': {
      'vi': 'Ấn vào trang để xem lớn.',
      'en': 'Tap a page to view it larger.',
      'zh': '点按页面放大查看。'
    },
    'store.orderTitle': {
      'vi': 'Đặt yêu cầu mua sách',
      'en': 'Order this book',
      'zh': '订购本书'
    },
    'store.orderHint': {
      'vi':
          'Chỉ một khung: để lại liên hệ và yêu cầu, có thể đính kèm file mọi định dạng.',
      'en':
          'One form only: leave your contact and request; you can attach a file in any format.',
      'zh': '只用一个表单：留下联系方式和需求，可附任意格式文件。'
    },
    'store.orderSubmit': {
      'vi': 'Gửi yêu cầu đặt sách',
      'en': 'Send order request',
      'zh': '发送订购请求'
    },
    'store.sentTitle': {
      'vi': 'Đã gửi yêu cầu',
      'en': 'Request sent',
      'zh': '请求已发送'
    },
    'store.sentBody': {
      'vi': 'Đội TarotDesk sẽ liên hệ lại với bạn.',
      'en': 'The TarotDesk team will get back to you.',
      'zh': 'TarotDesk 团队会与您联系。'
    },
    'store.close': {'vi': 'Đóng', 'en': 'Close', 'zh': '关闭'},
    'store.searchHint': {
      'vi': 'Tìm theo tên sách, tác giả, dịch giả...',
      'en': 'Search by title, author, translator...',
      'zh': '按书名、作者、译者搜索...'
    },
    'store.allFormats': {
      'vi': 'Tất cả định dạng',
      'en': 'All formats',
      'zh': '全部格式'
    },
    'store.sort': {'vi': 'Sắp xếp', 'en': 'Sort', 'zh': '排序'},
    'store.sortFeatured': {'vi': 'Nổi bật', 'en': 'Featured', 'zh': '精选'},
    'store.sortTitle': {'vi': 'Tên A-Z', 'en': 'Title A-Z', 'zh': '书名 A-Z'},
    'store.sortAuthor': {
      'vi': 'Tác giả A-Z',
      'en': 'Author A-Z',
      'zh': '作者 A-Z'
    },
    'store.sortPriceAsc': {
      'vi': 'Giá thấp đến cao',
      'en': 'Price low to high',
      'zh': '价格从低到高'
    },
    'store.sortPriceDesc': {
      'vi': 'Giá cao đến thấp',
      'en': 'Price high to low',
      'zh': '价格从高到低'
    },
    'store.backToShelf': {
      'vi': 'Quay lại kệ sách',
      'en': 'Back to shelf',
      'zh': '返回书架'
    },
    'store.noResults': {
      'vi': 'Không có cuốn nào khớp tìm kiếm hoặc bộ lọc.',
      'en': 'No book matches your search or filter.',
      'zh': '没有符合搜索或筛选的书。'
    },
    'store.clearFilters': {
      'vi': 'Xóa tìm kiếm và bộ lọc',
      'en': 'Clear search and filters',
      'zh': '清除搜索与筛选'
    },
    'store.booksCount': {
      'vi': 'cuốn trên kệ',
      'en': 'book(s) on the shelf',
      'zh': '本书在架'
    },
  };
}

String storeField(Map<String, dynamic> b, List<String> keys) {
  for (final k in keys) {
    final v = b[k];
    if (v != null && '$v'.trim().isNotEmpty) return '$v'.trim();
  }
  return '';
}

num storeNumber(Map<String, dynamic> b, List<String> keys) {
  for (final k in keys) {
    final v = b[k];
    if (v is num) return v;
    final parsed = num.tryParse('${v ?? ''}'.replaceAll(',', '').trim());
    if (parsed != null) return parsed;
  }
  return 0;
}

bool storeVisible(Map<String, dynamic> b) {
  // Cột thật trong D1 là `active` (0/1); admin GET trả `active` chứ
  // không có `visible`. Thiếu `active` ở đây thì sách đã ẩn vẫn bị
  // coi là đang hiện, nút bấm chỉ gửi lệnh ẩn mãi, không hiện lại được.
  final v = b['visible'] ?? b['is_visible'] ?? b['published'] ?? b['active'];
  if (v == null) return true;
  if (v is bool) return v;
  final t = '$v'.toLowerCase();
  return t == 'true' || t == '1' || t == 'yes';
}

String formatVnd(num value) {
  final digits = value.round().abs().toString();
  final buf = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buf.write('.');
    buf.write(digits[i]);
  }
  return (value < 0 ? '-' : '') + buf.toString();
}

String storePriceLabel(SettingsProvider settings, Map<String, dynamic> b) {
  final price = storeNumber(b, ['price_vnd', 'price']);
  if (price <= 0) return StoreStrings.of(settings, 'store.negotiable');
  return '${formatVnd(price)} đ';
}

String storeFormatLabel(SettingsProvider settings, Map<String, dynamic> b) {
  final f = storeField(b, ['format']).toLowerCase();
  if (f == 'both' || f.contains('both')) {
    return StoreStrings.of(settings, 'store.formatBoth');
  }
  if (f.contains('pdf')) return StoreStrings.of(settings, 'store.formatPdf');
  if (f.contains('print') || f.contains('physical') || f.contains('paper')) {
    return StoreStrings.of(settings, 'store.formatPrint');
  }
  return StoreStrings.of(settings, 'store.formatDigital');
}
