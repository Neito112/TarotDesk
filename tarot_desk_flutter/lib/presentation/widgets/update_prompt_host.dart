import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/update_prompt_gate.dart';
import '../../core/update_service.dart';

typedef UpdateChecker = Future<UpdateInfo?> Function();

/// Chủ thông báo cập nhật ở cấp app: kiểm tra lúc khởi động, kiểm
/// tra lại mỗi 45 phút khi app đang mở và khi quay lại app sau đủ
/// lâu. Mọi lần hiện hộp thoại đều qua [UpdatePromptGate] nên tuyệt
/// đối không chen vào màn trải/bốc bài, xem lá hay giải nghĩa; bản
/// mới phát hiện trong lúc đó được xếp hàng chờ đến khi rời màn.
class UpdatePromptHost extends StatefulWidget {
  const UpdatePromptHost({
    super.key,
    required this.child,
    required this.currentPath,
    this.routeChanges,
    this.blockingRouteDepth,
    this.navigatorKey,
    this.checker,
    this.gate,
  });

  final Widget child;
  final String? Function() currentPath;
  final Listenable? routeChanges;
  final ValueListenable<int>? blockingRouteDepth;

  // Host nam tren Navigator (MaterialApp.builder) nen dialog phai mo
  // bang context cua Navigator qua key nay, khong dung context cua host.
  final GlobalKey<NavigatorState>? navigatorKey;
  final UpdateChecker? checker;
  final UpdatePromptGate? gate;

  @override
  State<UpdatePromptHost> createState() => _UpdatePromptHostState();
}

