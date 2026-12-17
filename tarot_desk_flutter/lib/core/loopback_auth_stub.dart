/// Stub for platforms without dart:io (web). Desktop loopback
/// login is unavailable there; web uses same-tab redirect.
class LoopbackAuthServer {
  int get port => 0;
  Future<Map<String, String>?> get result async => null;
  Future<void> close() async {}
}

Future<LoopbackAuthServer?> startLoopbackAuthServer() async => null;
