import 'dart:async';

import 'package:http/http.dart' as http;

import 'auth_session_manager.dart';

/// An [http.Client] that makes access-token expiry invisible to the app.
///
/// Installed once with `http.runWithClient`, so every existing `http.get/post/…`
/// (and `MultipartRequest.send`) call to the central API gains:
///   * the CURRENT access token on every request (stale tokens held in widget
///     state are replaced),
///   * a refresh BEFORE sending when the token is expired/about to expire,
///   * one refresh + one automatic retry when the API still answers 401.
///
/// Requests to other hosts are passed through untouched. Failures that are not
/// a definitive 401 (offline, timeout, 5xx) are returned/thrown exactly as
/// before — and never touch the session.
class AuthHttpClient extends http.BaseClient {
  AuthHttpClient({
    required http.Client inner,
    required AuthSessionManager auth,
    required Uri Function() apiBase,
  }) : _inner = inner,
       _auth = auth,
       _apiBase = apiBase;

  final http.Client _inner;
  final AuthSessionManager _auth;
  final Uri Function() _apiBase;

  bool _isApi(Uri url) {
    final base = _apiBase();
    return url.host == base.host && url.port == base.port;
  }

  static bool _isAuthEndpoint(Uri url) {
    final p = url.path;
    return p.startsWith('/auth/login') ||
        p.startsWith('/auth/refresh') ||
        p.startsWith('/auth/logout');
  }

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final header = request.headers['Authorization'];
    final usesBearer = header != null && header.startsWith('Bearer ');
    if (!usesBearer || !_isApi(request.url) || _isAuthEndpoint(request.url)) {
      return _inner.send(request);
    }

    // Buffer once so the request can be replayed (multipart included).
    final body = await request.finalize().toBytes();

    final sent = await _auth.validAccessToken() ?? header.substring(7);
    final first = await _inner.send(_copy(request, body, sent));
    if (first.statusCode != 401) return first;

    if (!await _auth.recoverFromUnauthorized(sent)) return first;

    await first.stream.drain<void>(); // discard the 401 body
    return _inner.send(_copy(request, body, _auth.token ?? sent));
  }

  http.BaseRequest _copy(http.BaseRequest original, List<int> body, String token) {
    final copy = http.Request(original.method, original.url)
      ..followRedirects = original.followRedirects
      ..maxRedirects = original.maxRedirects
      ..persistentConnection = original.persistentConnection;
    copy.headers.addAll(original.headers);
    copy.headers['Authorization'] = 'Bearer $token';
    if (body.isNotEmpty) copy.bodyBytes = body;
    return copy;
  }

  /// `http.get(...)` closes the client it creates after each call; the real
  /// connection pool is shared and must outlive that.
  @override
  void close() {}
}
