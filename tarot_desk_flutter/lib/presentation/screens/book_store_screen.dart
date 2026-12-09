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
    'The Star',
    'https://neito112.github.io/TarotDesk/images/fountain-preview-the-star.jpg',
  ),
];

/// Cửa hàng sách tarot đã dịch: bìa thật lớn, thông tin + giá thương lượng,
/// dải xem trước trang sách thật, 1 nút Đặt yêu cầu mở form tối giản.
/// Không chip/nhãn phụ chồng chéo; điện thoại xếp 1 cột, desktop cân giữa.
class BookStoreScreen extends StatefulWidget {
  const BookStoreScreen({super.key});

  @override
  State<BookStoreScreen> createState() => _BookStoreScreenState();
}

class _BookStoreScreenState extends State<BookStoreScreen> {
  late Future<List<Map<String, dynamic>>> _future;
  String? _openBookId;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<Map<String, dynamic>>> _load() {
    final token = context.read<AuthProvider>().sessionToken;
    return TarotdeskApiService().listStoreBooks(token ?? '');
  }

  void _retry() => setState(() => _future = _load());

  bool _isFountain(Map<String, dynamic> book) =>
      '${book['title'] ?? ''}'.toLowerCase().contains('fountain');

  String _coverFor(Map<String, dynamic> book) {
    // Cuốn Fountain luôn ưu tiên bìa thật bản đội soạn, kể cả khi cover_url
    // trong D1 còn trống hoặc đang trỏ ảnh cũ (lá Fool).
    if (_isFountain(book)) return fountainBookCoverUrl;
    return '${book['cover_url'] ?? ''}'.trim();
  }

  void _openPreview(List<_PreviewPage> pages, int initialIndex) {
    var index = initialIndex;
    final controller = PageController(initialPage: initialIndex);
    showDialog<void>(
      context: context,
      builder: (dialogContext) {
        final size = MediaQuery.sizeOf(dialogContext);
        final theme = Theme.of(dialogContext);
        return Dialog(
          backgroundColor: theme.colorScheme.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          clipBehavior: Clip.antiAlias,
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 24,
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: StatefulBuilder(
              builder: (context, setDialogState) {
                return Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 8, 12),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              pages[index].label,
                              style: theme.textTheme.titleMedium,
                              softWrap: true,
                            ),
                          ),
                          IconButton(
                            tooltip: 'Đóng',
                            constraints: const BoxConstraints.tightFor(
                              width: 48,
                              height: 48,
                            ),
                            onPressed: () => Navigator.of(context).pop(),
                            icon: const Icon(Icons.close),
                          ),
                        ],
                      ),
                      SizedBox(
                        height: math.min(640, size.height * 0.66),
                        child: PageView.builder(
                          controller: controller,
                          itemCount: pages.length,
                          onPageChanged: (i) =>
                              setDialogState(() => index = i),
                          itemBuilder: (context, i) => InteractiveViewer(
                            maxScale: 4,
                            child: Image.network(
                              pages[i].url,
                              fit: BoxFit.contain,
                              errorBuilder: (context, error, stack) =>
                                  const Center(
                                child: Icon(
                                  Icons.broken_image_outlined,
                                  size: 56,
                                ),
                              ),
                              loadingBuilder: (context, child, progress) =>
                                  progress == null
                                      ? child
                                      : const Center(
                                          child: CircularProgressIndicator(),
                                        ),
                            ),
                          ),
                        ),
                      ),
                      Row(
                        children: [
                          IconButton(
                            tooltip: 'Trang trước',
                            constraints: const BoxConstraints.tightFor(
                              width: 48,
                              height: 48,
                            ),
                            onPressed: index == 0
                                ? null
                                : () => controller.previousPage(
                                      duration:
                                          const Duration(milliseconds: 250),
                                      curve: Curves.easeOut,
                                    ),
                            icon: const Icon(Icons.chevron_left),
                          ),
                          Expanded(
                            child: Text(
                              '${index + 1}/${pages.length} · ${pages[index].label}',
                              textAlign: TextAlign.center,
                              softWrap: true,
                            ),
                          ),
                          IconButton(
                            tooltip: 'Trang sau',
                            constraints: const BoxConstraints.tightFor(
                              width: 48,
                              height: 48,
                            ),
                            onPressed: index >= pages.length - 1
                                ? null
                                : () => controller.nextPage(
                                      duration:
                                          const Duration(milliseconds: 250),
                                      curve: Curves.easeOut,
                                    ),
                            icon: const Icon(Icons.chevron_right),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        );
      },
    ).whenComplete(controller.dispose);
  }

