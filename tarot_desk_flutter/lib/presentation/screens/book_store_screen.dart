import "package:flutter/material.dart";
import "package:provider/provider.dart";

import '../../logic/auth_provider.dart';
import '../../logic/settings_provider.dart';

import "../../data/datasources/tarotdesk_api_service.dart";
import "../widgets/simple_request_form.dart";

/// Kệ sách tarot đã được đội TarotDesk dịch.
/// Đặt yêu cầu = 1 khung nhập + nút up file + nút Gửi.
class BookStoreScreen extends StatefulWidget {
  const BookStoreScreen({super.key});

  @override
  State<BookStoreScreen> createState() => _BookStoreScreenState();
}

class _BookStoreScreenState extends State<BookStoreScreen> {
  late Future<List<Map<String, dynamic>>> _booksFuture;
  String? _openBookId;

  @override
  void initState() {
    super.initState();
    _booksFuture = _loadBooks();
  }

  Future<List<Map<String, dynamic>>> _loadBooks() {
    final token = context.read<AuthProvider>().sessionToken ?? "";
    return TarotdeskApiService().listStoreBooks(token);
  }

  void _reload() {
    setState(() {
      _booksFuture = _loadBooks();
    });
  }

  String _coverFor(Map<String, dynamic> book) {
    final cover = "${book["cover_url"] ?? ""}".trim();
    if (cover.isNotEmpty) return cover;
    final title = "${book["title"] ?? ""}".toLowerCase();
    if (title.contains("fountain")) {
      return "https://tarotdesk-oauth.thewolverineking.workers.dev/img?u=https%3A%2F%2Ftarotfans.com%2Fwp-content%2Fthemes%2Ftarotfans-orica-child%2Fassets%2Fimages%2Ffountain-tarot-cards%2F01-the-fool.webp";
    }
    return "";
  }

  String _priceLabel(Map<String, dynamic> book) {
    final price = book["price_vnd"];
    final value = price is num ? price : num.tryParse("$price") ?? 0;
    if (value <= 0) return "Giá thương lượng";
    final text = value.toInt().toString().replaceAllMapped(
      RegExp(r"(\d)(?=(\d{3})+$)"),
      (m) => "${m[1]}.",
    );
    return "$text đ";
  }

  String _formatLabel(Object? format) {
    switch ("$format") {
      case "both":
        return "Bản điện tử + sách vật lý";
      case "physical":
        return "Sách vật lý";
      case "ebook":
        return "Bản điện tử";
      default:
        return "Sách tarot đã dịch";
    }
  }

