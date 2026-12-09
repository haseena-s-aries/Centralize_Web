// lib/dashboard_page.dart
//
// Dashboard shell. Visual building blocks live in lib/dashboard/*; this file
// owns state, role resolution and the app-launch / SSO logic (unchanged).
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
import 'dashboard/activity_tracker.dart';
import 'dashboard/dash_app_card.dart';
import 'dashboard/dash_apps.dart';
import 'dashboard/dash_header.dart';
import 'dashboard/dash_notification_panel.dart';
import 'dashboard/dash_notifications.dart';
import 'dashboard/dash_popup.dart';
import 'dashboard/dash_profile.dart';
import 'dashboard/dash_sidebar.dart';
import 'dashboard/dash_theme.dart';
import 'dashboard/software_domains_view.dart';
import 'dashboard/user_activity_view.dart';
import 'pending_users_page.dart';
import 'web_redirect_stub.dart' if (dart.library.html) 'web_redirect_web.dart';

// Other pages import these from here.
export 'dashboard/dash_apps.dart' show AppType;
export 'dashboard/dash_theme.dart' show AppTheme, themeNotifier;

const _kSidebarCollapsedKey = 'oneapp_sidebar_collapsed';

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
  final _scaffoldKey = GlobalKey<ScaffoldState>();
  final _search = TextEditingController();
  final _searchFocus = FocusNode();
  final _bellPopup = DashPopupController();
  final _profilePopup = DashPopupController();
  late NotificationController _notifications;
  bool _collapsed = html.window.localStorage[_kSidebarCollapsedKey] == 'true';
  String _query = '';
  // Which admin module is shown inside the shell ('dashboard' = app launcher).
  // Display only: both modules' APIs authorise admins on the server.
  String _view = 'dashboard';
  late final ActivityTracker _tracker = ActivityTracker(() => widget.jwt);

  // Whether to show admin UI. Display only: every admin endpoint is still
  // authorised by the API on each call (same rule the dashboard always used).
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

  DashClaims get _me => DashClaims.fromJwt(widget.jwt, widget.email);
  String get _role => _isAdmin ? 'Admin' : 'User';

  @override
  void initState() {
    super.initState();
    _notifications = NotificationController(
      jwt: widget.jwt,
      email: widget.email,
      isAdmin: _isAdmin,
      enabledApps: widget.enabledApps,
    )..start();
    _tracker.start('dashboard');
    _search.addListener(() {
      final q = _search.text.trim().toLowerCase();
      if (q != _query) setState(() => _query = q);
    });
  }

  @override
  void didUpdateWidget(covariant DashboardPage old) {
    super.didUpdateWidget(old);
    // A silently renewed token just updates the credential used for requests.
    _notifications.jwt = widget.jwt;
    if (old.enabledApps.join(',') != widget.enabledApps.join(',')) {
      _notifications.enabledApps = widget.enabledApps;
      _notifications.load(silent: true);
    }
  }

  @override
  void dispose() {
    _bellPopup.close();
    _profilePopup.close();
    _notifications.dispose();
    _tracker.dispose();
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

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

  Future<void> _openApp(DashApp app, BuildContext context) async {
    // Record the launch (the server only counts it if the user is authorised).
    // Fire-and-forget: it never delays or blocks the existing launch/SSO logic.
    const launchKeys = {
      AppType.plasmaPhase2: 'plasma_phase2',
      AppType.hiring: 'hiring',
      AppType.travel: 'travel',
      AppType.visitingCard: 'visitingcard',
      AppType.emailContacts: 'emailcontacts',
      AppType.padeye: 'padeye',
    };
    final launchKey = launchKeys[app.type];
    if (launchKey != null) _tracker.authorizeLaunch(launchKey);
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

  // ── Navigation ─────────────────────────────────────────────────────────────
  void _closeOverlays() {
    _bellPopup.close();
    _profilePopup.close();
    if (_scaffoldKey.currentState?.isDrawerOpen ?? false) {
      Navigator.of(context).pop();
    }
  }

  void _showView(String v) {
    _closeOverlays();
    if (v != 'dashboard' && !_isAdmin) return; // admin modules are admin-only
    setState(() => _view = v);
    _tracker.setModule(v == 'dashboard' ? 'dashboard' : 'administration');
  }

  Future<void> _push(Widget page) async {
    _closeOverlays();
    await Navigator.push(context, MaterialPageRoute(builder: (_) => page));
    // Counts may have changed (approvals, requests): refresh quietly.
    if (mounted) _notifications.load(silent: true);
  }

  void _openSettings() => _push(
    DashSettingsPage(me: _me, role: _role, onLogout: widget.onLogout),
  );

  void _openNotificationsPage() => _push(
    NotificationsPage(
      controller: _notifications,
      onOpen: (ctx, n) => _openNotification(n, fromPage: true),
    ),
  );

  void _openRequestAccess() => _push(
    RequestAccessPage(jwt: widget.jwt, enabledApps: widget.enabledApps),
  );

  void _openPendingUsers() => _push(PendingUsersPage(jwt: widget.jwt));

  void _openAccessRequests() => _push(
    AccessRequestsAdminPage(
      jwt: widget.jwt,
      onChanged: () => _notifications.load(silent: true),
    ),
  );

  void _openUserManagement() => _push(AdminUsersPage(jwt: widget.jwt));

  void _openAddUser() => _push(AdminRegisterPage(jwt: widget.jwt));

  void _openNotification(AppNotification n, {bool fromPage = false}) {
    _notifications.markRead(n.id);
    switch (n.action) {
      case NotifAction.requestAccess:
        if (!_isAdmin) _openRequestAccess();
      case NotifAction.pendingUsers:
        if (_isAdmin) _openPendingUsers();
      case NotifAction.accessRequests:
        if (_isAdmin) _openAccessRequests();
      case NotifAction.none:
        break;
    }
  }

  bool get _canRequestMore =>
      !_isAdmin &&
      !kRequestableAppKeys.every(
        (k) => widget.enabledApps.map((a) => a.toLowerCase()).contains(k),
      );

  List<DashNavSection> _sections() {
    final n = _notifications;
    return [
      DashNavSection('Workspace', [
        DashNavItem(
          id: 'dashboard',
          label: 'Dashboard',
          icon: Icons.grid_view_rounded,
          onTap: () => _showView('dashboard'),
        ),
      ]),
      DashNavSection('Options', [
        DashNavItem(
          id: 'settings',
          label: 'Settings',
          icon: Icons.settings_outlined,
          onTap: _openSettings,
        ),
        if (_canRequestMore)
          DashNavItem(
            id: 'request',
            label: 'Request Access',
            icon: Icons.add_circle_outline_rounded,
            onTap: _openRequestAccess,
          ),
        DashNavItem(
          id: 'notifications',
          label: 'Notifications',
          icon: Icons.notifications_none_rounded,
          badge: n.unreadCount,
          onTap: _openNotificationsPage,
        ),
      ]),
      if (_isAdmin)
        DashNavSection('Administration', [
          DashNavItem(
            id: 'activity',
            label: 'User Activity',
            icon: Icons.insights_rounded,
            onTap: () => _showView('activity'),
          ),
          DashNavItem(
            id: 'domains',
            label: 'Software Domains',
            icon: Icons.language_rounded,
            onTap: () => _showView('domains'),
          ),
          DashNavItem(
            id: 'access',
            label: 'Access Requests',
            icon: Icons.request_page_outlined,
            badge: n.pendingAccessRequests,
            onTap: _openAccessRequests,
          ),
          DashNavItem(
            id: 'pending',
            label: 'Pending Users',
            icon: Icons.pending_actions_rounded,
            badge: n.pendingUsers,
            onTap: _openPendingUsers,
          ),
          DashNavItem(
            id: 'users',
            label: 'User Management',
            icon: Icons.manage_accounts_outlined,
            onTap: _openUserManagement,
          ),
          DashNavItem(
            id: 'adduser',
            label: 'Add User',
            icon: Icons.person_add_alt_1_outlined,
            onTap: _openAddUser,
          ),
        ]),
    ];
  }

  Future<void> _logout() async {
    _closeOverlays();
    await widget.onLogout();
  }

  // ── Build ──────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: themeNotifier,
      builder: (context, mode, _) {
        final isDark = mode == ThemeMode.dark;
        final t = AppTheme(isDark);
        return LayoutBuilder(
          builder: (context, constraints) {
            final w = constraints.maxWidth;
            final isMobile = w < 760;
            final isTablet = !isMobile && w < 1100;
            // Tablet gets the compact rail automatically; desktop honours the toggle.
            final collapsed = isTablet || (!isMobile && _collapsed);

            return AnimatedBuilder(
              animation: _notifications,
              builder: (context, _) {
                final sidebar = DashSidebar(
                  theme: t,
                  sections: _sections(),
                  activeId: _view,
                  collapsed: isMobile ? false : collapsed,
                  me: _me,
                  role: _role,
                  onLogout: _logout,
                  onToggleCollapse: (isMobile || isTablet)
                      ? null
                      : () {
                          setState(() => _collapsed = !_collapsed);
                          html.window.localStorage[_kSidebarCollapsedKey] =
                              '$_collapsed';
                        },
                );
                return Scaffold(
                  key: _scaffoldKey,
                  backgroundColor: t.bg,
                  drawer: isMobile
                      ? Drawer(
                          width: AppTheme.sidebarW,
                          backgroundColor: t.bgCard,
                          shape: const RoundedRectangleBorder(),
                          child: SafeArea(child: sidebar),
                        )
                      : null,
                  body: Row(
                    children: [
                      if (!isMobile) sidebar,
                      Expanded(
                        child: Column(
                          children: [
                            DashHeader(
                              theme: t,
                              isDark: isDark,
                              isMobile: isMobile,
                              isTablet: isTablet,
                              showSearch: _view == 'dashboard',
                              me: _me,
                              search: _search,
                              searchFocus: _searchFocus,
                              onMenu: isMobile
                                  ? () => _scaffoldKey.currentState?.openDrawer()
                                  : null,
                              bell: Builder(
                                builder: (ctx) => NotificationBell(
                                  theme: t,
                                  controller: _notifications,
                                  onPressed: () {
                                    _profilePopup.close();
                                    _bellPopup.open(
                                      ctx,
                                      width: 400,
                                      builder: (_) => NotificationDropdown(
                                        theme: AppTheme(
                                          themeNotifier.value == ThemeMode.dark,
                                        ),
                                        controller: _notifications,
                                        onOpen: (n) {
                                          _bellPopup.close();
                                          _openNotification(n);
                                        },
                                        onViewAll: _openNotificationsPage,
                                      ),
                                    );
                                  },
                                ),
                              ),
                              profile: Builder(
                                builder: (ctx) => ProfileButton(
                                  theme: t,
                                  me: _me,
                                  role: _role,
                                  compact: isMobile || isTablet,
                                  onPressed: () {
                                    _bellPopup.close();
                                    _profilePopup.open(
                                      ctx,
                                      width: 300,
                                      builder: (_) => ProfileMenuPanel(
                                        theme: AppTheme(
                                          themeNotifier.value == ThemeMode.dark,
                                        ),
                                        me: _me,
                                        role: _role,
                                        items: [
                                          ProfileMenuItem(
                                            icon: Icons.settings_outlined,
                                            label: 'Settings',
                                            onTap: _openSettings,
                                          ),
                                          ProfileMenuItem(
                                            icon: Icons.notifications_none_rounded,
                                            label: 'Notifications',
                                            badge: _notifications.unreadCount,
                                            onTap: _openNotificationsPage,
                                          ),
                                          if (_canRequestMore)
                                            ProfileMenuItem(
                                              icon: Icons.add_circle_outline_rounded,
                                              label: 'Request Access',
                                              onTap: _openRequestAccess,
                                            ),
                                        ],
                                        onLogout: _logout,
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ),
                            Expanded(child: _content(t, w, isMobile)),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            );
          },
        );
      },
    );
  }

  Widget _content(AppTheme t, double totalWidth, bool isMobile) {
    if (_isAdmin && _view == 'activity') {
      return UserActivityView(jwt: widget.jwt, theme: t, isMobile: isMobile);
    }
    if (_isAdmin && _view == 'domains') {
      return SoftwareDomainsView(jwt: widget.jwt, theme: t, isMobile: isMobile);
    }
    final all = visibleApps(isAdmin: _isAdmin, enabledApps: widget.enabledApps);
    final shown = _query.isEmpty
        ? all
        : all
              .where(
                (a) =>
                    a.title.toLowerCase().contains(_query) ||
                    a.subtitle.toLowerCase().contains(_query) ||
                    a.badge.toLowerCase().contains(_query),
              )
              .toList();
    final hPad = isMobile ? 16.0 : 28.0;
    final side = ((totalWidth - 1440) / 2).clamp(0.0, double.infinity) + hPad;

    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: EdgeInsets.fromLTRB(side, isMobile ? 20 : 28, side, 14),
          sliver: SliverToBoxAdapter(
            child: Row(
              children: [
                Text(
                  'Applications',
                  style: TextStyle(
                    fontSize: isMobile ? 17 : 19,
                    fontWeight: FontWeight.w700,
                    color: t.textPri,
                    letterSpacing: -0.4,
                  ),
                ),
                const SizedBox(width: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                  decoration: BoxDecoration(
                    color: t.accentSoft,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    _query.isEmpty
                        ? '${all.length}'
                        : '${shown.length} of ${all.length}',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: t.accentFg,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (shown.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: _emptyState(t, all.isEmpty),
          )
        else
          SliverPadding(
            padding: EdgeInsets.fromLTRB(side, 0, side, 32),
            sliver: DashAppGrid(
              apps: shown,
              theme: t,
              onOpen: (a) => _openApp(a, context),
            ),
          ),
      ],
    );
  }

  Widget _emptyState(AppTheme t, bool noneAssigned) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              noneAssigned ? Icons.apps_outage_rounded : Icons.search_off_rounded,
              size: 38,
              color: t.textMuted,
            ),
            const SizedBox(height: 12),
            Text(
              noneAssigned
                  ? 'No applications assigned yet'
                  : 'No applications match "${_search.text.trim()}"',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: t.textSec,
              ),
            ),
            const SizedBox(height: 6),
            if (noneAssigned && _canRequestMore)
              TextButton(
                onPressed: _openRequestAccess,
                child: const Text('Request access'),
              )
            else if (!noneAssigned)
              TextButton(onPressed: _search.clear, child: const Text('Clear search')),
          ],
        ),
      ),
    );
  }
}
