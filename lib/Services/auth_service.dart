import 'dart:convert';
import 'dart:html' as html;
import 'package:centraliseapp/ApiConfig.dart';
import 'package:centraliseapp/role_options.dart';

class AuthService {
  static const _kJwt = 'centralised_jwt';
  static const _kRole = 'centralised_role';
  static const _kEmail = 'centralised_email';
  static const _kApps = 'centralised_apps';
  static const _kRememberMe = 'centralised_remember_me';
  static const _legacyRememberKeys = [
    'remember_me',
    'rememberMe',
    'isRememberMe',
  ];

  static void _log(String message) {
    assert(() {
      print(message);
      return true;
    }());
  }

  static bool get isRememberMeEnabled =>
      html.window.localStorage[_kRememberMe] == 'true';

  static void saveSession(
    String jwt,
    String role,
    String email, [
    List<String>? enabledApps,
  ]) {
    _log('RememberMe/AuthService: saving persistent session');
    html.window.localStorage[_kRememberMe] = 'true';
    for (final key in _legacyRememberKeys) {
      html.window.localStorage.remove(key);
    }
    html.window.localStorage[_kJwt] = jwt;
    html.window.localStorage[_kRole] = role;
    html.window.localStorage[_kEmail] = email;
    if (enabledApps != null) {
      html.window.localStorage[_kApps] = enabledApps.join(',');
    }
  }

  static void clearSession() {
    _log('RememberMe/AuthService: clearing local session');
    html.window.localStorage.remove(_kJwt);
    html.window.localStorage.remove(_kRole);
    html.window.localStorage.remove(_kEmail);
    html.window.localStorage.remove(_kApps);
    html.window.localStorage.remove(_kRememberMe);
    for (final key in _legacyRememberKeys) {
      html.window.localStorage.remove(key);
    }
  }

  static String? getToken() {
    if (!isRememberMeEnabled) return null;
    return html.window.localStorage[_kJwt];
  }

  static String? getRole() => html.window.localStorage[_kRole];
  static String? getEmail() => html.window.localStorage[_kEmail];

  static List<String> getEnabledApps() {
    final raw = html.window.localStorage[_kApps] ?? '';
    if (raw.isNotEmpty) {
      return raw
          .split(',')
          .map((s) => s.trim().toLowerCase())
          .where((s) => s.isNotEmpty)
          .toList();
    }
    return getEnabledAppsFromToken();
  }

  static List<String> getEnabledAppsFromToken([String? jwt]) {
    final token = jwt ?? getToken();
    if (token == null || token.isEmpty) return [];
    return _extractEnabledApps(
      _decodeJwt(token),
    ).map((app) => app.toLowerCase()).toList();
  }

  static bool isSessionValid() {
    final token = getToken();
    if (token == null || token.isEmpty) return false;
    return !_isExpired(token);
  }

  // ── Refresh app access from API on every dashboard load ───────
  static Future<List<String>> refreshAppAccess() async {
    final session = await refreshSession();
    final refreshed = session?.enabledApps ?? const <String>[];
    if (refreshed.isNotEmpty) return refreshed;
    return getEnabledApps();
  }

