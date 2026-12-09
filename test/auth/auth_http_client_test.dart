import 'dart:async';
import 'dart:convert';

import 'package:centraliseapp/Services/auth_http_client.dart';
import 'package:centraliseapp/Services/auth_session_manager.dart';
import 'package:centraliseapp/Services/auth_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'test_helpers.dart';

/// A fake API that accepts only the access tokens the fake auth server issued.
class FakeApi {
  FakeApi(this.auth);
  final FakeAuthServer auth;
  final List<({String path, String? bearer, String body})> calls = [];
  Object? networkError;
  int? forcedStatus;

  Future<http.Response> handle(http.Request r) async {
    calls.add((
      path: r.url.path,
      bearer: r.headers['Authorization'],
      body: r.body,
    ));
    if (networkError != null) throw networkError!;
    if (forcedStatus != null) return http.Response('x', forcedStatus!);
    final bearer = r.headers['Authorization']?.replaceFirst('Bearer ', '');
    if (bearer == null || !auth.validTokens.contains(bearer)) {
      return http.Response('{"error":"unauthorized"}', 401);
    }
    return http.Response('{"ok":true,"echo":${jsonEncode(r.body)}}', 200);
  }
}

void main() {
  late FakeClock clock;
  late FakeAuthServer server;
  late MemoryAuthStore store;
  late AuthSessionManager auth;
  late FakeApi api;
  late http.Client client; // what the app's http.get/post actually talk to

  setUp(() async {
    clock = FakeClock();
    server = FakeAuthServer(clock);
    api = FakeApi(server);
    store = MemoryAuthStore();
    auth = makeManager(store: store, clock: clock, client: authClientFor(server));
    await auth.init();

    // Sign in: a valid access token that the API accepts.
    final t = makeJwt(exp: clock.now.add(const Duration(hours: 1)));
    server.validTokens.add(t);
    await auth.completeLogin({'token': t});

    client = AuthHttpClient(
      inner: MockClient(api.handle),
      auth: auth,
      apiBase: () => Uri.parse('https://api.test'),
    );
  });

  Uri url(String path) => Uri.parse('https://api.test$path');
  Map<String, String> bearer(String? t) => {'Authorization': 'Bearer $t'};

  test('a healthy request passes straight through with the current token', () async {
    final res = await client.get(url('/auth/admin/users'), headers: bearer(auth.token));
    expect(res.statusCode, 200);
    expect(server.refreshCount, 0);
    expect(api.calls, hasLength(1));
  });

  test('a stale token held by a widget is replaced by the current one', () async {
    final stale = auth.token;
    await auth.refresh(); // token rotated since the widget captured it
    expect(auth.token, isNot(stale));
    server.validTokens.remove(stale);

    final res = await client.get(url('/data'), headers: bearer(stale));

    expect(res.statusCode, 200);
    expect(api.calls.single.bearer, 'Bearer ${auth.token}');
  });

  test('an expired access token is refreshed BEFORE the request is sent', () async {
    clock.advance(const Duration(hours: 2));
    final res = await client.get(url('/data'), headers: bearer(auth.token));
    expect(res.statusCode, 200);
    expect(server.refreshCount, 1);
    expect(api.calls, hasLength(1)); // no wasted 401 round-trip
  });

  test('a 401 triggers ONE refresh and ONE automatic retry that succeeds', () async {
    // Token still looks fine locally (clock-wise) but the server no longer accepts it.
    server.validTokens.clear();

    final res = await client.get(url('/data'), headers: bearer(auth.token));

    expect(res.statusCode, 200);
    expect(server.refreshCount, 1);
    expect(api.calls, hasLength(2));
    expect(api.calls[0].bearer, isNot(api.calls[1].bearer)); // retried with the new token
  });

  test('the retry replays the request body exactly (POST JSON)', () async {
    server.validTokens.clear();
    final res = await client.post(
      url('/auth/admin/users'),
      headers: {...bearer(auth.token), 'Content-Type': 'application/json'},
      body: jsonEncode({'name': 'Ada', 'n': 42}),
    );
    expect(res.statusCode, 200);
    expect(api.calls, hasLength(2));
    expect(api.calls[1].body, api.calls[0].body);
    expect(jsonDecode(api.calls[1].body), {'name': 'Ada', 'n': 42});
  });

  test('a multipart upload is replayable too', () async {
    server.validTokens.clear();
    final req = http.MultipartRequest('POST', url('/bugs'))
      ..headers['Authorization'] = 'Bearer ${auth.token}'
      ..fields['title'] = 'Crash on save'
      ..files.add(http.MultipartFile.fromBytes('file', utf8.encode('hello'), filename: 'a.txt'));

    final streamed = await client.send(req);
    expect(streamed.statusCode, 200);
    expect(api.calls, hasLength(2));
    expect(api.calls[1].body, contains('Crash on save'));
    expect(api.calls[1].body, contains('hello'));
  });

  test('many simultaneous 401s share a single refresh', () async {
    server.validTokens.clear();
    final results = await Future.wait(
      List.generate(15, (i) => client.get(url('/data/$i'), headers: bearer(auth.token))),
    );
    expect(results.every((r) => r.statusCode == 200), isTrue);
    expect(server.refreshCount, 1);
  });

  test('retries only ONCE — a request the API keeps refusing is returned as 401', () async {
    api.forcedStatus = 401;
    final res = await client.get(url('/data'), headers: bearer(auth.token));
    expect(res.statusCode, 401);
    expect(server.refreshCount, 1);
    expect(api.calls, hasLength(2));
  });

  group('failures that must not log the user out', () {
    test('offline during the refresh: the 401 is returned, the session survives', () async {
      server.validTokens.clear();
      server.failWith = const _NetErr();
      final ended = <SessionEndReason>[];
      auth.onSessionEnded.listen(ended.add);

      final res = await client.get(url('/data'), headers: bearer(auth.token));

      expect(res.statusCode, 401);
      expect(auth.hasSessionMarker, isTrue);
      expect(auth.token, isNotNull);
      expect(ended, isEmpty);

      // Network is back: the very next request recovers on its own.
      server.failWith = null;
      final again = await client.get(url('/data'), headers: bearer(auth.token));
      expect(again.statusCode, 200);
    });

    test('offline during the API call itself: the error reaches the caller, session untouched', () async {
      api.networkError = const _NetErr();
      await expectLater(
        client.get(url('/data'), headers: bearer(auth.token)),
        throwsA(isA<_NetErr>()),
      );
      expect(server.refreshCount, 0);
      expect(auth.hasSessionMarker, isTrue);
    });

    test('a 500 from the API is not an auth problem', () async {
      api.forcedStatus = 500;
      final res = await client.get(url('/data'), headers: bearer(auth.token));
      expect(res.statusCode, 500);
      expect(server.refreshCount, 0);
    });

    test('refresh server 503: session kept', () async {
      server.validTokens.clear();
      server.failStatus = 503;
      final res = await client.get(url('/data'), headers: bearer(auth.token));
      expect(res.statusCode, 401);
      expect(auth.hasSessionMarker, isTrue);
    });
  });

  group('real session end', () {
    test('revoked refresh session: the 401 is returned and the app is signed out', () async {
      server.validTokens.clear();
      server.failStatus = 401;
      server.failBody = {'code': 'SESSION_REVOKED'};
      final ended = <SessionEndReason>[];
      auth.onSessionEnded.listen(ended.add);

      final res = await client.get(url('/data'), headers: bearer(auth.token));
      await Future<void>.delayed(Duration.zero);

      expect(res.statusCode, 401);
      expect(ended, [SessionEndReason.revoked]);
      expect(auth.token, isNull);
      expect(auth.hasSessionMarker, isFalse);
    });

    test('disabled account is reported as such', () async {
      server.validTokens.clear();
      server.failStatus = 401;
      server.failBody = {'code': 'ACCOUNT_DISABLED'};
      final ended = <SessionEndReason>[];
      auth.onSessionEnded.listen(ended.add);
      await client.get(url('/data'), headers: bearer(auth.token));
      await Future<void>.delayed(Duration.zero);
      expect(ended, [SessionEndReason.accountDisabled]);
    });
  });

  group('requests that must be left alone', () {
    test('other hosts are untouched (no token swap, no refresh)', () async {
      final seen = <http.BaseRequest>[];
      final other = AuthHttpClient(
        inner: MockClient((r) async {
          seen.add(r);
          return http.Response('nope', 401);
        }),
        auth: auth,
        apiBase: () => Uri.parse('https://api.test'),
      );
      final res = await other.get(
        Uri.parse('https://mailextraction.example.com/api/mails/'),
        headers: bearer('some-other-token'),
      );
      expect(res.statusCode, 401);
      expect(seen.single.headers['Authorization'], 'Bearer some-other-token');
      expect(server.refreshCount, 0);
    });

    test('requests without a bearer token (public endpoints) are untouched', () async {
      final res = await client.get(url('/auth/roles'));
      expect(res.statusCode, 401); // fake API rejects, but nothing else happens
      expect(server.refreshCount, 0);
      expect(api.calls, hasLength(1));
    });

    test('login/refresh/logout never trigger the retry machinery', () async {
      final res = await client.post(url('/auth/login'), headers: bearer('x'), body: '{}');
      expect(res.statusCode, 401);
      expect(server.refreshCount, 0);
      expect(api.calls, hasLength(1));
    });
  });

  test('close() on the per-call wrapper does not kill the shared client', () async {
    client.close();
    final res = await client.get(url('/data'), headers: bearer(auth.token));
    expect(res.statusCode, 200);
  });

  test('works through http.runWithClient, i.e. plain http.get() in app code', () async {
    server.validTokens.clear();
    final res = await http.runWithClient(
      () => http.get(url('/data'), headers: bearer(auth.token)),
      () => client,
    );
    expect(res.statusCode, 200);
    expect(server.refreshCount, 1);
  });
}

class _NetErr implements Exception {
  const _NetErr();
  @override
  String toString() => 'SocketException: Failed host lookup';
}
