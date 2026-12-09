import "package:flutter/material.dart";

import "../widgets/simple_request_form.dart";

/// Dịch sách tarot / Thiết kế sách tarot vật lý.
/// Mỗi tab chỉ có 1 khung nhập yêu cầu + nút up file + nút Gửi.
class BookServiceScreen extends StatelessWidget {
  const BookServiceScreen({super.key, this.initialRequestType = "translation"});

  final String initialRequestType;

  @override
  Widget build(BuildContext context) {
    final initialIndex = initialRequestType == "physical_design" ? 1 : 0;
    return DefaultTabController(
      length: 2,
      initialIndex: initialIndex,
      child: Scaffold(
        appBar: AppBar(
          title: const Text("Sách tarot"),
          bottom: const TabBar(
            tabs: [
              Tab(icon: Icon(Icons.translate), text: "Dịch sách tarot"),
              Tab(
                icon: Icon(Icons.menu_book_outlined),
                text: "Thiết kế sách tarot vật lý",
              ),
            ],
          ),
        ),
        body: const TabBarView(
          children: [
            _ServiceTab(
              title: "Dịch sách tarot",
              description: "Ghi mọi thứ vào một khung: tên sách tarot, ngôn ngữ gốc, ngôn ngữ muốn dịch, yêu cầu cụ thể và cách liên hệ. Có file sách thì up kèm.",
              form: SimpleRequestForm(
                requestType: "translation",
                placeholder: "Ví dụ: Dịch cuốn The Fountain Tarot guidebook từ tiếng Anh sang tiếng Việt. Tôi là … , liên hệ Zalo/email … . Mong muốn …",
              ),
            ),
            _ServiceTab(
              title: "Thiết kế sách tarot vật lý",
              description: "Ghi mọi thứ vào một khung: tên sách tarot, khổ sách, số trang, in màu/đen trắng, loại bìa, số lượng, hạn mong muốn và cách liên hệ. Có file bản thảo/bìa thì up kèm.",
              form: SimpleRequestForm(
                requestType: "physical_design",
                placeholder: "Ví dụ: Thiết kế sách tarot … khổ A5, khoảng … trang, in màu, bìa cứng, số lượng … cuốn, cần trước … . Tôi là … , liên hệ …",
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ServiceTab extends StatelessWidget {
  const _ServiceTab({
    required this.title,
    required this.description,
    required this.form,
  });

  final String title;
  final String description;
  final Widget form;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(title, style: theme.textTheme.headlineSmall),
              const SizedBox(height: 8),
              Text(
                description,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 18),
              form,
            ],
          ),
        ),
      ),
    );
  }
}
