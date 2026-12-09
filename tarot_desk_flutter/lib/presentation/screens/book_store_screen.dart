import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/datasources/tarotdesk_api_service.dart';
import '../../logic/auth_provider.dart';
import '../../logic/settings_provider.dart'; import 'book_service_screen.dart';

/// Nhãn cửa hàng sách dịch — 5 ngôn ngữ (vi/en/zh/ko/ja).
/// Để tại đây thay vì localization.dart để tránh sửa file chuỗi lớn;
/// vẫn theo đúng ngôn ngữ giao diện hiện tại của [SettingsProvider].
class StoreStrings {
  static const Map<String, Map<String, String>> _values = {
    'store.title': {
      'vi': 'Cửa hàng sách dịch',
      'en': 'Translated book store',
      'zh': '译书商店',
      'ko': '번역 도서 상점',
      'ja': '翻訳書籍ストア',
    },
    'store.negotiable': {
      'vi': 'Giá thương lượng',
      'en': 'Price negotiable',
      'zh': '价格面议',
      'ko': '가격 협의',
      'ja': '価格応相談',
    },
    'store.author': {
      'vi': 'Tác giả', 'en': 'Author', 'zh': '作者', 'ko': '저자', 'ja': '著者',
    },
    'store.translator': {
      'vi': 'Dịch giả', 'en': 'Translator', 'zh': '译者', 'ko': '번역자', 'ja': '翻訳者',
    },
    'store.format': {
      'vi': 'Định dạng', 'en': 'Format', 'zh': '形式', 'ko': '형식', 'ja': '形式',
    },
    'store.formatPhysical': {'vi': 'Sách vật lý', 'en': 'Physical book', 'zh': '实体书', 'ko': '실물 도서', 'ja': '紙の本'}, 'store.formatEbook': {'vi': 'Sách điện tử', 'en': 'Ebook', 'zh': '电子书', 'ko': '전자책', 'ja': '電子書籍'}, 'store.formatBoth': {'vi': 'Sách vật lý + điện tử', 'en': 'Physical + ebook', 'zh': '实体书+电子书', 'ko': '실물+전자책', 'ja': '紙+電子'}, 'store.stock': {
      'vi': 'Tồn kho', 'en': 'In stock', 'zh': '库存', 'ko': '재고', 'ja': '在庫',
    },
    'store.preview': {
      'vi': 'Xem thử', 'en': 'Preview', 'zh': '试读', 'ko': '미리보기', 'ja': '試し読み',
    },
    'store.order': {
      'vi': 'Đặt yêu cầu', 'en': 'Place request', 'zh': '提交订购', 'ko': '주문 요청', 'ja': '注文リクエスト',
    },
    'store.empty': {
      'vi': 'Chưa có sách nào trong cửa hàng.',
      'en': 'No books in the store yet.',
      'zh': '商店暂无书籍。',
      'ko': '상점에 아직 도서가 없습니다.',
      'ja': 'ストアにまだ書籍がありません。',
    },
    'store.address': {
      'vi': 'Địa chỉ nhận sách',
      'en': 'Delivery address',
      'zh': '收货地址',
      'ko': '배송 주소',
      'ja': '配送先住所',
    },
    'store.orderSent': {
      'vi': 'Đã gửi yêu cầu đặt sách',
      'en': 'Book request sent',
      'zh': '订购请求已发送',
      'ko': '주문 요청이 전송되었습니다',
      'ja': '注文リクエストを送信しました',
    },
    'store.orderCode': {
      'vi': 'Mã đơn', 'en': 'Order code', 'zh': '订单编号', 'ko': '주문 코드', 'ja': '注文コード',
    },
    'store.contactNote': {
      'vi': 'Chúng tôi sẽ liên hệ để thỏa thuận giá và giao sách. Bạn chưa cần thanh toán ngay.',
      'en': 'We will contact you to agree the price and delivery. No payment is due now.',
      'zh': '我们会联系您协商价格与交付，现在无需付款。',
      'ko': '가격과 배송을 협의하기 위해 연락드리겠습니다. 지금 결제할 필요는 없습니다.',
      'ja': '価格と配送についてご連絡します。今すぐのお支払いは不要です。',
    },
    'store.retry': {
      'vi': 'Thử lại', 'en': 'Retry', 'zh': '重试', 'ko': '다시 시도', 'ja': '再試行',
    },
    'store.hidden': {
      'vi': 'Đang ẩn', 'en': 'Hidden', 'zh': '已隐藏', 'ko': '숨김', 'ja': '非表示',
    },
    'store.visible': {
      'vi': 'Đang hiện', 'en': 'Visible', 'zh': '显示中', 'ko': '표시 중', 'ja': '表示中',
    },
    'store.addBook': {
      'vi': 'Thêm sách', 'en': 'Add book', 'zh': '添加书籍', 'ko': '도서 추가', 'ja': '書籍を追加',
    },
    'store.editBook': {
      'vi': 'Sửa sách', 'en': 'Edit book', 'zh': '编辑书籍', 'ko': '도서 편집', 'ja': '書籍を編集',
    },
    'store.coverUrl': {
      'vi': 'Link ảnh bìa', 'en': 'Cover image URL', 'zh': '封面图片链接', 'ko': '표지 이미지 URL', 'ja': '表紙画像URL',
    },
    'store.previewUrl': {
      'vi': 'Link xem thử', 'en': 'Preview URL', 'zh': '试读链接', 'ko': '미리보기 URL', 'ja': '試し読みURL',
    },
    'store.description': {
      'vi': 'Mô tả', 'en': 'Description', 'zh': '简介', 'ko': '설명', 'ja': '説明',
    },
    'store.price': {
      'vi': 'Giá (VNĐ, 0 = thương lượng)',
      'en': 'Price (VND, 0 = negotiable)',
      'zh': '价格（越南盾，0=面议）',
      'ko': '가격(VND, 0=협의)',
      'ja': '価格（VND、0=応相談）',
    },
    'store.orders': {
      'vi': 'Đơn đặt sách', 'en': 'Book orders', 'zh': '图书订单', 'ko': '도서 주문', 'ja': '書籍注文',
    },
    'store.noOrders': {
      'vi': 'Chưa có đơn nào.',
      'en': 'No orders yet.',
      'zh': '暂无订单。',
      'ko': '아직 주문이 없습니다.',
      'ja': '注文はまだありません。',
    },
    'store.save': {
      'vi': 'Lưu', 'en': 'Save', 'zh': '保存', 'ko': '저장', 'ja': '保存',
    },
  };

