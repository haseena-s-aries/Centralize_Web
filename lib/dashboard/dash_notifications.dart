// Notification model + controller.
//
// There is no notifications table in the API: the feed is assembled from data
// the caller is already allowed to read (their own access list and, for admins
// only, the pending-user / access-request queues — endpoints the server
// authorises itself). "Read" state is therefore kept per user in this browser.
import 'dart:async';
import 'dart:convert';
import 'dart:html' as html;
import 'package:centraliseapp/ApiConfig.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dash_apps.dart';
import 'dash_theme.dart';

/// Set these Dart defines on the Centralised App release that accompanies a
/// VisitingCard deployment. Leave the release ID empty to publish no notice.
const _visitingCardReleaseId = String.fromEnvironment(
  'VISITINGCARD_RELEASE_ID',
);
const _visitingCardReleaseVersion = String.fromEnvironment(
  'VISITINGCARD_RELEASE_VERSION',
);
const _visitingCardReleaseDate = String.fromEnvironment(
  'VISITINGCARD_RELEASE_DATE',
);
const _visitingCardReleaseNotes = String.fromEnvironment(
  'VISITINGCARD_RELEASE_NOTES',
);

enum NotifAction { none, requestAccess, pendingUsers, accessRequests }

class AppNotification {
  final String id;
  final String title;
  final String body;
  final DateTime createdAt;
  final IconData icon;
  final Color color;
  final NotifAction action;
  final bool isUnread;

  const AppNotification({
    required this.id,
    required this.title,
    required this.body,
    required this.createdAt,
    required this.icon,
    required this.color,
    this.action = NotifAction.none,
    this.isUnread = false,
  });

  AppNotification asRead() => AppNotification(
    id: id,
    title: title,
    body: body,
    createdAt: createdAt,
    icon: icon,
    color: color,
    action: action,
    isUnread: false,
  );
}

String timeAgo(DateTime t, {DateTime? now}) {
  final d = (now ?? DateTime.now()).difference(t);
  if (d.inSeconds < 45) return 'Just now';
  if (d.inMinutes < 60) return '${d.inMinutes} min ago';
  if (d.inHours < 24) return '${d.inHours} hr ago';
  if (d.inDays == 1) return 'Yesterday';
  if (d.inDays < 7) return '${d.inDays} days ago';
  return '${t.day}/${t.month}/${t.year}';
}

class NotificationController extends ChangeNotifier {
  final String email;
  final bool isAdmin;
  List<String> enabledApps;
  String jwt;

  NotificationController({
    required this.jwt,
    required this.email,
    required this.isAdmin,
    required this.enabledApps,
  });

  List<AppNotification> items = [];
  bool loading = true;
  String? error;
  int pendingUsers = 0;
  int pendingAccessRequests = 0;
  Timer? _timer;
  bool _disposed = false;
  bool _inFlight = false;

  int get unreadCount => items.where((n) => n.isUnread).length;

  String get _scope => email.trim().toLowerCase();
  String get _readKey => 'oneapp_notif_read_$_scope';
  String get _seenKey => 'oneapp_notif_seen_$_scope';

