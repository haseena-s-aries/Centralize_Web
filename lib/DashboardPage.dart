// lib/dashboard_page.dart
import 'dart:math' as math;
import 'dart:convert';
import 'dart:html' as html;
import 'package:centraliseapp/AccessRequestsAdminPage.dart';
import 'package:centraliseapp/ApiConfig.dart';
import 'package:centraliseapp/BugReportsPage.dart';
import 'package:centraliseapp/DeveloperDocsPage.dart';
import 'package:centraliseapp/RequestAccessPage.dart';
import 'package:centraliseapp/admin_users_page.dart';
import 'package:centraliseapp/app_urls.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';
import 'admin_register_page.dart';
import 'pending_users_page.dart';
import 'web_redirect_stub.dart' if (dart.library.html) 'web_redirect_web.dart';

final themeNotifier = ValueNotifier<ThemeMode>(ThemeMode.light);

String _formatPersonName(String value) {
  final base = value.trim().split('@').first;
  final words = base
      .split(RegExp(r'[._\-\s]+'))
      .where((part) => part.trim().isNotEmpty)
      .toList();

  if (words.isEmpty) return 'User';

  return words
      .map((word) {
        final lower = word.toLowerCase();
        return lower[0].toUpperCase() + lower.substring(1);
      })
      .join(' ');
}

// ── Design Tokens ─────────────────────────────────────────────────────────────
class AppTheme {
  final bool isDark;
  const AppTheme(this.isDark);

  Color get bg => isDark ? const Color(0xFF0D0F1A) : const Color(0xFFF0F2FF);
  Color get bgCard =>
      isDark ? const Color(0xFF13162A) : const Color(0xFFFFFFFF);
  Color get bgSurface =>
      isDark ? const Color(0xFF181C35) : const Color(0xFFEEF0FA);
  Color get bgElevated =>
      isDark ? const Color(0xFF1E2340) : const Color(0xFFE4E6F5);
  Color get border =>
      isDark ? const Color(0xFF252A4A) : const Color(0xFFD5D8F0);
  Color get borderLight =>
      isDark ? const Color(0xFF2E3559) : const Color(0xFFC0C4E8);
  Color get textPri =>
      isDark ? const Color(0xFFFFFFFF) : const Color(0xFF060818);
  Color get textSec =>
      isDark ? const Color(0xFFB8BFFF) : const Color(0xFF1E2545);
  Color get textMuted =>
      isDark ? const Color(0xFF8B93BE) : const Color(0xFF4A5280);

  static const accent1 = Color(0xFF6C63FF);
  static const accent2 = Color(0xFF3ECFFF);
  static const sidebarW = 230.0;
}

class _Palette {
  final List<Color> gradient;
  final Color glow;
  final Color badgeBg;
  final Color badgeText;
  const _Palette({
    required this.gradient,
    required this.glow,
    required this.badgeBg,
    required this.badgeText,
  });
}

// ── Notification Model ────────────────────────────────────────────────────────
class AppNotification {
  final String title;
  final String body;
  final String time;
  final IconData icon;
  final Color color;
  final bool isUnread;

  const AppNotification({
    required this.title,
    required this.body,
    required this.time,
    required this.icon,
    required this.color,
    this.isUnread = false,
  });
}

// ── Sample Notifications (replace with API call) ──────────────────────────────
final _sampleNotifications = [
  const AppNotification(
    title: 'New user pending approval',
    body: 'john.doe@company.com has registered and is awaiting admin review.',
    time: '2 min ago',
    icon: Icons.person_add_rounded,
    color: Color(0xFF6C63FF),
    isUnread: true,
  ),
  const AppNotification(
    title: 'Travel app maintenance',
    body: 'Scheduled downtime on Sunday 2–4 AM IST for system upgrades.',
    time: '1 hr ago',
    icon: Icons.build_rounded,
    color: Color(0xFFF59E0B),
    isUnread: true,
  ),
  const AppNotification(
    title: 'Hiring app updated',
    body: 'New interview scheduling feature has been deployed to production.',
    time: 'Yesterday',
    icon: Icons.new_releases_rounded,
    color: Color(0xFF10B981),
    isUnread: false,
  ),
  const AppNotification(
    title: 'Employee master synced',
    body: 'Master data refreshed successfully. 3 new employees added.',
    time: '2 days ago',
    icon: Icons.sync_rounded,
    color: Color(0xFF3ECFFF),
    isUnread: false,
  ),
];

// ── Main Page ─────────────────────────────────────────────────────────────────
const _allAppKeys = [
  'hiring',
  'travel',
  'plasma_phase2',
  'padeye',
  'emailcontacts',
  'developerdocs',
  'visitingcard',
];

const _appLabels = {
  'hiring': 'Hiring App',
  'travel': 'Travel App',
  'plasma_phase2': 'Plasma',
  'padeye': 'Calculations',
  'emailcontacts': 'Email Extraction',
  'developerdocs': 'Developer Docs',
  'visitingcard': 'VisitingCard',
};

class _NotificationFeed {
  static Future<List<AppNotification>> load({
    required String jwt,
    required String email,
    required bool isAdmin,
    required List<String> enabledApps,
  }) async {
    final items = <AppNotification>[];
    final displayName = _formatPersonName(email);
    final normalizedApps = enabledApps.map((a) => a.toLowerCase()).toSet();

    if (_isFirstSeen(email)) {
      items.add(
        AppNotification(
          title: 'Welcome to OneApp',
          body: '$displayName is signed in and ready to use approved apps.',
          time: 'Now',
          icon: Icons.verified_user_rounded,
          color: const Color(0xFF10B981),
          isUnread: true,
        ),
      );
    }

    items.add(
      AppNotification(
        title: 'Account active',
        body: enabledApps.isEmpty
            ? 'Your profile is active. Request access to apps as needed.'
            : 'You currently have access to ${enabledApps.length} approved apps.',
        time: 'Now',
        icon: Icons.check_circle_rounded,
        color: const Color(0xFF10B981),
      ),
    );

    final missingApps = _allAppKeys
        .where((key) => !normalizedApps.contains(key))
        .map((key) => _appLabels[key] ?? key)
        .toList();
    if (!isAdmin && missingApps.isNotEmpty) {
      items.add(
        AppNotification(
          title: 'App access available',
          body: 'Request access for ${missingApps.take(3).join(', ')}.',
          time: 'Now',
          icon: Icons.add_circle_rounded,
          color: AppTheme.accent1,
          isUnread: true,
        ),
      );
    }

    if (isAdmin) {
      await _appendPendingUsers(items, jwt);
      await _appendAccessRequests(items, jwt);
    }

    return items;
  }

  static bool _isFirstSeen(String email) {
    final key = 'oneapp_seen_${email.trim().toLowerCase()}';
    if (html.window.localStorage[key] == 'true') return false;
    html.window.localStorage[key] = 'true';
    return true;
  }