  static String of(SettingsProvider settings, String key) {
    final entry = _values[key];
    if (entry == null) return key;
    return entry[settings.language.code] ?? entry['vi'] ?? key;
  }
}

/// Đọc field chuỗi đầu tiên có giá trị trong [keys] (backend có thể
/// dùng vài tên field tương đương).
String storeField(Map<String, dynamic> item, List<String> keys) {
  for (final key in keys) {
    final value = item[key];
    if (value != null && value.toString().trim().isNotEmpty) {
      return value.toString().trim();
    }
  }
  return '';
}

int storeNumber(Map<String, dynamic> item, List<String> keys) {
  for (final key in keys) {
    final value = item[key];
    if (value is num) return value.toInt();
    final parsed = int.tryParse(value?.toString().trim() ?? '');
    if (parsed != null) return parsed;
  }
  return 0;
}

bool storeVisible(Map<String, dynamic> book) {
  for (final key in ['visible', 'is_visible', 'active', 'is_active']) {
    final value = book[key];
    if (value is bool) return value;
    if (value is num) return value != 0;
    final text = value?.toString().toLowerCase();
    if (text == 'true' || text == '1') return true;
    if (text == 'false' || text == '0') return false;
  }
  final status = storeField(book, ['status']).toLowerCase();
  if (status == 'hidden' || status == 'inactive' || status == 'draft') {
    return false;
  }
  return true;
}

bool storeIsPhysical(Map<String, dynamic> book) {
  final format =
      storeField(book, ['format', 'book_format', 'type']).toLowerCase();
  if (format.isEmpty) return true;
  return format.contains('physical') ||
      format.contains('print') ||
      format.contains('paper') ||
      format.contains('vật lý') ||
      format.contains('vat ly');
}

