/// Loopback OAuth receiver for desktop (conditional export).
///
/// Desktop login follows RFC 8252 loopback redirection: the app
/// opens a one-shot HTTP server on 127.0.0.1, the web callback
/// redirects the browser to it with the session token, and the
/// running desktop app receives its own session instead of leaving
/// the user signed in only on the web.
export 'loopback_auth_stub.dart'
    if (dart.library.io) 'loopback_auth_io.dart';
