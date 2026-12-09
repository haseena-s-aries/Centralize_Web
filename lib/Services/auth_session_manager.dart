import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'auth_store.dart';

/// Why a signed-in session ended. Only these end a session — a network error,
/// a timeout, a 5xx or a 429 never does.
enum SessionEndReason {
  loggedOut,
  loggedOutElsewhere,
  noSession,
  expired,
  revoked,
  accountDisabled,
  invalid,
}

enum RefreshOutcome {
  /// New access token in memory.
  success,

  /// The server says the session is over (or none exists). Local state cleared.
  sessionEnded,

  /// Could not tell (offline, timeout, 5xx, 429…). Session is untouched.
  transient,
}

enum RestoreStatus { authenticated, unauthenticated, offline }

class RestoreResult {
  final RestoreStatus status;
  final AuthSession? session;
  const RestoreResult(this.status, [this.session]);
}

class AuthSession {
  final String token;
  final String role;
  final String email;
  final List<String> enabledApps;

  const AuthSession({
    required this.token,
    required this.role,
    required this.email,
    required this.enabledApps,
  });
}

/// Owns the in-memory access token and the persistent refresh session.
///
/// * The access token is memory-only (never written to storage).
/// * The refresh token is an HttpOnly cookie on web (invisible to this code)
///   and lives in secure storage on Android / iOS.
/// * Every refresh goes through one single-flight gate, so a burst of 401s,
///   several widgets and a lifecycle resume still cause exactly one request.
class AuthSessionManager {
  AuthSessionManager({
    required this.store,
    required this.baseUrl,
    required http.Client authClient,
    DateTime Function()? now,
    this.requestTimeout = const Duration(seconds: 15),
    this.reuseWindow = const Duration(seconds: 20),
    this.expirySkew = const Duration(seconds: 45),
    String Function(Map<String, dynamic> payload, List<String> apps)? deriveRole,
  }) : _client = authClient,
       _now = now ?? DateTime.now,
       _deriveRole = deriveRole ?? _defaultDeriveRole;

  final AuthStore store;
  final String Function() baseUrl;
  final http.Client _client;
  final DateTime Function() _now;
  final Duration requestTimeout;

  /// A refresh that succeeded this recently is reused by [refreshSession].
  final Duration reuseWindow;

  /// Access tokens this close to expiry are refreshed before use.
  final Duration expirySkew;
  final String Function(Map<String, dynamic>, List<String>) _deriveRole;

  // ── state ───────────────────────────────────────────────────────────────
  String? _accessToken;
  String _role = 'User';
  String _email = '';
  List<String> _apps = const [];
  DateTime? _lastRefreshAt;
  Future<RefreshOutcome>? _inflight;
  StreamSubscription<String?>? _externalSub;
  bool _initialised = false;

  /// Current session (null when signed out). UI listens to this.
  final ValueNotifier<AuthSession?> session = ValueNotifier<AuthSession?>(null);

  final StreamController<SessionEndReason> _ended =
      StreamController<SessionEndReason>.broadcast();

  /// Fires when a session ends for a real reason (see [SessionEndReason]).
  Stream<SessionEndReason> get onSessionEnded => _ended.stream;

  // ── lifecycle ───────────────────────────────────────────────────────────
  Future<void> init() async {
    if (_initialised) return;
    _initialised = true;
    await store.init();

    // The access token used to be persisted in localStorage. It is not any more.
    await store.delete(AuthKeys.legacyJwt);
    for (final k in AuthKeys.legacyRememberKeys) {
      await store.delete(k);
    }

    if (store.read(AuthKeys.deviceId)?.isNotEmpty != true) {
      await store.write(AuthKeys.deviceId, _newDeviceId());
    }

    // Mirror an explicit logout performed in another tab.
    _externalSub = store.onExternalChange.listen((key) {
      final concerns = key == null || key == AuthKeys.rememberMe;
      if (concerns && !hasSessionMarker && _accessToken != null) {
        unawaited(_clearLocal(SessionEndReason.loggedOutElsewhere));
      }
    });
  }

  @visibleForTesting
  Future<void> dispose() async => _externalSub?.cancel();

