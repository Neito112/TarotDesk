import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:app_links/app_links.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/loopback_auth.dart';
import '../core/web_redirect.dart';
import '../data/datasources/tarotdesk_api_service.dart';

/// Login state of the Google session.
enum AuthState {
  /// Restoring a saved session (initial state).
  loading,

  /// No saved / valid session.
  loggedOut,

  /// A session token is saved and the Worker confirmed the user.
  loggedIn,

  /// Using the app offline without a Google account (guest mode).
  ///
  /// A guest keeps full local use (sqflite decks / readings);
  /// cloud sync, shared-deck submit and the admin UI need a login
  /// and fail with a readable error instead of crashing.
  guest,
}

/// Google login state (OAuth Web Application Flow) for TarotDesk.
///
/// Flow: the user taps login, the app redirects the same browser tab
/// to Google's authorize page; Google redirects back to the app with
/// `?code=` + `?state=`, and [restoreSession] exchanges the code for
/// a Worker `session_token` via [TarotdeskApiService]. The Worker —
/// never the app — talks to Google (it holds the OAuth client secret
/// as a Worker secret).
///
/// The app keeps sqflite as its local store; the Worker is a cloud
/// layer on top. This provider only owns the login session: the saved
/// session token and the logged-in user. It never touches local
/// sqflite data.
///
/// Admin rule: the logged-in Google email `orenji11299@gmail.com`
/// is the admin; every other account is a regular user ([isAdmin]).
///
/// No UI strings live here (no `tr()` calls) — screens own their
/// strings. The session token is never logged, displayed, or sent
/// anywhere except the `Authorization` header inside
/// [TarotdeskApiService].
class AuthProvider extends ChangeNotifier {
  AuthProvider({TarotdeskApiService? api}) : api = api ?? TarotdeskApiService();

  final TarotdeskApiService api;

  static const String _sessionTokenKey = 'tarotdesk_google_session_token';
  static const String _oauthStateKey = 'tarotdesk_oauth_state';
  static const String _pendingNativeStateKey = 'pending_native_oauth_state';

  /// True when [state] belongs to a native handoff login: Android
  /// (`native:<random>`, token returns via intent) or Windows desktop
  /// (`native-win:<port>:<random>`, token returns via loopback).
  /// The pending state lives in the native app, NOT in the browser
  /// that receives the Google callback, so the web callback must not
  /// compare it against browser-saved state. Build 58 only exempted
  /// `native:` here, so every desktop login died as state_mismatch
  /// on the web page and never reached the loopback receiver.
  static bool isNativeHandoffState(String? state) =>
      state != null &&
      (state.startsWith('native:') || state.startsWith('native-win:'));

  /// Google email of the admin / server owner.
  static const String adminEmail = 'orenji11299@gmail.com';

  /// Client ID of the Google OAuth client "TarotDesk Web".
  /// This is a public identifier, not a secret. There is NO client
  /// secret in the app — the Worker holds it as a Worker secret and
  /// performs the code exchange server-side.
  static const String clientId =
      '123408820943-7jqa6sqoncp591485d2uo9euumvnlpii.apps.googleusercontent.com';

  /// OAuth scopes requested by the Web Application Flow.
  static const String oauthScope = 'openid email profile';

  /// Redirect URI registered on the Google OAuth client. It must
  /// match exactly — the authorize URL and the code exchange both
  /// use this value.
  static const String redirectUri = 'https://neito112.github.io/TarotDesk/';

  static final Random _secureRandom = Random.secure();

  AuthState _state = AuthState.loading;
  TarotdeskUser? _user;
  String? _sessionToken;
  bool _isCompletingOAuthCallback = false;
  String? _lastAuthErrorCode;
  String? _lastAuthErrorDetail;

  AuthState get state => _state;
  TarotdeskUser? get user => _user;
  bool get isLoggedIn => _state == AuthState.loggedIn;

  /// True while using the app offline without a Google account.
  bool get isGuest => _state == AuthState.guest;

