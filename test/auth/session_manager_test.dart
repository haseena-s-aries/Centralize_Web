import 'dart:async';
import 'dart:convert';

import 'package:centraliseapp/Services/auth_session_manager.dart';
import 'package:centraliseapp/Services/auth_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'test_helpers.dart';

void main() {
  late FakeClock clock;
  late FakeAuthServer server;
  late MemoryAuthStore store;
  late AuthSessionManager auth;

  Future<AuthSessionManager> boot({MemoryAuthStore? s, http.Client? client}) async {
    final m = makeManager(
      store: s ?? store,
      clock: clock,
      client: client ?? authClientFor(server),
    );
    await m.init();
    return m;
  }

  setUp(() async {
    clock = FakeClock();
    server = FakeAuthServer(clock);
    store = MemoryAuthStore();
    auth = await boot();
  });

  Map<String, dynamic> loginBody({String apps = 'hiring,travel'}) => {
    'token': makeJwt(exp: clock.now.add(const Duration(hours: 1)), apps: apps),
    'expiresIn': 3600,
  };

  group('login & persistence', () {
    test('login keeps the access token in memory ONLY and marks a remembered session', () async {
      final body = loginBody();
      await auth.completeLogin(body);

      expect(auth.token, body['token']);
      expect(auth.email, 'jane@example.com');
      expect(auth.enabledApps, ['hiring', 'travel']);
      expect(auth.hasSessionMarker, isTrue); // remember-me on by default
      // The JWT must not be written anywhere persistent…
      expect(store.data.values, isNot(contains(body['token'])));
      expect(store.data.containsKey('centralised_jwt'), isFalse);
      // …and on web there is no refresh token in JS-visible storage either.
      expect(store.data.containsKey(AuthKeys.refreshToken), isFalse);
    });

    test('legacy localStorage JWT from older versions is purged on startup', () async {
      final s = MemoryAuthStore()..data['centralised_jwt'] = 'old.jwt.value';
      s.data['remember_me'] = 'true';
      await boot(s: s);
      expect(s.data.containsKey('centralised_jwt'), isFalse);
      expect(s.data.containsKey('remember_me'), isFalse);
    });

    test('a stable device id is generated once and reused', () async {
      final id = auth.deviceId;
      expect(id, hasLength(32));
      final again = await boot();
      expect(again.deviceId, id);
    });
  });

  group('startup restoration', () {
    test('after an app restart the session is restored from the refresh cookie alone', () async {
      await auth.completeLogin(loginBody());
      await auth.dispose();

      // "Restart": new process → no memory, same persistent storage.
      final restarted = await boot();
      expect(restarted.token, isNull);

      final r = await restarted.restore();

      expect(r.status, RestoreStatus.authenticated);
      expect(r.session!.email, 'jane@example.com');
      expect(restarted.token, isNotNull);
      expect(server.refreshCount, 1);

      final req = server.requests.single;
      expect(req.headers['X-CSRF-Guard'], '1'); // CSRF guard header
      expect(req.headers['X-Device-Id'], restarted.deviceId);
      expect(req.headers['X-Client-Type'], isNull); // web => cookie, not body
      expect(jsonDecode(server.bodies.single), isEmpty); // no token in a web body
    });

    test('no remembered session => straight to login without any network call', () async {
      final r = await auth.restore();
      expect(r.status, RestoreStatus.unauthenticated);
      expect(server.refreshCount, 0);
    });

    test('a still-valid in-memory token is used as is (no refresh)', () async {
      await auth.completeLogin(loginBody());
      final r = await auth.restore();
      expect(r.status, RestoreStatus.authenticated);
      expect(server.refreshCount, 0);
    });

    for (final c in {
      'NO_SESSION': SessionEndReason.noSession,
      'SESSION_INVALID': SessionEndReason.invalid,
      'SESSION_EXPIRED': SessionEndReason.expired,
      'SESSION_REVOKED': SessionEndReason.revoked,
      'ACCOUNT_DISABLED': SessionEndReason.accountDisabled,
    }.entries) {
      test('server says ${c.key} => signed out, local state cleared', () async {
        await auth.completeLogin(loginBody());
        await auth.dispose();
        final restarted = await boot();
        final ended = <SessionEndReason>[];
        restarted.onSessionEnded.listen(ended.add);

        server.failStatus = 401;
        server.failBody = {'code': c.key, 'error': 'nope'};
        final r = await restarted.restore();
        await Future<void>.delayed(Duration.zero);

        expect(r.status, RestoreStatus.unauthenticated);
        expect(restarted.hasSessionMarker, isFalse);
        expect(store.data.containsKey(AuthKeys.email), isFalse);
        if (c.key != 'NO_SESSION') expect(ended, [c.value]);
      });
    }
  });

  group('network interruption never signs the user out', () {
    Future<AuthSessionManager> restartedWithSession() async {
      await auth.completeLogin(loginBody());
      await auth.dispose();
      return boot();
    }

    final transient = <String, void Function(FakeAuthServer)>{
      'socket error (offline)': (s) => s.failWith = const _NetErr(),
      'request timeout': (s) => s.failWith = TimeoutException('slow'),
      '503 service unavailable': (s) => s.failStatus = 503,
      '502 bad gateway': (s) {
        s.failStatus = 502;
        s.failBody = {'error': 'bad gateway'};
      },
      '429 too many requests': (s) => s.failStatus = 429,
      '403 CSRF/CORS block': (s) {
        s.failStatus = 403;
        s.failBody = {'code': 'CSRF_FAILED'};
      },
      '401 from a proxy (no auth code)': (s) {
        s.failStatus = 401;
        s.failBody = {'message': 'Unauthorized'};
      },
    };

    for (final t in transient.entries) {
      test('restore during: ${t.key} => offline, session kept, recovers when back', () async {
        final restarted = await restartedWithSession();
        final ended = <SessionEndReason>[];
        restarted.onSessionEnded.listen(ended.add);

        t.value(server);
        var r = await restarted.restore();
        expect(r.status, RestoreStatus.offline);
        expect(restarted.hasSessionMarker, isTrue);
        expect(store.data[AuthKeys.email], 'jane@example.com');
        expect(ended, isEmpty);

        // Network returns.
        server
          ..failWith = null
          ..failStatus = null;
        r = await restarted.restore();
        expect(r.status, RestoreStatus.authenticated);
        expect(restarted.token, isNotNull);
      });
    }

    test('a garbled 200 body (captive portal) is transient, not a logout', () async {
      final restarted = await restartedWithSession();
      final bad = MockClient((_) async => http.Response('<html>login to wifi</html>', 200));
      final m = makeManager(store: store, clock: clock, client: bad);
      await m.init();
      expect((await m.restore()).status, RestoreStatus.offline);
      expect(m.hasSessionMarker, isTrue);
      expect(restarted.hasSessionMarker, isTrue);
    });
  });

  group('refresh', () {
    test('concurrent refreshes share ONE request (single flight)', () async {
      await auth.completeLogin(loginBody());
      final results = await Future.wait(List.generate(25, (_) => auth.refresh()));
      expect(results.every((r) => r == RefreshOutcome.success), isTrue);
      expect(server.refreshCount, 1);
    });

    test('a later refresh after the first finished makes a new request', () async {
      await auth.completeLogin(loginBody());
      await auth.refresh();
      await auth.refresh();
      expect(server.refreshCount, 2);
    });

    test('an expired access token is refreshed before use', () async {
      await auth.completeLogin(loginBody());
      final first = auth.token;
      clock.advance(const Duration(hours: 2)); // access token long expired

      final t = await auth.validAccessToken();
      expect(t, isNot(first));
      expect(server.refreshCount, 1);
      expect(auth.hasValidAccessToken, isTrue);
    });

    test('a token about to expire (inside the skew) is refreshed proactively', () async {
      await auth.completeLogin(loginBody());
      clock.advance(const Duration(minutes: 59, seconds: 40)); // 20s left < 45s skew
      await auth.validAccessToken();
      expect(server.refreshCount, 1);
    });

    test('a healthy token is NOT refreshed', () async {
      await auth.completeLogin(loginBody());
      clock.advance(const Duration(minutes: 30));
      await auth.validAccessToken();
      expect(server.refreshCount, 0);
    });

    test('expired token + offline: keeps the session, returns the old token for the server to judge', () async {
      await auth.completeLogin(loginBody());
      final old = auth.token;
      clock.advance(const Duration(hours: 2));
      server.failWith = const _NetErr();

      expect(await auth.validAccessToken(), old);
      expect(auth.hasSessionMarker, isTrue);
    });

    test('refreshSession reuses a very recent refresh instead of rotating again', () async {
      await auth.completeLogin(loginBody());
      await auth.refresh(); // t0
      await auth.refreshSession();
      await auth.refreshSession();
      expect(server.refreshCount, 1);

      clock.advance(const Duration(seconds: 25));
      await auth.refreshSession();
      expect(server.refreshCount, 2);
    });

    test('refresh picks up changed app access', () async {
      await auth.completeLogin(loginBody(apps: 'hiring'));
      expect(auth.enabledApps, ['hiring']);
      await auth.refresh();
      expect(auth.enabledApps, ['hiring', 'travel']);
    });

    test('recoverFromUnauthorized: someone else already refreshed => no new request', () async {
      await auth.completeLogin(loginBody());
      final stale = auth.token;
      await auth.refresh(); // another caller got there first
      server.refreshCount = 0;
      expect(await auth.recoverFromUnauthorized(stale), isTrue);
      expect(server.refreshCount, 0);
    });

    test('concurrent 401 recoveries cause one refresh', () async {
      await auth.completeLogin(loginBody());
      final stale = auth.token;
      final r = await Future.wait(List.generate(10, (_) => auth.recoverFromUnauthorized(stale)));
      expect(r.every((x) => x), isTrue);
      expect(server.refreshCount, 1);
    });
  });

  group('logout', () {
    test('manual logout revokes server-side, clears everything and is not restorable', () async {
      await auth.completeLogin(loginBody());
      final ended = <SessionEndReason>[];
      auth.onSessionEnded.listen(ended.add);

      await auth.logout();
      await Future<void>.delayed(Duration.zero);

      expect(server.logoutCount, 1);
      final req = server.requests.single;
      expect(req.url.path, '/auth/logout');
      expect(req.headers['X-CSRF-Guard'], '1');
      expect(auth.token, isNull);
      expect(auth.hasSessionMarker, isFalse);
      expect(store.data.containsKey(AuthKeys.pendingLogout), isFalse);
      expect(ended, [SessionEndReason.loggedOut]);

      // restart: stays logged out, no refresh attempt
      await auth.dispose();
      final restarted = await boot();
      expect((await restarted.restore()).status, RestoreStatus.unauthenticated);
      expect(server.refreshCount, 0);
    });

    test('logout while offline still logs out locally and finishes the server revoke at next start', () async {
      await auth.completeLogin(loginBody());
      server.failWith = const _NetErr();
      await auth.logout();

      expect(auth.token, isNull);
      expect(store.data[AuthKeys.pendingLogout], '1'); // remembered for later

      // Next start, network is back: the revoke is completed, and the user is NOT restored.
      server.failWith = null;
      await auth.dispose();
      final restarted = await boot();
      final r = await restarted.restore();
      expect(r.status, RestoreStatus.unauthenticated);
      expect(server.logoutCount, 2); // 1 failed + 1 retried
      expect(store.data.containsKey(AuthKeys.pendingLogout), isFalse);
      expect(server.refreshCount, 0);
    });

    test('logging in again clears a pending logout', () async {
      store.data[AuthKeys.pendingLogout] = '1';
      await auth.completeLogin(loginBody());
      expect(store.data.containsKey(AuthKeys.pendingLogout), isFalse);
    });

    test('logout in another tab signs this tab out; unrelated storage changes do not', () async {
      await auth.completeLogin(loginBody());
      final ended = <SessionEndReason>[];
      auth.onSessionEnded.listen(ended.add);

      store.simulateExternalChange('centralised_theme'); // theme toggled elsewhere
      store.simulateExternalChange(AuthKeys.email);
      await Future<void>.delayed(Duration.zero);
      expect(ended, isEmpty);
      expect(auth.token, isNotNull);

      store.data.remove(AuthKeys.rememberMe); // the other tab logged out
      store.simulateExternalChange(AuthKeys.rememberMe);
      await Future<void>.delayed(Duration.zero);
      expect(ended, [SessionEndReason.loggedOutElsewhere]);
      expect(auth.token, isNull);
    });
  });

  group('SSO hand-over token', () {
    test('is accepted but not "refreshed" (no refresh session exists behind it)', () async {
      final t = makeJwt(exp: clock.now.add(const Duration(hours: 1)), apps: 'plasma');
      expect(auth.acceptExternalToken(t), isTrue);
      expect(auth.token, t);

      expect((await auth.refreshSession())?.token, t);
      expect(server.refreshCount, 0);
      expect(auth.token, t); // not wiped by a NO_SESSION answer
    });

    test('an expired hand-over token is rejected', () {
      final t = makeJwt(exp: clock.now.subtract(const Duration(minutes: 1)));
      expect(auth.acceptExternalToken(t), isFalse);
    });

    test('when the API stops accepting it, the session ends (nothing to renew it with)', () async {
      final t = makeJwt(exp: clock.now.add(const Duration(hours: 1)));
      auth.acceptExternalToken(t);
      expect(await auth.recoverFromUnauthorized(t), isFalse);
      expect(auth.token, isNull);
    });
  });

  group('native (Android / iOS) mode', () {
    late MemoryAuthStore native;
    late AuthSessionManager n;

    setUp(() async {
      native = MemoryAuthStore(usesCookies: false, platform: 'android');
      server.validateNativeToken = true;
      n = await boot(s: native);
    });

    test('login stores the refresh token in secure storage and requires it', () async {
      expect(
        () => n.completeLogin(loginBody()),
        throwsA(isA<StateError>()),
        reason: 'a native login without a refresh token cannot persist',
      );
      await n.completeLogin({...loginBody(), 'refreshToken': 'rt-0'});
      expect(native.data[AuthKeys.refreshToken], 'rt-0');
      expect(n.deviceHeaders['X-Client-Type'], 'native');
      expect(n.deviceHeaders['X-Client-Platform'], 'android');
    });

    test('restart restores via the stored refresh token and stores the ROTATED one', () async {
      await n.completeLogin({...loginBody(), 'refreshToken': 'rt-0'});
      await n.dispose();
      final restarted = await boot(s: native);

      expect((await restarted.restore()).status, RestoreStatus.authenticated);
      expect(jsonDecode(server.bodies.single)['refreshToken'], 'rt-0');
      expect(native.data[AuthKeys.refreshToken], 'rt-1'); // rotated, not the original

      // The next refresh must present the rotated token, not the original.
      expect(await restarted.refresh(), RefreshOutcome.success);
      expect(jsonDecode(server.bodies.last)['refreshToken'], 'rt-1');
      expect(native.data[AuthKeys.refreshToken], 'rt-2');
    });

    test('no stored refresh token => signed out without a request', () async {
      native.data[AuthKeys.rememberMe] = 'true';
      expect((await n.restore()).status, RestoreStatus.unauthenticated);
      expect(server.refreshCount, 0);
    });

    test('logout sends the refresh token and wipes secure storage', () async {
      await n.completeLogin({...loginBody(), 'refreshToken': 'rt-0'});
      await n.logout();
      expect(jsonDecode(server.bodies.single)['refreshToken'], 'rt-0');
      expect(native.data.containsKey(AuthKeys.refreshToken), isFalse);
    });

    test('offline restart keeps the refresh token for later', () async {
      await n.completeLogin({...loginBody(), 'refreshToken': 'rt-0'});
      await n.dispose();
      final restarted = await boot(s: native);
      server.failWith = const _NetErr();
      expect((await restarted.restore()).status, RestoreStatus.offline);
      expect(native.data[AuthKeys.refreshToken], 'rt-0');
    });
  });
}

class _NetErr implements Exception {
  const _NetErr();
  @override
  String toString() => 'SocketException: Failed host lookup';
}