  // ── read-only state ─────────────────────────────────────────────────────
  String? get token => _accessToken;
  String get role => _role;
  String get email => _email;
  List<String> get enabledApps => _apps;
  String get deviceId => store.read(AuthKeys.deviceId) ?? '';
  bool get hasSessionMarker => store.read(AuthKeys.rememberMe) == 'true';
  bool get hasValidAccessToken =>
      _accessToken != null && !_isExpired(_accessToken!, Duration.zero);

  /// Headers identifying this install/device to the API.
  Map<String, String> get deviceHeaders => {
    'X-Device-Id': deviceId,
    'X-Client-Platform': store.platform,
    if (!store.usesCookies) 'X-Client-Type': 'native',
  };

  // ── startup restoration ─────────────────────────────────────────────────
  /// Decide, once at startup, whether the user is signed in. The caller shows
  /// a loading screen until this completes, so a remembered user never sees
  /// the login page flash.
  Future<RestoreResult> restore() async {
    if (store.read(AuthKeys.pendingLogout) == '1') {
      await _serverLogout(); // finish a logout that could not reach the server
      if (store.read(AuthKeys.pendingLogout) != '1') {
        await _wipeProfile();
      }
      return const RestoreResult(RestoreStatus.unauthenticated);
    }

    if (hasValidAccessToken) {
      return RestoreResult(RestoreStatus.authenticated, _currentSession());
    }
    if (!hasSessionMarker) {
      return const RestoreResult(RestoreStatus.unauthenticated);
    }

    switch (await refresh()) {
      case RefreshOutcome.success:
        return RestoreResult(RestoreStatus.authenticated, _currentSession());
      case RefreshOutcome.sessionEnded:
        return const RestoreResult(RestoreStatus.unauthenticated);
      case RefreshOutcome.transient:
        return const RestoreResult(RestoreStatus.offline);
    }
  }

  // ── refresh (single flight) ─────────────────────────────────────────────
  /// All callers share one in-flight request.
  Future<RefreshOutcome> refresh() {
    // No refresh session behind this token (e.g. an SSO hand-over): there is
    // nothing to refresh with, and asking would only get NO_SESSION back.
    if (!hasSessionMarker) return Future.value(RefreshOutcome.sessionEnded);
    return _inflight ??= _refreshOnce().whenComplete(() => _inflight = null);
  }

  Future<RefreshOutcome> _refreshOnce() async {
    final native = !store.usesCookies;
    final refreshToken = native ? store.read(AuthKeys.refreshToken) : null;

    if (native && (refreshToken == null || refreshToken.isEmpty)) {
      await _clearLocal(SessionEndReason.noSession);
      return RefreshOutcome.sessionEnded;
    }

    http.Response res;
    try {
      res = await _client
          .post(
            Uri.parse('${baseUrl()}/auth/refresh'),
            headers: {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
              // CSRF guard: a custom header forces a CORS preflight, which a
              // cross-site attacker's page cannot pass.
              'X-CSRF-Guard': '1',
              ...deviceHeaders,
            },
            body: jsonEncode(native ? {'refreshToken': refreshToken} : {}),
          )
          .timeout(requestTimeout);
    } catch (_) {
      return RefreshOutcome.transient; // offline, DNS, TLS, timeout…
    }

    if (res.statusCode == 200) {
      try {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        await _applyRefresh(data);
        return RefreshOutcome.success;
      } catch (_) {
        return RefreshOutcome.transient; // garbled body (captive portal…)
      }
    }

    if (res.statusCode == 401) {
      final reason = _terminalReason(res.body);
      if (reason != null) {
        await _clearLocal(reason);
        return RefreshOutcome.sessionEnded;
      }
      return RefreshOutcome.transient; // a 401 from some proxy, not our API
    }

    // 403 (CSRF/CORS), 429, 5xx, … say nothing about the session itself.
    return RefreshOutcome.transient;
  }

  SessionEndReason? _terminalReason(String body) {
    try {
      final code = (jsonDecode(body) as Map)['code']?.toString();
      switch (code) {
        case 'NO_SESSION':
          return SessionEndReason.noSession;
        case 'SESSION_EXPIRED':
          return SessionEndReason.expired;
        case 'SESSION_REVOKED':
          return SessionEndReason.revoked;
        case 'ACCOUNT_DISABLED':
          return SessionEndReason.accountDisabled;
        case 'SESSION_INVALID':
          return SessionEndReason.invalid;
      }
    } catch (_) {}
    return null;
  }

