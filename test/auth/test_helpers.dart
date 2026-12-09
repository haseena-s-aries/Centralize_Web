import 'dart:async';
import 'dart:convert';

import 'package:centraliseapp/Services/auth_session_manager.dart';
import 'package:centraliseapp/Services/auth_store.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// A controllable clock.
class FakeClock {
  DateTime now = DateTime.utc(2026, 12, 9, 10, 0, 0);
  DateTime call() => now;
  void advance(Duration d) => now = now.add(d);
}

String b64(Map<String, dynamic> m) =>
    base64Url.encode(utf8.encode(jsonEncode(m))).replaceAll('=', '');

/// An unsigned JWT-shaped token (the client never verifies signatures).
String makeJwt({
  required DateTime exp,
  String email = 'jane@example.com',
  String apps = 'hiring,travel',
  bool admin = false,
  String nonce = '',
}) => [
  b64({'alg': 'HS256', 'typ': 'JWT'}),
  b64({
    'sub': '1',
    'email': email,
    'enabled_apps': apps,
    'is_admin': admin.toString(),
    'exp': exp.millisecondsSinceEpoch ~/ 1000,
    'n': nonce,
  }),
  'sig',
].join('.');

http.Response json(int status, Object body) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json'},
);

/// Fake backend for /auth/* that records every call.
class FakeAuthServer {
  FakeAuthServer(this.clock);
  final FakeClock clock;

  final List<http.BaseRequest> requests = [];
  final List<String> bodies = [];
  int refreshCount = 0;
  int logoutCount = 0;
  int tokenSeq = 0;
  Duration accessLifetime = const Duration(hours: 1);

  /// Set to make the next refresh(es) fail.
  Object? failWith; // an exception to throw
  int? failStatus;
  Map<String, dynamic>? failBody;

  /// Native refresh-token rotation bookkeeping.
  String currentRefreshToken = 'rt-0';
  bool validateNativeToken = false;

  String newAccessToken({String? apps}) => makeJwt(
    exp: clock.now.add(accessLifetime),
    apps: apps ?? 'hiring,travel',
    nonce: '${++tokenSeq}',
  );

  /// The set of access tokens the (fake) API currently accepts.
  final Set<String> validTokens = {};

  Future<http.Response> handleAuth(http.Request r) async {
    requests.add(r);
    bodies.add(r.body);
    if (r.url.path == '/auth/refresh') {
      refreshCount++;
      if (failWith != null) throw failWith!;
      if (failStatus != null) {
        return json(failStatus!, failBody ?? {'error': 'x'});
      }
      if (validateNativeToken) {
        final sent = (jsonDecode(r.body) as Map)['refreshToken'];
        if (sent != currentRefreshToken) {
          return json(401, {'code': 'SESSION_REVOKED', 'error': 'reuse'});
        }
        currentRefreshToken = 'rt-$refreshCount';
      }
      final t = newAccessToken();
      validTokens.add(t);
      return json(200, {
        'token': t,
        'email': 'jane@example.com',
        'enabledApps': ['hiring', 'travel'],
        'expiresIn': accessLifetime.inSeconds,
        if (validateNativeToken) 'refreshToken': currentRefreshToken,
      });
    }
    if (r.url.path == '/auth/logout') {
      logoutCount++;
      if (failWith != null) throw failWith!;
      return json(200, {'message': 'Logged out.'});
    }
    return json(404, {});
  }
}

AuthSessionManager makeManager({
  required AuthStore store,
  required FakeClock clock,
  required http.Client client,
  Duration timeout = const Duration(seconds: 5),
}) => AuthSessionManager(
  store: store,
  baseUrl: () => 'https://api.test',
  authClient: client,
  now: clock.call,
  requestTimeout: timeout,
);

MockClient authClientFor(FakeAuthServer s) =>
    MockClient((r) => s.handleAuth(r));
