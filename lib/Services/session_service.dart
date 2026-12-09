import 'auth_service.dart';

/// Legacy entry point kept so older call sites still compile.
///
/// It used to keep a second copy of the JWT in localStorage and clear it when
/// it expired. All session state now lives in [AuthService] (access token in
/// memory, refresh token in an HttpOnly cookie / secure storage), so this is
/// just a thin read-only view.
class SessionService {
  static String? getToken() => AuthService.getToken();
  static String? getRole() => AuthService.getRole();
  static String? getEmail() => AuthService.getEmail();
  static bool isSessionValid() => AuthService.isSessionValid();

  static Map<String, String>? loadSession() {
    final jwt = getToken();
    if (jwt == null || !isSessionValid()) return null;
    return {'jwt': jwt, 'role': getRole() ?? 'User', 'email': getEmail() ?? ''};
  }
}
