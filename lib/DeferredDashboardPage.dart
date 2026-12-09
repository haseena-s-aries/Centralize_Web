import 'package:centraliseapp/DashboardPage.dart' deferred as dashboard;
import 'package:centraliseapp/Services/auth_service.dart';
import 'package:flutter/material.dart';

class DeferredDashboardPage extends StatefulWidget {
  final String jwt;
  final String email;
  final List<String> enabledApps;
  final Future<void> Function() onLogout;

  const DeferredDashboardPage({
    super.key,
    required this.jwt,
    required this.email,
    required this.enabledApps,
    required this.onLogout,
  });

  @override
  State<DeferredDashboardPage> createState() => _DeferredDashboardPageState();
}

class _DeferredDashboardPageState extends State<DeferredDashboardPage> {
  late Future<void> _loadDashboardFuture;
  late List<String> _apps;

  @override
  void initState() {
    super.initState();
    _apps = _cachedApps();
    _loadDashboardFuture = dashboard.loadLibrary();
    _refreshAppsInBackground();
  }

  @override
  void didUpdateWidget(covariant DeferredDashboardPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    // The access token is renewed silently about once an hour. That must not
    // reload the dashboard library (which would rebuild it and lose its state),
    // so only a change in app access reacts here.
    if (oldWidget.enabledApps.join(',') != widget.enabledApps.join(',')) {
      setState(() => _apps = _cachedApps());
      _refreshAppsInBackground();
    }
  }

  List<String> _cachedApps() {
    if (widget.enabledApps.isNotEmpty) {
      return widget.enabledApps.map((app) => app.toLowerCase()).toList();
    }

    return AuthService.getEnabledAppsFromToken(widget.jwt);
  }

  Future<void> _refreshAppsInBackground() async {
    final refreshed = await AuthService.refreshAppAccess();
    if (!mounted || refreshed.isEmpty) return;
    setState(() => _apps = refreshed.map((app) => app.toLowerCase()).toList());
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<void>(
      future: _loadDashboardFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        return dashboard.DashboardPage(
          jwt: widget.jwt,
          email: widget.email,
          enabledApps: _apps,
          onLogout: widget.onLogout,
        );
      },
    );
  }
}