  Future<void> _applyRefresh(Map<String, dynamic> data) async {
    final token = data['token'] as String;
    final payload = decodeJwt(token);
    final rawApps = data['enabledApps'];
    final apps = rawApps is List
        ? rawApps.map((a) => a.toString()).toList()
        : extractEnabledApps(payload);
    final email = (data['email'] ?? payload['email'] ?? payload['sub'] ?? '')
        .toString();

    if (!store.usesCookies) {
      final rt = data['refreshToken']?.toString();
      if (rt != null && rt.isNotEmpty) {
        await store.write(AuthKeys.refreshToken, rt);
      }
    }
    await _setSession(token, email, apps, payload);
    _lastRefreshAt = _now();
  }

  // ── on-demand helpers used by the HTTP client ───────────────────────────
  /// The access token to attach to a request, refreshed first if it is
  /// expired or about to be. Returns whatever token exists if refreshing is
  /// not possible right now (the server then decides — and a 401 triggers
  /// [recoverFromUnauthorized]).
  Future<String?> validAccessToken() async {
    final t = _accessToken;
    if (t != null && !_isExpired(t, expirySkew)) return t;
    if (t == null && !hasSessionMarker) return null;
    await refresh();
    return _accessToken ?? t;
  }

  /// Called after the API answered 401 to a request sent with [sentToken].
  /// Returns true when a different/new access token is now available and the
  /// request should be retried once.
  Future<bool> recoverFromUnauthorized(String? sentToken) async {
    final current = _accessToken;
    if (current != null && current != sentToken) {
      return true; // someone already refreshed while this request was in flight
    }
    if (!hasSessionMarker) {
      // A hand-over token that the API no longer accepts and that cannot be renewed.
      if (current != null) await _clearLocal(SessionEndReason.expired);
      return false;
    }
    return (await refresh()) == RefreshOutcome.success;
  }

  /// Refresh the token (and app access) unless that was done very recently.
  Future<AuthSession?> refreshSession({bool force = false}) async {
    final last = _lastRefreshAt;
    if (!force &&
        last != null &&
        _now().difference(last) < reuseWindow &&
        hasValidAccessToken) {
      return _currentSession();
    }
    if (!hasSessionMarker) return _accessToken != null ? _currentSession() : null;
    if (await refresh() == RefreshOutcome.success) return _currentSession();
    return null;
  }

  /// Quietly make sure a usable access token exists (app resumed, network back).
  Future<void> ensureFresh() async {
    if (!hasSessionMarker) return;
    final t = _accessToken;
    if (t == null || _isExpired(t, expirySkew)) await refresh();
  }

  // ── login / logout ──────────────────────────────────────────────────────
  /// Call with the decoded body of a successful `/auth/login` response.
  Future<void> completeLogin(Map<String, dynamic> data) async {
    final token = data['token'] as String;
    final payload = decodeJwt(token);
    final apps = extractEnabledApps(payload);
    final email =
        (payload['email'] ?? payload['username'] ?? payload['sub'] ?? 'User')
            .toString();

    if (!store.usesCookies) {
      final rt = data['refreshToken']?.toString();
      if (rt == null || rt.isEmpty) {
        throw StateError('Login response carried no refresh token.');
      }
      await store.write(AuthKeys.refreshToken, rt);
    }
    await store.delete(AuthKeys.pendingLogout);
    await _setSession(token, email, apps, payload);
    _lastRefreshAt = _now();
  }