  static Future<void> _appendPendingUsers(
    List<AppNotification> items,
    String jwt,
  ) async {
    try {
      final resp = await http.get(
        Uri.parse('${ApiConfig.baseUrl}/auth/pending-users'),
        headers: {'Authorization': 'Bearer $jwt', 'Accept': 'application/json'},
      );
      if (resp.statusCode != 200) return;
      final users = json.decode(resp.body) as List<dynamic>;
      if (users.isEmpty) return;

      final first = _field(users.first, ['fullName', 'email', 'username']);
      items.add(
        AppNotification(
          title: 'Users pending approval',
          body: users.length == 1
              ? '$first is waiting for admin approval.'
              : '${users.length} users are waiting for admin approval.',
          time: 'Now',
          icon: Icons.person_add_rounded,
          color: AppTheme.accent1,
          isUnread: true,
        ),
      );
    } catch (_) {}
  }

  static Future<void> _appendAccessRequests(
    List<AppNotification> items,
    String jwt,
  ) async {
    try {
      final resp = await http.get(
        Uri.parse(
          '${ApiConfig.baseUrl}/auth/admin/access-requests?status=Pending',
        ),
        headers: {'Authorization': 'Bearer $jwt', 'Accept': 'application/json'},
      );
      if (resp.statusCode != 200) return;
      final requests = json.decode(resp.body) as List<dynamic>;
      if (requests.isEmpty) return;

      final first = requests.first;
      final user = _field(first, ['fullName', 'email', 'username', 'userName']);
      final apps = _requestedApps(first);
      items.add(
        AppNotification(
          title: 'App access requests',
          body: requests.length == 1
              ? '$user requested $apps.'
              : '${requests.length} app access requests need review.',
          time: 'Now',
          icon: Icons.lock_open_rounded,
          color: const Color(0xFFF59E0B),
          isUnread: true,
        ),
      );
    } catch (_) {}
  }

  static String _field(dynamic row, List<String> keys) {
    if (row is! Map) return 'User';
    for (final key in keys) {
      final value = row[key];
      if (value != null && value.toString().trim().isNotEmpty) {
        return _formatPersonName(value.toString());
      }
    }
    return 'User';
  }

  static String _requestedApps(dynamic row) {
    if (row is! Map) return 'new app access';
    final raw =
        row['requestedApps'] ??
        row['requestedApp'] ??
        row['appKeys'] ??
        row['appKey'];
    final apps = raw is List
        ? raw.map((a) => a.toString()).toList()
        : raw.toString().split(',');
    final labels = apps
        .map((key) => key.trim().toLowerCase())
        .where((key) => key.isNotEmpty && key != 'null')
        .map((key) => _appLabels[key] ?? key)
        .toList();
    return labels.isEmpty ? 'new app access' : labels.take(3).join(', ');
  }
}

class DashboardPage extends StatefulWidget {
  final String jwt;
  final String email;
  final List<String> enabledApps;
  final Future<void> Function() onLogout;

  const DashboardPage({
    super.key,
    required this.jwt,
    required this.email,
    required this.enabledApps,
    required this.onLogout,
  });

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  int _pendingRequestCount = 0;
  int _pendingUserCount = 0;

  bool get _isAdmin {
    if (widget.enabledApps.contains('centraladmin')) return true;

    try {
      final parts = widget.jwt.split('.');
      if (parts.length != 3) return false;
      final payload =
          json.decode(
                utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
              )
              as Map<String, dynamic>;
      final isAdmin = payload['is_admin']?.toString().toLowerCase() == 'true';
      final role = payload['role']?.toString().toLowerCase() == 'admin';
      return isAdmin || role;
    } catch (_) {
      return false;
    }
  }

  @override
  void initState() {
    super.initState();
    _loadPendingCount();
  }

  Future<void> _loadPendingCount() async {
    final isAdmin = _isAdmin;
    if (!isAdmin) return;
    try {
      final headers = {
        'Authorization': 'Bearer ${widget.jwt}',
        'Accept': 'application/json',
      };
      final responses = await Future.wait([
        http.get(
          Uri.parse(
            '${ApiConfig.baseUrl}/auth/admin/access-requests?status=Pending',
          ),
          headers: headers,
        ),
        http.get(
          Uri.parse('${ApiConfig.baseUrl}/auth/pending-users'),
          headers: headers,
        ),
      ]);
      final accessResp = responses[0];
      final usersResp = responses[1];
      if (mounted) {
        setState(() {
          if (accessResp.statusCode == 200) {
            _pendingRequestCount =
                (json.decode(accessResp.body) as List).length;
          }
          if (usersResp.statusCode == 200) {
            _pendingUserCount = (json.decode(usersResp.body) as List).length;
          }
        });
      }
    } catch (_) {}
  }

