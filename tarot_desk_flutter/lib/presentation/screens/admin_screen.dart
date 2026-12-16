import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/responsive.dart';
import '../../data/datasources/tarotdesk_api_service.dart';
import '../../data/models/tarot_card.dart';
import '../../logic/auth_provider.dart';
import '../../logic/settings_provider.dart';
import '../widgets/glass_panel.dart';
import '../widgets/localized_card_text.dart';
import '../widgets/localized_content_text.dart';
import '../widgets/tarot_card_image.dart';
import 'book_store_screen.dart';

/// Admin / server management screen.
///
/// Only reachable when the logged-in Google account is the admin
/// ([AuthProvider.isAdmin]); the caller gates navigation, but a
/// non-admin who lands here anyway only sees a "not authorized"
/// message, never the management UI.
///
/// One list, served by [TarotdeskApiService] against the Worker:
/// pending deck submissions (approve / reject). Approving moves the
/// submission into the shared library directly on the Worker —
/// there is no separate move step. Each pending deck is shown as a
/// card like the library cards (§60) — cover (the deck's first
/// card, §52), name, card count + author, Approve / Reject —
/// tapping the cover opens the deck preview (cards with image +
/// name + meaning) so the admin reads the content BEFORE deciding
/// to approve or reject — never approve blind. (§48 added the
/// preview behind a "Xem trước" button; §52 replaced the button
/// with the tappable cover card.)
/// The shared library itself is NOT shown here (§60: redundant —
/// the library screen already shows it); deleting an approved
/// shared deck is done from the library (admin-only trash button
/// on the shared deck card, §60).
class AdminScreen extends StatefulWidget {
  const AdminScreen({Key? key}) : super(key: key);

  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen> {
  final TarotdeskApiService _api = TarotdeskApiService();

  Future<List<Map<String, dynamic>>>? _pendingFuture;
  Future<List<Map<String, dynamic>>>? _bookServiceFuture;
  Future<List<Map<String, dynamic>>>? _storeBooksFuture;
  Future<List<Map<String, dynamic>>>? _storeOrdersFuture;
  Future<List<Map<String, dynamic>>>? _simpleRequestsFuture;

  // Per-item busy state so one running action never disables the
  // whole screen. Keyed by submission / shared-deck id.
  final Set<String> _busyIds = {};
  bool _isRefreshing = false;

  // §50: session token the current futures were loaded with.
  // On a page reload (F5) the admin screen's initState runs BEFORE
  // the session is restored — main.dart fires restoreSession()
  // unawaited, and the GET /me validation is a network call — so
  // the first load throws "Not logged in" and the error sticks:
  // the futures are created once in initState and never recreated
  // when the session arrives. When the token changes, reload.
  String? _loadedToken;

  @override
  void initState() {
    super.initState();
    _loadedToken = context.read<AuthProvider>().sessionToken;
    _loadAll();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Fires when a watched provider changes (build already watches
    // AuthProvider). The token check makes non-auth changes
    // (e.g. language) a no-op.
    final token = context.read<AuthProvider>().sessionToken;
    if (token != _loadedToken) {
      _loadedToken = token;
      _loadAll();
    }
  }

  String _sessionToken() {
    final token = context.read<AuthProvider>().sessionToken;
    if (!context.read<AuthProvider>().isAdmin || token == null || token.isEmpty) {
      throw TarotdeskApiException('unauthorized', 'Not logged in');
    }
    return token;
  }

  void _loadAll() { if (!context.read<AuthProvider>().isAdmin) return; // cổng quyền: không phải admin thì không gọi API quản trị
    setState(() {
      // A null session token (guest) never reaches this screen as an
      // admin, but the calls below throw a readable unauthorized
      // error instead of crashing if it ever happens.
      _pendingFuture = _loadPending();
      _bookServiceFuture = _loadBookServiceRequests();
      _storeBooksFuture = _api.listStoreBooksAdmin(_sessionToken());
      _storeOrdersFuture = _api.listStoreOrders(_sessionToken());
      _simpleRequestsFuture = _api.listAdminSimpleRequests(_sessionToken());
      _simpleRequestsFuture = _api.listAdminSimpleRequests(_sessionToken());
    });
  }

  Future<List<Map<String, dynamic>>> _loadPending() async {
    return _api.listSubmissions(_sessionToken());
  }

  Future<List<Map<String, dynamic>>> _loadBookServiceRequests() async {
    return _api.listBookServiceRequests(_sessionToken());
  }

  Future<void> _updateBookServiceStatus(
    Map<String, dynamic> item,
    String? status,
  ) async {
    final id = _entryId(item);
    if (status == null || id.isEmpty) return;
    try {
      await _api.updateBookServiceRequestStatus(
        _sessionToken(),
        id: id,
        status: status,
      );
      if (!mounted) return;
      setState(() {
        _bookServiceFuture = _loadBookServiceRequests();
      });
    } catch (_) {
      if (!mounted) return;
      _showMessage(context.read<SettingsProvider>().tr('bookService.error'));
    }
  }

  void _refreshAll() => _loadAll();
  Future<void> _onManualRefresh() async {
    if (_isRefreshing) return;
    final settings = context.read<SettingsProvider>();
    setState(() => _isRefreshing = true);
    _loadAll();
    try {
      await _pendingFuture;
      if (!mounted) return;
      _showMessage(settings.tr('admin.refreshed'));
    } catch (_) {
    } finally {
      if (mounted) setState(() => _isRefreshing = false);
    }
  }

  /// Submission / shared-deck id as a string (the Worker ids may be
  /// strings or numbers; both are accepted here).
  String _entryId(Map<String, dynamic> entry) {
    final id = entry['id'];
    return id == null ? '' : id.toString();
  }

  /// Display title of a submission: the submitted deck's name, then
  /// the entry's own name/title, then the id.
  String _entryTitle(Map<String, dynamic> entry) {
    final deck = entry['deck'];
    if (deck is Map) {
      final name = deck['name'];
      if (name is String && name.isNotEmpty) return name;
    }
    for (final key in <String>['name', 'title', 'deckName']) {
      final value = entry[key];
      if (value is String && value.isNotEmpty) return value;
    }
    return _entryId(entry);
  }

  /// Who submitted it: author name, then email, then submitter id.
  String _entryAuthor(Map<String, dynamic> entry) {
    for (final key in <String>[
      'author',
      'authorName',
      'email',
      'submittedBy',
    ]) {
      final value = entry[key];
      if (value is String && value.isNotEmpty) return value;
    }
    return '';
  }

  // §51: thông báo đồng bộ với UI tổng thể — trước đây SnackBar
  // mặc định (nền xám, chữ mặc định) lạc lõng với giao diện
  // kính tối + viền vàng của app. Giờ dùng nền thẻ tối, chữ theo
  // theme, bo góc + viền vàng, nổi (floating) với lề.
  void _showMessage(String message) {
    if (!mounted) return;
    final theme = context.read<SettingsProvider>().currentThemeData;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message, style: TextStyle(color: theme.textColor)),
        backgroundColor: theme.cardBackgroundColor,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: theme.primaryColor.withOpacity(0.5),
            width: 1,
          ),
        ),
        width: 480,
      ),
    );
  }

  Future<void> _approve(Map<String, dynamic> item) async {
    final id = _entryId(item);
    if (id.isEmpty || _busyIds.contains(id)) return;
    final settings = context.read<SettingsProvider>();
    setState(() => _busyIds.add(id));
    try {
      await _api.approveSubmission(_sessionToken(), id);
      if (!mounted) return;
      _refreshAll();
      _showMessage(settings.tr('admin.approved'));
    } on TarotdeskApiException catch (e) {
      if (!mounted) return;
      _showMessage(e.message);
    } catch (e) {
      if (!mounted) return;
      _showMessage(e.toString());
    } finally {
      if (mounted) setState(() => _busyIds.remove(id));
    }
  }

  Future<void> _reject(Map<String, dynamic> item) async {
    final settings = context.read<SettingsProvider>();
    final theme = settings.currentThemeData;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.black.withOpacity(0.94),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: theme.primaryColor.withOpacity(0.5),
            width: 1,
          ),
        ),
        title: Text(
          settings.tr('admin.rejectTitle'),
          style: TextStyle(color: theme.primaryColor),
        ),
        content: Text.rich(
          TextSpan(
            children: templateWithLocalizedName(
              template: settings.tr('admin.rejectConfirm'),
              placeholder: '{title}',
              nameWidget: LocalizedDeckName.fromName(
                name: _entryTitle(item),
                style: const TextStyle(color: Colors.white, height: 1.6),
              ),
              style: const TextStyle(color: Colors.white, height: 1.6),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(settings.tr('common.cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(
              settings.tr('admin.reject'),
              style: TextStyle(color: Colors.red.shade300),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final id = _entryId(item);
    if (id.isEmpty || _busyIds.contains(id)) return;
    setState(() => _busyIds.add(id));
    try {
      await _api.rejectSubmission(_sessionToken(), id);
      if (!mounted) return;
      _refreshAll();
      _showMessage(settings.tr('admin.rejected'));
    } on TarotdeskApiException catch (e) {
      if (!mounted) return;
      _showMessage(e.message);
    } catch (e) {
      if (!mounted) return;
      _showMessage(e.toString());
    } finally {
      if (mounted) setState(() => _busyIds.remove(id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final theme = settings.currentThemeData;
    final auth = context.watch<AuthProvider>();

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: Text(settings.tr('admin.title')),
        backgroundColor: Colors.transparent,
        foregroundColor: theme.primaryColor,
        elevation: 0,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
          child: ResponsiveCenter(
            child: auth.isAdmin
                ? _buildAdminBody(context, theme, settings)
                : Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 48),
                      child: Text(
                        settings.tr('admin.notAuthorized'),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: theme.textColor,
                          fontSize: 15,
                          height: 1.6,
                        ),
                      ),
                    ),
                  ),
          ),
        ),
      ),
    );
  }

  Widget _buildAdminBody(
    BuildContext context,
    dynamic theme,
    SettingsProvider settings,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildPendingSection(context, theme, settings),
        const SizedBox(height: 24),
        _buildStoreBooksSection(context, theme, settings),
        const SizedBox(height: 24),
        _buildSimpleRequestsSection(context, theme, settings),
        _buildStoreOrdersSection(context, theme, settings),
        const SizedBox(height: 24),
        _buildBookServiceSection(context, theme, settings),
        const SizedBox(height: 24),
      ],
    );
  }

  /// Section header: title + refresh button.
  Widget _sectionHeader(
    dynamic theme,
    SettingsProvider settings,
    String title,
  ) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Text(
            title,
            style: TextStyle(
              color: theme.primaryColor,
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        IconButton(
          icon: _isRefreshing
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Icon(Icons.refresh, color: theme.primaryColor, size: 22),
          tooltip: settings.tr('admin.refresh'),
          onPressed: _isRefreshing ? null : _onManualRefresh,
        ),
      ],
    );
  }

  Widget _sectionPanel(
    dynamic theme,
    SettingsProvider settings,
    String title,
    Widget child,
  ) {
    return GlassPanel(
      backgroundColor: theme.cardBackgroundColor,
      borderColor: theme.glassBorderColor,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _sectionHeader(theme, settings, title),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }

  Widget _loadingIndicator(dynamic theme) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: CircularProgressIndicator(color: theme.primaryColor),
      ),
    );
  }

  Widget _emptyText(dynamic theme, String text) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Text(
        text,
        style: TextStyle(
          color: theme.secondaryTextColor,
          fontSize: 14,
          height: 1.6,
        ),
      ),
    );
  }

  /// Error box with the translated label, the raw error detail, and
  /// a retry button — the screen never goes blank on API failure.
  Widget _errorBox(dynamic theme, SettingsProvider settings, Object error) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          settings.tr('admin.loadError'),
          style: TextStyle(
            color: Colors.red.shade300,
            fontSize: 14,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          error.toString(),
          style: TextStyle(
            color: theme.secondaryTextColor,
            fontSize: 13,
            height: 1.5,
          ),
        ),
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            onPressed: _isRefreshing ? null : _onManualRefresh,
            icon: const Icon(Icons.refresh, size: 18),
            label: Text(settings.tr('admin.retry')),
            style: OutlinedButton.styleFrom(
              foregroundColor: theme.primaryColor,
              side: BorderSide(color: theme.primaryColor),
            ),
          ),
        ),
      ],
    );
  }

  // --- Section 1: pending deck submissions ------------------------

  String _formatBookDate(String raw) {
    final ms = int.tryParse(raw);
    if (ms == null) return raw;
    final d = DateTime.fromMillisecondsSinceEpoch(ms).toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(d.day)}/${two(d.month)}/${d.year} ${two(d.hour)}:${two(d.minute)}';
  }

  // --- Store: sách dịch + đơn đặt sách ---------------------------

  void _reloadStore() {
    setState(() {
      _storeBooksFuture = _api.listStoreBooksAdmin(_sessionToken());
      _storeOrdersFuture = _api.listStoreOrders(_sessionToken());
      _simpleRequestsFuture = _api.listAdminSimpleRequests(_sessionToken());
    });
  }

  Future<void> _editStoreBook(
    SettingsProvider settings, [
    Map<String, dynamic>? book,
  ]) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _StoreBookDialog(api: _api, book: book),
    );
    if (saved == true && mounted) _reloadStore();
  }

  Future<void> _toggleStoreBook(
    SettingsProvider settings,
    Map<String, dynamic> book,
  ) async {
    try {
      final visible = !storeVisible(book);
      await _api.upsertStoreBook(
        _sessionToken(),
        body: {
          'id':
              int.tryParse(storeField(book, ['id'])) ??
              storeField(book, ['id']),
          'title': storeField(book, ['title', 'name', 'book_title']),
          'author': storeField(book, ['author']),
          'translator': storeField(book, ['translator']),
          'format': storeField(book, ['format', 'book_format', 'type']),
          'price_vnd': storeNumber(book, ['price_vnd', 'price']),
          'stock': storeNumber(book, ['stock', 'inventory']),
          'cover_url': storeField(book, ['cover_url', 'cover']),
          'preview_url': storeField(book, ['preview_url', 'sample_url']),
          'sample_url': storeField(book, ['sample_url', 'preview_url']),
          'description': storeField(book, ['description']),
          'visible': visible,
          'is_visible': visible,
          'active': visible,
          'status': visible ? 'visible' : 'hidden',
        },
      );
      if (mounted) _reloadStore();
    } catch (_) {
      if (mounted) _showMessage(settings.tr('bookService.error'));
    }
  }

  Future<void> _updateStoreOrderStatus(
    SettingsProvider settings,
    Map<String, dynamic> order,
    String? status,
  ) async {
    if (status == null) return;
    try {
      await _api.updateStoreOrderStatus(
        _sessionToken(),
        id: storeField(order, ['id', 'order_id']),
        status: status,
      );
      if (mounted) _reloadStore();
    } catch (_) {
      if (mounted) _showMessage(settings.tr('bookService.error'));
    }
  }

  Widget _buildStoreBooksSection(
    BuildContext context,
    dynamic theme,
    SettingsProvider settings,
  ) {
    String tr(String key) => StoreStrings.of(settings, key);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: _sectionHeader(theme, settings, tr('store.title'))),
            FilledButton.icon(
              onPressed: () => _editStoreBook(settings),
              icon: const Icon(Icons.add, size: 18),
              label: Text(tr('store.addBook')),
            ),
          ],
        ),
        FutureBuilder<List<Map<String, dynamic>>>(
          future: _storeBooksFuture,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return _loadingIndicator(theme);
            }
            if (snapshot.hasError) {
              return _errorBox(theme, settings, snapshot.error!);
            }
            final items = snapshot.data ?? const [];
            if (items.isEmpty) return _emptyText(theme, tr('store.empty'));
            return Column(
              children: [
                for (final book in items)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: GlassPanel(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              storeField(book, ['title', 'name', 'book_title']),
                              style: TextStyle(
                                color: theme.textColor,
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              '${storeField(book, ['author'])} · '
                              '${storeField(book, ['translator'])} · '
                              '${storeField(book, ['format', 'type'])}',
                              style: TextStyle(color: theme.textColor),
                            ),
                            Text(
                              '${storePriceLabel(settings, book)} · '
                              '${tr('store.stock')}: '
                              '${storeNumber(book, ['stock', 'inventory'])} · '
                              '${storeVisible(book) ? tr('store.visible') : tr('store.hidden')}',
                              style: TextStyle(color: theme.textColor),
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 8,
                              children: [
                                OutlinedButton.icon(
                                  onPressed: () =>
                                      _editStoreBook(settings, book),
                                  icon: const Icon(Icons.edit, size: 18),
                                  label: Text(tr('store.editBook')),
                                ),
                                OutlinedButton.icon(
                                  onPressed: () =>
                                      _toggleStoreBook(settings, book),
                                  icon: Icon(
                                    storeVisible(book)
                                        ? Icons.visibility_off
                                        : Icons.visibility,
                                    size: 18,
                                  ),
                                  label: Text(
                                    storeVisible(book)
                                        ? tr('store.hidden')
                                        : tr('store.visible'),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _buildSimpleRequestsSection(
    BuildContext context,
    dynamic theme,
    dynamic settings,
  ) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _simpleRequestsFuture,
      builder: (context, snapshot) {
        final rows = snapshot.data ?? const <Map<String, dynamic>>[];
        return ExpansionTile(
          initiallyExpanded: true,
          title: Text(
            "Yêu cầu sách tarot (1 khung + file) (${rows.length})",
            style: TextStyle(
              color: theme.textColor,
              fontWeight: FontWeight.w700,
            ),
          ),
          children: [
            if (snapshot.connectionState == ConnectionState.waiting)
              const Padding(
                padding: EdgeInsets.all(16),
                child: CircularProgressIndicator(),
              )
            else if (snapshot.hasError)
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  "Chưa tải được yêu cầu: ${snapshot.error}",
                  style: TextStyle(color: theme.textColor),
                ),
              )
            else if (rows.isEmpty)
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  "Chưa có yêu cầu nào.",
                  style: TextStyle(color: theme.secondaryTextColor),
                ),
              )
            else
              for (final row in rows)
                Card(
                  margin: const EdgeInsets.fromLTRB(12, 6, 12, 6),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "${row["request_type"] ?? "yêu cầu"} · ${row["status"] ?? "new"} · ${row["created_at"] ?? ""}",
                          style: TextStyle(
                            color: theme.secondaryTextColor,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 8),
                        SelectableText(
                          "${row["message"] ?? ""}",
                          style: TextStyle(color: theme.textColor),
                        ),
                        if ("${row["book_id"] ?? ""}".isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Text(
                            "book_id: ${row["book_id"]}",
                            style: TextStyle(color: theme.secondaryTextColor),
                          ),
                        ],
                        if (row["file_id"] != null) ...[
                          const SizedBox(height: 10),
                          OutlinedButton.icon(
                            onPressed: () => _downloadSimpleRequestFile(row),
                            icon: const Icon(Icons.download_outlined),
                            label: Text(
                              "Tải file: ${row["file_name"] ?? "đính kèm"} (${row["file_size"] ?? ""} bytes)",
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
          ],
        );
      },
    );
  }

  Future<void> _downloadSimpleRequestFile(Map<String, dynamic> row) async {
    final token = _sessionToken();
    if (token == null || token.isEmpty) return;
    try {
      final bytes = await _api.downloadAdminRequestFile(token, row["file_id"]);
      await FilePicker.platform.saveFile(
        fileName: "${row["file_name"] ?? "tarotdesk-request-file"}",
        bytes: bytes,
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text("Không tải được file: $e")));
    }
  }

  Widget _buildStoreOrdersSection(
    BuildContext context,
    dynamic theme,
    SettingsProvider settings,
  ) {
    String tr(String key) => StoreStrings.of(settings, key);
    const statuses = [
      'new',
      'contacted',
      'confirmed',
      'shipped',
      'done',
      'cancelled',
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sectionHeader(theme, settings, tr('store.orders')),
        FutureBuilder<List<Map<String, dynamic>>>(
          future: _storeOrdersFuture,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return _loadingIndicator(theme);
            }
            if (snapshot.hasError) {
              return _errorBox(theme, settings, snapshot.error!);
            }
            final items = snapshot.data ?? const [];
            if (items.isEmpty) return _emptyText(theme, tr('store.noOrders'));
            return Column(
              children: [
                for (final order in items)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: GlassPanel(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${tr('store.orderCode')}: '
                              '${storeField(order, ['id', 'order_id'])} · '
                              '${storeField(order, ['book_title', 'title'])}',
                              style: TextStyle(
                                color: theme.textColor,
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              '${storeField(order, ['customer_name', 'name'])} · '
                              '${storeField(order, ['contact'])} · '
                              '${settings.tr('bookService.quantity')}: '
                              '${storeField(order, ['quantity'])}',
                              style: TextStyle(color: theme.textColor),
                            ),
                            if (storeField(order, [
                              'address',
                              'shipping_address',
                            ]).isNotEmpty)
                              Text(
                                storeField(order, [
                                  'address',
                                  'shipping_address',
                                ]),
                                style: TextStyle(color: theme.textColor),
                              ),
                            if (storeField(order, ['note']).isNotEmpty)
                              Text(
                                storeField(order, ['note']),
                                style: TextStyle(color: theme.textColor),
                              ),
                            if (storeField(order, ['created_at']).isNotEmpty)
                              Text(
                                _formatBookDate(
                                  storeField(order, ['created_at']),
                                ),
                                style: TextStyle(color: theme.textColor),
                              ),
                            const SizedBox(height: 10),
                            DropdownButton<String>(
                              dropdownColor:
                                  settings.currentThemeData.backgroundColor,
                              value:
                                  statuses.contains(
                                    storeField(order, ['status']),
                                  )
                                  ? storeField(order, ['status'])
                                  : 'new',
                              items: [
                                for (final status in statuses)
                                  DropdownMenuItem(
                                    value: status,
                                    child: Text(status),
                                  ),
                              ],
                              onChanged: (status) => _updateStoreOrderStatus(
                                settings,
                                order,
                                status,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _buildBookServiceSection(
    BuildContext context,
    dynamic theme,
    SettingsProvider settings,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sectionHeader(theme, settings, 'Yêu cầu dịch & thiết kế sách'),
        FutureBuilder<List<Map<String, dynamic>>>(
          future: _bookServiceFuture,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Center(child: CircularProgressIndicator()),
              );
            }
            if (snapshot.hasError) {
              return _errorBox(theme, settings, snapshot.error!);
            }
            final items = snapshot.data ?? const [];
            if (items.isEmpty) {
              return _emptyText(theme, 'Chưa có yêu cầu nào.');
            }
            return Column(
              children: [
                for (final item in items)
                  _bookServiceCard(settings, theme, item),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _bookServiceCard(
    SettingsProvider settings,
    dynamic theme,
    Map<String, dynamic> item,
  ) {
    String value(String key) => item[key]?.toString().trim() ?? '';
    final isTranslation = value('request_type') == 'translation';
    final typeLabel = isTranslation
        ? settings.tr('bookService.translation')
        : settings.tr('bookService.physicalDesign');
    final details = <String>[
      if (value('author').isNotEmpty)
        '${settings.tr('bookService.author')}: ${value('author')}',
      if (isTranslation && value('source_language').isNotEmpty)
        '${value('source_language')} → ${value('target_language')}',
      if (!isTranslation && value('book_size').isNotEmpty)
        '${settings.tr('bookService.bookSize')}: ${value('book_size')}',
      if (!isTranslation && value('page_count').isNotEmpty)
        '${settings.tr('bookService.pageCount')}: ${value('page_count')}',
      if (!isTranslation && value('print_color').isNotEmpty)
        '${settings.tr('bookService.printColor')}: ${value('print_color') == 'black_white' ? settings.tr('bookService.blackWhite') : settings.tr('bookService.color')}',
      if (!isTranslation && value('cover_type').isNotEmpty)
        '${settings.tr('bookService.coverType')}: ${value('cover_type') == 'hard' ? settings.tr('bookService.hardCover') : settings.tr('bookService.softCover')}',
      if (!isTranslation && value('quantity').isNotEmpty)
        '${settings.tr('bookService.quantity')}: ${value('quantity')}',
      if (!isTranslation && value('deadline').isNotEmpty)
        '${settings.tr('bookService.deadline')}: ${value('deadline')}',
      if (value('note').isNotEmpty)
        '${settings.tr('bookService.note')}: ${value('note')}',
      if (value('created_at').isNotEmpty) _formatBookDate(value('created_at')),
    ];
    const statuses = [
      'new',
      'contacted',
      'quoted',
      'in_progress',
      'done',
      'rejected',
    ];
    final currentStatus = statuses.contains(value('status'))
        ? value('status')
        : 'new';
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: GlassPanel(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '$typeLabel — ${value('book_title')}',
                style: TextStyle(
                  color: theme.textColor,
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '${value('customer_name')} · ${value('contact')}',
                style: TextStyle(color: theme.textColor),
              ),
              for (final line in details) ...[
                const SizedBox(height: 4),
                Text(line, style: TextStyle(color: theme.textColor)),
              ],
              if (value('file_url').isNotEmpty) ...[
                const SizedBox(height: 8),
                InkWell(
                  onTap: () {
                    final uri = Uri.tryParse(value('file_url'));
                    if (uri != null) {
                      launchUrl(uri, mode: LaunchMode.externalApplication);
                    }
                  },
                  child: Text(
                    value('file_url'),
                    style: TextStyle(
                      color: theme.primaryColor,
                      decoration: TextDecoration.underline,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              DropdownButton<String>(
                dropdownColor: settings.currentThemeData.backgroundColor,
                value: currentStatus,
                items: [
                  for (final status in statuses)
                    DropdownMenuItem(value: status, child: Text(status)),
                ],
                onChanged: (status) => _updateBookServiceStatus(item, status),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPendingSection(
    BuildContext context,
    dynamic theme,
    SettingsProvider settings,
  ) {
    return _sectionPanel(
      theme,
      settings,
      settings.tr('server.pendingTitle'),
      FutureBuilder<List<Map<String, dynamic>>>(
        future: _pendingFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return _loadingIndicator(theme);
          }
          if (snapshot.hasError) {
            return _errorBox(theme, settings, snapshot.error!);
          }
          final items = (snapshot.data ?? const <Map<String, dynamic>>[])
              // §51: chỉ hiện các bộ đang CHỜ DUYỆT. Worker trả về
              // TẤT CẢ submission (pending + approved + rejected,
              // xếp pending lên đầu) — trước đây màn hình vẽ hết
              // nên bộ vừa Từ chối (status 'rejected') vẫn hiện
              // trong mục chờ duyệt, người dùng tưởng Từ chối
              // không có tác dụng.
              .where((item) => item['status'] == 'pending')
              .toList();
          if (items.isEmpty) {
            return _emptyText(theme, settings.tr('server.noPending'));
          }
          // §60: bộ chờ duyệt hiện như thẻ trong kho (lưới thẻ,
          // không phải dòng chữ) — bìa + tên + số lá + tác giả +
          // Duyệt / Từ chối.
          return GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: items.length,
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: Responsive.gridColumns(context),
              crossAxisSpacing: Responsive.isDesktop(context) ? 10 : 12,
              mainAxisSpacing: Responsive.isDesktop(context) ? 10 : 12,
              childAspectRatio: Responsive.isDesktop(context) ? 0.47 : 0.44,
            ),
            itemBuilder: (context, index) {
              final item = items[index];
              final id = _entryId(item);
              final busy = _busyIds.contains(id);
              return _PendingDeckCard(
                cards: _previewCards(item),
                name: _entryTitle(item),
                author: _entryAuthor(item),
                theme: theme,
                isDesktop: Responsive.isDesktop(context),
                busy: busy,
                onApprove: (busy || id.isEmpty) ? null : () => _approve(item),
                onReject: busy ? null : () => _reject(item),
                onPreview: busy
                    ? null
                    : () => _showDeckPreview(item, theme, settings),
              );
            },
          );
        },
      ),
    );
  }

  // --- §48: xem trước bộ bài chờ duyệt ---------------------------
  //
  // The pending entry already carries the full submitted deck
  // (`deck` + `cards` from GET /admin/submissions via deckEntry),
  // so the preview needs NO extra network call and NO local DB
  // write — it just renders what the server already sent.
  //
  // Cards arrive as raw maps ({name, meaning, image_path}); they
  // have no local sqflite id and no deck_id, so they are NOT parsed
  // with TarotCardModel.fromMap (its `deck_id as int` would throw
  // on a missing deck_id). They are built by hand with deckId 0
  // and safe string defaults instead.

  /// The submitted deck's cards as [TarotCardModel]s for display.
  List<TarotCardModel> _previewCards(Map<String, dynamic> item) {
    final raw = item['cards'];
    if (raw is! List) return const <TarotCardModel>[];
    final cards = <TarotCardModel>[];
    for (final entry in raw) {
      if (entry is! Map) continue;
      final name = entry['name'];
      final meaning = entry['meaning'];
      final imagePath = entry['image_path'];
      cards.add(
        TarotCardModel(
          deckId: 0,
          name: name is String ? name : '',
          meaning: meaning is String ? meaning : '',
          imagePath: imagePath is String ? imagePath : '',
        ),
      );
    }
    return cards;
  }

  /// Opens the deck preview: the submitted deck's cards in a grid
  /// (image + name). Tapping a card opens its detail (large image
  /// + full meaning, read-only). The admin reads the content here
  /// and goes back to the row to approve or reject — the preview
  /// itself never approves or rejects.
  void _showDeckPreview(
    Map<String, dynamic> item,
    dynamic theme,
    SettingsProvider settings,
  ) {
    final cards = _previewCards(item);
    final title = _entryTitle(item);
    final author = _entryAuthor(item);
    final isDesktop = Responsive.isDesktop(context);
    showDialog(
      context: context,
      builder: (dialogContext) {
        return Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: EdgeInsets.symmetric(
            horizontal: isDesktop ? 24 : 16,
            vertical: 24,
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: isDesktop ? 720 : 560,
              maxHeight: MediaQuery.of(dialogContext).size.height * 0.85,
            ),
            child: GlassPanel(
              backgroundColor: theme.backgroundColor,
              borderColor: theme.primaryColor,
              borderRadius: BorderRadius.circular(20),
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Row(
                            children: [
                              Icon(Icons.visibility, color: theme.primaryColor),
                              const SizedBox(width: 8),
                              Expanded(
                                child: LocalizedDeckName.fromName(
                                  name: title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: theme.textColor,
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close, color: Colors.white70),
                          onPressed: () => Navigator.pop(dialogContext),
                        ),
                      ],
                    ),
                    if (author.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        settings
                            .tr('admin.byAuthor')
                            .replaceAll('{author}', author),
                        style: TextStyle(
                          color: theme.secondaryTextColor,
                          fontSize: 13,
                        ),
                      ),
                    ],
                    const SizedBox(height: 4),
                    Text(
                      settings
                          .tr('admin.previewCards')
                          .replaceAll('{count}', cards.length.toString()),
                      style: TextStyle(
                        color: theme.secondaryTextColor,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (cards.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 24),
                        child: Text(
                          settings.tr('admin.previewEmpty'),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: theme.secondaryTextColor,
                            fontSize: 14,
                            height: 1.6,
                          ),
                        ),
                      )
                    else
                      Expanded(
                        child: GridView.builder(
                          gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: isDesktop
                                    ? 5
                                    : (Responsive.isTablet(context) ? 4 : 3),
                                childAspectRatio: 0.62,
                                crossAxisSpacing: 10,
                                mainAxisSpacing: 10,
                              ),
                          itemCount: cards.length,
                          itemBuilder: (context, index) {
                            final card = cards[index];
                            return GestureDetector(
                              onTap: () =>
                                  _showPreviewCardDetail(card, theme, settings),
                              child: GlassPanel(
                                padding: EdgeInsets.zero,
                                backgroundColor: theme.cardBackgroundColor,
                                borderColor: theme.glassBorderColor,
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(12),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      Expanded(
                                        // Ảnh lá hiện trọn (contain) — ảnh gốc 7:12, cover cắt mất tên lá.
                                        child: TarotCardImage(
                                          card: card,
                                          fit: BoxFit.contain,
                                        ),
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 4,
                                          horizontal: 2,
                                        ),
                                        color: Colors.black87,
                                        child: LocalizedCardName(
                                          card: card,
                                          textAlign: TextAlign.center,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: theme.textColor,
                                            fontSize: 10,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: Row(
                        children: [
                          Expanded(
                            child: ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: theme.primaryColor,
                                foregroundColor: Colors.black,
                                minimumSize: const Size(120, 48),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                ),
                              ),
                              onPressed: () {
                                Navigator.pop(dialogContext);
                                _approve(item);
                              },
                              child: Text(settings.tr('admin.approve')),
                            ),
                          ),
                          const SizedBox(width: 8),
                          OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: theme.primaryColor,
                              side: BorderSide(color: theme.primaryColor),
                              minimumSize: const Size(120, 48),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                              ),
                            ),
                            onPressed: () {
                              Navigator.pop(dialogContext);
                              _reject(item);
                            },
                            child: Text(settings.tr('admin.reject')),
                          ),
                          const SizedBox(width: 8),
                          TextButton(
                            onPressed: () => Navigator.pop(dialogContext),
                            child: Text(
                              settings.tr('common.close'),
                              style: TextStyle(color: theme.primaryColor),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  /// One card from the preview, read-only: large image + name +
  /// full meaning. No edit button — the submitted deck is not the
  /// admin's local data and is never edited from here.
  void _showPreviewCardDetail(
    TarotCardModel card,
    dynamic theme,
    SettingsProvider settings,
  ) {
    final isDesktop = Responsive.isDesktop(context);
    showDialog(
      context: context,
      builder: (dialogContext) {
        return Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: EdgeInsets.symmetric(
            horizontal: isDesktop ? 24 : 16,
            vertical: 24,
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: isDesktop ? 420 : 560),
            child: GlassPanel(
              backgroundColor: theme.backgroundColor,
              borderColor: theme.primaryColor,
              borderRadius: BorderRadius.circular(20),
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.auto_stories, color: theme.primaryColor),
                            const SizedBox(width: 8),
                            Text(
                              settings.tr('deckDetail.cardDetailTitle'),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                        IconButton(
                          icon: const Icon(Icons.close, color: Colors.white70),
                          onPressed: () => Navigator.pop(dialogContext),
                        ),
                      ],
                    ),
                    const Divider(color: Colors.white24, height: 16),
                    Container(
                      width: isDesktop ? 96 : 110,
                      height: isDesktop ? 160 : 180,
                      decoration: BoxDecoration(
                        color: Colors.black,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: theme.primaryColor,
                          width: 1.5,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.4),
                            blurRadius: 8,
                            spreadRadius: 1,
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: TarotCardImage(card: card, fit: BoxFit.contain),
                      ),
                    ),
                    const SizedBox(height: 16),
                    card.name.isNotEmpty
                        ? LocalizedCardName(
                            card: card,
                            style: TextStyle(
                              color: theme.primaryColor,
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          )
                        : Text(
                            settings.tr('deckDetail.unnamedCard'),
                            style: TextStyle(
                              color: theme.primaryColor,
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                    const SizedBox(height: 12),
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxHeight:
                            MediaQuery.of(dialogContext).size.height * 0.4,
                      ),
                      child: SingleChildScrollView(
                        child: SelectionArea(
                          child: card.meaning.isNotEmpty
                              ? LocalizedCardMeaning(
                                  card: card,
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 13,
                                    height: 1.5,
                                  ),
                                )
                              : Text(
                                  settings.tr('deckDetail.noMeaning'),
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 13,
                                    height: 1.5,
                                  ),
                                ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: () => Navigator.pop(dialogContext),
                        child: Text(
                          settings.tr('common.close'),
                          style: TextStyle(color: theme.primaryColor),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Thẻ một bộ chờ duyệt — hiển thị Y NHƯ thẻ bộ chung trong kho
/// (§60): bìa 5:8 (lá đầu tiên), tên, số lá + tác giả, hàng nút
/// Duyệt / Từ chối. Bấm bìa/tên mở hộp xem bộ bài (§48/§52).
/// Tác giả hiện gọn trong cùng dòng phụ (đầy đủ trong hộp xem).
class _PendingDeckCard extends StatelessWidget {
  final List<TarotCardModel> cards;
  final String name;
  final String author;
  final dynamic theme;
  final bool isDesktop;
  final bool busy;
  final VoidCallback? onApprove;
  final VoidCallback? onReject;
  final VoidCallback? onPreview;

  const _PendingDeckCard({
    required this.cards,
    required this.name,
    required this.author,
    required this.theme,
    required this.isDesktop,
    required this.busy,
    required this.onApprove,
    required this.onReject,
    required this.onPreview,
  });

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final actionHeight = isDesktop ? 32.0 : 48.0;
    final cover = cards.isNotEmpty ? cards.first : null;
    final subtitle = author.isNotEmpty
        ? '${settings.tr('library.cardCount').replaceAll('{count}', '${cards.length}')} · $author'
        : settings
              .tr('library.cardCount')
              .replaceAll('{count}', '${cards.length}');
    return GlassPanel(
      backgroundColor: theme.cardBackgroundColor,
      borderColor: theme.glassBorderColor,
      padding: EdgeInsets.all(isDesktop ? 10 : 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GestureDetector(
            onTap: onPreview,
            child: AspectRatio(
              aspectRatio: 5 / 8,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  color: Colors.black,
                  child: cover != null
                      ? SizedBox.expand(
                          child: TarotCardImage(
                            card: cover,
                            fit: BoxFit.contain,
                          ),
                        )
                      : const Icon(
                          Icons.auto_stories,
                          color: Colors.amberAccent,
                          size: 28,
                        ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          GestureDetector(
            onTap: onPreview,
            behavior: HitTestBehavior.opaque,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LocalizedDeckName.fromName(
                  name: name,
                  style: TextStyle(
                    color: theme.textColor,
                    fontWeight: FontWeight.bold,
                    fontSize: isDesktop ? 13 : 15,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: TextStyle(
                    color: theme.secondaryTextColor,
                    fontSize: isDesktop ? 11 : 12,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            height: actionHeight,
            child: Row(
              children: [
                Expanded(
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: theme.primaryColor,
                      foregroundColor: Colors.black,
                      minimumSize: Size(100, actionHeight),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      textStyle: TextStyle(fontSize: isDesktop ? 13 : 14),
                    ),
                    onPressed: onApprove,
                    child: busy
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Text(settings.tr('admin.approve')),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: theme.primaryColor,
                    side: BorderSide(color: theme.primaryColor),
                    minimumSize: Size(100, actionHeight),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    textStyle: TextStyle(fontSize: isDesktop ? 13 : 14),
                  ),
                  onPressed: onReject,
                  child: Text(settings.tr('admin.reject')),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Form thêm/sửa sách trong cửa hàng (Admin). Giá 0 = giá thương lượng.
class _StoreBookDialog extends StatefulWidget {
  const _StoreBookDialog({required this.api, this.book});

  final TarotdeskApiService api;
  final Map<String, dynamic>? book;

  @override
  State<_StoreBookDialog> createState() => _StoreBookDialogState();
}

class _StoreBookDialogState extends State<_StoreBookDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _title;
  late final TextEditingController _author;
  late final TextEditingController _translator;
  late final TextEditingController _format;
  late final TextEditingController _price;
  late final TextEditingController _stock;
  late final TextEditingController _cover;
  late final TextEditingController _preview;
  late final TextEditingController _description;
  late bool _visible;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final book = widget.book ?? const <String, dynamic>{};
    _title = TextEditingController(
      text: storeField(book, ['title', 'name', 'book_title']),
    );
    _author = TextEditingController(text: storeField(book, ['author']));
    _translator = TextEditingController(text: storeField(book, ['translator']));
    _format = TextEditingController(
      text: storeField(book, ['format', 'book_format', 'type']),
    );
    _price = TextEditingController(
      text: storeNumber(book, ['price_vnd', 'price']).toString(),
    );
    _stock = TextEditingController(
      text: storeNumber(book, ['stock', 'inventory']).toString(),
    );
    _cover = TextEditingController(
      text: storeField(book, ['cover_url', 'cover']),
    );
    _preview = TextEditingController(
      text: storeField(book, ['preview_url', 'sample_url']),
    );
    _description = TextEditingController(
      text: storeField(book, ['description']),
    );
    _visible = widget.book == null ? true : storeVisible(book);
  }

  @override
  void dispose() {
    for (final c in [
      _title,
      _author,
      _translator,
      _format,
      _price,
      _stock,
      _cover,
      _preview,
      _description,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save(SettingsProvider settings) async {
    if (_saving || !(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);
    try {
      final token = context.read<AuthProvider>().sessionToken;
      if (!context.read<AuthProvider>().isAdmin || token == null || token.isEmpty) {
        throw const TarotdeskApiException('unauthorized', 'Not logged in');
      }
      final id = widget.book == null
          ? ''
          : storeField(widget.book!, ['id', 'book_id']);
      await widget.api.upsertStoreBook(
        token,
        body: {
          if (id.isNotEmpty) 'id': int.tryParse(id) ?? id,
          'title': _title.text.trim(),
          'author': _author.text.trim(),
          'translator': _translator.text.trim(),
          'format': _format.text.trim(),
          'price_vnd': int.tryParse(_price.text.trim()) ?? 0,
          'stock': int.tryParse(_stock.text.trim()) ?? 0,
          'cover_url': _cover.text.trim(),
          'preview_url': _preview.text.trim(),
          'sample_url': _preview.text.trim(),
          'description': _description.text.trim(),
          'visible': _visible,
          'is_visible': _visible,
          'active': _visible,
          'status': _visible ? 'visible' : 'hidden',
        },
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(settings.tr('bookService.error'))));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    String tr(String key) => StoreStrings.of(settings, key);
    Widget field(
      TextEditingController c,
      String label, {
      bool number = false,
      bool required = false,
      int maxLines = 1,
    }) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextFormField(
          controller: c,
          keyboardType: number ? TextInputType.number : null,
          maxLines: maxLines,
          decoration: InputDecoration(
            labelText: required ? '$label *' : label,
            border: const OutlineInputBorder(),
          ),
          validator: required
              ? (v) => (v == null || v.trim().isEmpty)
                    ? settings.tr('bookService.required')
                    : null
              : null,
        ),
      );
    }

    return AlertDialog(
      backgroundColor: settings.currentThemeData.backgroundColor,
      title: Text(
        widget.book == null ? tr('store.addBook') : tr('store.editBook'),
      ),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                field(
                  _title,
                  settings.tr('bookService.bookTitle'),
                  required: true,
                ),
                field(_author, tr('store.author')),
                field(_translator, tr('store.translator')),
                field(_format, tr('store.format')),
                field(_price, tr('store.price'), number: true),
                field(_stock, tr('store.stock'), number: true),
                field(_cover, tr('store.coverUrl')),
                field(_preview, tr('store.previewUrl')),
                field(_description, tr('store.description'), maxLines: 3),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _visible,
                  onChanged: (v) => setState(() => _visible = v),
                  title: Text(
                    _visible ? tr('store.visible') : tr('store.hidden'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: Text(settings.tr('common.cancel')),
        ),
        FilledButton(
          onPressed: _saving ? null : () => _save(settings),
          child: Text(tr('store.save')),
        ),
      ],
    );
  }
}
