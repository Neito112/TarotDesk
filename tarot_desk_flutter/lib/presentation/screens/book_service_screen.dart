import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../data/datasources/tarotdesk_api_service.dart';
import '../../logic/auth_provider.dart';
import '../../logic/settings_provider.dart';

class BookServiceScreen extends StatefulWidget {
  const BookServiceScreen({super.key, this.initialRequestType = 'translation'});

  /// 'translation' (dịch sách) hoặc 'physical_design' (thiết kế sách vật lý).
  final String initialRequestType;

  @override
  State<BookServiceScreen> createState() => _BookServiceScreenState();
}

class _BookServiceScreenState extends State<BookServiceScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _contactController = TextEditingController();
  final _bookTitleController = TextEditingController();
  final _authorController = TextEditingController();
  final _fileUrlController = TextEditingController();
  final _sourceLanguageController = TextEditingController();
  final _targetLanguageController = TextEditingController();
  final _pageCountController = TextEditingController();
  final _quantityController = TextEditingController();
  final _deadlineController = TextEditingController();
  final _noteController = TextEditingController();

  String _requestType = 'translation';
  String _bookSize = 'A5';
  String _printColor = 'color';
  String _coverType = 'soft';
  bool _rightsConfirmed = false;
  bool _rightsError = false;
  bool _sending = false;

  bool get _isTranslation => _requestType == 'translation';

  @override
  void initState() {
    super.initState();
    _requestType = widget.initialRequestType == 'physical_design'
        ? 'physical_design'
        : 'translation';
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
    _bookTitleController.dispose();
    _authorController.dispose();
    _fileUrlController.dispose();
    _sourceLanguageController.dispose();
    _targetLanguageController.dispose();
    _pageCountController.dispose();
    _quantityController.dispose();
    _deadlineController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  String? _required(SettingsProvider settings, String? value) {
    if (value == null || value.trim().isEmpty) {
      return settings.tr('bookService.required');
    }
    return null;
  }

  String? _optionalNumber(SettingsProvider settings, String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return null;
    final number = int.tryParse(text);
    if (number == null || number <= 0) {
      return settings.tr('bookService.invalidNumber');
    }
    return null;
  }

  int? _parseOptionalInt(TextEditingController controller) {
    final text = controller.text.trim();
    return text.isEmpty ? null : int.tryParse(text);
  }

  String? _optionalText(TextEditingController controller) {
    final text = controller.text.trim();
    return text.isEmpty ? null : text;
  }

  Future<void> _submit(SettingsProvider settings) async {
    if (_sending) return;
    setState(() => _rightsError = !_rightsConfirmed);
    if (!(_formKey.currentState?.validate() ?? false) || !_rightsConfirmed) {
      return;
    }
    setState(() => _sending = true);
    try {
      final auth = context.read<AuthProvider>();
      final result = await TarotdeskApiService().createBookServiceRequest(
        sessionToken: auth.sessionToken,
        body: {
          'request_type': _requestType,
          'customer_name': _nameController.text.trim(),
          'contact': _contactController.text.trim(),
          'book_title': _bookTitleController.text.trim(),
          'author': _optionalText(_authorController),
          'source_language': _isTranslation
              ? _sourceLanguageController.text.trim()
              : null,
          'target_language': _isTranslation
              ? _targetLanguageController.text.trim()
              : null,
          'file_url': _optionalText(_fileUrlController),
          'book_size': _isTranslation ? null : _bookSize,
          'page_count':
              _isTranslation ? null : _parseOptionalInt(_pageCountController),
          'print_color': _isTranslation ? null : _printColor,
          'cover_type': _isTranslation ? null : _coverType,
          'quantity':
              _isTranslation ? null : _parseOptionalInt(_quantityController),
          'deadline': _isTranslation ? null : _optionalText(_deadlineController),
          'note': _optionalText(_noteController),
          'rights_confirmed': true,
        },
      );
      if (!mounted) return;
      final id = result['id']?.toString() ?? '';
      final shortId = id.length > 8 ? id.substring(0, 8) : id;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(settings.tr('bookService.success')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (shortId.isNotEmpty)
                Text('${settings.tr('bookService.requestCode')}: $shortId'),
              const SizedBox(height: 8),
              Text(settings.tr('bookService.successQuote')),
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
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(settings.tr('bookService.error'))),
      );
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Widget _field({
    required TextEditingController controller,
    required String label,
    String? hint,
    bool required = false,
    TextInputType? keyboardType,
    List<TextInputFormatter>? inputFormatters,
    int maxLines = 1,
    String? Function(String?)? validator,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: TextFormField(
        controller: controller,
        keyboardType: keyboardType,
        inputFormatters: inputFormatters,
        maxLines: maxLines,
        decoration: InputDecoration(
          labelText: required ? '$label *' : label,
          hintText: hint,
          border: const OutlineInputBorder(),
        ),
        validator: validator,
      ),
    );
  }

  Widget _dropdown({
    required String label,
    required String value,
    required List<DropdownMenuItem<String>> items,
    required ValueChanged<String?> onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: DropdownButtonFormField<String>(dropdownColor: context.read<SettingsProvider>().currentThemeData.backgroundColor,
        initialValue: value,
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
        ),
        items: items,
        onChanged: onChanged,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final theme = settings.currentThemeData;
    String tr(String key) => settings.tr(key);

    return Scaffold(
      backgroundColor: theme.backgroundColor,
      appBar: AppBar(
        title: Text(tr('bookService.title')),
        backgroundColor: theme.backgroundColor,
        foregroundColor: theme.primaryColor,
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SegmentedButton<String>(
                      segments: [
                        ButtonSegment(
                          value: 'translation',
                          icon: const Icon(Icons.translate),
                          label: Text(tr('bookService.translation')),
                        ),
                        ButtonSegment(
                          value: 'physical_design',
                          icon: const Icon(Icons.menu_book),
                          label: Text(tr('bookService.physicalDesign')),
                        ),
                      ],
                      selected: {_requestType},
                      onSelectionChanged: (selection) {
                        setState(() => _requestType = selection.first);
                      },
                    ),
                    const SizedBox(height: 20),
                    _field(
                      controller: _nameController,
                      label: tr('bookService.name'),
                      required: true,
                      validator: (value) => _required(settings, value),
                    ),
                    _field(
                      controller: _contactController,
                      label: tr('bookService.contact'),
                      required: true,
                      keyboardType: TextInputType.emailAddress,
                      validator: (value) => _required(settings, value),
                    ),
                    _field(
                      controller: _bookTitleController,
                      label: tr('bookService.bookTitle'),
                      required: true,
                      validator: (value) => _required(settings, value),
                    ),
                    _field(
                      controller: _authorController,
                      label: tr('bookService.author'),
                    ),
                    if (_isTranslation) ...[
                      _field(
                        controller: _sourceLanguageController,
                        label: tr('bookService.sourceLanguage'),
                        required: true,
                        validator: (value) => _required(settings, value),
                      ),
                      _field(
                        controller: _targetLanguageController,
                        label: tr('bookService.targetLanguage'),
                        required: true,
                        validator: (value) => _required(settings, value),
                      ),
                    ],
                    _field(
                      controller: _fileUrlController,
                      label: tr('bookService.fileUrl'),
                      hint: tr('bookService.fileUrlHint'),
                      required: _isTranslation,
                      keyboardType: TextInputType.url,
                      validator: _isTranslation
                          ? (value) => _required(settings, value)
                          : null,
                    ),
                    if (!_isTranslation) ...[
                      _dropdown(
                        label: tr('bookService.bookSize'),
                        value: _bookSize,
                        items: [
                          const DropdownMenuItem(value: 'A7', child: Text('A7')),
                          const DropdownMenuItem(value: 'A6', child: Text('A6')),
                          const DropdownMenuItem(value: 'A5', child: Text('A5')),
                          DropdownMenuItem(
                            value: 'other',
                            child: Text(tr('bookService.otherSize')),
                          ),
                        ],
                        onChanged: (value) {
                          if (value != null) setState(() => _bookSize = value);
                        },
                      ),
                      _field(
                        controller: _pageCountController,
                        label: tr('bookService.pageCount'),
                        keyboardType: TextInputType.number,
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                        validator: (value) => _optionalNumber(settings, value),
                      ),
                      _dropdown(
                        label: tr('bookService.printColor'),
                        value: _printColor,
                        items: [
                          DropdownMenuItem(
                            value: 'color',
                            child: Text(tr('bookService.color')),
                          ),
                          DropdownMenuItem(
                            value: 'black_white',
                            child: Text(tr('bookService.blackWhite')),
                          ),
                        ],
                        onChanged: (value) {
                          if (value != null) setState(() => _printColor = value);
                        },
                      ),
                      _dropdown(
                        label: tr('bookService.coverType'),
                        value: _coverType,
                        items: [
                          DropdownMenuItem(
                            value: 'soft',
                            child: Text(tr('bookService.softCover')),
                          ),
                          DropdownMenuItem(
                            value: 'hard',
                            child: Text(tr('bookService.hardCover')),
                          ),
                        ],
                        onChanged: (value) {
                          if (value != null) setState(() => _coverType = value);
                        },
                      ),
                      _field(
                        controller: _quantityController,
                        label: tr('bookService.quantity'),
                        keyboardType: TextInputType.number,
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                        validator: (value) => _optionalNumber(settings, value),
                      ),
                      _field(
                        controller: _deadlineController,
                        label: tr('bookService.deadline'),
                        hint: 'YYYY-MM-DD',
                      ),
                    ],
                    _field(
                      controller: _noteController,
                      label: tr('bookService.note'),
                      maxLines: 3,
                    ),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      value: _rightsConfirmed,
                      onChanged: (value) {
                        setState(() {
                          _rightsConfirmed = value ?? false;
                          if (_rightsConfirmed) _rightsError = false;
                        });
                      },
                      title: Text(tr('bookService.rights')),
                      subtitle: _rightsError
                          ? Text(
                              tr('bookService.required'),
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.error,
                              ),
                            )
                          : null,
                    ),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: _sending ? null : () => _submit(settings),
                      icon: _sending
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.send),
                      label: Text(
                        _sending
                            ? tr('bookService.sending')
                            : tr('bookService.submit'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