  static final List<_AppTile> _allApps = [
    _AppTile(
      appKey: 'bugreports',
      title: 'Bug Reports',
      subtitle: 'Issue Tracking',
      badge: 'SUPPORT',
      icon: Icons.bug_report_rounded,
      type: AppType.bugReports,
      palette: const _Palette(
        gradient: [Color(0xFFEF4444), Color(0xFFF97316)],
        glow: Color(0x44EF4444),
        badgeBg: Color(0xFF2D0A0A),
        badgeText: Color(0xFFF97316),
      ),
    ),
    _AppTile(
      appKey: 'hiring', // NEW
      title: 'Hiring App',
      subtitle: 'Recruitment & HR',
      badge: 'HR',
      icon: Icons.work_rounded,
      type: AppType.hiring,
      palette: const _Palette(
        gradient: [Color(0xFF0EA5E9), Color(0xFF38BDF8)],
        glow: Color(0x440EA5E9),
        badgeBg: Color(0xFF0C2D40),
        badgeText: Color(0xFF38BDF8),
      ),
    ),
    _AppTile(
      appKey: 'travel', // NEW
      title: 'Travel App',
      subtitle: 'Logistics & Booking',
      badge: 'TRAVEL',
      icon: Icons.flight_rounded,
      type: AppType.travel,
      palette: const _Palette(
        gradient: [Color(0xFF10B981), Color(0xFF34D399)],
        glow: Color(0x4410B981),
        badgeBg: Color(0xFF0C2D22),
        badgeText: Color(0xFF34D399),
      ),
    ),
    _AppTile(
      appKey: 'emailcontacts', // NEW
      title: 'Email Extraction',
      subtitle: 'Contact Management',
      badge: 'CONTACTS',
      icon: Icons.mark_email_read_rounded,
      type: AppType.emailContacts,
      palette: const _Palette(
        gradient: [Color(0xFFF59E0B), Color(0xFFFBBF24)],
        glow: Color(0x44F59E0B),
        badgeBg: Color(0xFF2D200A),
        badgeText: Color(0xFFFBBF24),
      ),
    ),
    _AppTile(
      appKey: 'padeye', // NEW
      title: 'Calculations',
      subtitle: 'Analysis & Engineering',
      badge: 'TOOLS',
      icon: Icons.calculate_rounded,
      type: AppType.padeye,
      palette: const _Palette(
        gradient: [Color(0xFFEC4899), Color(0xFFF472B6)],
        glow: Color(0x44EC4899),
        badgeBg: Color(0xFF2D0A20),
        badgeText: Color(0xFFF472B6),
      ),
    ),
    _AppTile(
      appKey: 'developerdocs', // NEW
      title: 'Developer Docs',
      subtitle: 'API Reference',
      badge: 'DOCS',
      icon: Icons.description_rounded,
      type: AppType.developerDocs,
      palette: const _Palette(
        gradient: [Color(0xFF7C6EF7), Color(0xFFB8AFFF)],
        glow: Color(0x447C6EF7),
        badgeBg: Color(0xFF1A1530),
        badgeText: Color(0xFFB8AFFF),
      ),
    ),
    _AppTile(
      appKey: 'visitingcard',
      title: 'VisitingCard',
      subtitle: 'Digital Visiting Card',
      badge: 'VCARD',
      icon: Icons.badge_rounded,
      type: AppType.visitingCard,
      palette: const _Palette(
        gradient: [Color(0xFF14B8A6), Color(0xFF2DD4BF)],
        glow: Color(0x4414B8A6),
        badgeBg: Color(0xFF0F2E2A),
        badgeText: Color(0xFF5EEAD4),
      ),
    ),
    _AppTile(
      appKey: 'plasma_phase2',
      title: 'Plasma',
      subtitle: 'Calendar & Planning',
      badge: 'PLASMA',
      icon: Icons.calendar_month_rounded,
      type: AppType.plasmaPhase2,
      palette: const _Palette(
        gradient: [Color(0xFF16A34A), Color(0xFF22C55E)],
        glow: Color(0x4416A34A),
        badgeBg: Color(0xFF0C2D16),
        badgeText: Color(0xFF22C55E),
      ),
    ),
  ];
  Future<String> _entryTokenForApp(String appKey) async {
    try {
      final resp = await http.get(
        Uri.parse('${ApiConfig.baseUrl}/auth/app-entry-token/$appKey'),
        headers: {
          'Authorization': 'Bearer ${widget.jwt}',
          'Accept': 'application/json',
        },
      );
      if (resp.statusCode == 200) {
        final data = json.decode(resp.body);
        final token = data['token']?.toString();
        if (token != null && token.isNotEmpty) return token;
      }
    } catch (_) {}
    return widget.jwt;
  }

  Future<void> _openPlasmaPhase2App() async {
    final origin = html.window.location.origin;
    final returnUrl = '$origin/dashboard';
    final token = await _entryTokenForApp('plasma_phase2');
    final uri = Uri.parse(
      AppUrls.plasmaPhase2BaseUrl,
    ).replace(queryParameters: {'token': token, 'returnUrl': returnUrl});

    if (kIsWeb) {
      WebRedirect.redirect(uri.toString());
    } else if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  Future<void> _openHiringApp() async {
    final token = await _entryTokenForApp('hiring');
    final uri = Uri.parse(
      '${AppUrls.hiringSsoBase}/Sso/ExternalLogin',
    ).replace(queryParameters: {'token': token, 'returnUrl': '/'});
    if (kIsWeb)
      WebRedirect.redirect(uri.toString());
    else if (await canLaunchUrl(uri))
      await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Future<void> _openTravelApp() async {
    final token = await _entryTokenForApp('travel');
    final uri = Uri.parse(
      '${AppUrls.travelSsoBase}/Sso/ExternalLogin',
    ).replace(queryParameters: {'token': token, 'returnUrl': '/'});
    if (kIsWeb)
      WebRedirect.redirect(uri.toString());
    else if (await canLaunchUrl(uri))
      await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Future<void> _openVisitingCardApp() async {
    final origin = html.window.location.origin;
    final returnUrl = '$origin/dashboard';
    final token = await _entryTokenForApp('visitingcard');
    final uri = Uri.parse('${AppUrls.visitingCardBaseUrl}/sso/').replace(
      queryParameters: {'token': token, 'returnUrl': returnUrl},
    );

    if (kIsWeb)
      WebRedirect.redirect(uri.toString());
    else if (await canLaunchUrl(uri))
      await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Future<void> _openApp(_AppTile app, BuildContext context) async {
    switch (app.type) {
      case AppType.plasmaPhase2:
        await _openPlasmaPhase2App();
      case AppType.hiring:
        await _openHiringApp();
      case AppType.travel:
        await _openTravelApp();
      case AppType.visitingCard:
        await _openVisitingCardApp();
      case AppType.emailContacts:
        final token = await _entryTokenForApp('emailcontacts');
        final uri = Uri.parse(
          '${ApiConfig.djangoUrl}/sso/',
        ).replace(queryParameters: {'token': token});
        if (kIsWeb)
          WebRedirect.redirect(uri.toString());
        else if (await canLaunchUrl(uri))
          await launchUrl(uri, mode: LaunchMode.externalApplication);
      case AppType.padeye:
        final token = await _entryTokenForApp('padeye');
        final uri = Uri.parse(
          '${ApiConfig.padeyeUrl}/sso/',
        ).replace(queryParameters: {'token': token});
        if (kIsWeb)
          WebRedirect.redirect(uri.toString());
        else if (await canLaunchUrl(uri))
          await launchUrl(uri, mode: LaunchMode.externalApplication);
      case AppType.developerDocs:
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => const DevDocsPage(
              jwt: '',
              currentUserEmail: '',
              currentUserRole: '',
            ),
          ),
        );
      case AppType.bugReports:
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => BugReportsPage(jwt: widget.jwt, isAdmin: _isAdmin),
          ),
        );
      default:
        break;
    }
  }

