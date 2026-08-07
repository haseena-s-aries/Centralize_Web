import 'package:centraliseapp/ApiConfig.dart';
import 'package:centraliseapp/DeferredDashboardPage.dart';
import 'package:centraliseapp/Services/auth_service.dart';

import 'package:centraliseapp/forgot_password_page.dart'
    deferred as forgot_flow;
import 'package:centraliseapp/register_page.dart' deferred as register_flow;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'dart:html' as html;

void _log(String msg) {
  assert(() {
    debugPrint(msg);
    return true;
  }());
}

Map<String, dynamic> _decodeJwtPayload(String token) {
  final parts = token.split('.');
  if (parts.length != 3) throw Exception('Invalid JWT format');
  final normalized = base64Url.normalize(parts[1]);
  return json.decode(utf8.decode(base64Url.decode(normalized)))
      as Map<String, dynamic>;
}

bool _isJwtExpired(Map<String, dynamic> payload) {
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
}

const _kJwtKey = 'centralised_jwt';
const _kEmailKey = 'centralised_email';
const _kRoleKey = 'centralised_role';
const _kThemeKey = 'centralised_theme'; // NEW: persist theme preference
const _kAppsKey = 'centralised_apps'; // NEW
const _kLoggedOutTokenKey = 'centralised_logged_out_token';
const _kRememberMeKey = 'centralised_remember_me';
const _legacyRememberKeys = ['remember_me', 'rememberMe', 'isRememberMe'];
void _saveSession(String jwt, String email, List<String> enabledApps) {
  _log('RememberMe: saving persistent session');
  html.window.localStorage[_kRememberMeKey] = 'true';
  for (final key in _legacyRememberKeys) {
    html.window.localStorage.remove(key);
  }

  html.window.localStorage[_kJwtKey] = jwt;
  html.window.localStorage[_kEmailKey] = email;
  html.window.localStorage[_kAppsKey] = enabledApps.join(',');

  String role = _deriveRoleFromApps(enabledApps);
  try {
    final payload = _decodeJwtPayload(jwt);
    final tokenRole = payload['role'] as String?;
    role = tokenRole?.isNotEmpty == true
        ? tokenRole!
        : _deriveRoleFromApps(
            enabledApps,
            isAdmin: payload['is_admin']?.toString().toLowerCase() == 'true',
          );
  } catch (_) {}

  html.window.localStorage[_kJwtKey] = jwt;
  html.window.localStorage[_kEmailKey] = email;
  html.window.localStorage[_kAppsKey] = enabledApps.join(','); // NEW
  html.window.localStorage[_kRoleKey] = role;
}

void _clearSession() {
  _log('RememberMe: clearing local session');
  html.window.localStorage.remove(_kJwtKey);
  html.window.localStorage.remove(_kEmailKey);
  html.window.localStorage.remove(_kRoleKey);
  html.window.localStorage.remove(_kAppsKey);
  html.window.localStorage.remove(_kRememberMeKey);
  for (final key in _legacyRememberKeys) {
    html.window.localStorage.remove(key);
  }
}

void _stripUrlToken() {
  html.window.history.replaceState(
    null,
    html.document.title,
    html.window.location.pathname,
  );
}

void _markLoggedOutToken(String? token) {
  final value = (token ?? '').trim();
  if (value.isNotEmpty) {
    html.window.localStorage[_kLoggedOutTokenKey] = value;
  }
}

Future<void> _clearServerSessionCookie() async {
  try {
    _log('RememberMe: clearing server auth cookie');
    await html.HttpRequest.request(
      '${ApiConfig.baseUrl}/auth/logout',
      method: 'POST',
      withCredentials: true,
    ).timeout(const Duration(seconds: 8));
  } catch (e) {
    _log('RememberMe: server cookie clear failed: $e');
  }
}

String _deriveRoleFromApps(List<String> enabledApps, {bool isAdmin = false}) {
  final apps = enabledApps.map((a) => a.toLowerCase()).toSet();
  if (isAdmin || apps.contains('centraladmin')) return 'Admin';
  return 'User';
}

void main() {
  final inboundToken =
      Uri.base.queryParameters['token'] ??
      Uri.base.queryParameters['access_token'];
  if (inboundToken != null && inboundToken.isNotEmpty) {
    final loggedOutToken = html.window.localStorage[_kLoggedOutTokenKey] ?? '';
    final accepted = loggedOutToken == inboundToken
        ? false
        : AuthService.handleSsoToken(inboundToken);
    if (accepted) {
      html.window.localStorage.remove(_kLoggedOutTokenKey);
      _stripUrlToken();
    } else if (loggedOutToken == inboundToken) {
      _stripUrlToken();
    }
  }

  final rawToken = html.window.localStorage[_kJwtKey] ?? '';
  final rawEmail = html.window.localStorage[_kEmailKey] ?? 'User';
  final rawApps = html.window.localStorage[_kAppsKey] ?? ''; // NEW
  final rememberMeEnabled = html.window.localStorage[_kRememberMeKey] == 'true';
  final savedTheme = html.window.localStorage[_kThemeKey] ?? 'light';

  String? validJwt;
  String email = 'User';
  List<String> enabledApps = []; // NEW

  _log('RememberMe: startup flag centralised_remember_me=$rememberMeEnabled');

  if (!rememberMeEnabled && rawToken.isNotEmpty) {
    _log('RememberMe: startup restore blocked; clearing stale local token');
    _clearSession();
  } else if (rawToken.isNotEmpty) {
    try {
      final payload = _decodeJwtPayload(rawToken);
      if (!_isJwtExpired(payload)) {
        validJwt = rawToken;
        email = rawEmail;
        enabledApps = rawApps.isEmpty
            ? []
            : rawApps.split(',').map((s) => s.trim()).toList(); // NEW
        _log('✅ Valid token found for: $email apps: $enabledApps');
      } else {
        _log('⚠️ Token expired — clearing session');
        _clearSession();
      }
    } catch (e) {
      _log('❌ Invalid token: $e — clearing session');
      _clearSession();
    }
  } else {
    _log('ℹ️ No token found');
  }

  WidgetsFlutterBinding.ensureInitialized();

  final isDark = savedTheme == 'dark';
  // ... rest unchanged ...

  runApp(
    MyApp(
      initialJwt: validJwt,
      initialEmail: email,
      initialEnabledApps: enabledApps, // NEW
      initialThemeMode: isDark ? ThemeMode.dark : ThemeMode.light,
    ),
  );
}

// ════════════════════════════════════════════════════════════════════════════
// APP
// ════════════════════════════════════════════════════════════════════════════
class MyApp extends StatefulWidget {
  final String? initialJwt;
  final String initialEmail;
  final List<String> initialEnabledApps; // NEW
  final ThemeMode initialThemeMode;

