import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/datasources/tarotdesk_api_service.dart';
import '../../logic/auth_provider.dart';

/// Form yêu cầu tối giản dùng chung cho 3 dịch vụ sách tarot:
/// đúng 1 khung nội dung yêu cầu + 1 nút up file + nút Gửi.
/// File nhận mọi định dạng, chỉ giới hạn dung lượng 25MB.
/// Khách không cần đăng nhập; nếu đã đăng nhập thì tự đính kèm
/// tên + email vào cuối nội dung gửi lên để Admin liên hệ lại.
class SimpleRequestForm extends StatefulWidget {
  const SimpleRequestForm({
    super.key,
    required this.requestType,
    required this.placeholder,
    this.bookId,
    this.submitLabel = 'Gửi',
    this.sentTitle = 'Đã gửi yêu cầu',
    this.sentBody = 'Cảm ơn bạn! Đội TarotDesk sẽ liên hệ lại sớm nhất có thể.',
    this.closeLabel = 'Đóng',
  });

  /// 'translation' | 'physical_design' | 'store_order'
  final String requestType;
  final String placeholder;
  final String? bookId;
  final String submitLabel;
  final String sentTitle;
  final String sentBody;
  final String closeLabel;

  @override
  State<SimpleRequestForm> createState() => _SimpleRequestFormState();
}

class _SimpleRequestFormState extends State<SimpleRequestForm> {
  static const _maxBytes = 25 * 1024 * 1024;

  final _messageController = TextEditingController();
  PlatformFile? _file;
  bool _sending = false;
  bool _sent = false;
  String? _error;

  @override
  void dispose() {
    _messageController.dispose();
    super.dispose();
  }

  String _formatSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  Future<void> _pickFile() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.any,
      withData: true,
    );
    if (result == null || result.files.isEmpty) return;
    final file = result.files.single;
    if (file.size > _maxBytes) {
      setState(() {
        _error = 'File quá lớn: ${_formatSize(file.size)} (tối đa 25MB). '
            'Hãy chọn file nhỏ hơn.';
        _file = null;
      });
      return;
    }
    setState(() {
      _file = file;
      _error = null;
    });
  }

  Future<void> _submit() async {
    final message = _messageController.text.trim();
    if (message.isEmpty && _file == null) {
      setState(
        () => _error = 'Hãy ghi nội dung yêu cầu hoặc đính kèm file.',
      );
      return;
    }
    final auth = context.read<AuthProvider>();
    final user = auth.user;
    final contact = user == null
        ? ''
        : '\n\n---\nKhách đã đăng nhập: ${user.name} (${user.email})';
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await TarotdeskApiService().createSimpleRequest(
        requestType: widget.requestType,
        message: '${message.isEmpty ? '(Chỉ đính kèm file)' : message}$contact',
        bookId: widget.bookId,
        fileName: _file?.name,
        fileBytes: _file?.bytes,
        sessionToken: auth.sessionToken,
      );
      if (!mounted) return;
      setState(() {
        _sending = false;
        _sent = true;
      });
    } on TarotdeskApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _error = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _error = 'Chưa gửi được. Kiểm tra kết nối rồi bấm Gửi lại.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (_sent) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Icon(
            Icons.check_circle_outline,
            size: 56,
            color: theme.colorScheme.primary,
          ),
          const SizedBox(height: 12),
          Text(
            widget.sentTitle,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          Text(widget.sentBody, textAlign: TextAlign.center, softWrap: true),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () => Navigator.of(context).maybePop(),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
            ),
            child: Text(widget.closeLabel),
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _messageController,
          minLines: 5,
          maxLines: 9,
          textInputAction: TextInputAction.newline,
          decoration: InputDecoration(
            hintText: widget.placeholder,
            alignLabelWithHint: true,
            border: const OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        OutlinedButton(
          onPressed: _sending ? null : _pickFile,
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(52),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          ),
          child: const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.attach_file),
              SizedBox(width: 8),
              Flexible(
                child: Text(
                  'Up file đính kèm (mọi định dạng, tối đa 25MB)',
                  textAlign: TextAlign.center,
                  softWrap: true,
                ),
              ),
            ],
          ),
        ),
        if (_file != null) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              const Icon(Icons.insert_drive_file_outlined, size: 22),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${_file!.name} · ${_formatSize(_file!.size)}',
                  softWrap: true,
                ),
              ),
              IconButton(
                tooltip: 'Bỏ file',
                constraints: const BoxConstraints.tightFor(
                  width: 48,
                  height: 48,
                ),
                onPressed: _sending ? null : () => setState(() => _file = null),
                icon: const Icon(Icons.close),
              ),
            ],
          ),
        ],
        if (_error != null) ...[
          const SizedBox(height: 10),
          Text(
            _error!,
            style: TextStyle(color: theme.colorScheme.error),
            softWrap: true,
          ),
        ],
        const SizedBox(height: 16),
        FilledButton(
          onPressed: _sending ? null : _submit,
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(52),
          ),
          child: _sending
              ? const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2.5),
                )
              : Text(widget.submitLabel),
        ),
      ],
    );
  }
}
