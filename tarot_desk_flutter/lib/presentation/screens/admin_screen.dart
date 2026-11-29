import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/responsive.dart';
import '../../data/datasources/tarotdesk_api_service.dart';
import '../../data/models/tarot_card.dart';
import '../../logic/auth_provider.dart';
import '../../logic/settings_provider.dart';
import '../widgets/glass_panel.dart';
import '../widgets/localized_card_text.dart';
import '../widgets/localized_content_text.dart';
import '../widgets/tarot_card_image.dart';

/// Admin / server management screen.
///
/// Only reachable when the logged-in Google account is the admin
/// ([AuthProvider.isAdmin]); the caller gates navigation, but a
/// non-admin who lands here anyway only sees a "not authorized"
/// message, never the management UI.
///
/// Two lists, both served by [TarotdeskApiService] against the Worker:
/// 1. Pending deck submissions (approve / reject). Approving moves the
///    submission into the shared library directly on the Worker —
///    there is no separate move step. Each pending row shows ONE
///    representative card (the deck's first card, §52) at the row's
///    head — tapping it opens the deck preview (cards with image +
///    name + meaning) so the admin reads the content BEFORE deciding
///    to approve or reject — never approve blind. (§48 added the
///    preview behind a "Xem trước" button; §52 replaced the button
///    with the tappable cover card.)
/// 2. The shared library itself, with delete.
class AdminScreen extends StatefulWidget {
  const AdminScreen({Key? key}) : super(key: key);

  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen> {
  final TarotdeskApiService _api = TarotdeskApiService();

  Future<List<Map<String, dynamic>>>? _pendingFuture;
  Future<List<Map<String, dynamic>>>? _sharedFuture;

  // Per-item busy state so one running action never disables the
  // whole screen. Keyed by submission / shared-deck id.
  final Set<String> _busyIds = {};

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
    if (token == null || token.isEmpty) {
      throw TarotdeskApiException('unauthorized', 'Not logged in');
    }
    return token;
  }

  void _loadAll() {
    setState(() {
      // A null session token (guest) never reaches this screen as an
      // admin, but the calls below throw a readable unauthorized
      // error instead of crashing if it ever happens.
      _pendingFuture = _loadPending();
      _sharedFuture = _loadShared();
    });
  }

  Future<List<Map<String, dynamic>>> _loadPending() async {
    return _api.listSubmissions(_sessionToken());
  }

  Future<List<Map<String, dynamic>>> _loadShared() async {
    return _api.listSharedDecksAdmin(_sessionToken());
  }

