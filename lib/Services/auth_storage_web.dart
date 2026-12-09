// ignore: avoid_web_libraries_in_flutter
import 'dart:html' as html;

import 'dart:async';

import 'auth_store.dart';

/// Browser implementation. Only non-secret values are stored; the refresh
/// token lives in an HttpOnly cookie managed by the browser.
class PlatformAuthStore implements AuthStore {
  @override
  bool get usesCookies => true;

  @override
  Future<void> init() async {}

  @override
  String? read(String key) => html.window.localStorage[key];

  @override
  Future<void> write(String key, String value) async {
    html.window.localStorage[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    html.window.localStorage.remove(key);
  }

  /// Fires when ANOTHER tab changes a key (the `storage` event is never raised
  /// in the tab that made the change). Used to mirror an explicit logout.
  @override
  Stream<String?> get onExternalChange => html.window.onStorage.map((e) => e.key);

  @override
  String get platform => 'web';
}
