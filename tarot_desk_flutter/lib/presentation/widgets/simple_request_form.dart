import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/datasources/tarotdesk_api_service.dart';
import '../../logic/auth_provider.dart';

/// Form yêu cầu tối giản dùng cho cả 3 dịch vụ sách tarot:
/// đúng 1 khung nội dung + 1 nút up file + nút Gửi.
/// File nhận mọi định dạng, chỉ giới hạn dung lượng 25MB.
class SimpleRequestForm extends StatefulWidget {
  const SimpleRequestForm({
    super.key,
    required this.requestType,
    required this.placeholder,
    this.bookId,
    this.submitLabel = 'Gửi',
  });

  /// translation | physical_design | store_order
  final String requestType;
  final String placeholder;
  final String? bookId;
  final String submitLabel;

  @override
  State<SimpleRequestForm> createState() => _SimpleRequestFormState();
}

class _SimpleRequestFormState extends State<SimpleRequestForm> {
  static const _maxBytes = 25 * 1024 * 1024;

  final _controller = TextEditingController();
  PlatformFile? _file;
  Uint8List? _bytes;
  String? _error;
  bool _sending = false;
  bool _sent = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  String _formatSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  Future<void> _pick() async {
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
        _bytes = null;
      });
      return;
    }
    setState(() {
      _file = file;
      _bytes = file.bytes;
      _error = null;
    });
  }

  Future<void> _submit() async {
    var content = _controller.text.trim();
    if (content.isEmpty && _file == null) {
      setState(() => _error = 'Hãy ghi nội dung yêu cầu hoặc đính kèm file.');
      return;
    }
    if (content.isEmpty) content = '(Chỉ đính kèm file)';
    final auth = context.read<AuthProvider>();
    final account = auth.isLoggedIn && auth.user != null
        ? ' [Tài khoản: ${auth.user!.username} '
            '(${auth.user!.roleLabelVi})]'
        : '';
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await TarotDeskApiService.instance.submitSimpleRequest(
        requestType: widget.requestType,
        content: '$content$account',
        bookId: widget.bookId,
        fileName: _file?.name,
        fileBytes: _bytes,
      );
      if (!mounted) return;
      setState(() {
        _sending = false;
        _sent = true;
      });
    } catch (e) {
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
            'Đã gửi yêu cầu',
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () => Navigator.of(context).maybePop(),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
            ),
            child: const Text('Đóng'),
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _controller,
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
          onPressed: _sending ? null : _pick,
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
                onPressed: _sending
                    ? null
                    : () => setState(() {
                          _file = null;
                          _bytes = null;
                        }),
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
