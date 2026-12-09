import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/datasources/tarotdesk_api_service.dart';
import '../../logic/auth_provider.dart';

/// Form yêu cầu tối giản dùng cho cả 3 màn sách tarot:
/// đúng 1 khung nhập + 1 nút up file (không bắt buộc) + nút Gửi.
class SimpleRequestForm extends StatefulWidget {
  const SimpleRequestForm({
    super.key,
    required this.requestType,
    required this.placeholder,
    this.bookId,
    this.submitLabel = 'Gửi yêu cầu',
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
  static const _extensions = [
    'pdf',
    'epub',
    'docx',
    'zip',
    'jpg',
    'jpeg',
    'png',
    'webp',
  ];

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
    if (bytes < 1024) return "$bytes B";
    if (bytes < 1024 * 1024) {
      return "${(bytes / 1024).toStringAsFixed(1)} KB";
    }
    return "${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB";
  }

  Future<void> _pickFile() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: _extensions,
        withData: true,
      );
      if (result == null || result.files.isEmpty) return;
      final file = result.files.single;
      final ext = (file.extension ?? "").toLowerCase();
      if (!_extensions.contains(ext)) {
        setState(
          () => _error =
              "Loại file chưa hỗ trợ. Hãy chọn PDF, EPUB, DOCX, ZIP hoặc ảnh.",
        );
        return;
      }
      if (file.size > _maxBytes) {
        setState(() => _error = "File quá lớn (tối đa 25 MB).");
        return;
      }
      if (file.bytes == null) {
        setState(() => _error = "Không đọc được file đã chọn.");
        return;
      }
      setState(() {
        _file = file;
        _bytes = file.bytes;
        _error = null;
      });
    } catch (_) {
      if (mounted) {
        setState(() => _error = "Không mở được trình chọn file.");
      }
    }
  }

  Future<void> _submit() async {
    final message = _controller.text.trim();
    if (message.isEmpty) {
      setState(() => _error = "Hãy ghi yêu cầu vào khung nhập.");
      return;
    }
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final auth = context.read<AuthProvider>();
      final user = auth.user;
      final account = user == null
          ? ""
          : "\n\n[Tài khoản đã đăng nhập: ${user.name} <${user.email}>]";
      await TarotdeskApiService().createSimpleRequest(
        requestType: widget.requestType,
        message: "$message$account",
        bookId: widget.bookId,
        fileName: _file?.name,
        fileBytes: _bytes,
        sessionToken: auth.sessionToken,
      );
      if (!mounted) return;
      setState(() {
        _sent = true;
        _sending = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _error = "Gửi chưa được: $e";
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final auth = context.watch<AuthProvider>();
    if (_sent) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Icon(Icons.check_circle_outline, size: 48, color: scheme.primary),
          const SizedBox(height: 12),
          Text(
            "Đã gửi yêu cầu. Đội TarotDesk sẽ liên hệ lại sớm.",
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: 16),
          OutlinedButton(
            onPressed: () => setState(() {
              _sent = false;
              _controller.clear();
              _file = null;
              _bytes = null;
            }),
            child: const Text("Gửi yêu cầu khác"),
          ),
        ],
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _controller,
          minLines: 6,
          maxLines: 10,
          textInputAction: TextInputAction.newline,
          decoration: InputDecoration(
            hintText: widget.placeholder,
            alignLabelWithHint: true,
            filled: true,
            fillColor: scheme.surfaceContainerHighest.withValues(alpha: 0.45),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: scheme.outlineVariant),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: scheme.primary, width: 1.6),
            ),
            contentPadding: const EdgeInsets.all(16),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          auth.user != null
              ? "Đã tự kèm tài khoản ${auth.user!.name} <${auth.user!.email}> vào yêu cầu."
              : "Chưa đăng nhập — nhớ ghi tên và cách liên hệ (Zalo/email/SĐT) trong khung trên.",
          style: theme.textTheme.bodySmall?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 12),
        if (_file == null)
          OutlinedButton.icon(
            onPressed: _sending ? null : _pickFile,
            icon: const Icon(Icons.upload_file_outlined),
            label: const Text(
              "Up file đính kèm (không bắt buộc, tối đa 25 MB)",
            ),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          )
        else
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest.withValues(alpha: 0.45),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: scheme.outlineVariant),
            ),
            child: Row(
              children: [
                Icon(Icons.attach_file, color: scheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    "${_file!.name} · ${_formatSize(_file!.size)}",
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                IconButton(
                  tooltip: "Bỏ file",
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
          ),
        if (_error != null) ...[
          const SizedBox(height: 10),
          Text(
            _error!,
            style: TextStyle(color: scheme.error, fontWeight: FontWeight.w600),
          ),
        ],
        const SizedBox(height: 14),
        FilledButton.icon(
          onPressed: _sending ? null : _submit,
          icon: _sending
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.send_outlined),
          label: Text(_sending ? "Đang gửi…" : widget.submitLabel),
          style: FilledButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 16),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
        ),
      ],
    );
  }
}
