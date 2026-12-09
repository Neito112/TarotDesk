import 'package:flutter/material.dart';

import '../widgets/simple_request_form.dart';

/// Một dịch vụ sách tarot: chỉ gồm tiêu đề, 1 khung nội dung yêu cầu,
/// 1 nút up file và nút Gửi. Không tab phụ, không chip, không mô tả dài.
class BookServiceScreen extends StatelessWidget {
  const BookServiceScreen({super.key, this.initialRequestType = 'translation'});

  final String initialRequestType;

  @override
  Widget build(BuildContext context) {
    final physical = initialRequestType == 'physical_design';
    final title = physical ? 'Thiết kế sách tarot vật lý' : 'Dịch sách tarot';
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: SimpleRequestForm(
                requestType: physical ? 'physical_design' : 'translation',
                placeholder: physical
                    ? 'Ghi nội dung yêu cầu thiết kế sách tarot vật lý của bạn…'
                    : 'Ghi nội dung yêu cầu dịch sách tarot của bạn…',
              ),
            ),
          ),
        ),
      ),
    );
  }
}