  const MyApp({
    super.key,
    this.initialJwt,
    this.initialEmail = 'User',
    this.initialEnabledApps = const [], // NEW
    this.initialThemeMode = ThemeMode.light,
  });

  static _MyAppState? of(BuildContext context) =>
      context.findAncestorStateOfType<_MyAppState>();

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  late ThemeMode _themeMode;

  @override
  void initState() {
    super.initState();
    _themeMode = widget.initialThemeMode;
  }

  void toggleTheme() {
    setState(() {
      _themeMode = _themeMode == ThemeMode.light
          ? ThemeMode.dark
          : ThemeMode.light;
    });
    final isLight = _themeMode == ThemeMode.light;
    html.window.localStorage[_kThemeKey] = isLight ? 'light' : 'dark';
    if (isLight) {
      html.document.body?.style.background =
          'linear-gradient(135deg, #F0F0F8 0%, #E8E4F8 100%)';
    } else {
      html.document.body?.style.background =
          'linear-gradient(135deg, #0D0F1A 0%, #1a1035 100%)';
    }
  }

  bool get isLight => _themeMode == ThemeMode.light;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'OneApp',
      debugShowCheckedModeBanner: false,
      themeMode: _themeMode,
      theme: ThemeData(
        brightness: Brightness.light,
        primarySwatch: Colors.blue,
        scaffoldBackgroundColor: const Color(0xFFF0F0F8),
      ),
      darkTheme: ThemeData(
        brightness: Brightness.dark,
        primarySwatch: Colors.blue,
        scaffoldBackgroundColor: const Color(0xFF0D0F1A),
      ),
      home: AuthWrapper(
        initialJwt: widget.initialJwt,
        initialEmail: widget.initialEmail,
        initialEnabledApps: widget.initialEnabledApps, // NEW
      ),
    );
  }
}

// ════════════════════════════════════════════════════════════════════════════
// AUTH WRAPPER
// ════════════════════════════════════════════════════════════════════════════
class StartupSplash extends StatelessWidget {
  const StartupSplash({super.key});