  /// True when the logged-in Google email is the admin account.
  /// Guests are never admins.
  bool get isAdmin => _user?.email == adminEmail;

  /// The saved Worker session token.
  ///
  /// For internal service calls only — NEVER log, display, or send
  /// it anywhere except the `Authorization` header.
  String? get sessionToken => _sessionToken;

  /// Backwards-compatible alias for [sessionToken] (the old provider
  /// exposed the session as `token`).
  String? get token => _sessionToken;

  /// Called (fire-and-forget) whenever this provider reaches
  /// [AuthState.loggedIn] — both after a Google login (the OAuth
  /// callback exchange in [handleOAuthCallback]) and after a saved
  /// session is validated on app start (page reload) in
  /// [restoreSession]. Wired by `main.dart` to run the automatic
  /// cloud sync ([CloudSyncService.syncAfterLogin] — the two-way
  /// login policy: download when the cloud has data this device
  /// lacks, upload when this device has user data the cloud lacks,
  /// never overwrite when both sides have data).
  ///
  /// This is a plain callback because AuthProvider cannot import
  /// the sync service (that would be a circular import — the sync
  /// service imports this provider). It is never awaited by this
  /// provider; a failure inside the hook must never break the
  /// login or the app start, so [_triggerLoginSync] swallows it.
  Future<void> Function()? onLoggedIn;

  /// Fire-and-forget the [onLoggedIn] hook. Never throws: a missing
  /// hook is a no-op and any error from the hook is swallowed, so
  /// the login / session restore always completes.
  void _triggerLoginSync() {
    final hook = onLoggedIn;
    if (hook == null) return;
    try {
      unawaited(hook().catchError((_) {}));
    } catch (_) {
      // A synchronously-throwing hook must never break the login.
    }
  }

  /// True while the app is exchanging the `?code=` from a Google
  /// redirect back to the app. The app gate shows a "completing
  /// sign-in" message instead of the login screen during this time.
  bool get isCompletingOAuthCallback => _isCompletingOAuthCallback;

  /// Machine-readable code of the last failed login attempt, if any:
  /// `'state_mismatch'`, `'exchange_failed'` or `'network'`. Null
  /// when the last attempt did not fail (or no attempt was made).
  String? get lastAuthErrorCode => _lastAuthErrorCode;

  /// English detail of the last failed login attempt, if the Worker
  /// / API supplied one. Null when there is no detail to show.
  String? get lastAuthErrorDetail => _lastAuthErrorDetail;

  /// Restore a saved session on app start.
  ///
  /// FIRST handles a Google OAuth callback (`?code=` + `?state=` in
  /// the URL): when one is present it is exchanged and this returns
  /// immediately. Otherwise, no saved session token ->
  /// [AuthState.loggedOut]; saved token + `GET /me` succeeds ->
  /// [AuthState.loggedIn]; saved token rejected by the Worker (401)
  /// -> the token is cleared and the state is [AuthState.loggedOut].
  /// Any other failure (e.g. no network) also lands on
  /// [AuthState.loggedOut] — the saved token is kept, so the next
  /// app start retries it. Always notifies listeners and never
  /// throws.
  Future<void> restoreSession() async {
    _listenForNativeAuthLinks();
    try {
      if (await handleOAuthCallback()) return;
      final prefs = await SharedPreferences.getInstance();
      final savedToken = prefs.getString(_sessionTokenKey);
      if (savedToken == null || savedToken.isEmpty) {
        _sessionToken = null;
        _user = null;
        _state = AuthState.loggedOut;
        return;
      }
      try {
        final fetchedUser = await api.getMe(savedToken);
        _sessionToken = savedToken;
        _user = fetchedUser;
        _state = AuthState.loggedIn;
      } on TarotdeskApiException catch (e) {
        if (e.code == 'unauthorized') {
          // Saved session is invalid / revoked: drop it and log out.
          await prefs.remove(_sessionTokenKey);
        }
        // Any other failure (network, server, ...): log out for now,
        // but keep the saved token unless it was rejected above.
        _sessionToken = null;
        _user = null;
        _state = AuthState.loggedOut;
      }
      // RELOAD trigger: a saved session validated on app start
      // (page reload) counts as a login for sync — run the
      // automatic two-way sync in the background. Guests and
      // logged-out states never reach here.
      if (_state == AuthState.loggedIn) _triggerLoginSync();
    } catch (_) {
      // SharedPreferences or anything else failed: fail logged-out,
      // never crash the app start.
      _sessionToken = null;
      _user = null;
      _state = AuthState.loggedOut;
    } finally {
      notifyListeners();
    }
  }

