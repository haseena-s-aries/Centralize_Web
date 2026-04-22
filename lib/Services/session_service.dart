import 'dart:convert';
import 'dart:html' as html;

class SessionService {
  // ── Same keys as Central app ──────────────────────────────────
  static const _kJwtKey = 'centralised_jwt';
  static const _kRoleKey = 'centralised_role';
  static const _kEmailKey = 'centralised_email';

  // ── Save session ──────────────────────────────────────────────
  static void saveSession({
    required String jwt,
    required String role,
    required String email,
  }) {
    html.window.localStorage[_kJwtKey] = jwt;
    html.window.localStorage[_kRoleKey] = role;
    html.window.localStorage[_kEmailKey] = email;
  }

  // ── Load session (null if missing or expired) ─────────────────
  static Map<String, String>? loadSession() {
    final jwt = html.window.localStorage[_kJwtKey];
    final role = html.window.localStorage[_kRoleKey];
    final email = html.window.localStorage[_kEmailKey];

    if (jwt == null || role == null || email == null) return null;

    if (_isJwtExpired(jwt)) {
      clearSession();
      return null;
    }

    return {'jwt': jwt, 'role': role, 'email': email};
  }

  // ── Clear session (logout) ────────────────────────────────────
  static void clearSession() {
    html.window.localStorage.remove(_kJwtKey);
    html.window.localStorage.remove(_kRoleKey);
    html.window.localStorage.remove(_kEmailKey);
  }

  // ── Getters ───────────────────────────────────────────────────
  static String? getToken() => html.window.localStorage[_kJwtKey];
  static String? getRole() => html.window.localStorage[_kRoleKey];
  static String? getEmail() => html.window.localStorage[_kEmailKey];

  // ── Session validity check ────────────────────────────────────
  static bool isSessionValid() {
    final token = getToken();
    if (token == null || token.isEmpty) return false;
    return !_isJwtExpired(token);
  }

  // ── JWT expiry check ──────────────────────────────────────────
  static bool _isJwtExpired(String token) {
    try {
      final parts = token.split('.');
      if (parts.length != 3) return true;
      final payload = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
      );
      final exp = payload['exp'];
      if (exp is! int) return true;
      return DateTime.now().toUtc().isAfter(
        DateTime.fromMillisecondsSinceEpoch(exp * 1000, isUtc: true),
      );
    } catch (_) {
      return true;
    }
  }
}