  /// Initial load, then a quiet refresh every minute (same endpoints the
  /// dashboard already used for its badges).
  void start() {
    load();
    _timer?.cancel();
    _timer = Timer.periodic(
      const Duration(seconds: 60),
      (_) => load(silent: true),
    );
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    super.dispose();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Set<String> _readIds() {
    try {
      final raw = html.window.localStorage[_readKey];
      if (raw == null) return {};
      return (json.decode(raw) as List).map((e) => e.toString()).toSet();
    } catch (_) {
      return {};
    }
  }

  void _saveReadIds(Set<String> ids) {
    // keep the list from growing without bound
    final list = ids.toList();
    final trimmed = list.length > 200 ? list.sublist(list.length - 200) : list;
    html.window.localStorage[_readKey] = json.encode(trimmed);
  }

  Map<String, DateTime> _seen() {
    try {
      final raw = html.window.localStorage[_seenKey];
      if (raw == null) return {};
      final m = json.decode(raw) as Map<String, dynamic>;
      return m.map((k, v) => MapEntry(k, DateTime.parse(v as String)));
    } catch (_) {
      return {};
    }
  }

  void _saveSeen(Map<String, DateTime> seen) {
    html.window.localStorage[_seenKey] = json.encode(
      seen.map((k, v) => MapEntry(k, v.toIso8601String())),
    );
  }

  Future<void> load({bool silent = false}) async {
    if (_inFlight) return;
    _inFlight = true;
    if (!silent) {
      loading = true;
      error = null;
      _notify();
    }
    try {
      final built = <_Draft>[];
      var failed = false;
      final apps = enabledApps.map((a) => a.toLowerCase()).toSet();
      final name = formatPersonName(email);

      // Release announcements are global release metadata, but scoped to the
      // app access in this user's backend-issued session. Admin status alone
      // does not make a user eligible for a VisitingCard announcement.
      final releaseId = _visitingCardReleaseId.trim();
      if (apps.contains('visitingcard') && releaseId.isNotEmpty) {
        final version = _visitingCardReleaseVersion.trim();
        final releaseDate = DateTime.tryParse(_visitingCardReleaseDate.trim());
        final releaseNotes = _visitingCardReleaseNotes.trim();
        built.add(
          _Draft(
            id: 'visitingcard-release:$releaseId',
            title: version.isEmpty
                ? 'VisitingCard has a new version'
                : 'VisitingCard updated — v$version',
            body: [
              if (releaseNotes.isNotEmpty) releaseNotes,
              'Please update VisitingCard on your mobile device to get the latest version.',
            ].join(' '),
            icon: Icons.system_update_alt_rounded,
            color: const Color(0xFF14B8A6),
            createdAt: releaseDate,
          ),
        );
      }

      // Legacy flag: users who already saw the old "Welcome" item shouldn't get it again.
      final legacySeen =
          html.window.localStorage['oneapp_seen_${_scope}'] == 'true';
      final seenMap = _seen();
      if (!legacySeen || seenMap.containsKey('welcome')) {
        built.add(
          _Draft(
            id: 'welcome',
            title: 'Welcome to OneApp',
            body: '$name is signed in and ready to use approved apps.',
            icon: Icons.verified_user_rounded,
            color: const Color(0xFF10B981),
          ),
        );
      }
      built.add(
        _Draft(
          id: 'account-active',
          title: 'Account active',
          body: enabledApps.isEmpty
              ? 'Your profile is active. Request access to apps as needed.'
              : 'You currently have access to ${enabledApps.length} approved apps.',
          icon: Icons.check_circle_rounded,
          color: const Color(0xFF10B981),
          defaultRead: true,
        ),
      );

      final missing = kRequestableAppKeys
          .where((k) => !apps.contains(k))
          .map((k) => kAppLabels[k] ?? k)
          .toList();
      if (!isAdmin && missing.isNotEmpty) {
        built.add(
          _Draft(
            id: 'access-available',
            title: 'App access available',
            body: 'Request access for ${missing.take(3).join(', ')}.',
            icon: Icons.add_circle_rounded,
            color: AppTheme.accent1,
            action: NotifAction.requestAccess,
          ),
        );
      }

      // Admin-only items: fetched only for admins, and the API authorises each call.
      if (isAdmin) {
        final headers = {
          'Authorization': 'Bearer $jwt',
          'Accept': 'application/json',
        };
        final results = await Future.wait([
          _getList('/auth/pending-users', headers),
          _getList('/auth/admin/access-requests?status=Pending', headers),
        ]);
        final users = results[0];
        final reqs = results[1];
        if (users.failed && reqs.failed) failed = true;
        if (!users.failed) pendingUsers = users.rows.length;
        if (!reqs.failed) pendingAccessRequests = reqs.rows.length;

        if (users.rows.isNotEmpty) {
          final first = _field(users.rows.first, [
            'fullName',
            'email',
            'username',
          ]);
          built.add(
            _Draft(
              id: 'pending-users:${users.rows.length}',
              title: 'Users pending approval',
              body: users.rows.length == 1
                  ? '$first is waiting for admin approval.'
                  : '${users.rows.length} users are waiting for admin approval.',
              icon: Icons.person_add_rounded,
              color: AppTheme.accent1,
              action: NotifAction.pendingUsers,
            ),
          );
        }
        if (reqs.rows.isNotEmpty) {
          final first = reqs.rows.first;
          final user = _field(first, [
            'fullName',
            'email',
            'username',
            'userName',
          ]);
          built.add(
            _Draft(
              id: 'access-requests:${reqs.rows.length}',
              title: 'App access requests',
              body: reqs.rows.length == 1
                  ? '$user requested ${_requestedApps(first)}.'
                  : '${reqs.rows.length} app access requests need review.',
              icon: Icons.lock_open_rounded,
              color: const Color(0xFFF59E0B),
              action: NotifAction.accessRequests,
            ),
          );
        }
      }

      // Stamp first-seen times & apply read state.
      final now = DateTime.now();
      final read = _readIds();
      final seen = seenMap;
      final out = <AppNotification>[];
      for (final d in built) {
        final at = d.createdAt ?? seen.putIfAbsent(d.id, () => now);
        final isRead = d.defaultRead || read.contains(d.id);
        out.add(
          AppNotification(
            id: d.id,
            title: d.title,
            body: d.body,
            createdAt: at,
            icon: d.icon,
            color: d.color,
            action: d.action,
            isUnread: !isRead,
          ),
        );
      }
      // Forget stale first-seen stamps (e.g. "pending-users:3" once the count moved on).
      seen.removeWhere(
        (k, _) => !built.any((d) => d.id == k) && k != 'welcome',
      );
      _saveSeen(seen);
      out.sort((a, b) {
        if (a.isUnread != b.isUnread) return a.isUnread ? -1 : 1;
        return b.createdAt.compareTo(a.createdAt);
      });

      items = out;
      error = failed ? 'Could not refresh notifications.' : null;
    } catch (_) {
      error = 'Could not load notifications.';
    } finally {
      _inFlight = false;
      loading = false;
      _notify();
    }
  }

  void markRead(String id) {
    final ids = _readIds()..add(id);
    _saveReadIds(ids);
    items = [for (final n in items) n.id == id ? n.asRead() : n];
    _notify();
  }

  void markAllRead() {
    final ids = _readIds()..addAll(items.map((n) => n.id));
    _saveReadIds(ids);
    items = [for (final n in items) n.asRead()];
    _notify();
  }

  Future<_Rows> _getList(String path, Map<String, String> headers) async {
    try {
      final r = await http.get(
        Uri.parse('${ApiConfig.baseUrl}$path'),
        headers: headers,
      );
      // 401/403: the API says this caller may not read it — show nothing.
      if (r.statusCode != 200)
        return _Rows(const [], failed: r.statusCode >= 500);
      return _Rows(json.decode(r.body) as List<dynamic>);
    } catch (_) {
      return const _Rows([], failed: true);
    }
  }

  static String _field(dynamic row, List<String> keys) {
    if (row is! Map) return 'User';
    for (final key in keys) {
      final v = row[key];
      if (v != null && v.toString().trim().isNotEmpty) {
        return formatPersonName(v.toString());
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
    if (raw == null) return 'new app access';
    final apps = raw is List
        ? raw.map((a) => a.toString()).toList()
        : raw.toString().split(',');
    final labels = apps
        .map((k) => k.trim().toLowerCase())
        .where((k) => k.isNotEmpty && k != 'null')
        .map((k) => kAppLabels[k] ?? k)
        .toList();
    return labels.isEmpty ? 'new app access' : labels.take(3).join(', ');
  }
}

class _Rows {
  final List<dynamic> rows;
  final bool failed;
  const _Rows(this.rows, {this.failed = false});
}

class _Draft {
  final String id, title, body;
  final IconData icon;
  final Color color;
  final NotifAction action;
  final bool defaultRead;
  final DateTime? createdAt;
  _Draft({
    required this.id,
    required this.title,
    required this.body,
    required this.icon,
    required this.color,
    this.action = NotifAction.none,
    this.defaultRead = false,
    this.createdAt,
  });
}
