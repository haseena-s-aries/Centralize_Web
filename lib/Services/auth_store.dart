import 'dart:async';

/// Storage keys. Kept identical to the previous implementation so existing
/// installs keep their remember-me flag and theme across the update.
class AuthKeys {
  static const rememberMe = 'centralised_remember_me'; // "a session may exist" marker
  static const email = 'centralised_email';
  static const role = 'centralised_role';
  static const apps = 'centralised_apps';
  static const deviceId = 'centralised_device_id';
  static const refreshToken = 'centralised_refresh_token'; // native only
  static const pendingLogout = 'centralised_pending_logout';

  /// Previous versions kept the access token in localStorage. It is purged on
  /// startup; it is no longer stored anywhere persistent.
  static const legacyJwt = 'centralised_jwt';
  static const legacyRememberKeys = ['remember_me', 'rememberMe', 'isRememberMe'];
}

/// Persistence for the session.
///
///  * Web    -> localStorage for NON-secret values only. The refresh token is
///              an HttpOnly cookie that JavaScript cannot read ([usesCookies]).
///  * Native -> flutter_secure_storage (Keychain / EncryptedSharedPreferences),
///              including the refresh token.
abstract class AuthStore {
  /// True when the refresh token is carried by an HttpOnly cookie.
  bool get usesCookies;

  /// web | android | ios | native
  String get platform;

  Future<void> init();
  String? read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);

  /// Emits the changed key when ANOTHER tab/window changes storage.
  Stream<String?> get onExternalChange;
}

/// In-memory store (tests, and a safe fallback).
class MemoryAuthStore implements AuthStore {
  MemoryAuthStore({this.usesCookies = true, this.platform = 'web'});

  @override
  final bool usesCookies;
  @override
  final String platform;

  final Map<String, String> data = {};
  final StreamController<String?> _external = StreamController.broadcast();

  @override
  Future<void> init() async {}
  @override
  String? read(String key) => data[key];
  @override
  Future<void> write(String key, String value) async => data[key] = value;
  @override
  Future<void> delete(String key) async => data.remove(key);
  @override
  Stream<String?> get onExternalChange => _external.stream;

  /// Test hook: simulate another tab touching [key].
  void simulateExternalChange(String? key) => _external.add(key);
}