  Widget _coverImage(
    BuildContext context,
    Map<String, dynamic> book,
    double width,
  ) {
    final cover = _coverFor(book);
    final theme = Theme.of(context);
    return InkWell(
      onTap: cover.isEmpty
          ? null
          : () => _openPreview(
                _isFountain(book)
                    ? _fountainPreviewPages
                    : [_PreviewPage('Bìa sách', cover)],
                0,
              ),
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        width: width,
        child: AspectRatio(
          aspectRatio: 0.72,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Container(
              color: theme.colorScheme.surfaceContainerHighest,
              child: cover.isEmpty
                  ? const Center(
                      child: Icon(Icons.menu_book_outlined, size: 64),
                    )
                  : Image.network(
                      cover,
                      fit: BoxFit.contain,
                      width: double.infinity,
                      height: double.infinity,
                      errorBuilder: (context, error, stack) => const Center(
                        child: Icon(Icons.menu_book_outlined, size: 64),
                      ),
                      loadingBuilder: (context, child, progress) =>
                          progress == null
                              ? child
                              : const Center(
                                  child: CircularProgressIndicator(),
                                ),
                    ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _previewStrip(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Xem trước sách', style: theme.textTheme.titleSmall),
        const SizedBox(height: 8),
        SizedBox(
          height: 140,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: _fountainPreviewPages.length,
            separatorBuilder: (context, i) => const SizedBox(width: 12),
            itemBuilder: (context, i) {
              final page = _fountainPreviewPages[i];
              return SizedBox(
                width: 92,
                child: InkWell(
                  onTap: () => _openPreview(_fountainPreviewPages, i),
                  borderRadius: BorderRadius.circular(10),
                  child: Column(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: Container(
                          width: 76,
                          height: 106,
                          color: theme.colorScheme.surfaceContainerHighest,
                          child: Image.network(
                            page.url,
                            fit: BoxFit.contain,
                            width: 76,
                            height: 106,
                            errorBuilder: (context, error, stack) =>
                                const Center(
                              child: Icon(Icons.broken_image_outlined),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        page.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _bookCard(
    BuildContext context,
    SettingsProvider settings,
    Map<String, dynamic> book,
  ) {
    final theme = Theme.of(context);
    final id = '${book['id'] ?? ''}';
    final open = _openBookId == id;
    final title = '${book['title'] ?? ''}';
    final author = '${book['author'] ?? ''}'.trim();
    final translator = '${book['translator'] ?? ''}'.trim();
    final description = '${book['description'] ?? ''}'.trim();
    final formatLabel = storeFormatLabel(settings, book);
    String t(String key) => StoreStrings.of(settings, key);
    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w700,
          ),
          softWrap: true,
        ),
        if (author.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text('${t('store.author')}: $author', softWrap: true),
        ],
        if (translator.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text('${t('store.translator')}: $translator', softWrap: true),
        ],
        const SizedBox(height: 10),
        Text(
          storePriceLabel(settings, book),
          style: theme.textTheme.titleMedium?.copyWith(
            color: theme.colorScheme.primary,
            fontWeight: FontWeight.w700,
          ),
          softWrap: true,
        ),
        if (formatLabel.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(formatLabel, softWrap: true),
        ],
        if (description.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(description, softWrap: true),
        ],
      ],
    );
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final narrow = constraints.maxWidth < 560;
            final coverWidth =
                narrow ? math.min(230.0, constraints.maxWidth) : 210.0;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (narrow) ...[
                  Center(child: _coverImage(context, book, coverWidth)),
                  const SizedBox(height: 16),
                  details,
                ] else
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _coverImage(context, book, coverWidth),
                      const SizedBox(width: 20),
                      Expanded(child: details),
                    ],
                  ),
                if (_isFountain(book)) ...[
                  const SizedBox(height: 16),
                  _previewStrip(context),
                ],
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () =>
                      setState(() => _openBookId = open ? null : id),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                  ),
                  child: Text(open ? 'Thu gọn' : t('store.orderButton')),
                ),
                if (open) ...[
                  const SizedBox(height: 16),
                  SimpleRequestForm(
                    requestType: 'store_order',
                    bookId: id.isEmpty ? null : id,
                    placeholder: t('store.orderPlaceholder'),
                    submitLabel: t('store.sendOrder'),
                    sentTitle: t('store.sentTitle'),
                    sentBody: t('store.sentBody'),
                    closeLabel: t('store.close'),
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    String t(String key) => StoreStrings.of(settings, key);
    return Scaffold(
      appBar: AppBar(
        title: Text(
          t('store.title'),
          style: const TextStyle(fontSize: 17),
          softWrap: true,
        ),
      ),
      body: SafeArea(
        child: FutureBuilder<List<Map<String, dynamic>>>(
          future: _future,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        t('store.loadError'),
                        textAlign: TextAlign.center,
                        softWrap: true,
                      ),
                      const SizedBox(height: 16),
                      FilledButton(
                        onPressed: _retry,
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(52),
                        ),
                        child: Text(t('store.retry')),
                      ),
                    ],
                  ),
                ),
              );
            }
            final books = snapshot.data ?? const [];
            if (books.isEmpty) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(t('store.empty'), textAlign: TextAlign.center),
                ),
              );
            }
            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 880),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final raw in books)
                        _bookCard(
                          context,
                          settings,
                          Map<String, dynamic>.from(raw as Map),
                        ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Chuỗi hiển thị shop + form theo ngôn ngữ. Dùng chung cho Admin.
class StoreStrings {
  const StoreStrings._();

  static const _vi = <String, String>{
    'store.title': 'Cửa hàng sách tarot đã dịch',
    'store.headline': 'Sách tarot do TarotDesk dịch',
    'store.intro':
        'Xem các bản dịch bên dưới và đặt yêu cầu. Giá thương lượng; để lại yêu cầu, đội sẽ liên hệ lại với bạn.',
    'store.orderButton': 'Đặt yêu cầu',
    'store.orderPlaceholder': 'Ghi yêu cầu đặt sách của bạn…',
    'store.sendOrder': 'Gửi',
    'store.sentTitle': 'Đã gửi yêu cầu',
    'store.sentBody': 'Đội đã nhận yêu cầu và sẽ liên hệ lại sớm.',
    'store.close': 'Đóng',
    'store.empty': 'Chưa có sách nào trong cửa hàng.',
    'store.loadError': 'Chưa tải được danh sách sách. Kiểm tra kết nối rồi thử lại.',
    'store.retry': 'Thử lại',
    'store.negotiable': 'Giá thương lượng',
    'store.author': 'Tác giả',
    'store.translator': 'Dịch giả',
    'store.addBook': 'Thêm sách',
    'store.editBook': 'Sửa sách',
    'store.deleteBook': 'Xóa sách',
    'store.bookTitle': 'Tên sách',
    'store.format': 'Định dạng',
    'store.price': 'Giá (VNĐ, 0 = thương lượng)',
    'store.stock': 'Tồn kho',
    'store.coverUrl': 'Link ảnh bìa',
    'store.previewUrl': 'Link xem trước',
    'store.description': 'Mô tả',
    'store.visible': 'Đang hiển thị',
    'store.hidden': 'Đang ẩn',
    'store.save': 'Lưu',
    'store.cancel': 'Hủy',
    'store.orders': 'Đơn đặt sách',
    'store.noOrders': 'Chưa có đơn đặt sách nào.',
  };

  static const _en = <String, String>{
    'store.title': 'Translated tarot book store',
    'store.headline': 'Tarot books translated by TarotDesk',
    'store.intro':
        'Browse the translated editions below and place a request. Prices are negotiable; leave your request and we will get back to you.',
    'store.orderButton': 'Place a request',
    'store.orderPlaceholder': 'Write your book request here…',
    'store.sendOrder': 'Send',
    'store.sentTitle': 'Request sent',
    'store.sentBody': 'We received your request and will contact you soon.',
    'store.close': 'Close',
    'store.empty': 'No books in the store yet.',
    'store.loadError': 'Could not load the book list.',
    'store.retry': 'Retry',
    'store.negotiable': 'Negotiable price',
    'store.author': 'Author',
    'store.translator': 'Translator',
  };

  static const _zh = <String, String>{
    'store.title': '已译塔罗书店',
    'store.headline': 'TarotDesk 翻译的塔罗书籍',
    'store.intro': '浏览下方译本并提交需求。价格可商议，留下需求后我们会联系你。',
    'store.orderButton': '提交需求',
    'store.orderPlaceholder': '写下你的购书需求…',
    'store.sendOrder': '发送',
    'store.sentTitle': '需求已发送',
    'store.sentBody': '我们已收到你的需求，会尽快联系你。',
    'store.close': '关闭',
    'store.empty': '书店暂无书籍。',
    'store.loadError': '无法加载书籍列表。',
    'store.retry': '重试',
    'store.negotiable': '价格可商议',
    'store.author': '作者',
    'store.translator': '译者',
  };

  static String of(SettingsProvider settings, String key) {
    final table = switch (settings.language) {
      'en' => _en,
      'zh' => _zh,
      _ => _vi,
    };
    return table[key] ?? _vi[key] ?? key;
  }
}

/// Lấy trường chữ đầu tiên không trống theo danh sách khóa.
String storeField(Map<String, dynamic> book, List<String> keys) {
  for (final key in keys) {
    final value = book[key];
    if (value != null && value.toString().trim().isNotEmpty) {
      return value.toString().trim();
    }
  }
  return '';
}

/// Lấy số nguyên đầu tiên đọc được theo danh sách khóa.
int storeNumber(Map<String, dynamic> book, List<String> keys) {
  for (final key in keys) {
    final value = book[key];
    if (value is num) return value.toInt();
    final parsed = int.tryParse(value?.toString() ?? '');
    if (parsed != null) return parsed;
  }
  return 0;
}

/// Sách có đang hiển thị trong cửa hàng không.
bool storeVisible(Map<String, dynamic> book) {
  final value = book['visible'] ?? book['is_visible'] ?? book['published'];
  if (value is bool) return value;
  if (value is num) return value != 0;
  final text = value?.toString().toLowerCase();
  return text != 'false' && text != '0';
}

/// Định dạng giá dùng chung cho Admin.
String formatStorePrice(Object? value) {
  final number = value is num ? value : num.tryParse(value?.toString() ?? '') ?? 0;
  if (number <= 0) return 'Giá thương lượng';
  final text = number.toInt().toString().replaceAllMapped(
        RegExp(r'(\d)(?=(\d{3})+$)'),
        (m) => m[1].toString() + '.',
      );
  return text + 'đ';
}

/// Nhãn giá: ưu tiên price_label, không có thì price_vnd/price,
/// cả hai trống thì giá thương lượng.
String storePriceLabel(SettingsProvider settings, Map<String, dynamic> book) {
  final label = storeField(book, ['price_label']);
  if (label.isNotEmpty) return label;
  final price = storeNumber(book, ['price_vnd', 'price']);
  if (price <= 0) return StoreStrings.of(settings, 'store.negotiable');
  return formatStorePrice(price);
}

/// Nhãn định dạng sách dùng chung cho Admin.
String storeFormatLabel(SettingsProvider settings, Map<String, dynamic> book) {
  final label = storeField(book, ['format_label']);
  if (label.isNotEmpty) return label;
  final format = storeField(book, ['format']).toLowerCase();
  switch (format) {
    case 'pdf':
      return 'Bản PDF';
    case 'physical':
    case 'print':
    case 'paperback':
    case 'hardcover':
      return 'Sách in vật lý';
    case 'both':
      return 'Bản số + sách in';
    case 'ebook':
    case 'digital':
      return 'Bản số';
    default:
      return format.isEmpty ? 'Bản số' : format;
  }
}