class _UpdatePromptHostState extends State<UpdatePromptHost>
    with WidgetsBindingObserver {
  late final UpdatePromptGate _gate = widget.gate ?? UpdatePromptGate();
  Timer? _startupTimer;
  Timer? _periodicTimer;
  bool _checking = false;
  bool _showChecking = supportsInAppUpdate;
  DateTime? _lastCheckAt;

  bool get _hasBlockingRouteOnTop =>
      (widget.blockingRouteDepth?.value ?? 0) > 0;

  @override
  void initState() {
    super.initState();
    if (widget.checker != null) _showChecking = true;
    WidgetsBinding.instance.addObserver(this);
    widget.routeChanges?.addListener(_onRouteChanged);
    widget.blockingRouteDepth?.addListener(_onRouteChanged);
    _startupTimer = Timer(_gate.startupDelay, () => _check());
    _periodicTimer = Timer.periodic(_gate.checkInterval, (_) => _check());
  }

  @override
  void dispose() {
    _startupTimer?.cancel();
    _periodicTimer?.cancel();
    widget.routeChanges?.removeListener(_onRouteChanged);
    widget.blockingRouteDepth?.removeListener(_onRouteChanged);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    _onRouteChanged();
    final last = _lastCheckAt;
    if (last == null ||
        DateTime.now().difference(last) >= _gate.checkInterval) {
      _check();
    }
  }

  void _onRouteChanged() {
    WidgetsBinding.instance.addPostFrameCallback((_) => _tryFlushPending());    WidgetsBinding.instance.scheduleFrame();
  }

  Future<void> _check() async {
    if (_checking || !mounted) return;
    _checking = true;
    _lastCheckAt = DateTime.now();
    try {
      final info = await (widget.checker ?? checkForUpdate)();
      if (!mounted || info == null) return;
      if (info.urlForPlatform(defaultTargetPlatform) == null) return;
      final toShow = _gate.offer(
        info,
        widget.currentPath(),
        hasBlockingRouteOnTop: _hasBlockingRouteOnTop,
      );
      if (mounted && _showChecking) {
        setState(() => _showChecking = false);
      }
      if (toShow != null) await _show(toShow);
    } catch (_) {
      // Mất mạng hoặc máy chủ lỗi: im lặng, lần kiểm tra sau thử lại.
    } finally {
      _checking = false;
      if (mounted && _showChecking) {
        setState(() => _showChecking = false);
      }
    }
  }

  void _tryFlushPending() {
    if (!mounted) return;
    final toShow = _gate.takePendingIfSafe(
      widget.currentPath(),
      hasBlockingRouteOnTop: _hasBlockingRouteOnTop,
    );
    if (toShow != null) _show(toShow);
  }

  Future<void> _show(UpdateInfo info) async {
    // Kiểm tra lại ngay trước khi hiện: người dùng có thể vừa vào
    // màn trải bài trong lúc chờ khung hình tiếp theo.
    if (!_gate.canShow(
      widget.currentPath(),
      hasBlockingRouteOnTop: _hasBlockingRouteOnTop,
    )) {
      _gate.offer(
        info,
        widget.currentPath(),
        hasBlockingRouteOnTop: _hasBlockingRouteOnTop,
      );
      return;
    }
    _gate.markShowing(info);
    try {
      await _showUpdateDialog(info);
    } finally {
      _gate.markClosed();
      _onRouteChanged();
    }
  }

  @override
  Widget build(BuildContext context) {
if (!_showChecking) return widget.child;
return Stack(children: [widget.child, Positioned(top: 0, left: 0, right: 0, child: IgnorePointer(child: SafeArea(child: Center(child: Container(margin: const EdgeInsets.fromLTRB(16, 10, 16, 0), padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8), decoration: BoxDecoration(color: const Color(0xE61B2340), borderRadius: BorderRadius.circular(999), border: Border.all(color: const Color(0x66F5C451))), child: const Row(mainAxisSize: MainAxisSize.min, children: [SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFFF5C451))), SizedBox(width: 9), Flexible(child: Text('Đang kiểm tra bản cập nhật…', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: Colors.white, fontSize: 13)))]))))))]);
}

  Future<void> _showUpdateDialog(UpdateInfo info) async {
    final mandatory = info.isMandatoryFor(APP_BUILD);
    final version =
        info.version.trim().isEmpty ? APP_VERSION : info.version.trim();
    final notes = info.notes.trim();
    await showDialog<void>(
      context: widget.navigatorKey?.currentContext ?? context,
      barrierDismissible: !mandatory,
      builder: (dialogContext) {
        return PopScope(
          canPop: !mandatory,
          child: AlertDialog(
            insetPadding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
            title: const Text('Có bản mới'),
            content: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Đã có phiên bản $version (build ${info.build}).',
                    ),
                    const SizedBox(height: 12),
                    Text(
                      supportsInAppUpdate
                          ? 'Bấm Cập nhật ngay để tải và cài bản mới ngay trong app.'
                          : 'Bấm Cập nhật ngay để mở trang tải bản mới.',
                    ),
                    if (notes.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Text(notes),
                    ],
                    if (mandatory) ...[
                      const SizedBox(height: 12),
                      const Text(
                        'Bản này bắt buộc cập nhật để tiếp tục sử dụng.',
                      ),
                    ],
                  ],
                ),
              ),
            ),
            actions: [
              if (!mandatory)
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text('Để sau'),
                ),
              FilledButton(
                onPressed: () async {
                  if (supportsInAppUpdate) {
                    final installed = await _downloadAndInstallUpdate(info);
                    if (installed && dialogContext.mounted) {
                      Navigator.of(dialogContext).pop();
                    }
                  } else {
                    await _openDownloadPage(info);
                    if (!mandatory && dialogContext.mounted) {
                      Navigator.of(dialogContext).pop();
                    }
                  }
                },
                child: const Text('Cập nhật ngay'),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<bool> _downloadAndInstallUpdate(UpdateInfo info) async {
    final progress = ValueNotifier<UpdateDownloadProgress?>(null);
    var progressDialogOpen = true;
    final progressFuture = showDialog<void>(
      context: widget.navigatorKey?.currentContext ?? context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return PopScope(
          canPop: false,
          child: AlertDialog(
            insetPadding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
            title: const Text('Đang tải bản cập nhật'),
            content: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360),
              child: ValueListenableBuilder<UpdateDownloadProgress?>(
                valueListenable: progress,
                builder: (context, value, child) {
                  final fraction = value?.fraction;
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      LinearProgressIndicator(value: fraction),
                      const SizedBox(height: 12),
                      Text(_progressLabel(value)),
                    ],
                  );
                },
              ),
            ),
          ),
        );
      },
    );
    progressFuture.whenComplete(() {
      progressDialogOpen = false;
      progress.dispose();
    });
    try {
      await downloadAndInstallUpdate(
        info,
        onProgress: (value) => progress.value = value,
      );
      if (progressDialogOpen && mounted) {
        Navigator.of(widget.navigatorKey?.currentContext ?? context, rootNavigator: true).pop();
      }
      return true;
    } catch (error) {
      if (progressDialogOpen && mounted) {
        Navigator.of(widget.navigatorKey?.currentContext ?? context, rootNavigator: true).pop();
      }
      if (mounted) await _showDownloadError(info, error);
      return false;
    }
  }

  String _progressLabel(UpdateDownloadProgress? value) {
    if (value == null) return 'Đang chuẩn bị tải...';
    if ((value.totalBytes ?? 0) > 0) {
      final percent = ((value.fraction ?? 0) * 100).round();
      return 'Đã tải ${_formatBytes(value.receivedBytes)} / ' 
          '${_formatBytes((value.totalBytes ?? 0))} ($percent%)';
    }
    return 'Đã tải ${_formatBytes(value.receivedBytes)}';
  }

  String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    final kb = bytes / 1024;
    if (kb < 1024) return '${kb.toStringAsFixed(0)} KB';
    return '${(kb / 1024).toStringAsFixed(1)} MB';
  }

  Future<void> _showDownloadError(UpdateInfo info, Object error) async {
    await showDialog<void>(
      context: widget.navigatorKey?.currentContext ?? context,
      builder: (dialogContext) {
        return AlertDialog(
          insetPadding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
          title: const Text('Không tải được bản cập nhật'),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: SingleChildScrollView(child: Text('$error')),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Đóng'),
            ),
            FilledButton(
              onPressed: () async {
                await _openDownloadPage(info);
                if (dialogContext.mounted) {
                  Navigator.of(dialogContext).pop();
                }
              },
              child: const Text('Mở trang tải'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _openDownloadPage(UpdateInfo info) async {
    final url = info.urlForPlatform(defaultTargetPlatform);    if (url == null) return;    final uri = Uri.tryParse(url);
    if (uri != null) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }
}