  String get _initials {
    final parts = widget.email.split('@').first.split('.');
    if (parts.length >= 2) return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    return widget.email.isNotEmpty ? widget.email[0].toUpperCase() : '?';
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: themeNotifier,
      builder: (context, mode, _) {
        final isDark = mode == ThemeMode.dark;
        final theme = AppTheme(isDark);
        final isAdmin = _isAdmin;
        final enabledAppKeys = widget.enabledApps
            .map((app) => app.trim().toLowerCase())
            .toSet();
        final apps = isAdmin
            ? List<_AppTile>.from(_allApps)
            : _allApps
                  .where(
                    (a) =>
                        a.appKey == 'bugreports' ||
                        enabledAppKeys.contains(a.appKey.toLowerCase()),
                  )
                  .toList();

        return LayoutBuilder(
          builder: (context, constraints) {
            final isMobile = constraints.maxWidth < 800;
            return Scaffold(
              backgroundColor: theme.bg,
              body: AnimatedContainer(
                duration: const Duration(milliseconds: 300),
                color: theme.bg,
                child: Stack(
                  children: [
                    // Glow blobs
                    Positioned(
                      top: -120,
                      left: -80,
                      child: _GlowBlob(
                        color: const Color(0xFF6C63FF),
                        size: 400,
                        opacity: isDark ? 1.0 : 0.3,
                      ),
                    ),
                    Positioned(
                      bottom: -100,
                      right: -60,
                      child: _GlowBlob(
                        color: const Color(0xFF3ECFFF),
                        size: 350,
                        opacity: isDark ? 1.0 : 0.2,
                      ),
                    ),
                    Positioned(
                      top: 200,
                      right: 100,
                      child: _GlowBlob(
                        color: const Color(0xFFEC4899),
                        size: 200,
                        opacity: isDark ? 1.0 : 0.15,
                      ),
                    ),
                    Row(
                      children: [
                        if (!isMobile)
                          _Sidebar(
                            email: widget.email,
                            initials: _initials,
                            jwt: widget.jwt,
                            onLogout: widget.onLogout,
                            theme: theme,
                            isAdmin: isAdmin,
                            pendingRequestCount: _pendingRequestCount, // NEW
                            pendingUserCount: _pendingUserCount,
                            onAdminCountsChanged: _loadPendingCount,
                          ),
                        Expanded(
                          child: Column(
                            children: [
                              _TopBar(
                                email: widget.email,
                                jwt: widget.jwt,
                                theme: theme,
                                isDark: isDark,
                                isAdmin: isAdmin,
                                enabledApps: widget.enabledApps,
                              ),
                              Expanded(
                                child: _MainContent(
                                  apps: apps,
                                  onTap: (a) => _openApp(a, context),
                                  theme: theme,
                                  isDark: isDark,
                                  jwt: widget.jwt,
                                  email: widget.email,
                                  isAdmin: isAdmin,
                                  enabledApps: widget.enabledApps,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}

// ── Main Content — apps list + notifications side panel ───────────────────────
class _MainContent extends StatelessWidget {
  final List<_AppTile> apps;
  final void Function(_AppTile) onTap;
  final AppTheme theme;
  final bool isDark;
  final String jwt;
  final String email;
  final bool isAdmin;
  final List<String> enabledApps;

  const _MainContent({
    required this.apps,
    required this.onTap,
    required this.theme,
    required this.isDark,
    required this.jwt,
    required this.email,
    required this.isAdmin,
    required this.enabledApps,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        // On wide screens show notifications panel on right
        final showSidePanel = constraints.maxWidth > 960;

        if (showSidePanel) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _AppList(apps: apps, onTap: onTap, theme: theme),
              ),
              _NotificationsPanel(
                theme: theme,
                isDark: isDark,
                jwt: jwt,
                email: email,
                isAdmin: isAdmin,
                enabledApps: enabledApps,
              ),
            ],
          );
        }

        // On smaller screens stack them vertically
        return SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _AppList(apps: apps, onTap: onTap, theme: theme),
              _NotificationsPanelCompact(
                theme: theme,
                isDark: isDark,
                jwt: jwt,
                email: email,
                isAdmin: isAdmin,
                enabledApps: enabledApps,
              ),
              const SizedBox(height: 24),
            ],
          ),
        );
      },
    );
  }
}

// ── App Grid — original grid layout ──────────────────────────────────────────
class _AppList extends StatelessWidget {
  final List<_AppTile> apps;
  final void Function(_AppTile) onTap;
  final AppTheme theme;

  const _AppList({
    required this.apps,
    required this.onTap,
    required this.theme,
  });

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(28, 28, 28, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Section header
          Row(
            children: [
              Container(
                width: 3,
                height: 16,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [AppTheme.accent1, AppTheme.accent2],
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                  ),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                'APPLICATIONS',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: theme.textMuted,
                  letterSpacing: 1.4,
                ),
              ),
              const SizedBox(width: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: AppTheme.accent1.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppTheme.accent1.withOpacity(0.2)),
                ),
                child: Text(
                  '${apps.length}',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.accent1,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Container(
                height: 1,
                width: 60,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [theme.borderLight, theme.border.withOpacity(0)],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),

          // Responsive grid
          LayoutBuilder(
            builder: (context, inner) {
              final cols = inner.maxWidth > 1100
                  ? 4
                  : inner.maxWidth > 750
                  ? 3
                  : inner.maxWidth > 480
                  ? 2
                  : 1;
              final cardWidth = (inner.maxWidth - (cols - 1) * 16) / cols;
              return Wrap(
                spacing: 16,
                runSpacing: 16,
                children: apps
                    .asMap()
                    .entries
                    .map(
                      (e) => SizedBox(
                        width: cardWidth,
                        child: RepaintBoundary(
                          child: _AppCard(
                            app: e.value,
                            index: e.key,
                            onTap: () => onTap(e.value),
                            theme: theme,
                          ),
                        ),
                      ),
                    )
                    .toList(),
              );
            },
          ),
        ],
      ),
    );
  }
}

// ── App Card (original grid style) ───────────────────────────────────────────
class _AppCard extends StatefulWidget {
  final _AppTile app;
  final int index;
  final VoidCallback onTap;
  final AppTheme theme;
  const _AppCard({
    required this.app,
    required this.index,
    required this.onTap,
    required this.theme,
  });
  @override
  State<_AppCard> createState() => _AppCardState();
}

class _AppCardState extends State<_AppCard>
    with SingleTickerProviderStateMixin {
  bool _hovered = false;
  late final AnimationController _shine = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  );

  @override
  void dispose() {
    _shine.dispose();
    super.dispose();
  }

  void _onEnter(_) {
    setState(() => _hovered = true);
    _shine.forward(from: 0);
  }

  void _onExit(_) => setState(() => _hovered = false);

  @override
  Widget build(BuildContext context) {
    final app = widget.app;
    final p = app.palette;
    final t = widget.theme;

    return MouseRegion(
      onEnter: _onEnter,
      onExit: _onExit,
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          transform: _hovered
              ? (Matrix4.identity()..translate(0.0, -4.0))
              : Matrix4.identity(),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            color: t.bgCard,
            border: Border.all(
              color: _hovered ? p.gradient[0].withOpacity(0.5) : t.border,
            ),
            boxShadow: _hovered
                ? [
                    BoxShadow(
                      color: p.glow,
                      blurRadius: 30,
                      offset: const Offset(0, 10),
                    ),
                    BoxShadow(
                      color: Colors.black.withOpacity(t.isDark ? 0.4 : 0.08),
                      blurRadius: 20,
                      offset: const Offset(0, 8),
                    ),
                  ]
                : [
                    BoxShadow(
                      color: Colors.black.withOpacity(t.isDark ? 0.2 : 0.05),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(17),
            child: Stack(
              children: [
                // Content
                Padding(
                  padding: const EdgeInsets.all(22),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 220),
                            width: 42,
                            height: 42,
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: p.gradient,
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                              borderRadius: BorderRadius.circular(14),
                              boxShadow: _hovered
                                  ? [
                                      BoxShadow(
                                        color: p.glow,
                                        blurRadius: 16,
                                        offset: const Offset(0, 6),
                                      ),
                                    ]
                                  : [
                                      BoxShadow(
                                        color: p.glow.withOpacity(0.5),
                                        blurRadius: 8,
                                        offset: const Offset(0, 3),
                                      ),
                                    ],
                            ),
                            child: Icon(
                              app.icon,
                              color: Colors.white,
                              size: 22,
                            ),
                          ),
                          const Spacer(),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: t.isDark
                                  ? p.badgeBg
                                  : p.gradient[0].withOpacity(0.1),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: p.gradient[0].withOpacity(0.25),
                              ),
                            ),
                            child: Text(
                              app.badge,
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: t.isDark ? p.badgeText : p.gradient[0],
                                letterSpacing: 0.8,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      Text(
                        app.title,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: t.textPri,
                          letterSpacing: -0.3,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        app.subtitle,
                        style: TextStyle(
                          fontSize: 13,
                          color: t.textSec,
                          fontWeight: FontWeight.w400,
                        ),
                      ),
                      const SizedBox(height: 18),
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 220),
                        height: 34,
                        decoration: BoxDecoration(
                          color: _hovered
                              ? p.gradient[0].withOpacity(0.12)
                              : t.bgSurface,
                          borderRadius: BorderRadius.circular(9),
                          border: Border.all(
                            color: _hovered
                                ? p.gradient[0].withOpacity(0.4)
                                : t.border,
                          ),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              'Open App',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: _hovered ? p.gradient[0] : t.textSec,
                              ),
                            ),
                            const SizedBox(width: 5),
                            AnimatedSlide(
                              duration: const Duration(milliseconds: 200),
                              offset: _hovered
                                  ? Offset.zero
                                  : const Offset(-0.25, 0),
                              child: AnimatedOpacity(
                                duration: const Duration(milliseconds: 200),
                                opacity: _hovered ? 1 : 0.35,
                                child: Icon(
                                  Icons.arrow_forward_rounded,
                                  size: 13,
                                  color: _hovered ? p.gradient[0] : t.textMuted,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                // Hover gradient tint
                Positioned.fill(
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 220),
                    opacity: _hovered ? 1 : 0,
                    child: Container(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            p.gradient[0].withOpacity(0.07),
                            p.gradient[1].withOpacity(0.03),
                            Colors.transparent,
                          ],
                        ),
                      ),
                    ),
                  ),
                ),

                // Shine sweep
                Positioned.fill(
                  child: AnimatedBuilder(
                    animation: _shine,
                    builder: (_, __) => Opacity(
                      opacity: (1 - _shine.value) * 0.08,
                      child: Transform.translate(
                        offset: Offset((-1 + 3 * _shine.value) * 220, 0),
                        child: Transform.rotate(
                          angle: math.pi / 6,
                          child: Container(
                            width: 60,
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [
                                  Colors.transparent,
                                  Colors.white.withOpacity(0.7),
                                  Colors.transparent,
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),

                // Top accent bar
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    height: 2,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: _hovered
                            ? p.gradient
                            : [Colors.transparent, Colors.transparent],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ── Notifications Side Panel (wide screens) ───────────────────────────────────
class _NotificationsPanel extends StatefulWidget {
  final AppTheme theme;
  final bool isDark;
  final String jwt;
  final String email;
  final bool isAdmin;
  final List<String> enabledApps;
  const _NotificationsPanel({
    required this.theme,
    required this.isDark,
    required this.jwt,
    required this.email,
    required this.isAdmin,
    required this.enabledApps,
  });

  @override
  State<_NotificationsPanel> createState() => _NotificationsPanelState();
}

class _NotificationsPanelState extends State<_NotificationsPanel> {
  bool _open = true;
  bool _loading = true;
  List<AppNotification> _notifications = [];

  @override
  void initState() {
    super.initState();
    _loadNotifications();
  }

  @override
  void didUpdateWidget(covariant _NotificationsPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    // (a silently renewed jwt alone does not warrant reloading the feed)
    if (oldWidget.email != widget.email ||
        oldWidget.enabledApps.join(',') != widget.enabledApps.join(',')) {
      _loadNotifications();
    }
  }

  Future<void> _loadNotifications() async {
    setState(() => _loading = true);
    final items = await _NotificationFeed.load(
      jwt: widget.jwt,
      email: widget.email,
      isAdmin: widget.isAdmin,
      enabledApps: widget.enabledApps,
    );
    if (!mounted) return;
    setState(() {
      _notifications = items;
      _loading = false;
    });
  }

  void _markAllRead() {
    setState(() {
      _notifications = _notifications
          .map(
            (n) => AppNotification(
              title: n.title,
              body: n.body,
              time: n.time,
              icon: n.icon,
              color: n.color,
              isUnread: false,
            ),
          )
          .toList();
    });
  }

  void _clearNotifications() {
    setState(() => _notifications.clear());
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.theme;
    final unreadCount = _notifications.where((n) => n.isUnread).length;

    if (!_open) {
      return AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        width: 54,
        decoration: BoxDecoration(
          color: t.bgCard,
          border: Border(left: BorderSide(color: t.border)),
        ),
        child: Padding(
          padding: const EdgeInsets.only(top: 18),
          child: Align(
            alignment: Alignment.topCenter,
            child: Tooltip(
              message: 'Open notifications',
              child: GestureDetector(
                onTap: () => setState(() => _open = true),
                child: _NotificationBadgeButton(
                  theme: t,
                  count: unreadCount,
                  icon: Icons.notifications_rounded,
                ),
              ),
            ),
          ),
        ),
      );
    }

    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      width: 300,
      decoration: BoxDecoration(
        color: t.bgCard,
        border: Border(left: BorderSide(color: t.border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Panel header
          Container(
            padding: const EdgeInsets.fromLTRB(18, 22, 14, 16),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: t.border)),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.notifications_rounded,
                  size: 16,
                  color: AppTheme.accent1,
                ),
                const SizedBox(width: 8),
                Text(
                  'Notifications',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: t.textPri,
                    letterSpacing: -0.2,
                  ),
                ),
                if (unreadCount > 0) ...[
                  const SizedBox(width: 7),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.accent1,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      '$unreadCount',
                      style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
                const Spacer(),
                if (_notifications.isNotEmpty)
                  GestureDetector(
                    onTap: _clearNotifications,
                    child: Text(
                      'Clear',
                      style: TextStyle(
                        fontSize: 11,
                        color: const Color(0xFFEF4444).withOpacity(0.9),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                if (unreadCount > 0)
                  Padding(
                    padding: const EdgeInsets.only(left: 10),
                    child: GestureDetector(
                      onTap: _markAllRead,
                      child: Text(
                        'Read',
                        style: TextStyle(
                          fontSize: 11,
                          color: AppTheme.accent1.withOpacity(0.8),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                IconButton(
                  tooltip: 'Close notifications',
                  onPressed: () => setState(() => _open = false),
                  icon: Icon(
                    Icons.keyboard_double_arrow_right_rounded,
                    size: 17,
                    color: t.textMuted,
                  ),
                ),
              ],
            ),
          ),

          // Notification list
          Expanded(
            child: _loading
                ? Center(
                    child: SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppTheme.accent1,
                      ),
                    ),
                  )
                : _notifications.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.notifications_off_outlined,
                          size: 32,
                          color: t.textMuted,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'All caught up!',
                          style: TextStyle(color: t.textMuted, fontSize: 13),
                        ),
                      ],
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    itemCount: _notifications.length,
                    separatorBuilder: (_, __) => Divider(
                      height: 1,
                      indent: 18,
                      endIndent: 18,
                      color: t.border,
                    ),
                    itemBuilder: (_, i) => _NotificationItem(
                      notification: _notifications[i],
                      theme: t,
                      onDismiss: () {
                        setState(() => _notifications.removeAt(i));
                      },
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

// ── Notifications Compact (narrow screens) ────────────────────────────────────
class _NotificationsPanelCompact extends StatefulWidget {
  final AppTheme theme;
  final bool isDark;
  final String jwt;
  final String email;
  final bool isAdmin;
  final List<String> enabledApps;
  const _NotificationsPanelCompact({
    required this.theme,
    required this.isDark,
    required this.jwt,
    required this.email,
    required this.isAdmin,
    required this.enabledApps,
  });

  @override
  State<_NotificationsPanelCompact> createState() =>
      _NotificationsPanelCompactState();
}

class _NotificationsPanelCompactState
    extends State<_NotificationsPanelCompact> {
  bool _expanded = false;
  bool _loading = true;
  List<AppNotification> _notifications = [];

  @override
  void initState() {
    super.initState();
    _loadNotifications();
  }

  Future<void> _loadNotifications() async {
    final items = await _NotificationFeed.load(
      jwt: widget.jwt,
      email: widget.email,
      isAdmin: widget.isAdmin,
      enabledApps: widget.enabledApps,
    );
    if (!mounted) return;
    setState(() {
      _notifications = items;
      _loading = false;
    });
  }

  void _clearNotifications() {
    setState(() => _notifications.clear());
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.theme;
    final unread = _notifications.where((n) => n.isUnread).length;

    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 0, 28, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Collapsible header
          GestureDetector(
            onTap: () => setState(() => _expanded = !_expanded),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
              decoration: BoxDecoration(
                color: t.bgCard,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: t.border),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.notifications_rounded,
                    size: 15,
                    color: AppTheme.accent1,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Notifications',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: t.textPri,
                    ),
                  ),
                  if (unread > 0) ...[
                    const SizedBox(width: 7),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: AppTheme.accent1,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        '$unread',
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                  const Spacer(),
                  if (_notifications.isNotEmpty)
                    GestureDetector(
                      onTap: _clearNotifications,
                      child: const Padding(
                        padding: EdgeInsets.only(right: 10),
                        child: Text(
                          'Clear',
                          style: TextStyle(
                            fontSize: 11,
                            color: Color(0xFFEF4444),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  Icon(
                    _expanded
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.keyboard_arrow_down_rounded,
                    size: 18,
                    color: t.textMuted,
                  ),
                ],
              ),
            ),
          ),
          if (_expanded)
            Container(
              margin: const EdgeInsets.only(top: 4),
              decoration: BoxDecoration(
                color: t.bgCard,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: t.border),
              ),
              child: Column(
                children: _loading
                    ? [
                        const Padding(
                          padding: EdgeInsets.all(18),
                          child: SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        ),
                      ]
                    : _notifications
                          .map(
                            (n) => _NotificationItem(
                              notification: n,
                              theme: t,
                              onDismiss: () {
                                setState(() => _notifications.remove(n));
                              },
                            ),
                          )
                          .toList(),
              ),
            ),
        ],
      ),
    );
  }
}

// ── Single Notification Item ──────────────────────────────────────────────────
class _NotificationBadgeButton extends StatelessWidget {
  final AppTheme theme;
  final int count;
  final IconData icon;

  const _NotificationBadgeButton({
    required this.theme,
    required this.count,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: theme.bgSurface,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: theme.border),
          ),
          child: Icon(icon, size: 16, color: AppTheme.accent1),
        ),
        if (count > 0)
          Positioned(
            right: -4,
            top: -5,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: AppTheme.accent1,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                '$count',
                style: const TextStyle(
                  fontSize: 9,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _NotificationItem extends StatefulWidget {
  final AppNotification notification;
  final AppTheme theme;
  final VoidCallback onDismiss;

  const _NotificationItem({
    required this.notification,
    required this.theme,
    required this.onDismiss,
  });

  @override
  State<_NotificationItem> createState() => _NotificationItemState();
}

class _NotificationItemState extends State<_NotificationItem> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final n = widget.notification;
    final t = widget.theme;

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        color: _hovered
            ? (t.isDark
                  ? Colors.white.withOpacity(0.03)
                  : Colors.black.withOpacity(0.02))
            : Colors.transparent,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Unread dot
            Padding(
              padding: const EdgeInsets.only(top: 5),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: n.isUnread ? n.color : Colors.transparent,
                  boxShadow: n.isUnread
                      ? [
                          BoxShadow(
                            color: n.color.withOpacity(0.5),
                            blurRadius: 4,
                          ),
                        ]
                      : [],
                ),
              ),
            ),
            const SizedBox(width: 10),

            // Icon
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: n.color.withOpacity(0.1),
                borderRadius: BorderRadius.circular(9),
                border: Border.all(color: n.color.withOpacity(0.2)),
              ),
              child: Icon(n.icon, size: 15, color: n.color),
            ),
            const SizedBox(width: 10),

            // Text
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    n.title,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: n.isUnread
                          ? FontWeight.w700
                          : FontWeight.w600,
                      color: n.isUnread ? t.textPri : t.textSec,
                      letterSpacing: -0.1,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    n.body,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: t.textMuted,
                      height: 1.4,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 5),
                  Text(
                    n.time,
                    style: TextStyle(
                      fontSize: 10.5,
                      color: t.textMuted.withOpacity(0.7),
                    ),
                  ),
                ],
              ),
            ),

            // Dismiss button (on hover)
            if (_hovered)
              GestureDetector(
                onTap: widget.onDismiss,
                child: Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: Icon(
                    Icons.close_rounded,
                    size: 13,
                    color: t.textMuted,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ── Theme Toggle ──────────────────────────────────────────────────────────────
class _ThemeToggle extends StatelessWidget {
  final bool isDark;
  const _ThemeToggle({required this.isDark});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        themeNotifier.value = isDark ? ThemeMode.light : ThemeMode.dark;
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        width: 56,
        height: 28,
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          color: isDark
              ? AppTheme.accent1.withOpacity(0.25)
              : const Color(0xFFE4E6F5),
          border: Border.all(
            color: isDark
                ? AppTheme.accent1.withOpacity(0.45)
                : const Color(0xFFD5D8F0),
          ),
        ),
        child: Stack(
          children: [
            Positioned(
              left: 3,
              top: 0,
              bottom: 0,
              child: Icon(
                Icons.nights_stay_rounded,
                size: 14,
                color: isDark ? AppTheme.accent1 : const Color(0xFFD5D8F0),
              ),
            ),
            Positioned(
              right: 3,
              top: 0,
              bottom: 0,
              child: Icon(
                Icons.wb_sunny_rounded,
                size: 14,
                color: isDark
                    ? const Color(0xFF4E5580)
                    : const Color(0xFFF59E0B),
              ),
            ),
            AnimatedAlign(
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeInOut,
              alignment: isDark ? Alignment.centerLeft : Alignment.centerRight,
              child: Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isDark ? AppTheme.accent1 : Colors.white,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.2),
                      blurRadius: 4,
                      offset: const Offset(0, 1),
                    ),
                  ],
                ),
                child: Icon(
                  isDark ? Icons.nights_stay_rounded : Icons.wb_sunny_rounded,
                  size: 12,
                  color: isDark ? Colors.white : const Color(0xFFF59E0B),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Glow Blob ─────────────────────────────────────────────────────────────────
class _GlowBlob extends StatelessWidget {
  final Color color;
  final double size;
  final double opacity;
  const _GlowBlob({
    required this.color,
    required this.size,
    this.opacity = 1.0,
  });

  @override
  Widget build(BuildContext context) => Opacity(
    opacity: opacity,
    child: Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          colors: [
            color.withOpacity(0.18),
            color.withOpacity(0.05),
            Colors.transparent,
          ],
        ),
      ),
    ),
  );
}

// ── Top Bar ───────────────────────────────────────────────────────────────────
class _TopBar extends StatelessWidget {
  final String email, jwt;
  final AppTheme theme;
  final bool isDark;
  final bool isAdmin; // NEW
  final List<String> enabledApps; // NEW
  const _TopBar({
    required this.email,
    required this.jwt,
    required this.theme,
    required this.isDark,
    required this.isAdmin, // NEW
    required this.enabledApps, // NEW
  });

  Widget _buildRequestAccessButton(BuildContext context) {
    final allAppKeys = [
      'hiring',
      'travel',
      'plasma_phase2',
      'padeye',
      'emailcontacts',
      'developerdocs',
      'visitingcard',
    ];
    // Import enabledApps in _TopBar
    // We'll pass it as parameter
    return _IconChip(
      icon: Icons.add_circle_rounded,
      label: 'Request Access',
      theme: theme,
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => RequestAccessPage(jwt: jwt, enabledApps: enabledApps),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = theme;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 16),
      decoration: BoxDecoration(
        color: t.bgCard.withOpacity(0.9),
        border: Border(bottom: BorderSide(color: t.border)),
      ),
      child: Row(
        children: [
          const Spacer(),
          _ThemeToggle(isDark: isDark),
          // Show Request Access button if user doesn't have all apps
          if (!isAdmin &&
              ![
                'hiring',
                'travel',
                'plasma_phase2',
                'padeye',
                'emailcontacts',
                'developerdocs',
                'visitingcard',
              ].every((k) => enabledApps.contains(k))) ...[
            const SizedBox(width: 12),
            _IconChip(
              icon: Icons.add_circle_rounded,
              label: 'Request Access',
              theme: t,
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) =>
                      RequestAccessPage(jwt: jwt, enabledApps: enabledApps),
                ),
              ),
            ),
          ],
          const SizedBox(width: 12),

          if (isAdmin) ...[
            // CHA _buildRequestAccessButton(context),NGED
            const SizedBox(width: 12),

            _IconChip(
              icon: Icons.pending_actions_rounded,
              label: 'Pending',
              theme: t,
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => PendingUsersPage(jwt: jwt)),
              ),
            ),
            const SizedBox(width: 10),
            _AddUserButton(
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => AdminRegisterPage(jwt: jwt)),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ── Pulse Dot ─────────────────────────────────────────────────────────────────
class _PulseDot extends StatefulWidget {
  @override
  State<_PulseDot> createState() => _PulseDotState();
}

class _PulseDotState extends State<_PulseDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 2),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    builder: (_, __) => Container(
      width: 7,
      height: 7,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: const Color(0xFF34D399),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF34D399).withOpacity(0.6 * (1 - _c.value)),
            blurRadius: 6 + 6 * _c.value,
            spreadRadius: 2 * _c.value,
          ),
        ],
      ),
    ),
  );
}