  static Future<AuthSession?> refreshSession() async {
    try {
      if (!isRememberMeEnabled) {
        _log(
          'RememberMe/AuthService: refresh blocked because remember flag is off',
        );
        clearSession();
        return null;
      }

      final token = getToken();
      if (token != null && token.isNotEmpty && _isExpired(token)) {
        clearSession();
        return null;
      }

      final response = await _sessionRequest(token);

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final refreshedToken = (data['token'] as String?) ?? token;
        if (refreshedToken == null || refreshedToken.isEmpty) return null;
        final payload = _decodeJwt(refreshedToken);
        final rawApps = data['enabledApps'];
        final enabledApps = rawApps is List
            ? rawApps.map((a) => a.toString()).toList()
            : _extractEnabledApps(payload);

        final role = (data['role'] as String?)?.isNotEmpty == true
            ? data['role'] as String
            : _deriveRole(payload, enabledApps);
        final email =
            (data['email'] ?? payload['email'] ?? payload['sub'] ?? '')
                .toString();

        saveSession(refreshedToken, role, email, enabledApps);
        return AuthSession(
          token: refreshedToken,
          role: role,
          email: email,
          enabledApps: enabledApps,
        );
      }

      if (response.statusCode == 401 || response.statusCode == 403) {
        clearSession();
        return null;
      }
    } catch (_) {}
    return null;
  }

  static Future<_SimpleResponse> _sessionRequest(String? token) async {
    final headers = <String, String>{'Content-Type': 'application/json'};
    if (token != null && token.isNotEmpty) {
      headers['Authorization'] = 'Bearer $token';
    }

    final request = await html.HttpRequest.request(
      '${ApiConfig.baseUrl}/auth/session',
      method: 'GET',
      requestHeaders: headers,
      withCredentials: true,
    ).timeout(const Duration(seconds: 12));

    return _SimpleResponse(request.status ?? 0, request.responseText ?? '');
  }

  static Future<AuthResult> loginWithCentral(
    String identifier,
    String password,
  ) async {
    try {
      final response = await html.HttpRequest.request(
        '${ApiConfig.baseUrl}/auth/login',
        method: 'POST',
        requestHeaders: const {'Content-Type': 'application/json'},
        sendData: jsonEncode({'email': identifier, 'password': password}),
        withCredentials: true,
      );

      final data = jsonDecode(response.responseText ?? '{}');

      if (response.status == 200) {
        final token = data['token'] as String?;
        if (token == null) return AuthResult.error('Token missing.');

        final payload = _decodeJwt(token);
        final enabledApps = _extractEnabledApps(payload);
        final role = (payload['role'] as String?)?.isNotEmpty == true
            ? payload['role'] as String
            : _deriveRole(payload, enabledApps);
        final email = (payload['email'] ?? payload['sub'] ?? '').toString();

        return AuthResult.success(token: token, role: role, email: email);
      } else if (response.status == 202) {
        return AuthResult.requiresSetup(
          requiresEmail: data['requiresEmail'] as bool? ?? false,
          employeeCode: data['employeeCode'] as String? ?? identifier,
          email: data['email'] as String? ?? '',
        );
      } else if (response.status == 403) {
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

  static bool handleSsoToken(String token) {
    try {
      if (_isExpired(token)) return false;
      final payload = _decodeJwt(token);
      final enabledApps = _extractEnabledApps(payload);
      final role = (payload['role'] as String?)?.isNotEmpty == true
          ? payload['role'] as String
          : _deriveRole(payload, enabledApps);
      final email = (payload['email'] ?? payload['sub'] ?? '').toString();
      saveSession(token, role, email, enabledApps);
      return true;
    } catch (_) {
      return false;
    }
  }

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

  static List<String> _extractEnabledApps(Map<String, dynamic> payload) {
    final raw = payload['enabled_apps'];
    if (raw is List) return raw.map((a) => a.toString().trim()).toList();
    if (raw is String && raw.isNotEmpty) {
      return raw.split(',').map((s) => s.trim()).toList();
    }
    return [];
  }

  static String _deriveRole(Map<String, dynamic> payload, List<String> apps) {
    final isAdmin =
        payload['is_admin'] == true ||
        payload['is_admin']?.toString().toLowerCase() == 'true';
    final normalizedApps = apps.map((a) => a.toLowerCase()).toSet();

    if (isAdmin || normalizedApps.contains('centraladmin')) return 'Admin';
    final appRoles = _extractAppRoles(payload);
    if (appRoles.contains('Sr Manager')) return 'Sr Manager';
    if (appRoles.contains('Manager')) return 'Manager';
    return 'User';
  }

  static Set<String> _extractAppRoles(Map<String, dynamic> payload) {
    final roles = <String>{};
    final raw = payload['app_roles'] ?? payload['appRoles'];
    if (raw is Map) {
      for (final value in raw.values) {
        roles.add(value.toString().trim());
      }
    } else if (raw is List) {
      for (final item in raw) {
        final text = item.toString();
        final role = text.contains(':') ? text.split(':').skip(1).join(':') : text;
        roles.add(role.trim());
      }
    } else if (raw is String && raw.isNotEmpty) {
      for (final item in raw.split(',')) {
        final role = item.contains(':') ? item.split(':').skip(1).join(':') : item;
        roles.add(role.trim());
      }
    }
    return roles
        .map(normalizeAppRole)
        .where((role) => appRoleOptions.contains(role))
        .toSet();
  }

  static bool _isExpired(String token) {
    try {
      final payload = _decodeJwt(token);
      final exp = payload['exp'];
      final seconds = exp is int
          ? exp
          : exp is num
          ? exp.toInt()
          : int.tryParse(exp?.toString() ?? '');
      if (seconds == null) return true;
      return DateTime.now().toUtc().isAfter(
        DateTime.fromMillisecondsSinceEpoch(seconds * 1000, isUtc: true),
      );
    } catch (_) {
      return true;
    }
  }
}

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

class _SimpleResponse {
  final int statusCode;
  final String body;

  const _SimpleResponse(this.statusCode, this.body);
}
