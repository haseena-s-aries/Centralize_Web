// lib/dashboard_page.dart
import 'dart:math' as math;
import 'package:centraliseapp/AccessRequestsAdminPage.dart';
import 'package:centraliseapp/ApiConfig.dart';
import 'package:centraliseapp/DeveloperDocsPage.dart';
import 'package:centraliseapp/RequestAccessPage.dart';
import 'package:centraliseapp/admin_users_page.dart';
import 'package:centraliseapp/app_urls.dart';
import 'package:centraliseapp/main.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';
import 'admin_register_page.dart';
import 'pending_users_page.dart';
import 'web_redirect_stub.dart' if (dart.library.html) 'web_redirect_web.dart';
import 'dart:convert';
import 'package:http/http.dart' as http;

final themeNotifier = ValueNotifier<ThemeMode>(ThemeMode.light);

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

  @override
  void initState() {
    super.initState();
    _loadPendingCount();
  }

  Future<void> _loadPendingCount() async {
    final isAdmin = widget.enabledApps.contains('centraladmin');
    if (!isAdmin) return;
    try {
      final resp = await http.get(
        Uri.parse(
          '${ApiConfig.baseUrl}/auth/admin/access-requests?status=Pending',
        ),
        headers: {
          'Authorization': 'Bearer ${widget.jwt}',
          'Accept': 'application/json',
        },
      );
      if (resp.statusCode == 200) {
        final list = json.decode(resp.body) as List;
        if (mounted) setState(() => _pendingRequestCount = list.length);
      }
    } catch (_) {}
  }

  static final List<_AppTile> _allApps = [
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
      appKey: 'plasma', // NEW
      title: 'Plasma',
      subtitle: 'Calendar & Planning',
      badge: 'PLASMA',
      icon: Icons.calendar_month_rounded,
      type: AppType.plasma,
      palette: const _Palette(
        gradient: [Color(0xFF16A34A), Color(0xFF22C55E)],
        glow: Color(0x4416A34A),
        badgeBg: Color(0xFF0C2D16),
        badgeText: Color(0xFF22C55E),
      ),
    ),
  ];
  Future<void> _openPlasmaApp() async {
    print('🔵 plasmaApiBase = ${ApiConfig.plasmaUrl}'); // ✅ ADD
    print(
      '🔵 central jwt starts with: ${widget.jwt.substring(0, 20)}',
    ); // ✅ ADD
    try {
      final resp = await http.post(
        Uri.parse('${ApiConfig.plasmaUrl}/api/auth/entry'),
        headers: {
          'Authorization': 'Bearer ${widget.jwt}',
          'Content-Type': 'application/json',
        },
      );

      print('🔵 Entry status: ${resp.statusCode}');
      print('🔵 Entry body: ${resp.body}');

      String tokenToUse = widget.jwt; // fallback

      if (resp.statusCode == 200) {
        final data = json.decode(resp.body);
        final plasmaToken = data['token'] as String?;
        if (plasmaToken != null && plasmaToken.isNotEmpty) {
          tokenToUse = plasmaToken; // ✅ use plasma token
          print('✅ Using Plasma token');
        } else {
          print('⚠️ No plasma token returned — using central JWT');
        }
      }

      final safeToken = Uri.encodeComponent(tokenToUse);
      final url = '${AppUrls.plasmaBaseUrl}?token=$safeToken';

      if (kIsWeb) {
        WebRedirect.redirect(url);
      } else if (await canLaunchUrl(Uri.parse(url))) {
        await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
      }
    } catch (e) {
      print('❌ _openPlasmaApp error: $e');
      // fallback to central JWT
      final safeToken = Uri.encodeComponent(widget.jwt);
      final url = '${AppUrls.plasmaBaseUrl}?token=$safeToken';
      if (kIsWeb) WebRedirect.redirect(url);
    }
  }

  Future<void> _openHiringApp() async {
    final uri = Uri.parse(
      '${AppUrls.hiringSsoBase}/Sso/ExternalLogin',
    ).replace(queryParameters: {'token': widget.jwt, 'returnUrl': '/'});
    if (kIsWeb)
      WebRedirect.redirect(uri.toString());
    else if (await canLaunchUrl(uri))
      await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Future<void> _openTravelApp() async {
    final uri = Uri.parse(
      '${AppUrls.travelSsoBase}/Sso/ExternalLogin',
    ).replace(queryParameters: {'token': widget.jwt, 'returnUrl': '/'});
    if (kIsWeb)
      WebRedirect.redirect(uri.toString());
    else if (await canLaunchUrl(uri))
      await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Future<void> _openApp(_AppTile app, BuildContext context) async {
    switch (app.type) {
      case AppType.plasma:
        await _openPlasmaApp();
      case AppType.hiring:
        await _openHiringApp();
      case AppType.travel:
        await _openTravelApp();
      case AppType.emailContacts:
        final uri = Uri.parse(
          '${ApiConfig.djangoUrl}/sso/',
        ).replace(queryParameters: {'token': widget.jwt});
        if (kIsWeb)
          WebRedirect.redirect(uri.toString());
        else if (await canLaunchUrl(uri))
          await launchUrl(uri, mode: LaunchMode.externalApplication);
      case AppType.padeye:
        final uri = Uri.parse(
          '${ApiConfig.padeyeUrl}/sso/',
        ).replace(queryParameters: {'token': widget.jwt}); // ← widget.jwt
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
      default:
        break;
    }
  }

  String get _initials {
    final parts = widget.email.split('@').first.split('.');
    if (parts.length >= 2) return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    return widget.email.isNotEmpty ? widget.email[0].toUpperCase() : '?';
  }

  static String _computeGreeting() {
    final h = DateTime.now().hour;
    if (h < 12) return 'morning';
    if (h < 17) return 'afternoon';
    return 'evening';
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: themeNotifier,
      builder: (context, mode, _) {
        final isDark = mode == ThemeMode.dark;
        final theme = AppTheme(isDark);
        final apps = _allApps
            .where((a) => widget.enabledApps.contains(a.appKey))
            .toList();
        final isAdmin = widget.enabledApps.contains('centraladmin');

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
                          ),
                        Expanded(
                          child: Column(
                            children: [
                              _TopBar(
                                email: widget.email,
                                greeting: _computeGreeting(),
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

  const _MainContent({
    required this.apps,
    required this.onTap,
    required this.theme,
    required this.isDark,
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
              _NotificationsPanel(theme: theme, isDark: isDark),
            ],
          );
        }

        // On smaller screens stack them vertically
        return SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _AppList(apps: apps, onTap: onTap, theme: theme),
              _NotificationsPanelCompact(theme: theme, isDark: isDark),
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
  const _NotificationsPanel({required this.theme, required this.isDark});

  @override
  State<_NotificationsPanel> createState() => _NotificationsPanelState();
}

class _NotificationsPanelState extends State<_NotificationsPanel> {
  List<AppNotification> _notifications = List.from(_sampleNotifications);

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

  @override
  Widget build(BuildContext context) {
    final t = widget.theme;
    final unreadCount = _notifications.where((n) => n.isUnread).length;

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
                if (unreadCount > 0)
                  GestureDetector(
                    onTap: _markAllRead,
                    child: Text(
                      'Mark all read',
                      style: TextStyle(
                        fontSize: 11,
                        color: AppTheme.accent1.withOpacity(0.8),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
              ],
            ),
          ),

          // Notification list
          Expanded(
            child: _notifications.isEmpty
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
  const _NotificationsPanelCompact({required this.theme, required this.isDark});

  @override
  State<_NotificationsPanelCompact> createState() =>
      _NotificationsPanelCompactState();
}

class _NotificationsPanelCompactState
    extends State<_NotificationsPanelCompact> {
  bool _expanded = false;
  List<AppNotification> _notifications = List.from(_sampleNotifications);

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
                children: _notifications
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
  final String email, greeting, jwt;
  final AppTheme theme;
  final bool isDark;
  final bool isAdmin; // NEW
  final List<String> enabledApps; // NEW
  const _TopBar({
    required this.email,
    required this.greeting,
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
      'plasma',
      'padeye',
      'emailcontacts',
      'developerdocs',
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
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    'Good $greeting  ',
                    style: TextStyle(
                      fontSize: 14,
                      color: t.textMuted,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                  RepaintBoundary(child: _PulseDot()),
                ],
              ),
              const SizedBox(height: 2),
              ShaderMask(
                shaderCallback: (b) => LinearGradient(
                  colors: isDark
                      ? [t.textPri, const Color(0xFFB8BFFF)]
                      : [const Color(0xFF0D0F1A), AppTheme.accent1],
                ).createShader(b),
                child: Text(
                  email.split('@').first,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                    letterSpacing: -0.6,
                  ),
                ),
              ),
            ],
          ),
          const Spacer(),
          _ThemeToggle(isDark: isDark),
          // Show Request Access button if user doesn't have all apps
          if (![
            'hiring',
            'travel',
            'plasma',
            'padeye',
            'emailcontacts',
            'developerdocs',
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

  const _Sidebar({
    required this.email,
    required this.initials,
    required this.jwt,
    required this.onLogout,
    required this.theme,
    required this.isAdmin, // NEW
    this.pendingRequestCount = 0,
  });

  @override
  Widget build(BuildContext context) {
    final t = theme;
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
                    'Central',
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
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => AccessRequestsAdminPage(jwt: jwt),
                          ),
                        ),
                      ),
                    ],
                    _SidebarItem(
                      icon: Icons.pending_actions_rounded,
                      label: 'Pending Users',
                      theme: t,
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => PendingUsersPage(jwt: jwt),
                        ),
                      ),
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
                        email.split('@').first,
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
  plasma,
  hiring,
  travel,
  emailContacts,
  padeye,
  developerDocs,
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