// ── Icon Chip ─────────────────────────────────────────────────────────────────
class _IconChip extends StatefulWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final AppTheme theme;
  const _IconChip({
    required this.icon,
    required this.label,
    required this.onTap,
    required this.theme,
  });

  @override
  State<_IconChip> createState() => _IconChipState();
}

class _IconChipState extends State<_IconChip> {
  bool _h = false;

  @override
  Widget build(BuildContext context) {
    final t = widget.theme;
    return MouseRegion(
      onEnter: (_) => setState(() => _h = true),
      onExit: (_) => setState(() => _h = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: _h ? t.bgElevated : t.bgSurface,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: _h ? t.borderLight : t.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(widget.icon, size: 14, color: t.textSec),
              const SizedBox(width: 6),
              Text(
                widget.label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: t.textSec,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Add User Button ───────────────────────────────────────────────────────────
class _AddUserButton extends StatefulWidget {
  final VoidCallback onTap;
  const _AddUserButton({required this.onTap});

  @override
  State<_AddUserButton> createState() => _AddUserButtonState();
}

class _AddUserButtonState extends State<_AddUserButton> {
  bool _h = false;

  @override
  Widget build(BuildContext context) => MouseRegion(
    onEnter: (_) => setState(() => _h = true),
    onExit: (_) => setState(() => _h = false),
    child: GestureDetector(
      onTap: widget.onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        transform: _h
            ? (Matrix4.identity()..translate(0.0, -1.5))
            : Matrix4.identity(),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [AppTheme.accent1, Color(0xFF9B8FFF)],
          ),
          borderRadius: BorderRadius.circular(10),
          boxShadow: [
            BoxShadow(
              color: AppTheme.accent1.withOpacity(_h ? 0.5 : 0.3),
              blurRadius: _h ? 18 : 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.person_add_rounded, color: Colors.white, size: 14),
            SizedBox(width: 7),
            Text(
              'Add User',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
                fontSize: 13,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

// ── Sidebar ───────────────────────────────────────────────────────────────────
class _Sidebar extends StatelessWidget {
  final String email, initials, jwt;
  final Future<void> Function() onLogout;
  final AppTheme theme;
  final bool isAdmin; // NEW
  final int pendingRequestCount; // NEW
  final int pendingUserCount;
  final VoidCallback? onAdminCountsChanged;

  const _Sidebar({
    required this.email,
    required this.initials,
    required this.jwt,
    required this.onLogout,
    required this.theme,
    required this.isAdmin, // NEW
    this.pendingRequestCount = 0,
    this.pendingUserCount = 0,
    this.onAdminCountsChanged,
  });

  @override
  Widget build(BuildContext context) {
    final t = theme;
    final displayName = _formatPersonName(email);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      width: AppTheme.sidebarW,
      decoration: BoxDecoration(
        color: t.bgCard,
        border: Border(right: BorderSide(color: t.border)),
      ),
      child: Column(
        children: [
          // Logo
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: t.border)),
            ),
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [AppTheme.accent1, AppTheme.accent2],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(10),
                    boxShadow: [
                      BoxShadow(
                        color: AppTheme.accent1.withOpacity(0.45),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.apps_rounded,
                    color: Colors.white,
                    size: 17,
                  ),
                ),
                const SizedBox(width: 11),
                ShaderMask(
                  shaderCallback: (b) => const LinearGradient(
                    colors: [AppTheme.accent1, AppTheme.accent2],
                  ).createShader(b),
                  child: const Text(
                    'OneApp',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                      letterSpacing: -0.5,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Nav
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _SidebarItem(
                    icon: Icons.grid_view_rounded,
                    label: 'Dashboard',
                    active: true,
                    theme: t,
                  ),
                  if (isAdmin) ...[
                    const SizedBox(height: 12),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 4,
                      ),
                      child: Text(
                        'ADMIN',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: t.isDark
                              ? t.textMuted.withOpacity(0.7)
                              : const Color(0xFF374151),
                          letterSpacing: 1.4,
                        ),
                      ),
                    ),
                    if (isAdmin) ...[
                      // ... existing items ...
                      _SidebarItem(
                        icon: Icons.request_page_rounded,
                        label: 'Access Requests',

                        theme: t,
                        badge: pendingRequestCount, // NEW
                        onTap: () async {
                          await Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => AccessRequestsAdminPage(
                                jwt: jwt,
                                onChanged: onAdminCountsChanged,
                              ),
                            ),
                          );
                          onAdminCountsChanged?.call();
                        },
                      ),
                    ],
                    _SidebarItem(
                      icon: Icons.pending_actions_rounded,
                      label: 'Pending Users',
                      theme: t,
                      badge: pendingUserCount,
                      onTap: () async {
                        await Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => PendingUsersPage(jwt: jwt),
                          ),
                        );
                        onAdminCountsChanged?.call();
                      },
                    ),
                    _SidebarItem(
                      icon: Icons.manage_accounts_rounded,
                      label: 'User Management',
                      theme: t,
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => AdminUsersPage(jwt: jwt),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),

          // User card
          Container(
            margin: const EdgeInsets.all(12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: t.bgSurface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: t.border),
            ),
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [AppTheme.accent1, AppTheme.accent2],
                    ),
                    borderRadius: BorderRadius.circular(10),
                    boxShadow: [
                      BoxShadow(
                        color: AppTheme.accent1.withOpacity(0.35),
                        blurRadius: 8,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: Center(
                    child: Text(
                      initials,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        displayName,
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                          color: t.textPri,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 1),
                      Text(
                        isAdmin ? 'Admin' : 'User',
                        style: TextStyle(fontSize: 10.5, color: t.textMuted),
                      ),
                    ],
                  ),
                ),
                GestureDetector(
                  onTap: () => onLogout(),
                  child: Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: t.isDark
                          ? Colors.white.withOpacity(0.05)
                          : Colors.black.withOpacity(0.04),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: t.border),
                    ),
                    child: Icon(
                      Icons.logout_rounded,
                      size: 14,
                      color: t.textMuted,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ── Sidebar Item ──────────────────────────────────────────────────────────────
class _SidebarItem extends StatefulWidget {
  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback? onTap;
  final AppTheme theme;
  final int badge;
  const _SidebarItem({
    required this.icon,
    required this.label,
    required this.theme,
    this.active = false,
    this.onTap,
    this.badge = 0,
  });

  @override
  State<_SidebarItem> createState() => _SidebarItemState();
}

class _SidebarItemState extends State<_SidebarItem> {
  bool _h = false;

  @override
  Widget build(BuildContext context) {
    final active = widget.active;
    final t = widget.theme;
    return MouseRegion(
      onEnter: (_) => setState(() => _h = true),
      onExit: (_) => setState(() => _h = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          margin: const EdgeInsets.symmetric(vertical: 1),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: BoxDecoration(
            color: active
                ? AppTheme.accent1.withOpacity(0.15)
                : _h
                ? (t.isDark
                      ? Colors.white.withOpacity(0.04)
                      : Colors.black.withOpacity(0.04))
                : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
            border: Border.all(
              color: active
                  ? AppTheme.accent1.withOpacity(0.3)
                  : Colors.transparent,
            ),
          ),
          child: Row(
            children: [
              Icon(
                widget.icon,
                size: 15,
                color: active
                    ? AppTheme.accent1
                    : _h
                    ? t.textSec
                    : t.textMuted,
              ),
              const SizedBox(width: 10),
              Text(
                widget.label,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                  color: active
                      ? AppTheme.accent1
                      : _h
                      ? t.textSec
                      : t.textMuted,
                ),
              ),
              if (active) ...[
                const Spacer(),
                Container(
                  width: 5,
                  height: 5,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppTheme.accent1,
                    boxShadow: [
                      BoxShadow(
                        color: AppTheme.accent1.withOpacity(0.6),
                        blurRadius: 4,
                      ),
                    ],
                  ),
                ),
              ],
              // NEW: show badge count if > 0
              if (!active && widget.badge > 0) ...[
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF6366F1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '${widget.badge}',
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// ── Data Models ───────────────────────────────────────────────────────────────
enum AppType {
  survey,
  bugReports,
  plasmaPhase2,
  hiring,
  travel,
  emailContacts,
  padeye,
  developerDocs,
  visitingCard,
}

class _AppTile {
  final String title, subtitle, badge;
  final String appKey; // NEW — replaces allowedRoles
  final IconData icon;
  final AppType type;
  final _Palette palette;

  _AppTile({
    required this.title,
    required this.subtitle,
    required this.badge,
    required this.appKey, // NEW
    required this.icon,
    required this.type,
    required this.palette,
  });
}