  Widget _bookCard(BuildContext context, Map<String, dynamic> book) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final id = "${book["id"] ?? ""}";
    final cover = _coverFor(book);
    final open = _openBookId == id;
    return Card(
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LayoutBuilder(
              builder: (context, constraints) {
                final narrow = constraints.maxWidth < 560;
                final coverWidget = ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: cover.isEmpty
                      ? Container(
                          width: 150,
                          height: 220,
                          color: scheme.surfaceContainerHighest,
                          child: Icon(
                            Icons.menu_book_outlined,
                            size: 56,
                            color: scheme.primary,
                          ),
                        )
                      : Image.network(
                          cover,
                          width: 150,
                          height: 220,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => Container(
                            width: 150,
                            height: 220,
                            color: scheme.surfaceContainerHighest,
                            child: Icon(
                              Icons.menu_book_outlined,
                              size: 56,
                              color: scheme.primary,
                            ),
                          ),
                        ),
                );
                final details = Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "${book["title"] ?? "Sách tarot đã dịch"}",
                      style: theme.textTheme.titleLarge,
                    ),
                    const SizedBox(height: 6),
                    if ("${book["author"] ?? ""}".isNotEmpty)
                      Text(
                        "Tác giả: ${book["author"]}",
                        style: theme.textTheme.bodyMedium,
                      ),
                    if ("${book["translator"] ?? ""}".isNotEmpty)
                      Text(
                        "Dịch: ${book["translator"]}",
                        style: theme.textTheme.bodyMedium,
                      ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        Chip(
                          avatar: const Icon(Icons.sell_outlined, size: 18),
                          label: Text(_priceLabel(book)),
                        ),
                        Chip(
                          avatar: const Icon(
                            Icons.library_books_outlined,
                            size: 18,
                          ),
                          label: Text(_formatLabel(book["format"])),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      "${book["description"] ?? ""}",
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                        height: 1.45,
                      ),
                    ),
                  ],
                );
                if (narrow) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Center(child: coverWidget),
                      const SizedBox(height: 16),
                      details,
                    ],
                  );
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    coverWidget,
                    const SizedBox(width: 20),
                    Expanded(child: details),
                  ],
                );
              },
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: () => setState(() {
                _openBookId = open ? null : id;
              }),
              icon: Icon(open ? Icons.expand_less : Icons.edit_note_outlined),
              label: Text(open ? "Thu gọn" : "Đặt yêu cầu"),
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 15),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
            if (open) ...[
              const SizedBox(height: 16),
              SimpleRequestForm(
                key: ValueKey("store-$id"),
                requestType: "store_order",
                bookId: id,
                submitLabel: "Gửi yêu cầu đặt sách",
                placeholder:
                    "Ví dụ: Tôi muốn đặt cuốn ${book["title"] ?? "sách tarot này"}, bản điện tử/sách vật lý, số lượng … . Tôi là … , liên hệ Zalo/email/SĐT … , địa chỉ nhận sách (nếu sách vật lý) …",
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text("Cửa hàng sách tarot đã dịch")),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: _booksFuture,
        builder: (context, snapshot) {
          return SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 880),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      "Kệ sách tarot đã dịch",
                      style: theme.textTheme.headlineSmall,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      "Những cuốn sách tarot đội TarotDesk đã dịch. Chọn cuốn bạn muốn, bấm Đặt yêu cầu rồi ghi mọi thứ vào một khung — có file thì up kèm.",
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        height: 1.45,
                      ),
                    ),
                    const SizedBox(height: 20),
                    if (snapshot.connectionState == ConnectionState.waiting)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 48),
                        child: Center(child: CircularProgressIndicator()),
                      )
                    else if (snapshot.hasError)
                      Column(
                        children: [
                          Text(
                            "Chưa tải được kệ sách: ${snapshot.error}",
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 12),
                          OutlinedButton.icon(
                            onPressed: _reload,
                            icon: const Icon(Icons.refresh),
                            label: const Text("Tải lại"),
                          ),
                        ],
                      )
                    else if ((snapshot.data ?? []).isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 48),
                        child: Text(
                          "Kệ sách đang được cập nhật. Bạn vẫn có thể gửi yêu cầu dịch sách tarot ở mục Dịch sách tarot.",
                          textAlign: TextAlign.center,
                        ),
                      )
                    else
                      for (final book in snapshot.data!) ...[
                        _bookCard(context, book),
                        const SizedBox(height: 18),
                      ],
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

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
      'vi': 'Tác giả',
      'en': 'Author',
      'zh': '作者',
      'ko': '저자',
      'ja': '著者',
    },
    'store.translator': {
      'vi': 'Dịch giả',
      'en': 'Translator',
      'zh': '译者',
      'ko': '번역자',
      'ja': '翻訳者',
    },
    'store.format': {
      'vi': 'Định dạng',
      'en': 'Format',
      'zh': '形式',
      'ko': '형식',
      'ja': '形式',
    },
    'store.formatPhysical': {
      'vi': 'Sách vật lý',
      'en': 'Physical book',
      'zh': '实体书',
      'ko': '실물 도서',
      'ja': '紙の本',
    },
    'store.formatEbook': {
      'vi': 'Sách điện tử',
      'en': 'Ebook',
      'zh': '电子书',
      'ko': '전자책',
      'ja': '電子書籍',
    },
    'store.formatBoth': {
      'vi': 'Sách vật lý + điện tử',
      'en': 'Physical + ebook',
      'zh': '实体书+电子书',
      'ko': '실물+전자책',
      'ja': '紙+電子',
    },
    'store.stock': {
      'vi': 'Tồn kho',
      'en': 'In stock',
      'zh': '库存',
      'ko': '재고',
      'ja': '在庫',
    },
    'store.preview': {
      'vi': 'Xem thử',
      'en': 'Preview',
      'zh': '试读',
      'ko': '미리보기',
      'ja': '試し読み',
    },
    'store.order': {
      'vi': 'Đặt yêu cầu',
      'en': 'Place request',
      'zh': '提交订购',
      'ko': '주문 요청',
      'ja': '注文リクエスト',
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
      'vi': 'Mã đơn',
      'en': 'Order code',
      'zh': '订单编号',
      'ko': '주문 코드',
      'ja': '注文コード',
    },
    'store.contactNote': {
      'vi': 'Chúng tôi sẽ liên hệ để thỏa thuận giá và giao sách. Bạn chưa cần thanh toán ngay.',
      'en': 'We will contact you to agree the price and delivery. No payment is due now.',
      'zh': '我们会联系您协商价格与交付，现在无需付款。',
      'ko': '가격과 배송을 협의하기 위해 연락드리겠습니다. 지금 결제할 필요는 없습니다.',
      'ja': '価格と配送についてご連絡します。今すぐのお支払いは不要です。',
    },
    'store.retry': {
      'vi': 'Thử lại',
      'en': 'Retry',
      'zh': '重试',
      'ko': '다시 시도',
      'ja': '再試行',
    },
    'store.hidden': {
      'vi': 'Đang ẩn',
      'en': 'Hidden',
      'zh': '已隐藏',
      'ko': '숨김',
      'ja': '非表示',
    },
    'store.visible': {
      'vi': 'Đang hiện',
      'en': 'Visible',
      'zh': '显示中',
      'ko': '표시 중',
      'ja': '表示中',
    },
    'store.addBook': {
      'vi': 'Thêm sách',
      'en': 'Add book',
      'zh': '添加书籍',
      'ko': '도서 추가',
      'ja': '書籍を追加',
    },
    'store.editBook': {
      'vi': 'Sửa sách',
      'en': 'Edit book',
      'zh': '编辑书籍',
      'ko': '도서 편집',
      'ja': '書籍を編集',
    },
    'store.coverUrl': {
      'vi': 'Link ảnh bìa',
      'en': 'Cover image URL',
      'zh': '封面图片链接',
      'ko': '표지 이미지 URL',
      'ja': '表紙画像URL',
    },
    'store.previewUrl': {
      'vi': 'Link xem thử',
      'en': 'Preview URL',
      'zh': '试读链接',
      'ko': '미리보기 URL',
      'ja': '試し読みURL',
    },
    'store.description': {
      'vi': 'Mô tả',
      'en': 'Description',
      'zh': '简介',
      'ko': '설명',
      'ja': '説明',
    },
    'store.price': {
      'vi': 'Giá (VNĐ, 0 = thương lượng)',
      'en': 'Price (VND, 0 = negotiable)',
      'zh': '价格（越南盾，0=面议）',
      'ko': '가격(VND, 0=협의)',
      'ja': '価格（VND、0=応相談）',
    },
    'store.orders': {
      'vi': 'Đơn đặt sách',
      'en': 'Book orders',
      'zh': '图书订单',
      'ko': '도서 주문',
      'ja': '書籍注文',
    },
    'store.noOrders': {
      'vi': 'Chưa có đơn nào.',
      'en': 'No orders yet.',
      'zh': '暂无订单。',
      'ko': '아직 주문이 없습니다.',
      'ja': '注文はまだありません。',
    },
    'store.save': {
      'vi': 'Lưu',
      'en': 'Save',
      'zh': '保存',
      'ko': '저장',
      'ja': '保存',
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
  final format = storeField(book, [
    'format',
    'book_format',
    'type',
  ]).toLowerCase();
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
