import 'dart:async';
import 'dart:io';

/// One-shot loopback HTTP server receiving the desktop OAuth
/// handoff at `http://127.0.0.1:<port>/auth?token=...&state=...`.
class LoopbackAuthServer {
  LoopbackAuthServer._(this._server);

  final HttpServer _server;
  final Completer<Map<String, String>?> _completer =
      Completer<Map<String, String>?>();

  int get port => _server.port;

  /// Token/state from the browser handoff, or null on timeout/close.
  Future<Map<String, String>?> get result => _completer.future;

  void _handle(HttpRequest request) {
    if (request.uri.path != '/auth') {
      request.response
        ..statusCode = HttpStatus.notFound
        ..close();
      return;
    }
    final token = request.uri.queryParameters['token'];
    final state = request.uri.queryParameters['state'];
    request.response
      ..statusCode = HttpStatus.ok
      ..headers.contentType = ContentType.html
      ..write(
        '<!doctype html><html lang="vi"><meta charset="utf-8">'
        '<title>TarotDesk</title>'
        '<body style="font-family:sans-serif;text-align:center;'
        'padding-top:15vh"><h2>Đăng nhập xong</h2>'
        '<p>Quay lại ứng dụng TarotDesk trên máy tính để dùng tiếp. '
        'Bạn có thể đóng tab này.</p></body></html>',
      )
      ..close();
    if (!_completer.isCompleted) {
      _completer.complete(
        (token == null || token.isEmpty || state == null)
            ? null
            : <String, String>{'token': token, 'state': state},
      );
    }
  }

  Future<void> close() async {
    if (!_completer.isCompleted) _completer.complete(null);
    await _server.close(force: true);
  }
}

/// Start the loopback receiver on an ephemeral port, or return
/// null when binding fails (caller falls back to an error state).
Future<LoopbackAuthServer?> startLoopbackAuthServer() async {
  try {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final loopback = LoopbackAuthServer._(server);
    server.listen(loopback._handle, onError: (_) {});
    return loopback;
  } catch (_) {
    return null;
  }
}