  void _refreshAll() => _loadAll();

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
    for (final key in <String>['author', 'authorName', 'email', 'submittedBy']) {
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
        content: Text(
          message,
          style: TextStyle(color: theme.textColor),
        ),
        backgroundColor: theme.cardBackgroundColor,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: theme.primaryColor.withOpacity(0.5),
            width: 1,
          ),
        ),
        margin: const EdgeInsets.all(16),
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

  Future<void> _deleteShared(Map<String, dynamic> info) async {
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
          settings.tr('admin.deleteTitle'),
          style: TextStyle(color: theme.primaryColor),
        ),
        content: Text.rich(
          TextSpan(
            children: templateWithLocalizedName(
              template: settings.tr('admin.deleteConfirm'),
              placeholder: '{name}',
              nameWidget: LocalizedDeckName.fromName(
                name: _entryTitle(info),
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
              settings.tr('common.delete'),
              style: TextStyle(color: Colors.red.shade300),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final id = _entryId(info);
    if (id.isEmpty || _busyIds.contains(id)) return;
    setState(() => _busyIds.add(id));
    try {
      await _api.deleteSharedDeck(_sessionToken(), id);
      if (!mounted) return;
      _refreshAll();
      _showMessage(settings.tr('admin.deleted'));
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
      backgroundColor: theme.backgroundColor,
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
        const SizedBox(height: 16),
        _buildSharedSection(context, theme, settings),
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
          icon: Icon(Icons.refresh, color: theme.primaryColor, size: 22),
          tooltip: settings.tr('admin.refresh'),
          onPressed: _refreshAll,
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
  Widget _errorBox(
    dynamic theme,
    SettingsProvider settings,
    Object error,
  ) {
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
            onPressed: _refreshAll,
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
          return Column(
            children: [
              for (final item in items) _buildPendingRow(item, theme, settings),
            ],
          );
        },
      ),
    );
  }

  Widget _buildPendingRow(
    Map<String, dynamic> item,
    dynamic theme,
    SettingsProvider settings,
  ) {
    final id = _entryId(item);
    final busy = _busyIds.contains(id);
    final author = _entryAuthor(item);
    // §52: 1 lá đại diện (lá đầu tiên của bộ) ở đầu dòng — bấm vào
    // mở hộp xem bộ bài; thay cho nút "Xem trước" (§48) vì user
    // không thích bấm nút. Không có lá/ảnh thì hiện biểu tượng sách.
    final cards = _previewCards(item);
    final cover = cards.isNotEmpty ? cards.first : null;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GestureDetector(
            onTap:
                busy ? null : () => _showDeckPreview(item, theme, settings),
            child: Container(
              width: 56,
              height: 88,
              decoration: BoxDecoration(
                color: Colors.black,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: theme.primaryColor.withOpacity(0.5),
                  width: 1,
                ),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(7),
                child: cover != null
                    ? TarotCardImage(card: cover, fit: BoxFit.cover)
                    : const Center(
                        child: Icon(Icons.auto_stories,
                            color: Colors.amberAccent, size: 28),
                      ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LocalizedDeckName.fromName(
                  name: _entryTitle(item),
                  style: TextStyle(
                    color: theme.textColor,
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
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
                const SizedBox(height: 10),
                Row(
                  children: [
                    ElevatedButton(
                      onPressed:
                          (busy || id.isEmpty) ? null : () => _approve(item),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: theme.primaryColor,
                        foregroundColor: theme.backgroundColor,
                      ),
                      child: busy
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text(settings.tr('admin.approve')),
                    ),
                    const SizedBox(width: 10),
                    OutlinedButton(
                      onPressed: busy ? null : () => _reject(item),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: theme.primaryColor,
                        side: BorderSide(color: theme.primaryColor),
                      ),
                      child: Text(settings.tr('admin.reject')),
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
      cards.add(TarotCardModel(
        deckId: 0,
        name: name is String ? name : '',
        meaning: meaning is String ? meaning : '',
        imagePath: imagePath is String ? imagePath : '',
      ));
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
                        settings.tr('admin.byAuthor').replaceAll('{author}', author),
                        style: TextStyle(
                          color: theme.secondaryTextColor,
                          fontSize: 13,
                        ),
                      ),
                    ],
                    const SizedBox(height: 4),
                    Text(
                      settings.tr('admin.previewCards').replaceAll('{count}', cards.length.toString()),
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
                          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: isDesktop ? 5 : (Responsive.isTablet(context) ? 4 : 3),
                            childAspectRatio: 0.62,
                            crossAxisSpacing: 10,
                            mainAxisSpacing: 10,
                          ),
                          itemCount: cards.length,
                          itemBuilder: (context, index) {
                            final card = cards[index];
                            return GestureDetector(
                              onTap: () => _showPreviewCardDetail(card, theme, settings),
                              child: GlassPanel(
                                padding: EdgeInsets.zero,
                                backgroundColor: theme.cardBackgroundColor,
                                borderColor: theme.glassBorderColor,
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(12),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.stretch,
                                    children: [
                                      Expanded(
                                        // Ảnh lá hiện trọn (contain) — ảnh gốc 7:12, cover cắt mất tên lá.
                                        child: TarotCardImage(card: card, fit: BoxFit.contain),
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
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
          insetPadding: EdgeInsets.symmetric(horizontal: isDesktop ? 24 : 16, vertical: 24),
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
                              style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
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
                        border: Border.all(color: theme.primaryColor, width: 1.5),
                        boxShadow: [
                          BoxShadow(color: Colors.black.withOpacity(0.4), blurRadius: 8, spreadRadius: 1)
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
                            style: TextStyle(color: theme.primaryColor, fontSize: 16, fontWeight: FontWeight.bold),
                          )
                        : Text(
                            settings.tr('deckDetail.unnamedCard'),
                            style: TextStyle(color: theme.primaryColor, fontSize: 16, fontWeight: FontWeight.bold),
                          ),
                    const SizedBox(height: 12),
                    ConstrainedBox(
                      constraints: BoxConstraints(maxHeight: MediaQuery.of(dialogContext).size.height * 0.4),
                      child: SingleChildScrollView(
                        child: SelectionArea(
                          child: card.meaning.isNotEmpty
                              ? LocalizedCardMeaning(
                                  card: card,
                                  style: const TextStyle(color: Colors.white70, fontSize: 13, height: 1.5),
                                )
                              : Text(
                                  settings.tr('deckDetail.noMeaning'),
                                  style: const TextStyle(color: Colors.white70, fontSize: 13, height: 1.5),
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

  // --- Section 2: shared library (server/decks/) --------------------

  Widget _buildSharedSection(
    BuildContext context,
    dynamic theme,
    SettingsProvider settings,
  ) {
    return _sectionPanel(
      theme,
      settings,
      settings.tr('server.sharedTitle'),
      FutureBuilder<List<Map<String, dynamic>>>(
        future: _sharedFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return _loadingIndicator(theme);
          }
          if (snapshot.hasError) {
            return _errorBox(theme, settings, snapshot.error!);
          }
          final items = snapshot.data ?? const <Map<String, dynamic>>[];
          if (items.isEmpty) {
            return _emptyText(theme, settings.tr('server.noShared'));
          }
          return Column(
            children: [
              for (final info in items) _buildSharedRow(info, theme, settings),
            ],
          );
        },
      ),
    );
  }

  Widget _buildSharedRow(
    Map<String, dynamic> info,
    dynamic theme,
    SettingsProvider settings,
  ) {
    final busy = _busyIds.contains(_entryId(info));
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Expanded(
            child: LocalizedDeckName.fromName(
              name: _entryTitle(info),
              style: TextStyle(
                color: theme.textColor,
                fontSize: 15,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          IconButton(
            icon: Icon(
              Icons.delete_outline,
              color: Colors.red.shade300,
              size: 22,
            ),
            tooltip: settings.tr('common.delete'),
            onPressed: busy ? null : () => _deleteShared(info),
          ),
        ],
      ),
    );
  }
}
