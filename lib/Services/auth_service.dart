import 'dart:convert';
import 'dart:html' as html;
import 'package:http/http.dart' as http;

class AuthService {
  // ── Session keys — same as Central app ────────────────────────
  static const _kJwt = 'centralised_jwt';
  static const _kRole = 'centralised_role';
  static const _kEmail = 'centralised_email';

  // ── Save / Clear / Get ────────────────────────────────────────
  static void saveSession(String jwt, String role, String email) {
    html.window.localStorage[_kJwt] = jwt;
    html.window.localStorage[_kRole] = role;
    html.window.localStorage[_kEmail] = email;
  }

  static void clearSession() {
    html.window.localStorage.remove(_kJwt);
    html.window.localStorage.remove(_kRole);
    html.window.localStorage.remove(_kEmail);
  }

  static String? getToken() => html.window.localStorage[_kJwt];
  static String? getRole() => html.window.localStorage[_kRole];
  static String? getEmail() => html.window.localStorage[_kEmail];

  static bool isSessionValid() {
    final token = getToken();
    if (token == null || token.isEmpty) return false;
    return !_isExpired(token);
  }

  // ── Central Auth login ────────────────────────────────────────
  static Future<AuthResult> loginWithCentral(
    String identifier,
    String password,
  ) async {
    try {
      final response = await http.post(
        Uri.parse('https://139.5.189.155:443/auth/login'),
        headers: const {'Content-Type': 'application/json'},
        body: jsonEncode({'email': identifier, 'password': password}),
      );

      final data = jsonDecode(response.body);

      if (response.statusCode == 200) {
        final token = data['token'] as String?;
        if (token == null) return AuthResult.error('Token missing.');

        final payload = _decodeJwt(token);
        final role = payload['role'] as String? ?? '';
        final email = (payload['email'] ?? payload['sub'] ?? '').toString();

        saveSession(token, role, email);
        return AuthResult.success(token: token, role: role, email: email);
      } else if (response.statusCode == 202) {
        return AuthResult.requiresSetup(
          requiresEmail: data['requiresEmail'] as bool? ?? false,
          employeeCode: data['employeeCode'] as String? ?? identifier,
          email: data['email'] as String? ?? '',
        );
      } else if (response.statusCode == 403) {
        return AuthResult.needsOtp(
          message: (data['error'] ?? data['message'] ?? '').toString(),
          email: data['email'] as String? ?? '',
        );
      } else {
        return AuthResult.error(
          (data['error'] ?? data['message'] ?? 'Login failed.').toString(),
        );
      }
    } catch (e) {
      return AuthResult.error('Connection error. Please try again.');
    }
  }

  // ── Token received from SSO URL (?token=...) ──────────────────
  // Called by SplashPage when Central app redirects with token
  static bool handleSsoToken(String token) {
    try {
      if (_isExpired(token)) return false;
      final payload = _decodeJwt(token);
      final role = payload['role'] as String? ?? '';
      final email = (payload['email'] ?? payload['sub'] ?? '').toString();
      saveSession(token, role, email);
      return true;
    } catch (_) {
      return false;
    }
  }

  // ── Plasma API helpers — token auto-attached ──────────────────
  static const String _plasmaBase = 'https://localhost:7261';

  static Future<http.Response> plasmaGet(String endpoint) {
    return http.get(
      Uri.parse('$_plasmaBase$endpoint'),
      headers: {
        'Authorization': 'Bearer ${getToken()}',
        'Content-Type': 'application/json',
      },
    );
  }

  static Future<http.Response> plasmaPost(
    String endpoint,
    Map<String, dynamic> body,
  ) {
    return http.post(
      Uri.parse('$_plasmaBase$endpoint'),
      headers: {
        'Authorization': 'Bearer ${getToken()}',
        'Content-Type': 'application/json',
      },
      body: jsonEncode(body),
    );
  }

  static Future<http.Response> plasmaDelete(String endpoint) {
    return http.delete(
      Uri.parse('$_plasmaBase$endpoint'),
      headers: {
        'Authorization': 'Bearer ${getToken()}',
        'Content-Type': 'application/json',
      },
    );
  }

  static Future<http.Response> plasmaPut(
    String endpoint,
    Map<String, dynamic> body,
  ) {
    return http.put(
      Uri.parse('$_plasmaBase$endpoint'),
      headers: {
        'Authorization': 'Bearer ${getToken()}',
        'Content-Type': 'application/json',
      },
      body: jsonEncode(body),
    );
  }

  // ── JWT helpers ───────────────────────────────────────────────
  static Map<String, dynamic> _decodeJwt(String token) {
    try {
      final parts = token.split('.');
      if (parts.length != 3) return {};
      return jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
      );
    } catch (_) {
      return {};
    }
  }

  static bool _isExpired(String token) {
    try {
      final payload = _decodeJwt(token);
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

// ── Result wrapper ─────────────────────────────────────────────
class AuthResult {
  final bool isSuccess;
  final bool needsEmailSetup;
  final bool needsOtpFlow;
  final String? token;
  final String? role;
  final String? email;
  final String? employeeCode;
  final bool requiresEmail;
  final String? errorMessage;

  const AuthResult._({
    required this.isSuccess,
    this.needsEmailSetup = false,
    this.needsOtpFlow = false,
    this.token,
    this.role,
    this.email,
    this.employeeCode,
    this.requiresEmail = false,
    this.errorMessage,
  });

  factory AuthResult.success({
    required String token,
    required String role,
    required String email,
  }) => AuthResult._(isSuccess: true, token: token, role: role, email: email);

  factory AuthResult.error(String message) =>
      AuthResult._(isSuccess: false, errorMessage: message);

  factory AuthResult.requiresSetup({
    required bool requiresEmail,
    required String employeeCode,
    required String email,
  }) => AuthResult._(
    isSuccess: false,
    needsEmailSetup: true,
    requiresEmail: requiresEmail,
    employeeCode: employeeCode,
    email: email,
  );

  factory AuthResult.needsOtp({
    required String message,
    required String email,
  }) => AuthResult._(
    isSuccess: false,
    needsOtpFlow: true,
    email: email,
    errorMessage: message,
  );
}