  @override
  Widget build(BuildContext context) {
    final isLight = Theme.of(context).brightness == Brightness.light;
    final background = isLight
        ? const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFF0F0F8), Color(0xFFE8E4F8)],
          )
        : const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF0D0F1A), Color(0xFF1A1035)],
          );
    final textMuted = isLight ? const Color(0xFF6B7280) : Colors.white70;

    return Scaffold(
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: BoxDecoration(gradient: background),
        child: Stack(
          children: [
            Positioned(
              top: -80,
              right: MediaQuery.of(context).size.width * 0.12,
              child: Container(
                width: 240,
                height: 240,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xFF6C63FF).withOpacity(0.18),
                ),
              ),
            ),
            Positioned(
              bottom: 90,
              left: MediaQuery.of(context).size.width * 0.1,
              child: Container(
                width: 180,
                height: 180,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xFF3ECFFF).withOpacity(0.14),
                ),
              ),
            ),
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 58,
                    height: 58,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF6C63FF), Color(0xFF3ECFFF)],
                      ),
                      borderRadius: BorderRadius.circular(18),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF6C63FF).withOpacity(0.32),
                          blurRadius: 38,
                          offset: const Offset(0, 16),
                        ),
                      ],
                    ),
                    child: const Icon(
                      Icons.apps_rounded,
                      color: Colors.white,
                      size: 28,
                    ),
                  ),
                  const SizedBox(height: 18),
                  ShaderMask(
                    shaderCallback: (b) => const LinearGradient(
                      colors: [Color(0xFF6C63FF), Color(0xFF3ECFFF)],
                    ).createShader(b),
                    child: const Text(
                      'OneApp',
                      style: TextStyle(
                        fontSize: 42,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                        letterSpacing: 0,
                        height: 1,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Your unified workspace.\nOne login, every tool.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 15,
                      height: 1.55,
                      color: textMuted,
                    ),
                  ),
                  const SizedBox(height: 28),
                  const SizedBox(
                    width: 32,
                    height: 32,
                    child: CircularProgressIndicator(
                      strokeWidth: 3,
                      valueColor: AlwaysStoppedAnimation<Color>(
                        Color(0xFF6C63FF),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class AuthWrapper extends StatefulWidget {
  final String? initialJwt;
  final String initialEmail;
  final List<String> initialEnabledApps; // NEW

  const AuthWrapper({
    super.key,
    this.initialJwt,
    this.initialEmail = 'User',
    this.initialEnabledApps = const [], // NEW
  });
  @override
  State<AuthWrapper> createState() => _AuthWrapperState();
}

class _AuthWrapperState extends State<AuthWrapper> {
  late String? _jwt;
  late String _email;
  late List<String> _enabledApps; // NEW
  late bool _sessionPersisted;
  bool _checkingSession = true;
  StreamSubscription<html.PopStateEvent>? _popStateSub;
  StreamSubscription<html.Event>? _focusSub;

  @override
  void initState() {
    super.initState();

    _jwt = widget.initialJwt;
    _email = widget.initialEmail;
    _enabledApps = widget.initialEnabledApps;

    _popStateSub = html.window.onPopState.listen((_) => _syncLogoutState());
    _focusSub = html.window.onFocus.listen((_) => _syncLogoutState());

    final rememberMeEnabled =
        html.window.localStorage[_kRememberMeKey] == 'true';

    final hasRememberedSession =
        rememberMeEnabled && _jwt != null && _jwt!.isNotEmpty;

    if (hasRememberedSession) {
      _sessionPersisted = true;
      _checkingSession = false;
      return;
    }

    _jwt = null;
    _email = 'User';
    _enabledApps = [];
    _sessionPersisted = false;

    if (!rememberMeEnabled) {
      _clearSession();
      _checkingSession = false;
      return;
    }

    _checkingSession = true;

    AuthService.refreshSession()
        .then((session) {
          if (!mounted) return;
          if (session == null) {
            final stillValid = AuthService.isSessionValid();
            setState(() {
              if (stillValid) {
                _jwt = AuthService.getToken() ?? _jwt;
                _email = AuthService.getEmail() ?? _email;
                _enabledApps = AuthService.getEnabledApps();
                _sessionPersisted = true;
              } else {
                _jwt = null;
                _email = 'User';
                _enabledApps = [];
                _sessionPersisted = false;
              }
              _checkingSession = false;
            });
          } else {
            setState(() {
              _jwt = session.token;
              _email = session.email.isEmpty ? _email : session.email;
              _enabledApps = session.enabledApps;
              _sessionPersisted = true;
              _checkingSession = false;
            });
          }
        })
        .catchError((_) {
          if (!mounted) return;
          setState(() {
            _checkingSession = false;
          });
        });
  }

  void _syncLogoutState() {
    if (!mounted) return;
    final token = html.window.localStorage[_kJwtKey] ?? '';
    if (_sessionPersisted && token.isEmpty && (_jwt?.isNotEmpty ?? false)) {
      setState(() {
        _jwt = null;
        _email = 'User';
        _enabledApps = [];
        _sessionPersisted = false;
      });
    }
  }

  @override
  void dispose() {
    _popStateSub?.cancel();
    _focusSub?.cancel();
    super.dispose();
  }

  Future<void> _handleLogout() async {
    debugPrint('🚪 Logout');
    final loggedOutToken = _jwt ?? html.window.localStorage[_kJwtKey];
    await _clearServerSessionCookie();
    _clearSession();
    _markLoggedOutToken(loggedOutToken);
    _stripUrlToken();
    setState(() {
      _jwt = null;
      _email = 'User';
      _enabledApps = []; // NEW
      _sessionPersisted = false;
      _checkingSession = false;
    });
  }

  // UPDATED: role removed from callback
  void _handleLoginSuccess(
    String jwt,
    String email,
    List<String> enabledApps,
    bool rememberMe,
  ) {
    _log('RememberMe: login success callback rememberMe=$rememberMe');
    if (rememberMe) {
      _saveSession(jwt, email, enabledApps);
    } else {
      _log('RememberMe: token save skipped; clearing cookie/local storage');
      _clearSession(); // ensure nothing persists
      unawaited(_clearServerSessionCookie());
    }
    if (mounted) {
      setState(() {
        _jwt = jwt;
        _email = email;
        _enabledApps = enabledApps; // NEW
        _sessionPersisted = rememberMe;
        _checkingSession = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_checkingSession) {
      return const StartupSplash();
    }

    if (_jwt == null || _jwt!.isEmpty) {
      return LoginPage(onLoginSuccess: _handleLoginSuccess);
    }
    return DeferredDashboardPage(
      jwt: _jwt!,
      email: _email,
      enabledApps: _enabledApps, // NEW
      onLogout: _handleLogout,
    );
  }
}

// ════════════════════════════════════════════════════════════════════════════
// THEME COLORS HELPER
// ════════════════════════════════════════════════════════════════════════════
class _C {
  final bool isLight;
  const _C(this.isLight);

  // Page background
  Color get pageBg =>
      isLight ? const Color(0xFFF0F0F8) : const Color(0xFF0D0F1A);

  // Card
  Color get cardBg =>
      isLight ? Colors.white.withOpacity(0.92) : Colors.white.withOpacity(0.04);
  Color get cardBorder => isLight
      ? const Color(0xFF6C63FF).withOpacity(0.15)
      : Colors.white.withOpacity(0.09);

  // Fields
  Color get fieldBg => isLight
      ? const Color(0xFF6C63FF).withOpacity(0.05)
      : Colors.white.withOpacity(0.06);
  Color get fieldBorder => isLight
      ? const Color(0xFF6C63FF).withOpacity(0.18)
      : Colors.white.withOpacity(0.09);

  // Prefix area
  Color get prefixBg => isLight
      ? const Color(0xFF6C63FF).withOpacity(0.10)
      : const Color(0xFF6C63FF).withOpacity(0.12);
  Color get prefixText =>
      isLight ? const Color(0xFF4f46e5) : const Color(0xFF9B8FFF);

  // Text
  Color get textPrimary => isLight ? const Color(0xFF0D0F1A) : Colors.white;
  Color get textSecondary => isLight
      ? const Color(0xFF0D0F1A).withOpacity(0.55)
      : Colors.white.withOpacity(0.5);
  Color get textMuted => isLight
      ? const Color(0xFF0D0F1A).withOpacity(0.45)
      : Colors.white.withOpacity(0.4);
  Color get textHint => isLight
      ? const Color(0xFF0D0F1A).withOpacity(0.28)
      : Colors.white.withOpacity(0.22);
  Color get textLabel => isLight
      ? const Color(0xFF0D0F1A).withOpacity(0.6)
      : Colors.white.withOpacity(0.55);

  // Preview / hint row
  Color get previewGreen =>
      isLight ? const Color(0xFF0D9488) : const Color(0xFF34D399);
  Color get hintColor => isLight
      ? const Color(0xFF0D0F1A).withOpacity(0.32)
      : Colors.white.withOpacity(0.28);

  // Divider / or
  Color get divider => isLight
      ? const Color(0xFF0D0F1A).withOpacity(0.08)
      : Colors.white.withOpacity(0.08);
  Color get orText => isLight
      ? const Color(0xFF0D0F1A).withOpacity(0.28)
      : Colors.white.withOpacity(0.25);

  // Links
  Color get linkColor => isLight
      ? const Color(0xFF4f46e5).withOpacity(0.9)
      : const Color(0xFF6C63FF).withOpacity(0.85);

  // Register muted
  Color get registerMuted => isLight
      ? const Color(0xFF0D0F1A).withOpacity(0.45)
      : Colors.white.withOpacity(0.4);

  // Dropdown
  Color get dropdownBg => isLight ? Colors.white : const Color(0xFF1a1035);

  // Toggle button
  Color get toggleBg => isLight
      ? const Color(0xFF6C63FF).withOpacity(0.08)
      : Colors.white.withOpacity(0.08);
  Color get toggleBorder => isLight
      ? const Color(0xFF6C63FF).withOpacity(0.2)
      : Colors.white.withOpacity(0.12);
  Color get toggleIcon =>
      isLight ? const Color(0xFF4f46e5) : Colors.white.withOpacity(0.6);

  // Snackbar
  Color get snackBg =>
      isLight ? const Color(0xFFEEEDFE) : const Color(0xFF2D1040);
  Color get snackText => isLight ? const Color(0xFF3C3489) : Colors.white;

  // Orb colours
  Color get orb1 => isLight
      ? const Color(0xFF6C63FF).withOpacity(0.10)
      : const Color(0xFF6C63FF).withOpacity(0.18);
  Color get orb2 => isLight
      ? const Color(0xFF3ECFFF).withOpacity(0.08)
      : const Color(0xFF3ECFFF).withOpacity(0.12);
  Color get orb3 => isLight
      ? const Color(0xFFEC4899).withOpacity(0.07)
      : const Color(0xFFEC4899).withOpacity(0.10);
}

// ════════════════════════════════════════════════════════════════════════════
// LOGIN PAGE
// ════════════════════════════════════════════════════════════════════════════
class LoginPage extends StatefulWidget {
  final void Function(
    String jwt,
    String email,
    List<String> enabledApps,
    bool rememberMe,
  )?
  onLoginSuccess;

  const LoginPage({super.key, this.onLoginSuccess});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

const _kEmployeeCodeKey = 'centralised_employee_code';

class _LoginPageState extends State<LoginPage> with TickerProviderStateMixin {
  static const List<String> _empPrefixes = [
    'AG0000',
    'AES',
    'EC',
    'EP',
    'FC',
    'FL',
    'MV',
    'PC',
    'PT',
    'ST',
    'TC',
    'TR',
  ];
  String _selectedPrefix = 'AG0000';
  final _empNumberController = TextEditingController();
  final _passwordController = TextEditingController();
  final _passwordFocusNode = FocusNode();
  final _isLoading = ValueNotifier<bool>(false);
  bool _obscurePassword = true;
  bool _rememberMe = true;

  String get _identifier {
    final num = _empNumberController.text.trim();
    return num.isEmpty ? _selectedPrefix : '$_selectedPrefix$num';
  }

  late final AnimationController _entryCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 520),
  )..forward();

  late final Animation<double> _fadeAnim = CurvedAnimation(
    parent: _entryCtrl,
    curve: const Interval(0.0, 0.8, curve: Curves.easeOut),
  );

  late final Animation<Offset> _slideAnim =
      Tween<Offset>(begin: const Offset(0, 0.06), end: Offset.zero).animate(
        CurvedAnimation(
          parent: _entryCtrl,
          curve: const Interval(0.0, 0.9, curve: Curves.easeOutCubic),
        ),
      );

  @override
  void dispose() {
    _empNumberController.dispose();
    _passwordController.dispose();
    _passwordFocusNode.dispose();
    _isLoading.dispose();
    _entryCtrl.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();

    final savedCode = html.window.localStorage[_kEmployeeCodeKey];

    if (savedCode != null && savedCode.isNotEmpty) {
      final prefix = _empPrefixes.firstWhere(
        (p) => savedCode.startsWith(p),
        orElse: () => 'AG0000',
      );

      _selectedPrefix = prefix;
      _empNumberController.text = savedCode.replaceFirst(prefix, '');
    }
  }

  String _loginErrorMessage(Map<String, dynamic> data, int? status) {
    final code = (data['errorCode'] ?? data['code'] ?? '').toString();
    switch (code) {
      case 'INVALID_PASSWORD':
        return 'The password you entered is incorrect.';
      case 'ACCOUNT_NOT_FOUND':
        return 'No account was found for this employee code.';
      case 'ACCOUNT_INACTIVE':
        return 'Your account is inactive. Please contact the administrator.';
      case 'PENDING_APPROVAL':
        return 'Your account is awaiting administrator approval.';
      case 'ACCOUNT_LOCKED':
        return (data['error'] ?? data['message'] ?? '').toString().isNotEmpty
            ? (data['error'] ?? data['message']).toString()
            : 'Your account is locked. Please contact the administrator.';
      case 'MISSING_CREDENTIALS':
        return 'Please enter your employee code and password.';
      case 'PASSWORD_NOT_SET':
        return (data['message'] ?? data['error'] ?? 'Password setup is required.')
            .toString();
    }

    final serverMessage = (data['error'] ?? data['message'] ?? '').toString();
    if (serverMessage.isNotEmpty && serverMessage != 'Invalid credentials.') {
      return serverMessage;
    }
    if (status == 401) {
      return 'The password you entered is incorrect.';
    }
    return 'Something went wrong. Please try again.';
  }

  bool _requiresPasswordSetup(Map<String, dynamic> data) {
    final code = (data['errorCode'] ?? data['code'] ?? '').toString();
    final message = (data['error'] ?? data['message'] ?? '').toString();
    return code == 'PASSWORD_NOT_SET' || message.contains('Password not set');
  }

  Future<void> _login() async {
    if (_isLoading.value) return;
    final identifier = _identifier;
    final empNum = _empNumberController.text.trim();
    if (empNum.isEmpty) {
      _showError('Please enter your employee number');
      return;
    }
    if (_passwordController.text.trim().isEmpty) {
      _showError('Please enter your password');
      return;
    }
    _isLoading.value = true;
    _log('RememberMe: login submitted rememberMe=$_rememberMe');
    try {
      final response = await html.HttpRequest.request(
        '${ApiConfig.baseUrl}/auth/login',
        method: 'POST',
        requestHeaders: const {'Content-Type': 'application/json'},
        sendData: json.encode({
          'email': identifier,
          'password': _passwordController.text.trim(),
          'rememberMe': _rememberMe,
        }),
        withCredentials: true,
      );
      if (!mounted) return;
      _isLoading.value = false;
      final data = json.decode(response.responseText ?? '{}')
          as Map<String, dynamic>;
      if (response.status == 200) {
        final jwt = data['token'] as String?;
        if (jwt == null) {
          _showError('Token missing');
          return;
        }
        final payload = _decodeJwtPayload(jwt);
        final email =
            (payload['email'] ??
                    payload['username'] ??
                    payload['sub'] ??
                    'User')
                .toString();

        // NEW: parse enabled_apps from JWT payload
        final rawApps = payload['enabled_apps'] as String? ?? '';
        final enabledApps = rawApps.isEmpty
            ? <String>[]
            : rawApps.split(',').map((s) => s.trim()).toList();

        if (_rememberMe) {
          html.window.localStorage[_kEmployeeCodeKey] = identifier;
        }

        _clearSession();

        widget.onLoginSuccess?.call(
          jwt,
          email,
          enabledApps,
          _rememberMe,
        ); // UPDATED
      } else if (response.status == 202) {
        final requiresEmail = data['requiresEmail'] as bool? ?? false;
        final employeeCode = data['employeeCode'] as String? ?? identifier;
        if (requiresEmail) {
          _showEmailDialog(employeeCode);
        } else {
          final email = data['email'] as String? ?? '';
          _navigateToOtpFlow(email, isNewEmployee: true, otpAlreadySent: true);
        }
      } else if (response.status == 403) {
        final email = data['email'] as String? ?? '';
        if (_requiresPasswordSetup(data)) {
          if (email.isNotEmpty) {
            _navigateToOtpFlow(email, isNewEmployee: true);
          } else {
            _showError(_loginErrorMessage(data, response.status));
          }
        } else {
          _showError(_loginErrorMessage(data, response.status));
        }
      } else if (response.status == 401) {
        _showError(_loginErrorMessage(data, response.status));
      } else {
        _showError(_loginErrorMessage(data, response.status));
      }
    } catch (e) {
      if (mounted) _isLoading.value = false;
      _showError('Connection error. Please try again.');
    }
  }

  Future<void> _navigateToOtpFlow(
    String email, {
    bool isNewEmployee = false,
    bool otpAlreadySent = false,
  }) async {
    await forgot_flow.loadLibrary();
    if (!mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => forgot_flow.ForgotFlowPage(
          prefilledEmail: email,
          isNewEmployee: isNewEmployee,
          otpAlreadySent: otpAlreadySent,
        ),
      ),
    );
  }

  void _showEmailDialog(String employeeCode) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => _EmployeeEmailDialog(
        employeeCode: employeeCode,
        onSubmit: (email) => _submitEmail(employeeCode, email),
      ),
    );
  }

  Future<void> _submitEmail(String employeeCode, String email) async {
    try {
      final response = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/auth/submit-email'),
        headers: const {'Content-Type': 'application/json'},
        body: json.encode({'employeeCode': employeeCode, 'email': email}),
      );
      if (!mounted) return;
      if (response.statusCode == 200) {
        _navigateToOtpFlow(email, isNewEmployee: true, otpAlreadySent: true);
      } else {
        final data = json.decode(response.body);
        _showError(data['error'] ?? 'Failed to submit email.');
      }
    } catch (e) {
      _showError('Connection error. Please try again.');
    }
  }

  void _showError(String message) {
    if (!mounted) return;
    final appState = MyApp.of(context);
    final c = _C(appState?.isLight ?? true);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message, style: TextStyle(color: c.snackText)),
        backgroundColor: c.snackBg,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        margin: const EdgeInsets.all(16),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final appState = MyApp.of(context);
    final isLight = appState?.isLight ?? true;
    final c = _C(isLight);
    final size = MediaQuery.of(context).size;
    final isMobile = size.width < 600;

    return Scaffold(
      backgroundColor: c.pageBg,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // Background gradient
          AnimatedContainer(
            duration: const Duration(milliseconds: 400),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: isLight
                    ? [const Color(0xFFF0F0F8), const Color(0xFFE8E4F8)]
                    : [const Color(0xFF0D0F1A), const Color(0xFF1a1035)],
              ),
            ),
          ),
          // Glow orbs
          Positioned(
            top: -100,
            left: -80,
            child: _GlowOrb(color: c.orb1, size: 420),
          ),
          Positioned(
            bottom: -80,
            right: -60,
            child: _GlowOrb(color: c.orb2, size: 340),
          ),
          Positioned(
            top: size.height * 0.35,
            right: isMobile ? -40 : size.width * 0.1,
            child: _GlowOrb(color: c.orb3, size: 180),
          ),

          // Theme toggle button
          Positioned(
            top: 20,
            right: 20,
            child: _ThemeToggleButton(
              isLight: isLight,
              onToggle: () => appState?.toggleTheme(),
            ),
          ),

          // Main content
          Center(
            child: isMobile
                ? _buildCard(isMobile: true, c: c, isLight: isLight)
                : Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      _buildBrandPanel(c: c),
                      const SizedBox(width: 56),
                      _buildCard(isMobile: false, c: c, isLight: isLight),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  // ── Brand panel ────────────────────────────────────────────────────────────
  Widget _buildBrandPanel({required _C c}) {
    return FadeTransition(
      opacity: _fadeAnim,
      child: SlideTransition(
        position: _slideAnim,
        child: SizedBox(
          width: 320,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF6C63FF), Color(0xFF3ECFFF)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF6C63FF).withOpacity(0.45),
                      blurRadius: 20,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.apps_rounded,
                  color: Colors.white,
                  size: 26,
                ),
              ),
              const SizedBox(height: 28),
              ShaderMask(
                shaderCallback: (b) => const LinearGradient(
                  colors: [Color(0xFF6C63FF), Color(0xFF3ECFFF)],
                ).createShader(b),
                child: const Text(
                  'OneApp',
                  style: TextStyle(
                    fontSize: 42,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                    letterSpacing: -1.5,
                    height: 1,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Your unified workspace.\nOne login, every tool.',
                style: TextStyle(
                  fontSize: 16,
                  color: c.textSecondary,
                  height: 1.6,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Login card ─────────────────────────────────────────────────────────────
  Widget _buildCard({
    required bool isMobile,
    required _C c,
    required bool isLight,
  }) {
    return FadeTransition(
      opacity: _fadeAnim,
      child: SlideTransition(
        position: _slideAnim,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 350),
          width: isMobile ? null : 380,
          margin: isMobile ? const EdgeInsets.symmetric(horizontal: 20) : null,
          padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 36),
          decoration: BoxDecoration(
            color: c.cardBg,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: c.cardBorder),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(isLight ? 0.12 : 0.45),
                blurRadius: 40,
                offset: const Offset(0, 16),
              ),
              BoxShadow(
                color: const Color(0xFF6C63FF).withOpacity(0.08),
                blurRadius: 60,
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (isMobile) ...[
                Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF6C63FF), Color(0xFF3ECFFF)],
                        ),
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: const Icon(
                        Icons.apps_rounded,
                        color: Colors.white,
                        size: 18,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      'OneApp',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: c.textPrimary,
                        letterSpacing: -0.5,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
              ],

              Text(
                'Sign in',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                  color: c.textPrimary,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Access your workspace',
                style: TextStyle(fontSize: 14, color: c.textMuted),
              ),
              const SizedBox(height: 24),

              _buildLabel('Employee Code', c),
              const SizedBox(height: 6),
              _buildEmployeeCodeField(c),
              const SizedBox(height: 16),

              _buildLabel('Password', c),
              const SizedBox(height: 6),
              _buildPasswordField(c),

              const SizedBox(height: 10),
              Row(
                children: [
                  SizedBox(
                    width: 22,
                    height: 22,
                    child: Checkbox(
                      value: _rememberMe,
                      activeColor: const Color(0xFF4f46e5),
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      onChanged: (value) {
                        final next = value ?? true;
                        _log('RememberMe: checkbox changed to $next');
                        setState(() => _rememberMe = next);
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Remember me',
                      style: TextStyle(fontSize: 13, color: c.textMuted),
                    ),
                  ),
                  TextButton(
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 2,
                      ),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    onPressed: _handleForgotPassword,
                    child: Text(
                      'Forgot password?',
                      style: TextStyle(
                        color: c.linkColor,
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 22),

              ValueListenableBuilder<bool>(
                valueListenable: _isLoading,
                builder: (_, loading, __) => GestureDetector(
                  onTap: loading ? null : _login,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 15),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: loading
                            ? [
                                const Color(0xFF4f46e5).withOpacity(0.6),
                                const Color(0xFF3b82f6).withOpacity(0.6),
                              ]
                            : [
                                const Color(0xFF4f46e5),
                                const Color(0xFF3b82f6),
                              ],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(12),
                      boxShadow: loading
                          ? []
                          : [
                              BoxShadow(
                                color: const Color(0xFF4f46e5).withOpacity(0.4),
                                blurRadius: 16,
                                offset: const Offset(0, 6),
                              ),
                            ],
                    ),
                    child: Center(
                      child: loading
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                color: Colors.white,
                                strokeWidth: 2,
                              ),
                            )
                          : const Text(
                              'Continue',
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                                fontSize: 15,
                                letterSpacing: 0.3,
                              ),
                            ),
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(child: Divider(color: c.divider, thickness: 1)),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Text(
                      'or',
                      style: TextStyle(color: c.orText, fontSize: 12),
                    ),
                  ),
                  Expanded(child: Divider(color: c.divider, thickness: 1)),
                ],
              ),
              const SizedBox(height: 16),
              Center(
                child: TextButton(
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: () async {
                    await register_flow.loadLibrary();
                    if (!context.mounted) return;
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => register_flow.RegisterPage(),
                      ),
                    );
                  },
                  child: RichText(
                    text: TextSpan(
                      style: TextStyle(fontSize: 13.5, color: c.registerMuted),
                      children: [
                        const TextSpan(text: "Don't have an account? "),
                        TextSpan(
                          text: 'Create one',
                          style: TextStyle(
                            color: c.linkColor,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showForgotEmailDialog() {
    final emailCtrl = TextEditingController();
    final appState = MyApp.of(context);
    final c = _C(appState?.isLight ?? true);

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => _buildForgotDialog(ctx, emailCtrl, c),
    );
  }

  Future<void> _handleForgotPassword() async {
    final empNum = _empNumberController.text.trim();
    if (empNum.isEmpty) {
      _showForgotEmailDialog();
      return;
    }

    final employeeCode = _identifier;
    _isLoading.value = true;
    try {
      final response = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/auth/forgot-password-employee-code'),
        headers: const {'Content-Type': 'application/json'},
        body: json.encode({'employeeCode': employeeCode}),
      );
      if (!mounted) return;
      _isLoading.value = false;

      final data = response.body.isNotEmpty
          ? json.decode(response.body) as Map<String, dynamic>
          : <String, dynamic>{};

      if (response.statusCode == 200) {
        final email = (data['email'] ?? '').toString();
        if (email.isEmpty) {
          _showError('OTP sent, but email was not returned. Please try again.');
          return;
        }
        final requiresAppAccess =
            data['requiresAppAccess'] as bool? ??
            data['isNewEmployee'] as bool? ??
            false;
        _navigateToOtpFlow(
          email,
          isNewEmployee: requiresAppAccess,
          otpAlreadySent: true,
        );
        return;
      }

      if (response.statusCode == 202 &&
          (data['requiresEmail'] as bool? ?? false)) {
        final code = (data['employeeCode'] ?? employeeCode).toString();
        _showEmailDialog(code);
        return;
      }

      _showError(
        (data['error'] ?? data['message'] ?? 'Unable to send OTP.').toString(),
      );
    } catch (e) {
      if (mounted) _isLoading.value = false;
      _showError('Connection error. Please try again.');
    }
  }

  Widget _buildForgotDialog(
    BuildContext ctx,
    TextEditingController emailCtrl,
    _C c,
  ) {
    return Dialog(
      backgroundColor: Colors.transparent,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        width: 420,
        padding: const EdgeInsets.all(28),
        decoration: BoxDecoration(
          color: c.cardBg,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: c.cardBorder),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.35),
              blurRadius: 40,
              offset: const Offset(0, 16),
            ),
            BoxShadow(
              color: const Color(0xFF6C63FF).withOpacity(0.10),
              blurRadius: 60,
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF6C63FF), Color(0xFF3ECFFF)],
                    ),
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: const Icon(
                    Icons.lock_reset_rounded,
                    color: Colors.white,
                    size: 18,
                  ),
                ),
                const SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Reset Password',
                      style: TextStyle(
                        color: c.textPrimary,
                        fontWeight: FontWeight.w700,
                        fontSize: 16,
                      ),
                    ),
                    Text(
                      'Enter your registered email',
                      style: TextStyle(color: c.textMuted, fontSize: 11.5),
                    ),
                  ],
                ),
                const Spacer(),
                GestureDetector(
                  onTap: () => Navigator.pop(ctx),
                  child: Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: c.fieldBg,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: c.fieldBorder),
                    ),
                    child: Icon(
                      Icons.close_rounded,
                      size: 14,
                      color: c.textMuted,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xFF6C63FF).withOpacity(0.08),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: const Color(0xFF6C63FF).withOpacity(0.2),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.info_outline_rounded,
                    size: 15,
                    color: const Color(0xFF6C63FF).withOpacity(0.8),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Enter the email registered with your employee account. An OTP will be sent to reset your password.',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: c.textSecondary,
                        height: 1.45,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'Registered Email Address',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: c.textLabel,
              ),
            ),
            const SizedBox(height: 7),
            Container(
              decoration: BoxDecoration(
                color: c.fieldBg,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: c.fieldBorder, width: 1.5),
              ),
              child: TextField(
                controller: emailCtrl,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.done,
                autofocus: true,
                style: TextStyle(
                  color: c.textPrimary,
                  fontSize: 14.5,
                  fontWeight: FontWeight.w500,
                ),
                cursorColor: const Color(0xFF6C63FF),
                decoration: InputDecoration(
                  prefixIcon: Icon(
                    Icons.alternate_email_rounded,
                    color: c.textHint,
                    size: 17,
                  ),
                  hintText: 'your@company.com',
                  hintStyle: TextStyle(color: c.textHint, fontSize: 14),
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(
                    vertical: 14,
                    horizontal: 4,
                  ),
                ),
                onSubmitted: (_) {
                  final email = emailCtrl.text.trim();
                  if (email.isEmpty || !email.contains('@')) return;
                  Navigator.pop(ctx);
                  _navigateToOtpFlow(email, isNewEmployee: false);
                },
              ),
            ),
            const SizedBox(height: 22),
            Row(
              children: [
                Expanded(
                  child: GestureDetector(
                    onTap: () => Navigator.pop(ctx),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      decoration: BoxDecoration(
                        color: c.fieldBg,
                        borderRadius: BorderRadius.circular(11),
                        border: Border.all(color: c.fieldBorder),
                      ),
                      child: Center(
                        child: Text(
                          'Cancel',
                          style: TextStyle(
                            color: c.textMuted,
                            fontWeight: FontWeight.w600,
                            fontSize: 13.5,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: GestureDetector(
                    onTap: () {
                      final email = emailCtrl.text.trim();
                      if (email.isEmpty || !email.contains('@')) {
                        _showError('Please enter a valid email');
                        return;
                      }
                      Navigator.pop(ctx);
                      _navigateToOtpFlow(email, isNewEmployee: false);
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF4f46e5), Color(0xFF3b82f6)],
                        ),
                        borderRadius: BorderRadius.circular(11),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFF4f46e5).withOpacity(0.4),
                            blurRadius: 14,
                            offset: const Offset(0, 5),
                          ),
                        ],
                      ),
                      child: const Center(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'Continue',
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                                fontSize: 13.5,
                              ),
                            ),
                            SizedBox(width: 6),
                            Icon(
                              Icons.arrow_forward_rounded,
                              color: Colors.white,
                              size: 14,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // ── Employee code field ────────────────────────────────────────────────────
  Widget _buildEmployeeCodeField(_C c) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          decoration: BoxDecoration(
            color: c.fieldBg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: c.fieldBorder),
          ),
          child: Row(
            children: [
              Container(
                height: 48,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                decoration: BoxDecoration(
                  color: c.prefixBg,
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(11),
                    bottomLeft: Radius.circular(11),
                  ),
                  border: Border(right: BorderSide(color: c.fieldBorder)),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: _selectedPrefix,
                    dropdownColor: c.dropdownBg,
                    isDense: true,
                    isExpanded: false,
                    menuMaxHeight: 260,
                    alignment: Alignment.center,
                    icon: Icon(
                      Icons.keyboard_arrow_down_rounded,
                      color: c.textMuted,
                      size: 18,
                    ),
                    style: TextStyle(
                      color: c.prefixText,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                    items: _empPrefixes.map((p) {
                      return DropdownMenuItem<String>(
                        value: p,
                        child: Text(p, overflow: TextOverflow.ellipsis),
                      );
                    }).toList(),
                    onChanged: (val) {
                      if (val != null) {
                        setState(() => _selectedPrefix = val);
                      }
                    },
                  ),
                ),
              ),

              Expanded(
                child: TextField(
                  controller: _empNumberController,
                  keyboardType: TextInputType.number,
                  maxLength: 8,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  textInputAction: TextInputAction.next,
                  onSubmitted: (_) => _passwordFocusNode.requestFocus(),
                  onChanged: (_) => setState(() {}),
                  style: TextStyle(
                    color: c.textPrimary,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w500,
                  ),
                  cursorColor: const Color(0xFF6C63FF),
                  decoration: InputDecoration(
                    hintText: '1001',
                    hintStyle: TextStyle(color: c.textHint, fontSize: 14),
                    border: InputBorder.none,
                    counterText: '',
                    contentPadding: const EdgeInsets.symmetric(
                      vertical: 14,
                      horizontal: 14,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ── Password field ─────────────────────────────────────────────────────────
  Widget _buildPasswordField(_C c) {
    return Container(
      decoration: BoxDecoration(
        color: c.fieldBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.fieldBorder),
      ),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: _passwordController,
              obscureText: _obscurePassword,
              focusNode: _passwordFocusNode,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _login(),
              style: TextStyle(
                color: c.textPrimary,
                fontSize: 14.5,
                fontWeight: FontWeight.w500,
              ),
              cursorColor: const Color(0xFF6C63FF),
              decoration: InputDecoration(
                prefixIcon: Icon(
                  Icons.lock_outline_rounded,
                  color: c.textHint,
                  size: 18,
                ),
                hintText: '••••••••',
                hintStyle: TextStyle(color: c.textHint, fontSize: 14),
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(
                  vertical: 15,
                  horizontal: 4,
                ),
              ),
            ),
          ),
          GestureDetector(
            onTap: () => setState(() => _obscurePassword = !_obscurePassword),
            child: Padding(
              padding: const EdgeInsets.only(right: 14),
              child: Icon(
                _obscurePassword
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
                size: 18,
                color: c.textHint,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLabel(String text, _C c) {
    return Text(
      text,
      style: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: c.textLabel,
        letterSpacing: 0.2,
      ),
    );
  }
}

// ════════════════════════════════════════════════════════════════════════════
// THEME TOGGLE BUTTON
// ════════════════════════════════════════════════════════════════════════════
class _ThemeToggleButton extends StatelessWidget {
  final bool isLight;
  final VoidCallback? onToggle;

  const _ThemeToggleButton({required this.isLight, this.onToggle});

  @override
  Widget build(BuildContext context) {
    final c = _C(isLight);
    return GestureDetector(
      onTap: onToggle,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        width: 42,
        height: 42,
        decoration: BoxDecoration(
          color: c.toggleBg,
          borderRadius: BorderRadius.circular(13),
          border: Border.all(color: c.toggleBorder, width: 1.5),
        ),
        child: Icon(
          isLight ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
          size: 20,
          color: c.toggleIcon,
        ),
      ),
    );
  }
}

// ════════════════════════════════════════════════════════════════════════════
// EMPLOYEE EMAIL DIALOG
// ════════════════════════════════════════════════════════════════════════════
class _EmployeeEmailDialog extends StatefulWidget {
  final String employeeCode;
  final Future<void> Function(String email) onSubmit;

  const _EmployeeEmailDialog({
    required this.employeeCode,
    required this.onSubmit,
  });

  @override
  State<_EmployeeEmailDialog> createState() => _EmployeeEmailDialogState();
}

class _EmployeeEmailDialogState extends State<_EmployeeEmailDialog> {
  final _emailCtrl = TextEditingController();
  bool _isSubmitting = false;
  String? _errorText;
  bool _showSuccess = false;
  bool _hasInteracted = false;

  @override
  void dispose() {
    _emailCtrl.dispose();
    super.dispose();
  }

  String? _validateEmail(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return 'Email is required';
    final atIndex = trimmed.indexOf('@');
    if (atIndex < 1) return 'Email must contain @';
    if (trimmed.indexOf('@', atIndex + 1) != -1)
      return 'Email has too many @ symbols';
    final parts = trimmed.split('@');
    if (parts[0].isEmpty) return 'Enter something before @';
    if (parts[1].isEmpty) return 'Enter a domain after @';
    if (!parts[1].contains('.'))
      return 'Domain must have a dot (e.g. gmail.com)';
    if (trimmed.contains(' ')) return 'Email cannot contain spaces';
    return null;
  }

  void _onEmailChanged(String value) {
    if (!_hasInteracted) return;
    setState(() {
      _errorText = _validateEmail(value);
      _showSuccess = _errorText == null && value.trim().isNotEmpty;
    });
  }

  Future<void> _handleSubmit() async {
    setState(() => _hasInteracted = true);
    final email = _emailCtrl.text.trim();
    final error = _validateEmail(email);
    if (error != null) {
      setState(() {
        _errorText = error;
        _showSuccess = false;
      });
      return;
    }
    setState(() => _isSubmitting = true);
    Navigator.pop(context);
    await widget.onSubmit(email);
  }

  @override
  Widget build(BuildContext context) {
    final appState = MyApp.of(context);
    final c = _C(appState?.isLight ?? true);

    Color borderColor;
    Color bgColor;
    if (!_hasInteracted) {
      borderColor = c.fieldBorder;
      bgColor = c.fieldBg;
    } else if (_errorText != null) {
      borderColor = const Color(0xFFFF5C7A);
      bgColor = const Color(0xFFFF5C7A).withOpacity(0.07);
    } else if (_showSuccess) {
      borderColor = const Color(0xFF34D399);
      bgColor = const Color(0xFF34D399).withOpacity(0.07);
    } else {
      borderColor = c.fieldBorder;
      bgColor = c.fieldBg;
    }

    return Dialog(
      backgroundColor: Colors.transparent,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        width: 420,
        padding: const EdgeInsets.all(28),
        decoration: BoxDecoration(
          color: c.cardBg,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: c.cardBorder),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.35),
              blurRadius: 40,
              offset: const Offset(0, 16),
            ),
            BoxShadow(
              color: const Color(0xFF6C63FF).withOpacity(0.10),
              blurRadius: 60,
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF6C63FF), Color(0xFF3ECFFF)],
                    ),
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: const Icon(
                    Icons.email_outlined,
                    color: Colors.white,
                    size: 18,
                  ),
                ),
                const SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Set Up Your Account',
                      style: TextStyle(
                        color: c.textPrimary,
                        fontWeight: FontWeight.w700,
                        fontSize: 16,
                      ),
                    ),
                    Text(
                      'Employee: ${widget.employeeCode}',
                      style: TextStyle(color: c.textMuted, fontSize: 11.5),
                    ),
                  ],
                ),
                const Spacer(),
                GestureDetector(
                  onTap: () => Navigator.pop(context),
                  child: Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: c.fieldBg,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(
                      Icons.close_rounded,
                      size: 14,
                      color: c.textMuted,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xFF6C63FF).withOpacity(0.08),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: const Color(0xFF6C63FF).withOpacity(0.2),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.info_outline_rounded,
                    size: 15,
                    color: const Color(0xFF6C63FF).withOpacity(0.8),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'No email was found for your account. Provide one to receive your OTP setup link.',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: c.textSecondary,
                        height: 1.45,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'Work Email Address',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: c.textLabel,
              ),
            ),
            const SizedBox(height: 7),
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              decoration: BoxDecoration(
                color: bgColor,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: borderColor, width: 1.5),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _emailCtrl,
                      onChanged: _onEmailChanged,
                      onSubmitted: (_) => _handleSubmit(),
                      style: TextStyle(color: c.textPrimary, fontSize: 14.5),
                      keyboardType: TextInputType.emailAddress,
                      cursorColor: const Color(0xFF6C63FF),
                      decoration: InputDecoration(
                        prefixIcon: Icon(
                          Icons.alternate_email_rounded,
                          color: c.textHint,
                          size: 17,
                        ),
                        hintText: 'your@company.com',
                        hintStyle: TextStyle(color: c.textHint, fontSize: 14),
                        border: InputBorder.none,
                        contentPadding: const EdgeInsets.symmetric(
                          vertical: 14,
                          horizontal: 4,
                        ),
                      ),
                    ),
                  ),
                  if (_hasInteracted)
                    Padding(
                      padding: const EdgeInsets.only(right: 12),
                      child: _errorText != null
                          ? const Icon(
                              Icons.error_outline_rounded,
                              size: 17,
                              color: Color(0xFFFF5C7A),
                            )
                          : _showSuccess
                          ? const Icon(
                              Icons.check_circle_outline_rounded,
                              size: 17,
                              color: Color(0xFF34D399),
                            )
                          : const SizedBox.shrink(),
                    ),
                ],
              ),
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOut,
              child: _errorText != null
                  ? Padding(
                      padding: const EdgeInsets.only(top: 7, left: 4),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.warning_amber_rounded,
                            size: 13,
                            color: Color(0xFFFF5C7A),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            _errorText!,
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFFFF5C7A),
                            ),
                          ),
                        ],
                      ),
                    )
                  : _showSuccess
                  ? Padding(
                      padding: const EdgeInsets.only(top: 7, left: 4),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.check_rounded,
                            size: 13,
                            color: Color(0xFF34D399),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            'Looks good!',
                            style: TextStyle(
                              fontSize: 12,
                              color: const Color(0xFF34D399).withOpacity(0.9),
                            ),
                          ),
                        ],
                      ),
                    )
                  : const SizedBox(height: 0),
            ),
            const SizedBox(height: 22),
            Row(
              children: [
                Expanded(
                  child: GestureDetector(
                    onTap: () => Navigator.pop(context),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      decoration: BoxDecoration(
                        color: c.fieldBg,
                        borderRadius: BorderRadius.circular(11),
                        border: Border.all(color: c.fieldBorder),
                      ),
                      child: Center(
                        child: Text(
                          'Cancel',
                          style: TextStyle(
                            color: c.textMuted,
                            fontWeight: FontWeight.w600,
                            fontSize: 13.5,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: GestureDetector(
                    onTap: _isSubmitting ? null : _handleSubmit,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: _isSubmitting
                              ? [
                                  const Color(0xFF4f46e5).withOpacity(0.5),
                                  const Color(0xFF3b82f6).withOpacity(0.5),
                                ]
                              : [
                                  const Color(0xFF4f46e5),
                                  const Color(0xFF3b82f6),
                                ],
                        ),
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: Center(
                        child: _isSubmitting
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  color: Colors.white,
                                  strokeWidth: 2,
                                ),
                              )
                            : const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    'Send OTP',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13.5,
                                    ),
                                  ),
                                  SizedBox(width: 6),
                                  Icon(
                                    Icons.send_rounded,
                                    color: Colors.white,
                                    size: 14,
                                  ),
                                ],
                              ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ════════════════════════════════════════════════════════════════════════════
// SHARED WIDGETS
// ════════════════════════════════════════════════════════════════════════════
class _GlowOrb extends StatelessWidget {
  final Color color;
  final double size;
  const _GlowOrb({required this.color, required this.size});

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      gradient: RadialGradient(colors: [color, Colors.transparent]),
    ),
  );
}
