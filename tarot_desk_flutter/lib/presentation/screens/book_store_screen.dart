import "package:flutter/material.dart";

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
    _booksFuture = TarotdeskApiService().listStoreBooks();
  }

  void _reload() {
    setState(() {
      _booksFuture = TarotdeskApiService().listStoreBooks();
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