String storePriceLabel(SettingsProvider settings, Map<String, dynamic> book) {
  final price = storeNumber(book, ['price_vnd', 'price']);
  if (price <= 0) return StoreStrings.of(settings, 'store.negotiable');
  final digits = price.toString();
  final buffer = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buffer.write('.');
    buffer.write(digits[i]);
  }
  return '$buffer ₫';
}

/// Cửa hàng sách dịch: bìa / tác giả / dịch giả / định dạng / giá
/// (0 = giá thương lượng) / tồn kho / xem thử / đặt yêu cầu.
/// Khách đặt yêu cầu rồi được liên hệ thỏa thuận — không thanh toán ngay.
class BookStoreScreen extends StatefulWidget {
  const BookStoreScreen({super.key});

  @override
  State<BookStoreScreen> createState() => _BookStoreScreenState();
}

class _BookStoreScreenState extends State<BookStoreScreen> { Widget _emptyStore(BuildContext context, SettingsProvider settings, dynamic theme) => Center(child: Padding(padding: const EdgeInsets.all(24), child: Column(mainAxisSize: MainAxisSize.min, children: [Text(StoreStrings.of(settings, 'store.empty'), textAlign: TextAlign.center, style: TextStyle(color: theme.secondaryTextColor)), const SizedBox(height: 16), Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [OutlinedButton.icon(onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const BookServiceScreen(initialRequestType: 'translation'))), icon: const Icon(Icons.translate), label: Text(settings.tr('bookService.translation'))), OutlinedButton.icon(onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const BookServiceScreen(initialRequestType: 'physical_design'))), icon: const Icon(Icons.menu_book), label: Text(settings.tr('bookService.physicalDesign')))])])));
  late Future<List<Map<String, dynamic>>> _booksFuture;

  @override
  void initState() {
    super.initState();
    _booksFuture = _load();
  }

  Future<List<Map<String, dynamic>>> _load() {
    final token = context.read<AuthProvider>().sessionToken;
    return TarotdeskApiService().listStoreBooks(token);
  }

  void _reload() => setState(() => _booksFuture = _load());

  Future<void> _openPreview(String url) async {
    final uri = Uri.tryParse(url);
    if (uri != null) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  Future<void> _order(Map<String, dynamic> book) async {
    final sent = await showDialog<bool>(
      context: context,
      builder: (_) => _StoreOrderDialog(book: book),
    );
    if (sent == true && mounted) _reload();
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final theme = settings.currentThemeData;
    String tr(String key) => StoreStrings.of(settings, key);
    return Scaffold(
      backgroundColor: theme.backgroundColor,
      appBar: AppBar(
        title: Text(tr('store.title')),
        backgroundColor: theme.backgroundColor,
        foregroundColor: theme.primaryColor,
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: FutureBuilder<List<Map<String, dynamic>>>(
              future: _booksFuture,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  return Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          settings.tr('bookService.error'),
                          style: TextStyle(color: theme.textColor),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 12),
                        OutlinedButton(
                          onPressed: _reload,
                          child: Text(tr('store.retry')),
                        ),
                      ],
                    ),
                  );
                }
                final books = (snapshot.data ?? const [])
                    .where(storeVisible)
                    .toList();
                if (books.isEmpty) return _emptyStore(context, settings, theme); 
                return LayoutBuilder(
                  builder: (context, constraints) {
                    final columns = constraints.maxWidth >= 720
                        ? 3
                        : constraints.maxWidth >= 460
                            ? 2
                            : 1;
                    return GridView.builder(
                      padding: const EdgeInsets.all(16),
                      gridDelegate:
                          SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: columns,
                        crossAxisSpacing: 14,
                        mainAxisSpacing: 14,
                        childAspectRatio: columns == 1 ? 1.45 : 0.62,
                      ),
                      itemCount: books.length,
                      itemBuilder: (context, index) =>
                          _bookCard(settings, books[index]),
                    );
                  },
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _bookCard(SettingsProvider settings, Map<String, dynamic> book) {
    final theme = settings.currentThemeData;
    String tr(String key) => StoreStrings.of(settings, key);
    final cover = storeField(book, ['cover_url', 'cover', 'image_url']);
    final preview = storeField(book, ['preview_url', 'sample_url', 'preview']);
    final author = storeField(book, ['author']);
    final translator = storeField(book, ['translator']);
    final format = storeField(book, ['format', 'book_format', 'type']);
    final description = storeField(book, ['description']);
    final stock = storeNumber(book, ['stock', 'inventory', 'quantity']);
    return Card(
      color: theme.cardBackgroundColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: theme.glassBorderColor),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: cover.isEmpty
                ? ColoredBox(
                    color: theme.backgroundColor,
                    child: Icon(Icons.menu_book,
                        size: 56, color: theme.primaryColor),
                  )
                : Image.network(
                    cover,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => ColoredBox(
                      color: theme.backgroundColor,
                      child: Icon(Icons.menu_book,
                          size: 56, color: theme.primaryColor),
                    ),
                  ),
          ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  storeField(book, ['title', 'name', 'book_title']),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: theme.textColor,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                if (author.isNotEmpty)
                  Text('${tr('store.author')}: $author',
                      style: TextStyle(color: theme.secondaryTextColor)),
                if (translator.isNotEmpty)
                  Text('${tr('store.translator')}: $translator',
                      style: TextStyle(color: theme.secondaryTextColor)),
                if (format.isNotEmpty)
                  Text('${tr('store.format')}: ${format.toLowerCase() == 'physical' ? tr('store.formatPhysical') : (format.toLowerCase() == 'ebook' || format.toLowerCase() == 'pdf') ? tr('store.formatEbook') : format.toLowerCase() == 'both' ? tr('store.formatBoth') : format}',
                      style: TextStyle(color: theme.secondaryTextColor)),
                Text('${tr('store.stock')}: $stock',
                    style: TextStyle(color: theme.secondaryTextColor)),
                if (description.isNotEmpty)
                  Text(
                    description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: theme.secondaryTextColor),
                  ),
                const SizedBox(height: 6),
                Text(
                  storePriceLabel(settings, book),
                  style: TextStyle(
                    color: theme.primaryColor,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (preview.isNotEmpty)
                      OutlinedButton.icon(
                        onPressed: () => _openPreview(preview),
                        icon: const Icon(Icons.visibility, size: 18),
                        label: Text(tr('store.preview')),
                      ),
                    FilledButton.icon(
                      onPressed: () => _order(book),
                      icon: const Icon(Icons.shopping_bag, size: 18),
                      label: Text(tr('store.order')),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StoreOrderDialog extends StatefulWidget {
  const _StoreOrderDialog({required this.book});

  final Map<String, dynamic> book;

  @override
  State<_StoreOrderDialog> createState() => _StoreOrderDialogState();
}

class _StoreOrderDialogState extends State<_StoreOrderDialog> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _contactController = TextEditingController();
  final _quantityController = TextEditingController(text: '1');
  final _addressController = TextEditingController();
  final _noteController = TextEditingController();
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    final user = context.read<AuthProvider>().user;
    if (user != null) {
      _nameController.text = user.name;
      _contactController.text = user.email;
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _contactController.dispose();
    _quantityController.dispose();
    _addressController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _submit(SettingsProvider settings) async {
    if (_sending || !(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _sending = true);
    try {
      final auth = context.read<AuthProvider>();
      final bookId = storeField(widget.book, ['id', 'book_id']);
      final result = await TarotdeskApiService().createStoreOrder(
        sessionToken: auth.sessionToken,
        body: {
          'book_id': int.tryParse(bookId) ?? bookId,
          'book_title':
              storeField(widget.book, ['title', 'name', 'book_title']),
          'customer_name': _nameController.text.trim(),
          
          
          'contact': _contactController.text.trim(), 'customer_contact': _contactController.text.trim(), 'customer_phone': _contactController.text.trim(), 'customer_email': _contactController.text.trim(), 'contact_phone': _contactController.text.trim(), 'contact_email': _contactController.text.trim(), 'phone': _contactController.text.trim(), 'email': _contactController.text.trim(), 'buyer_name': _nameController.text.trim(), 'recipient_name': _nameController.text.trim(), 'customer_address': _addressController.text.trim(), 'delivery_address': _addressController.text.trim(), 'items': [{'book_id': int.tryParse(bookId) ?? bookId, 'quantity': int.tryParse(_quantityController.text.trim()) ?? 1}],
          
          
          'quantity': int.tryParse(_quantityController.text.trim()) ?? 1, 'qty': int.tryParse(_quantityController.text.trim()) ?? 1, 'amount': int.tryParse(_quantityController.text.trim()) ?? 1, 'bookId': bookId, 'customerName': _nameController.text.trim(), 'shippingAddress': _addressController.text.trim(), 'format': storeField(widget.book, ['format']), 'price_vnd': int.tryParse(storeField(widget.book, ['price_vnd', 'price'])) ?? 0, 'unit_price_vnd': int.tryParse(storeField(widget.book, ['price_vnd', 'price'])) ?? 0, 'total_price_vnd': (int.tryParse(storeField(widget.book, ['price_vnd', 'price'])) ?? 0) * (int.tryParse(_quantityController.text.trim()) ?? 1), 'currency': 'VND', 'customer': {'name': _nameController.text.trim(), 'contact': _contactController.text.trim(), 'phone': _contactController.text.trim(), 'email': _contactController.text.trim(), 'address': _addressController.text.trim()},
          'address': _addressController.text.trim(),
          'shipping_address': _addressController.text.trim(),
          'note': _noteController.text.trim(),
        },
      );
      if (!mounted) return;
      final id = storeField(result, ['id', 'order_id', 'code']);
      final shortId = id;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(StoreStrings.of(settings, 'store.orderSent')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (shortId.isNotEmpty)
                Text(
                    '${StoreStrings.of(settings, 'store.orderCode')}: $shortId'),
              const SizedBox(height: 8),
              Text(StoreStrings.of(settings, 'store.contactNote')),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(settings.tr('common.close')),
            ),
          ],
        ),
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${settings.tr('bookService.error')}: $e')),
      );
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    String tr(String key) => StoreStrings.of(settings, key);
    final physical = storeIsPhysical(widget.book);
    String? required(String? value) =>
        (value == null || value.trim().isEmpty)
            ? settings.tr('bookService.required')
            : null;
    Widget field(
      TextEditingController controller,
      String label, {
      bool isRequired = false,
      TextInputType? keyboardType,
      List<TextInputFormatter>? formatters,
      int maxLines = 1,
      String? Function(String?)? validator,
    }) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextFormField(
          controller: controller,
          keyboardType: keyboardType,
          inputFormatters: formatters,
          maxLines: maxLines,
          decoration: InputDecoration(
            labelText: isRequired ? '$label *' : label,
            border: const OutlineInputBorder(),
          ),
          validator: validator,
        ),
      );
    }

    return AlertDialog(
      backgroundColor: settings.currentThemeData.backgroundColor,
      title: Text(
        '${tr('store.order')} — '
        '${storeField(widget.book, ['title', 'name', 'book_title'])}',
      ),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  storePriceLabel(settings, widget.book),
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                field(_nameController, settings.tr('bookService.name'),
                    isRequired: true, validator: required),
                field(_contactController, settings.tr('bookService.contact'),
                    isRequired: true,
                    keyboardType: TextInputType.emailAddress,
                    validator: required),
                field(
                  _quantityController,
                  settings.tr('bookService.quantity'),
                  isRequired: true,
                  keyboardType: TextInputType.number,
                  formatters: [FilteringTextInputFormatter.digitsOnly],
                  validator: (value) {
                    final number = int.tryParse(value?.trim() ?? '');
                    return (number == null || number <= 0)
                        ? settings.tr('bookService.invalidNumber')
                        : null;
                  },
                ),
                field(
                  _addressController,
                  tr('store.address'),
                  isRequired: physical,
                  validator: physical ? required : null,
                ),
                field(_noteController, settings.tr('bookService.note'),
                    maxLines: 3),
                Text(tr('store.contactNote')),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _sending ? null : () => Navigator.of(context).pop(),
          child: Text(settings.tr('common.cancel')),
        ),
        FilledButton.icon(
          onPressed: _sending ? null : () => _submit(settings),
          icon: _sending
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.send),
          label: Text(_sending
              ? settings.tr('bookService.sending')
              : tr('store.order')),
        ),
      ],
    );
  }
}