  /// Handle a Google OAuth callback in the current URL, if one is
  /// present.
  ///
  /// No `code` query parameter -> returns `false` (not a callback).
  /// A callback is present -> returns `true` and this method owns
  /// the outcome: it verifies the `state` against the value saved
  /// by [startGoogleLogin], exchanges the code for a Worker session
  /// via [TarotdeskApiService.exchangeGoogleCode], saves the session
  /// token, sets the state to [AuthState.loggedIn] and cleans the
  /// `?code=` / `?state=` parameters out of the address bar.
  ///
  /// On failure the state becomes [AuthState.loggedOut] and the
  /// reason is stored in [lastAuthErrorCode] (+ [lastAuthErrorDetail]
  /// when the server supplied one) for the login screen to show:
  /// `'state_mismatch'` when the returned state does not match the
  /// saved one, `'network'` when the Worker could not be reached,
  /// `'exchange_failed'` for anything else. Never throws.
  Future<bool> handleOAuthCallback() async {
    final params = Uri.base.queryParameters;
    final code = params['code'];
    final returnedState = params['state'];
    if (code == null || code.isEmpty) return false;
    if (returnedState == null || returnedState.isEmpty) return false;
    _isCompletingOAuthCallback = true;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedState = prefs.getString(_oauthStateKey);
      if (!isNativeHandoffState(returnedState) &&
          (savedState == null || savedState != returnedState)) {
        await prefs.remove(_oauthStateKey);
        _lastAuthErrorCode = 'state_mismatch';
        _lastAuthErrorDetail = null;
        _sessionToken = null;
        _user = null;
        _state = AuthState.loggedOut;
        _isCompletingOAuthCallback = false;
        if (!isNativeHandoffState(returnedState)) _cleanCallbackUrl();
        notifyListeners();
        return true;
      }
      try {
        final result = await api.exchangeGoogleCode(
          code: code,
          redirectUri: redirectUri,
        );
        final token = result['session_token'];
        final userJson = result['user'];
        if (token is! String ||
            token.isEmpty ||
            userJson is! Map<String, dynamic>) {
          throw const TarotdeskApiException(
            'server',
            'The server returned an incomplete sign-in response.',
          );
        }
        await prefs.setString(_sessionTokenKey, token);
        await prefs.remove(_oauthStateKey);
        _sessionToken = token;
        _user = TarotdeskUser.fromJson(userJson);
        _lastAuthErrorCode = null;
        _lastAuthErrorDetail = null;
        _state = AuthState.loggedIn;
        if (returnedState.startsWith('native-win:')) {
          // Desktop handoff: send the browser to the loopback
          // receiver inside the running desktop app so the
          // session lands in the app, not only on the web.
          final port = int.tryParse(returnedState.split(':')[1]);
          if (port != null && port > 0 && port < 65536) {
            redirectTo(
              'http://127.0.0.1:$port/auth?token=${Uri.encodeQueryComponent(token)}&state=${Uri.encodeQueryComponent(returnedState)}',
            );
          }
        } else if (returnedState.startsWith('native:')) {
          redirectTo(
            'intent://auth?token=${Uri.encodeQueryComponent(token)}&state=${Uri.encodeQueryComponent(returnedState)}#Intent;scheme=tarotdesk;package=com.neito.tarot_desk_flutter;end',
          );
        }
      } on TarotdeskApiException catch (e) {
        await prefs.remove(_oauthStateKey);
        _lastAuthErrorCode = e.code == 'network'
            ? 'network'
            : 'exchange_failed';
        _lastAuthErrorDetail = e.message;
        _sessionToken = null;
        _user = null;
        _state = AuthState.loggedOut;
      }
      _isCompletingOAuthCallback = false;
      if (!isNativeHandoffState(returnedState)) _cleanCallbackUrl();
      notifyListeners();
      // LOGIN trigger: the Google OAuth callback exchanged
      // successfully — run the automatic two-way sync in the
      // background. Only fires when the login actually succeeded.
      if (_state == AuthState.loggedIn) _triggerLoginSync();
      return true;
    } catch (_) {
      // Anything unexpected (e.g. storage failure): fail logged-out
      // with a generic code, never crash and never leave the
      // completing flag stuck on.
      _lastAuthErrorCode = 'exchange_failed';
      _lastAuthErrorDetail = null;
      _sessionToken = null;
      _user = null;
      _state = AuthState.loggedOut;
      _isCompletingOAuthCallback = false;
      if (!isNativeHandoffState(returnedState)) _cleanCallbackUrl();
      notifyListeners();
      return true;
    }
  }

  /// Start the Google Web Application Flow: redirect the current tab
  /// to Google's authorize page.
  ///
  /// Generates a fresh random `state` for this attempt, saves it,
  /// then redirects the same tab to
  /// `accounts.google.com/o/oauth2/v2/auth` with this app's client
  /// id, redirect URI and `openid email profile` scope. Google
  /// redirects back to the app, where [restoreSession] /
  /// [handleOAuthCallback] finishes the login.
  ///
  /// Never throws: when the redirect cannot start (e.g. storage
  /// failure on a non-web platform) the error is stored as
  /// [lastAuthErrorCode] (`'network'`) and the method returns — the
  /// login screen then shows the error instead of navigating away.
  bool _nativeLinkListenerStarted = false;
  void _listenForNativeAuthLinks() {
    if (kIsWeb || _nativeLinkListenerStarted) return;
    _nativeLinkListenerStarted = true;
    final appLinks = AppLinks();
    appLinks.uriLinkStream.listen(_handleNativeAuthLink, onError: (_) {});
    appLinks.getInitialLink().then((uri) {
      if (uri != null) _handleNativeAuthLink(uri);
    });
  }

  Future<void> _handleNativeAuthLink(Uri uri) async {
    if (uri.scheme != 'tarotdesk' || uri.host != 'auth') return;
    final prefs = await SharedPreferences.getInstance();
    final pending = prefs.getString(_pendingNativeStateKey);
    final token = uri.queryParameters['token'];
    final state = uri.queryParameters['state'];
    if (token != null && token == _sessionToken && _state == AuthState.loggedIn) return; if (token == null || token.isEmpty || pending == null || state != pending) { if (_state == AuthState.loggedIn) return;
      _lastAuthErrorCode = 'state_mismatch';
      _lastAuthErrorDetail =
          'Native sign-in link did not match the pending request.';
      notifyListeners();
      return;
    }
    await prefs.remove(_pendingNativeStateKey);
    await prefs.setString(_sessionTokenKey, token);
    await restoreSession();
  }

  /// Wait for the browser to hand the session back to the desktop
  /// loopback receiver, verify the pending state, then sign in
  /// inside the desktop app. Times out after five minutes.
  Future<void> _awaitLoopbackLogin(
    LoopbackAuthServer loopback,
    String expectedState,
  ) async {
    try {
      final handoff = await loopback.result.timeout(
        const Duration(minutes: 5),
        onTimeout: () => null,
      );
      if (handoff == null) return;
      final prefs = await SharedPreferences.getInstance();
      final pending = prefs.getString(_pendingNativeStateKey);
      if (pending != expectedState || handoff['state'] != expectedState) {
        if (_state == AuthState.loggedIn) return;
        _lastAuthErrorCode = 'state_mismatch';
        _lastAuthErrorDetail =
            'Desktop sign-in handoff did not match the pending request.';
        notifyListeners();
        return;
      }
      await prefs.remove(_pendingNativeStateKey);
      await prefs.setString(_sessionTokenKey, handoff['token']!);
      await restoreSession();
    } finally {
      await loopback.close();
    }
  }

  Future<void> startGoogleLogin() async {
    try {
      _lastAuthErrorCode = null;
      _lastAuthErrorDetail = null;
      final state = _generateState();
      final prefs = await SharedPreferences.getInstance();
      final isDesktop =
          !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;
      LoopbackAuthServer? loopback;
      var nativeState = 'native:$state';
      if (isDesktop) {
        loopback = await startLoopbackAuthServer();
        if (loopback == null) throw StateError('launch_failed');
        nativeState = 'native-win:${loopback.port}:$state';
        unawaited(_awaitLoopbackLogin(loopback, nativeState));
      }
      await prefs.setString(_oauthStateKey, kIsWeb ? state : nativeState);
      if (!kIsWeb) await prefs.setString(_pendingNativeStateKey, nativeState);
      final authorizeUrl = Uri.https(
        'accounts.google.com',
        '/o/oauth2/v2/auth',
        <String, String>{
          'client_id': clientId,
          'redirect_uri': redirectUri,
          'response_type': 'code',
          'scope': oauthScope,
          'state': kIsWeb ? state : nativeState,
          'prompt': 'select_account',
        },
      );
      if (kIsWeb) {
        redirectTo(authorizeUrl.toString());
      } else {
        final launched = await launchUrl(
          authorizeUrl,
          mode: LaunchMode.externalApplication,
        );
        if (!launched) throw StateError('launch_failed');
      }
    } catch (e) {
      _lastAuthErrorCode = e is UnsupportedError
          ? 'unsupported'
          : e.toString().contains('launch_failed')
          ? 'launch_failed'
          : (e.runtimeType.toString().contains('Socket') ||
                e.runtimeType.toString().contains('Client') ||
                e.runtimeType.toString().contains('Timeout'))
          ? 'network'
          : 'unknown';
      _lastAuthErrorDetail = null;
      notifyListeners();
    }
  }

  /// Continue without a Google account (offline guest mode).
  ///
  /// Clears any token/user, sets the state to [AuthState.guest] and
  /// notifies listeners, so the app gate shows HomeScreen. Local
  /// sqflite data is untouched. A guest can log in later from the
  /// login screen (via logout, which returns to loggedOut).
  void continueAsGuest() {
    _sessionToken = null;
    _user = null;
    _lastAuthErrorCode = null;
    _lastAuthErrorDetail = null;
    _state = AuthState.guest;
    notifyListeners();
  }

  /// Log out: clear the saved session token and reset the session.
  ///
  /// The Worker session is abandoned client-side only (there is no
  /// `/logout` endpoint in the API contract); the token is simply
  /// dropped, so it can no longer be used. Does NOT touch local
  /// sqflite data.
  Future<void> logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_sessionTokenKey);
    await prefs.remove(_oauthStateKey);
    _sessionToken = null;
    _user = null;
    _lastAuthErrorCode = null;
    _lastAuthErrorDetail = null;
    _state = AuthState.loggedOut;
    notifyListeners();
  }

  /// A fresh random OAuth `state` (16 random bytes as 32 hex chars),
  /// generated per login attempt.
  String _generateState() {
    final bytes = List<int>.generate(16, (_) => _secureRandom.nextInt(256));
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  /// Best-effort removal of the OAuth query parameters from the
  /// address bar. Never throws (the stub throws on non-web, and a
  /// failure here must not break the login outcome).
  void _cleanCallbackUrl() {
    try {
      cleanOAuthCallbackUrl();
    } catch (_) {
      // Non-web or unavailable: the ?code= stays in the URL, but the
      // login outcome above is already final.
    }
  }
}
