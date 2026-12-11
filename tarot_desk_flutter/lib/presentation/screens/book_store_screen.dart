import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/datasources/tarotdesk_api_service.dart';
import '../../logic/auth_provider.dart';
import '../../logic/settings_provider.dart';
import '../widgets/simple_request_form.dart';

/// Bìa thật bản Việt hoá đội soạn (trích trang 1 sách hoàn thiện).
const fountainBookCoverUrl =
    'https://neito112.github.io/TarotDesk/images/fountain-book-cover-vi.jpg';

class _PreviewPage {
  const _PreviewPage(this.label, this.url);
  final String label;
  final String url;
}

const _fountainPreviewPages = <_PreviewPage>[
  _PreviewPage('Bìa sách', fountainBookCoverUrl),
  _PreviewPage(
    'Lời nói đầu',
    'https://neito112.github.io/TarotDesk/images/fountain-preview-loi-noi-dau.jpg',
  ),
  _PreviewPage(
    'The Fool',
    'https://neito112.github.io/TarotDesk/images/fountain-preview-the-fool.jpg',
  ),
  _PreviewPage(
    'The Magician',
    'https://neito112.github.io/TarotDesk/images/fountain-preview-the-magician.jpg',
  ),
  _PreviewPage(
    'Ace of Cups',
    'https://neito112.github.io/TarotDesk/images/fountain-preview-ace-of-cups.jpg',
  ),
];

bool _isFountainBook(Map<String, dynamic> book) =>
    '${book['title'] ?? ''}'.toLowerCase().contains('fountain');

/// Cửa hàng sách thật: lưới kệ sách (desktop nhiều cột, điện thoại
/// 390/360 hai cột, hẹp hơn một cột), tìm kiếm, lọc định dạng, sắp xếp.
/// Thẻ bìa thật; ấn thẻ mở chi tiết bìa lớn + lời nói đầu/trang mẫu thật
/// (nếu có) + đặt yêu cầu một khung, tải file mọi định dạng.
/// Chỉ sách thật đang hiển thị từ máy chủ: không sách mẫu, không bịa,
/// không dữ liệu thử. Hiện tại đúng một cuốn Fountain đã dịch.
class BookStoreScreen extends StatefulWidget {
  const BookStoreScreen({super.key});

  @override
  State<BookStoreScreen> createState() => _BookStoreScreenState();
}