  /// Accept an access token handed over by another app (SSO redirect). There
  /// is no refresh session behind it, so it lasts until the token expires.
  bool acceptExternalToken(String token) {
    try {
      if (_isExpired(token, Duration.zero)) return false;
      final payload = decodeJwt(token);
      final apps = extractEnabledApps(payload);
      final email = (payload['email'] ?? payload['sub'] ?? '').toString();
      _accessToken = token;
      _apps = apps;
      _email = email;
      _role = _deriveRole(payload, apps);
      session.value = _currentSession();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// The one user-initiated way to end a session. Local state is always
  /// cleared; if the server cannot be reached the request is retried on the
  /// next start so the cookie/refresh token does not outlive the logout.
  Future<void> logout() async {
    await store.write(AuthKeys.pendingLogout, '1');
    await _serverLogout();
    await _clearLocal(SessionEndReason.loggedOut);
  }

  Future<void> _serverLogout() async {
    try {
      final native = !store.usesCookies;
      final res = await _client
          .post(
            Uri.parse('${baseUrl()}/auth/logout'),
            headers: {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
              'X-CSRF-Guard': '1',
              ...deviceHeaders,
            },
            body: jsonEncode(
              native ? {'refreshToken': store.read(AuthKeys.refreshToken)} : {},
            ),
          )
          .timeout(const Duration(seconds: 8));
      if (res.statusCode >= 200 && res.statusCode < 300) {
        await store.delete(AuthKeys.pendingLogout);
      }
    } catch (_) {
      // Leave pendingLogout set; retried at next start.
    }
  }

  // ── internals ───────────────────────────────────────────────────────────
  Future<void> _setSession(
    String token,
    String email,
    List<String> apps,
    Map<String, dynamic> payload,
  ) async {
    _accessToken = token;
    _email = email;
    _apps = apps;
    _role = _deriveRole(payload, apps);
    await store.write(AuthKeys.rememberMe, 'true');
    await store.write(AuthKeys.email, _email);
    await store.write(AuthKeys.role, _role);
    await store.write(AuthKeys.apps, apps.join(','));
    session.value = _currentSession();
  }

  AuthSession _currentSession() => AuthSession(
    token: _accessToken ?? '',
    role: _role,
    email: _email,
    enabledApps: _apps,
  );

  /// Forget the session. In-memory state is cleared synchronously (nothing can
  /// use the old token from this point); the returned future completes once
  /// persistent storage has been wiped too.
  Future<void> _clearLocal(SessionEndReason reason) async {
    final had = _accessToken != null || session.value != null;
    _accessToken = null;
    _email = '';
    _role = 'User';
    _apps = const [];
    _lastRefreshAt = null;
    session.value = null;
    await _wipeProfile();
    if (had || reason != SessionEndReason.noSession) _ended.add(reason);
  }

  Future<void> _wipeProfile() async {
    await store.delete(AuthKeys.rememberMe);
    await store.delete(AuthKeys.email);
    await store.delete(AuthKeys.role);
    await store.delete(AuthKeys.apps);
    await store.delete(AuthKeys.refreshToken);
  }

  bool _isExpired(String token, Duration skew) {
    final exp = decodeJwt(token)['exp'];
    final seconds = exp is num ? exp.toInt() : int.tryParse('$exp');
    if (seconds == null) return true;
    final expiry = DateTime.fromMillisecondsSinceEpoch(
      seconds * 1000,
      isUtc: true,
    );
    return !_now().toUtc().isBefore(expiry.subtract(skew));
  }

  static String _newDeviceId() {
    final r = Random.secure();
    return List.generate(
      16,
      (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
  }

  // ── JWT helpers (no signature check: the server is the authority) ───────
  static Map<String, dynamic> decodeJwt(String token) {
    try {
      final parts = token.split('.');
      if (parts.length != 3) return {};
      return jsonDecode(
            utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
          )
          as Map<String, dynamic>;
    } catch (_) {
      return {};
    }
  }

  static List<String> extractEnabledApps(Map<String, dynamic> payload) {
    final raw = payload['enabled_apps'];
    if (raw is List) return raw.map((a) => a.toString().trim()).toList();
    if (raw is String && raw.isNotEmpty) {
      return raw.split(',').map((s) => s.trim()).toList();
    }
    return [];
  }

  static String _defaultDeriveRole(
    Map<String, dynamic> payload,
    List<String> apps,
  ) {
    final isAdmin = payload['is_admin']?.toString().toLowerCase() == 'true';
    final normalized = apps.map((a) => a.toLowerCase()).toSet();
    return (isAdmin || normalized.contains('centraladmin')) ? 'Admin' : 'User';
  }
}
