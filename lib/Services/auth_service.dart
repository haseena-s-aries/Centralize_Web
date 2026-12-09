import 'dart:convert';

import 'package:centraliseapp/ApiConfig.dart';
import 'package:centraliseapp/role_options.dart';

import 'auth_session_manager.dart';
import 'auth_storage.dart';
import 'http_client_factory.dart';

export 'auth_session_manager.dart'
    show
        AuthSession,
        RefreshOutcome,
        RestoreResult,
        RestoreStatus,
        SessionEndReason;

/// Static facade over [AuthSessionManager] — the shape the rest of the app
/// already uses.
///
/// Persistent login in one paragraph: the access token (JWT, ~1h) lives only in
/// memory. The long-lived credential is a rotating refresh token — an HttpOnly,
/// Secure cookie on web, Flutter Secure Storage on Android/iOS — which the
/// backend stores hashed, per device. On every start [restoreSession] trades it
/// for a fresh access token; afterwards `AuthHttpClient` refreshes on demand.
class AuthService {
  /// Replaceable for tests.
  static AuthSessionManager manager = AuthSessionManager(
    store: PlatformAuthStore(),
    baseUrl: () => ApiConfig.baseUrl,
    authClient: createCredentialedClient(),
    deriveRole: _deriveRole,
  );

  // ── lifecycle ─────────────────────────────────────────────────────────
  static Future<void> init() => manager.init();
  static Future<RestoreResult> restoreSession() => manager.restore();
  static Future<void> ensureFresh() => manager.ensureFresh();
  static Stream<SessionEndReason> get onSessionEnded => manager.onSessionEnded;

  // ── session state ─────────────────────────────────────────────────────
  static bool get hasRememberedSession => manager.hasSessionMarker;

  /// Memory-only access token (null when signed out).
  static String? getToken() => manager.token;
  static String? getRole() => manager.role;
  static String? getEmail() => manager.email;
  static Map<String, String> get deviceHeaders => manager.deviceHeaders;

  static List<String> getEnabledApps() {
    final apps = manager.enabledApps;
    if (apps.isNotEmpty) {
      return apps
          .map((s) => s.trim().toLowerCase())
          .where((s) => s.isNotEmpty)
          .toList();
    }
    return getEnabledAppsFromToken();
  }

  static List<String> getEnabledAppsFromToken([String? jwt]) {
    final token = jwt ?? getToken();
    if (token == null || token.isEmpty) return [];
    return AuthSessionManager.extractEnabledApps(
      AuthSessionManager.decodeJwt(token),
    ).map((app) => app.toLowerCase()).toList();
  }

  static bool isSessionValid() => manager.hasValidAccessToken;

  // ── refresh ───────────────────────────────────────────────────────────
  /// Re-reads app access from the server (the dashboard calls this on load).
  /// Never signs the user out because of a network problem.
  static Future<List<String>> refreshAppAccess() async {
    final session = await refreshSession();
    final refreshed = session?.enabledApps ?? const <String>[];
    if (refreshed.isNotEmpty) return refreshed;
    return getEnabledApps();
  }

  static Future<AuthSession?> refreshSession() => manager.refreshSession();

  // ── login / logout ────────────────────────────────────────────────────
  /// Finish a successful `/auth/login` (decoded JSON body).
  static Future<void> completeLogin(Map<String, dynamic> loginResponse) =>
      manager.completeLogin(loginResponse);

  static Future<void> logout() => manager.logout();

  static Future<AuthResult> loginWithCentral(
    String identifier,
    String password, {
    bool rememberMe = true,
  }) async {
    try {
      final response = await createCredentialedClient().post(
        Uri.parse('${ApiConfig.baseUrl}/auth/login'),
        headers: {'Content-Type': 'application/json', ...deviceHeaders},
        body: jsonEncode({
          'email': identifier,
          'password': password,
          'rememberMe': rememberMe,
        }),
      );
      final data = jsonDecode(
        response.body.isEmpty ? '{}' : response.body,
      ) as Map<String, dynamic>;

      if (response.statusCode == 200) {
        final token = data['token'] as String?;
        if (token == null) return AuthResult.error('Token missing.');
        await completeLogin(data);
        return AuthResult.success(
          token: token,
          role: getRole() ?? 'User',
          email: getEmail() ?? '',
        );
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
      }
      return AuthResult.error(
        (data['error'] ?? data['message'] ?? 'Login failed.').toString(),
      );
    } catch (e) {
      return AuthResult.error('Connection error. Please try again.');
    }
  }

  /// Token handed over by another app (`?token=` redirect).
  static bool handleSsoToken(String token) => manager.acceptExternalToken(token);

  // ── role helpers ──────────────────────────────────────────────────────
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