class _BookStoreScreenState extends State<BookStoreScreen> {
  List<Map<String, dynamic>> _books = const [];
  bool _loading = true;
  String? _error;
  String _query = '';
  String _formatFilter = 'all';
  String _sort = 'featured';
  Map<String, dynamic>? _selectedBook;
  final _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final books = await TarotDeskApiService.instance.listStoreBooks();
      if (!mounted) return;
      setState(() {
        // Chỉ sách thật đang hiển thị; sách ẩn/thử không lên kệ.
        _books = books.where(storeVisible).toList();
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '$e';
        _loading = false;
      });
    }
  }

  String _field(Map<String, dynamic> book, String key) =>
      '${book[key] ?? ''}'.trim();

  num _price(Map<String, dynamic> book) =>
      storeNumber(book['price_vnd'] ?? book['price']);

  bool _matchesFormat(Map<String, dynamic> book) {
    if (_formatFilter == 'all') return true;
    final f = _field(book, 'format').toLowerCase();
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

  List<Map<String, dynamic>> get _visibleBooks {
    final q = _query.trim().toLowerCase();
    final list = _books.where((book) {
      if (!_matchesFormat(book)) return false;
      if (q.isEmpty) return true;
      final haystack = [
        _field(book, 'title'),
        _field(book, 'author'),
        _field(book, 'translator'),
        _field(book, 'description'),
        _field(book, 'format'),
      ].join(' ').toLowerCase();
      return haystack.contains(q);
    }).toList();
    switch (_sort) {
      case 'titleAsc':
        list.sort((a, b) => _field(a, 'title')
            .toLowerCase()
            .compareTo(_field(b, 'title').toLowerCase()));
        break;
      case 'authorAsc':
        list.sort((a, b) => _field(a, 'author')
            .toLowerCase()
            .compareTo(_field(b, 'author').toLowerCase()));
        break;
      case 'priceAsc':
        list.sort((a, b) {
          final pa = _price(a);
          final pb = _price(b);
          if (pa <= 0 && pb <= 0) return 0;
          if (pa <= 0) return 1;
          if (pb <= 0) return -1;
          return pa.compareTo(pb);
        });
        break;
      case 'priceDesc':
        list.sort((a, b) {
          final pa = _price(a);
          final pb = _price(b);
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
    final s = StoreStrings.of(context);
    final selected = _selectedBook;
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 40),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1280),
              child: selected != null
                  ? _detail(context, s, selected)
                  : _shelf(context, s),
            ),
          ),
        ),
      ),
    );
  }

  Widget _shelf(BuildContext context, StoreStrings s) {
    final theme = Theme.of(context);
    final books = _visibleBooks;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(s.headline, style: theme.textTheme.headlineMedium),
        const SizedBox(height: 8),
        Text(s.intro, style: theme.textTheme.bodyLarge),
        const SizedBox(height: 20),
        TextField(
          controller: _searchController,
          onChanged: (value) => setState(() => _query = value),
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.search),
            hintText: s.searchHint,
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
                      labelText: s.format,
                      border: const OutlineInputBorder(),
                    ),
                    items: [
                      DropdownMenuItem(
                          value: 'all', child: Text(s.allFormats)),
                      DropdownMenuItem(
                          value: 'pdf', child: Text(s.formatPdf)),
                      DropdownMenuItem(
                          value: 'print', child: Text(s.formatPrint)),
                      DropdownMenuItem(
                          value: 'digital', child: Text(s.formatDigital)),
                      DropdownMenuItem(
                          value: 'both', child: Text(s.formatBoth)),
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
                      labelText: s.sort,
                      border: const OutlineInputBorder(),
                    ),
                    items: [
                      DropdownMenuItem(
                          value: 'featured', child: Text(s.sortFeatured)),
                      DropdownMenuItem(
                          value: 'titleAsc', child: Text(s.sortTitle)),
                      DropdownMenuItem(
                          value: 'authorAsc', child: Text(s.sortAuthor)),
                      DropdownMenuItem(
                          value: 'priceAsc', child: Text(s.sortPriceAsc)),
                      DropdownMenuItem(
                          value: 'priceDesc', child: Text(s.sortPriceDesc)),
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
        if (_loading)
          const Center(
            child: Padding(
              padding: EdgeInsets.all(40),
              child: CircularProgressIndicator(),
            ),
          )
        else if (_error != null)
          _messageCard(
            context,
            icon: Icons.cloud_off,
            text: '${s.loadFailed}\n$_error',
            actionLabel: s.retry,
            onAction: _load,
          )
        else if (_books.isEmpty)
          _messageCard(context, icon: Icons.menu_book, text: s.empty)
        else if (books.isEmpty)
          _messageCard(
            context,
            icon: Icons.search_off,
            text: s.noResults,
            actionLabel: s.clearFilters,
            onAction: _clearFilters,
          )
        else ...[
          Text('${books.length} ${s.booksCount}',
              style: theme.textTheme.titleSmall),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              // Desktop nhiều cột; điện thoại 390/360 hai cột; hẹp hơn một cột.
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
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  mainAxisExtent: cardHeight,
                  crossAxisSpacing: spacing,
                  mainAxisSpacing: spacing,
                ),
                itemCount: books.length,
                itemBuilder: (context, index) =>
                    _shelfCard(context, s, books[index]),
              );
            },
          ),
        ],
      ],
    );
  }

  Widget _shelfCard(
      BuildContext context, StoreStrings s, Map<String, dynamic> book) {
    final theme = Theme.of(context);
    final title = _field(book, 'title');
    final author = _field(book, 'author');
    final price = _price(book);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => setState(() => _selectedBook = book),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(
              aspectRatio: 0.72,
              child: _coverImage(context, book, s, tapToPreview: false),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title.isEmpty ? s.untitled : title,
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
                    price > 0 ? '${formatVnd(price)} đ' : s.negotiable,
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: theme.colorScheme.primary,
                    ),
                  ),
                  Text(
                    storeFormatLabel(book, s),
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

  Widget _detail(
      BuildContext context, StoreStrings s, Map<String, dynamic> book) {
    final theme = Theme.of(context);
    final title = _field(book, 'title');
    final author = _field(book, 'author');
    final translator = _field(book, 'translator');
    final description = _field(book, 'description');
    final price = _price(book);
    final id = '${book['id'] ?? ''}';
    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title.isEmpty ? s.untitled : title,
            style: theme.textTheme.headlineSmall),
        const SizedBox(height: 8),
        if (author.isNotEmpty)
          Text('${s.author}: $author', style: theme.textTheme.bodyLarge),
        if (translator.isNotEmpty)
          Text('${s.translator}: $translator',
              style: theme.textTheme.bodyLarge),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            Chip(label: Text(storeFormatLabel(book, s))),
            if (_field(book, 'language').isNotEmpty)
              Chip(label: Text(_field(book, 'language'))),
            if (storeNumber(book['pages']) > 0)
              Chip(label: Text('${book['pages']} ${s.pages}')), 
          ],
        ),
        const SizedBox(height: 16),
        Text(
          price > 0 ? '${formatVnd(price)} đ' : s.negotiable,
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
          label: Text(s.backToShelf),
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, constraints) {
            final cover = ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 340),
              child: AspectRatio(
                aspectRatio: 0.72,
                child: _coverImage(context, book, s, tapToPreview: true),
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
        if (_isFountainBook(book)) ...[
          const SizedBox(height: 24),
          Text(s.previewTitle, style: theme.textTheme.titleMedium),
          const SizedBox(height: 4),
          Text(s.previewHint, style: theme.textTheme.bodySmall),
          const SizedBox(height: 12),
          _previewStrip(context, s),
        ],
        const SizedBox(height: 28),
        // Đặt yêu cầu đúng một khung; form tải file mọi định dạng.
        SimpleRequestForm(
          key: ValueKey('store-$id'),
          title: s.orderTitle,
          hint: s.orderHint,
          submitLabel: s.orderSubmit,
          onSubmit: (payload) async {
            final auth = context.read<AuthProvider>();
            await TarotDeskApiService.instance.createStoreOrder(
              token: auth.token,
              bookId: id,
              payload: payload,
            );
          },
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

  Widget _coverImage(
    BuildContext context,
    Map<String, dynamic> book,
    StoreStrings s, {
    required bool tapToPreview,
  }) {
    final url = storeCoverUrl(book);
    final theme = Theme.of(context);
    Widget child;
    if (url.isEmpty) {
      child = Container(
        color: theme.colorScheme.surfaceContainerHighest,
        alignment: Alignment.center,
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.menu_book, size: 44),
            const SizedBox(height: 8),
            Text(
              _field(book, 'title'),
              textAlign: TextAlign.center,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      );
    } else {
      child = Image.network(
        url,
        fit: BoxFit.contain,
        errorBuilder: (_, __, ___) => Container(
          color: theme.colorScheme.surfaceContainerHighest,
          alignment: Alignment.center,
          child: const Icon(Icons.broken_image, size: 40),
        ),
        loadingBuilder: (context, child, progress) => progress == null
            ? child
            : const Center(child: CircularProgressIndicator()),
      );
    }
    final framed = Container(
      color: theme.colorScheme.surfaceContainerHighest,
      child: child,
    );
    if (!tapToPreview || url.isEmpty) return framed;
    return InkWell(
      onTap: () => _showPreview(context, s, url, _field(book, 'title')),
      child: framed,
    );
  }

  Widget _previewStrip(BuildContext context, StoreStrings s) {
    return SizedBox(
      height: 190,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: _fountainPreviewPages.length,
        separatorBuilder: (_, __) => const SizedBox(width: 12),
        itemBuilder: (context, index) {
          final page = _fountainPreviewPages[index];
          return Column(
            children: [
              Expanded(
                child: InkWell(
                  onTap: () =>
                      _showPreview(context, s, page.url, page.label),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.network(
                      page.url,
                      width: 118,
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
              Text(page.label,
                  style: Theme.of(context).textTheme.bodySmall),
            ],
          );
        },
      ),
    );
  }

  void _showPreview(
      BuildContext context, StoreStrings s, String url, String title) {
    showDialog<void>(
      context: context,
      builder: (context) => Dialog(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: math.min(760, MediaQuery.sizeOf(context).width * 0.94),
            maxHeight: MediaQuery.sizeOf(context).height * 0.9,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                title: Text(title.isEmpty ? s.previewTitle : title),
                trailing: IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.pop(context),
                ),
              ),
              Flexible(
                child: InteractiveViewer(
                  child: Image.network(url, fit: BoxFit.contain),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ===== Dùng chung với Admin (giữ nguyên hợp đồng cũ) =====

bool storeVisible(Map<String, dynamic> book) {
  final v = book['visible'] ?? book['is_visible'] ?? book['published'];
  if (v == null) return true;
  if (v is bool) return v;
  final t = '$v'.toLowerCase();
  return t == 'true' || t == '1' || t == 'yes';
}

num storeNumber(Object? value) {
  if (value is num) return value;
  return num.tryParse('${value ?? ''}'.replaceAll(',', '').trim()) ?? 0;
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

String storeCoverUrl(Map<String, dynamic> book) {
  final raw = '${book['cover_url'] ?? book['coverUrl'] ?? ''}'.trim();
  if (raw.isNotEmpty) return raw;
  if (_isFountainBook(book)) return fountainBookCoverUrl;
  return '';
}

String storeFormatLabel(Map<String, dynamic> book, StoreStrings s) {
  final f = '${book['format'] ?? ''}'.toLowerCase();
  if (f == 'both' || f.contains('both')) return s.formatBoth;
  if (f.contains('pdf')) return s.formatPdf;
  if (f.contains('print') || f.contains('physical') || f.contains('paper')) {
    return s.formatPrint;
  }
  return s.formatDigital;
}

class StoreStrings {
  const StoreStrings({
    required this.headline,
    required this.intro,
    required this.empty,
    required this.loadFailed,
    required this.retry,
    required this.untitled,
    required this.negotiable,
    required this.author,
    required this.translator,
    required this.pages,
    required this.format,
    required this.formatPdf,
    required this.formatPrint,
    required this.formatDigital,
    required this.formatBoth,
    required this.previewTitle,
    required this.previewHint,
    required this.orderTitle,
    required this.orderHint,
    required this.orderSubmit,
    required this.searchHint,
    required this.allFormats,
    required this.sort,
    required this.sortFeatured,
    required this.sortTitle,
    required this.sortAuthor,
    required this.sortPriceAsc,
    required this.sortPriceDesc,
    required this.backToShelf,
    required this.noResults,
    required this.clearFilters,
    required this.booksCount,
  });

  final String headline;
  final String intro;
  final String empty;
  final String loadFailed;
  final String retry;
  final String untitled;
  final String negotiable;
  final String author;
  final String translator;
  final String pages;
  final String format;
  final String formatPdf;
  final String formatPrint;
  final String formatDigital;
  final String formatBoth;
  final String previewTitle;
  final String previewHint;
  final String orderTitle;
  final String orderHint;
  final String orderSubmit;
  final String searchHint;
  final String allFormats;
  final String sort;
  final String sortFeatured;
  final String sortTitle;
  final String sortAuthor;
  final String sortPriceAsc;
  final String sortPriceDesc;
  final String backToShelf;
  final String noResults;
  final String clearFilters;
  final String booksCount;

  static StoreStrings of(BuildContext context) {
    final lang = context.watch<SettingsProvider>().languageCode;
    return switch (lang) {
      'en' => const StoreStrings(
          headline: 'Book store',
          intro: 'Translated tarot books from the TarotDesk team.',
          empty: 'No books are on the shelf yet.',
          loadFailed: 'Could not load the book store.',
          retry: 'Retry',
          untitled: 'Untitled',
          negotiable: 'Price on request',
          author: 'Author',
          translator: 'Translator',
          pages: 'pages',
          format: 'Format',
          formatPdf: 'PDF edition',
          formatPrint: 'Printed book',
          formatDigital: 'Digital edition',
          formatBoth: 'Digital + printed',
          previewTitle: 'Foreword and sample pages',
          previewHint: 'Tap a page to view it larger.',
          orderTitle: 'Order this book',
          orderHint:
              'One form only: leave your contact and request; you can attach a file in any format.',
          orderSubmit: 'Send order request',
          searchHint: 'Search by title, author, translator...',
          allFormats: 'All formats',
          sort: 'Sort',
          sortFeatured: 'Featured',
          sortTitle: 'Title A-Z',
          sortAuthor: 'Author A-Z',
          sortPriceAsc: 'Price low to high',
          sortPriceDesc: 'Price high to low',
          backToShelf: 'Back to shelf',
          noResults: 'No book matches your search or filter.',
          clearFilters: 'Clear search and filters',
          booksCount: 'book(s) on the shelf',
        ),
      'zh' => const StoreStrings(
          headline: '书店',
          intro: 'TarotDesk 团队翻译的塔罗书籍。',
          empty: '书架上还没有书。',
          loadFailed: '无法加载书店。',
          retry: '重试',
          untitled: '无标题',
          negotiable: '价格面议',
          author: '作者',
          translator: '译者',
          pages: '页',
          format: '格式',
          formatPdf: 'PDF 版',
          formatPrint: '纸质书',
          formatDigital: '电子版',
          formatBoth: '电子版 + 纸质书',
          previewTitle: '前言与样页',
          previewHint: '点按页面放大查看。',
          orderTitle: '订购本书',
          orderHint: '只用一个表单：留下联系方式和需求，可附任意格式文件。',
          orderSubmit: '发送订购请求',
          searchHint: '按书名、作者、译者搜索...',
          allFormats: '全部格式',
          sort: '排序',
          sortFeatured: '精选',
          sortTitle: '书名 A-Z',
          sortAuthor: '作者 A-Z',
          sortPriceAsc: '价格从低到高',
          sortPriceDesc: '价格从高到低',
          backToShelf: '返回书架',
          noResults: '没有符合搜索或筛选的书。',
          clearFilters: '清除搜索与筛选',
          booksCount: '本书在架',
        ),
      _ => const StoreStrings(
          headline: 'Cửa hàng sách',
          intro: 'Sách tarot đã dịch của đội TarotDesk.',
          empty: 'Kệ sách chưa có cuốn nào.',
          loadFailed: 'Không tải được cửa hàng sách.',
          retry: 'Thử lại',
          untitled: 'Chưa có tên',
          negotiable: 'Giá liên hệ',
          author: 'Tác giả',
          translator: 'Dịch giả',
          pages: 'trang',
          format: 'Định dạng',
          formatPdf: 'Bản PDF',
          formatPrint: 'Sách in vật lý',
          formatDigital: 'Bản số',
          formatBoth: 'Bản số + sách in',
          previewTitle: 'Lời nói đầu và trang mẫu',
          previewHint: 'Ấn vào trang để xem lớn.',
          orderTitle: 'Đặt yêu cầu mua sách',
          orderHint:
              'Chỉ một khung: để lại liên hệ và yêu cầu, có thể đính kèm file mọi định dạng.',
          orderSubmit: 'Gửi yêu cầu đặt sách',
          searchHint: 'Tìm theo tên sách, tác giả, dịch giả...',
          allFormats: 'Tất cả định dạng',
          sort: 'Sắp xếp',
          sortFeatured: 'Nổi bật',
          sortTitle: 'Tên A-Z',
          sortAuthor: 'Tác giả A-Z',
          sortPriceAsc: 'Giá thấp đến cao',
          sortPriceDesc: 'Giá cao đến thấp',
          backToShelf: 'Quay lại kệ sách',
          noResults: 'Không có cuốn nào khớp tìm kiếm hoặc bộ lọc.',
          clearFilters: 'Xóa tìm kiếm và bộ lọc',
          booksCount: 'cuốn trên kệ',
        ),
    };
  }
}
