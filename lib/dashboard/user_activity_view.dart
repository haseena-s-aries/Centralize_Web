// User Activity — admin module. Data comes from /user-activity/* (AdminOnly on the server).
import 'dart:convert';
import 'dart:html' as html;
import 'package:centraliseapp/ApiConfig.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'dash_data_table.dart';
import 'dash_theme.dart';

String fmtDuration(num secs) {
  final s = secs.round();
  if (s <= 0) return '0m';
  final h = s ~/ 3600, m = (s % 3600) ~/ 60;
  if (h > 0) return '${h}h ${m.toString().padLeft(2, '0')}m';
  return m > 0 ? '${m}m' : '${s}s';
}

String moduleLabel(String? m) => switch (m) {
  null || '' => '—',
  'dashboard' => 'Dashboard',
  'administration' => 'Administration',
  'bugreports' => 'Bug Reports',
  'developerdocs' => 'Developer Docs',
  'hiring' => 'Hiring',
  'travel' => 'Travel',
  'emailcontacts' => 'Email Extraction',
  'padeye' => 'Calculations',
  'visitingcard' => 'VisitingCard',
  'plasma_phase2' => 'Plasma',
  'settings' => 'Settings',
  'notifications' => 'Notifications',
  _ => m,
};

String csvCell(Object? v) {
  var s = (v ?? '').toString();
  if (RegExp(r'^[=+\-@\t\r]').hasMatch(s)) s = "'$s"; // neutralise spreadsheet formulas
  return '"${s.replaceAll('"', '""')}"';
}

class ActUser {
  final int id; final String name, code, coverage; final int logins, seconds; final String? module; final DateTime? last;
  ActUser.fromJson(Map<String, dynamic> j)
    : id = j['userId'] as int, name = (j['name'] ?? '').toString(), code = (j['employeeCode'] ?? '').toString(),
      coverage = (j['coverage'] ?? '').toString(), logins = (j['logins'] ?? 0) as int, seconds = ((j['recordedSeconds'] ?? 0) as num).round(),
      module = j['mostUsedModule'] as String?, last = j['lastActivityUtc'] == null ? null : DateTime.tryParse(j['lastActivityUtc'].toString())?.toLocal();
}

class ModStat {
  final String module; final int visits, seconds, launches, users;
  ModStat.fromJson(Map<String, dynamic> j)
    : module = (j['module'] ?? '').toString(), visits = (j['visits'] ?? 0) as int, seconds = ((j['recordedSeconds'] ?? 0) as num).round(),
      launches = (j['launchAuthorizations'] ?? 0) as int, users = (j['uniqueUsers'] ?? 0) as int;
}

enum _Range { today, yesterday, d7, d30, custom }

class UserActivityView extends StatefulWidget {
  final String jwt;
  final AppTheme theme;
  final bool isMobile;
  const UserActivityView({super.key, required this.jwt, required this.theme, required this.isMobile});
  @override
  State<UserActivityView> createState() => _UserActivityViewState();
}

class _UserActivityViewState extends State<UserActivityView> {
  final _search = TextEditingController();
  _Range _range = _Range.d7;
  DateTimeRange? _custom;
  int? _userId;
  List<Map<String, dynamic>> _userOptions = [];
  bool _loading = true;
  String? _error;
  Map<String, dynamic>? _cards;
  List<ActUser> _users = [];
  List<ModStat> _mods = [];
  String _note = '';
  DateTime? _trackingStart, _from, _to;
  String _panel = 'users'; // users | ranking | modules
  final _panelKey = GlobalKey();

  void _showPanel(String p) {
    setState(() => _panel = p);
    // The panel is below the summary; bring it into view so the click visibly does something.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final c = _panelKey.currentContext;
      if (c != null) Scrollable.ensureVisible(c, duration: const Duration(milliseconds: 300), curve: Curves.easeOut, alignment: 0.02);
    });
  }

  Map<String, String> get _h => {'Authorization': 'Bearer ${widget.jwt}', 'Accept': 'application/json'};

  (DateTime, DateTime) _bounds() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    switch (_range) {
      case _Range.today: return (today, now);
      case _Range.yesterday: return (today.subtract(const Duration(days: 1)), today);
      case _Range.d30: return (now.subtract(const Duration(days: 30)), now);
      case _Range.custom:
        final c = _custom ?? DateTimeRange(start: now.subtract(const Duration(days: 7)), end: now);
        return (DateTime(c.start.year, c.start.month, c.start.day), DateTime(c.end.year, c.end.month, c.end.day).add(const Duration(days: 1)));
      case _Range.d7: return (now.subtract(const Duration(days: 7)), now);
    }
  }

  Map<String, String> get _qs {
    final (a, b) = _bounds();
    return {
      'from': a.toUtc().toIso8601String(),
      'to': b.toUtc().toIso8601String(),
      if (_userId != null) 'userId': '$_userId',
      if (_search.text.trim().isNotEmpty) 'search': _search.text.trim(),
    };
  }

  Uri _u(String p, Map<String, String> q) => Uri.parse('${ApiConfig.baseUrl}/user-activity/$p').replace(queryParameters: q);

  @override
  void initState() { super.initState(); _loadUsers(); _load(); }
  @override
  void dispose() { _search.dispose(); super.dispose(); }

  Future<void> _loadUsers() async {
    try {
      final r = await http.get(_u('users', {}), headers: _h);
      if (r.statusCode == 200 && mounted) setState(() => _userOptions = (json.decode(r.body) as List).cast<Map<String, dynamic>>());
    } catch (_) {}
  }

  String _problem(http.Response r) {
    if (r.statusCode == 403) return 'You do not have permission to view user activity.';
    if (r.statusCode == 401) return 'Your session has ended. Please sign in again.';
    try { final m = json.decode(r.body); if (m is Map && m['error'] != null) return m['error'].toString(); } catch (_) {}
    return 'Request failed (${r.statusCode}).';
  }

  Future<void> _load() async {
    if (_range == _Range.custom && _custom == null) { await _pickRange(); if (_custom == null) return; }
    setState(() { _loading = true; _error = null; });
    try {
      final q = _qs;
      final res = await Future.wait([http.get(_u('summary', q), headers: _h), http.get(_u('modules', q), headers: _h)]);
      if (!mounted) return;
      final bad = res.where((r) => r.statusCode != 200);
      if (bad.isNotEmpty) { setState(() { _error = _problem(bad.first); _loading = false; }); return; }
      final s = json.decode(res[0].body) as Map<String, dynamic>;
      final m = json.decode(res[1].body) as Map<String, dynamic>;
      setState(() {
        _cards = (s['cards'] as Map).cast<String, dynamic>();
        _users = (s['users'] as List).map((e) => ActUser.fromJson(e as Map<String, dynamic>)).toList();
        _mods = (m['modules'] as List).map((e) => ModStat.fromJson(e as Map<String, dynamic>)).toList();
        _note = (s['coverageNote'] ?? '').toString();
        _trackingStart = s['trackingStartedUtc'] == null ? null : DateTime.tryParse(s['trackingStartedUtc'].toString())?.toLocal();
        _from = DateTime.tryParse(s['periodFromUtc'].toString())?.toLocal();
        _to = DateTime.tryParse(s['periodToUtc'].toString())?.toLocal();
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() { _error = 'Could not reach the server. Check your connection and try again.'; _loading = false; });
    }
  }

  Future<void> _pickRange() async {
    final now = DateTime.now();
    final r = await showDateRangePicker(context: context, firstDate: DateTime(2024), lastDate: now, initialDateRange: _custom);
    if (r != null) setState(() { _custom = r; _range = _Range.custom; });
  }

  void _exportCsv() {
    final rows = <List<Object?>>[
      ['Employee code', 'Name', 'Logins', 'Recorded seconds', 'Recorded time', 'Most used module', 'Last activity', 'Coverage'],
      for (final u in _users) [u.code, u.name, u.logins, u.seconds, fmtDuration(u.seconds), moduleLabel(u.module), u.last?.toIso8601String() ?? '', u.coverage],
    ];
    final csv = '﻿${rows.map((r) => r.map(csvCell).join(',')).join('\r\n')}';
    final blob = html.Blob([csv], 'text/csv;charset=utf-8');
    final url = html.Url.createObjectUrlFromBlob(blob);
    final a = html.AnchorElement(href: url)..download = 'user-activity-${DateFormat('yyyyMMdd').format(DateTime.now())}.csv';
    html.document.body!.append(a); a.click(); a.remove();
    html.Url.revokeObjectUrl(url);
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.theme;
    final m = widget.isMobile;
    return ListView(
      padding: EdgeInsets.fromLTRB(m ? 16 : 28, m ? 20 : 28, m ? 16 : 28, 32),
      children: [
        DashModuleHeader(theme: t, compact: m, title: 'User Activity', subtitle: 'Centralised App usage and recorded foreground activity. Usage is not a measure of employee productivity.'),
        const SizedBox(height: 18),
        _filters(t),
        const SizedBox(height: 16),
        if (_loading && _cards == null)
          DashStateBlock(theme: t, loading: true, message: 'Loading activity…')
        else if (_error != null)
          DashStateBlock(theme: t, icon: Icons.cloud_off_rounded, message: _error!, actionLabel: 'Try again', onAction: _load)
        else ...[
          _cardsGrid(t),
          const SizedBox(height: 14),
          _info(t),
          const SizedBox(height: 14),
          KeyedSubtree(key: _panelKey, child: _tabs(t)),
          const SizedBox(height: 12),
          if (_panel == 'users') _usersTable(t) else if (_panel == 'ranking') _ranking(t) else _modules(t),
        ],
      ],
    );
  }

  Widget _filters(AppTheme t) {
    final chips = [(_Range.today, 'Today'), (_Range.yesterday, 'Yesterday'), (_Range.d7, 'Last 7 Days'), (_Range.d30, 'Last 30 Days'), (_Range.custom, 'Custom Range')];
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: t.bgCard, borderRadius: BorderRadius.circular(16), border: Border.all(color: t.border)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final (r, label) in chips)
            _Pill(
              theme: t,
              selected: _range == r,
              label: r == _Range.custom && _custom != null && _range == _Range.custom ? '${DateFormat.MMMd().format(_custom!.start)} – ${DateFormat.MMMd().format(_custom!.end)}' : label,
              onTap: () async { if (r == _Range.custom) { await _pickRange(); } else { setState(() => _range = r); } },
            ),
        ]),
        const SizedBox(height: 12),
        Wrap(spacing: 10, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
          SizedBox(width: widget.isMobile ? double.infinity : 260, child: TextField(controller: _search, onSubmitted: (_) => _load(), style: TextStyle(fontSize: 13.5, color: t.textPri), decoration: dashInput(t, hint: 'Employee name or code', icon: Icons.search_rounded))),
          SizedBox(
            width: widget.isMobile ? double.infinity : 240,
            child: DropdownButtonFormField<int?>(
              value: _userId, isExpanded: true, dropdownColor: t.bgCard, style: TextStyle(fontSize: 13.5, color: t.textPri),
              decoration: dashInput(t, hint: 'All users'),
              items: [const DropdownMenuItem<int?>(value: null, child: Text('All users')), for (final u in _userOptions) DropdownMenuItem<int?>(value: u['id'] as int, child: Text('${u['name']} (${u['employeeCode']})', overflow: TextOverflow.ellipsis))],
              onChanged: (v) => setState(() => _userId = v),
            ),
          ),
          DashPrimaryButton(label: 'Apply', icon: Icons.filter_alt_rounded, onPressed: _loading ? null : _load),
          DashOutlineButton(theme: t, label: 'User Ranking', icon: Icons.leaderboard_rounded, onPressed: () => _showPanel('ranking')),
          DashOutlineButton(theme: t, label: 'Module Analytics', icon: Icons.bar_chart_rounded, onPressed: () => _showPanel('modules')),
          DashOutlineButton(theme: t, label: 'Export CSV', icon: Icons.download_rounded, onPressed: _users.isEmpty ? null : _exportCsv),
        ]),
      ]),
    );
  }

  Widget _cardsGrid(AppTheme t) {
    final c = _cards ?? {};
    final items = [
      ('Matching users', '${c['matchingUsers'] ?? 0}', Icons.people_alt_rounded, const Color(0xFF6C63FF)),
      ('Successful logins', '${c['successfulLogins'] ?? 0}', Icons.login_rounded, const Color(0xFF0EA5E9)),
      ('Recorded active time', fmtDuration((c['recordedActiveSeconds'] ?? 0) as num), Icons.timer_outlined, const Color(0xFF10B981)),
      ('Module visits', '${c['moduleVisits'] ?? 0}', Icons.touch_app_rounded, const Color(0xFFF59E0B)),
      ('Launch authorizations', '${c['launchAuthorizations'] ?? 0}', Icons.rocket_launch_rounded, const Color(0xFFEC4899)),
    ];
    return LayoutBuilder(builder: (_, bc) {
      final cols = bc.maxWidth >= 1000 ? 5 : bc.maxWidth >= 640 ? 3 : 2;
      const gap = 12.0;
      final w = (bc.maxWidth - gap * (cols - 1)) / cols;
      return Wrap(spacing: gap, runSpacing: gap, children: [
        for (final (label, value, icon, color) in items)
          Container(
            width: w, padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: t.bgCard, borderRadius: BorderRadius.circular(16), border: Border.all(color: t.border)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(width: 36, height: 36, decoration: BoxDecoration(color: color.withOpacity(t.isDark ? 0.2 : 0.12), borderRadius: BorderRadius.circular(10)), child: Icon(icon, size: 19, color: color)),
              const SizedBox(height: 12),
              Text(value, style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: t.textPri, height: 1.1)),
              const SizedBox(height: 4),
              Text(label, style: TextStyle(fontSize: 12.5, color: t.textSec)),
            ]),
          ),
      ]);
    });
  }

  Widget _info(AppTheme t) {
    final f = DateFormat.yMMMd().add_jm();
    final period = (_from != null && _to != null) ? '${f.format(_from!)} → ${f.format(_to!)}' : '—';
    final started = _trackingStart == null ? 'No activity recorded yet' : DateFormat.yMMMd().format(_trackingStart!);
    final partial = _trackingStart != null && _from != null && _from!.isBefore(_trackingStart!);
    Widget row(IconData i, String k, String v) => Padding(padding: const EdgeInsets.symmetric(vertical: 3), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Icon(i, size: 16, color: t.textMuted), const SizedBox(width: 8),
      Expanded(child: Text.rich(TextSpan(children: [TextSpan(text: '$k: ', style: TextStyle(fontWeight: FontWeight.w700, color: t.textPri)), TextSpan(text: v, style: TextStyle(color: t.textSec))]), style: const TextStyle(fontSize: 12.5, height: 1.4))),
    ]));
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: t.bgSurface, borderRadius: BorderRadius.circular(14), border: Border.all(color: t.border)),
      child: Column(children: [
        row(Icons.date_range_rounded, 'Reporting period', period),
        row(Icons.flag_outlined, 'Activity collection started', started),
        row(Icons.info_outline_rounded, 'Coverage', _note.isEmpty ? 'Recorded time is foreground use of the Centralised App only; time inside external applications is not measured.' : _note),
        if (partial) row(Icons.warning_amber_rounded, 'Incomplete data', 'Part of the selected period is before activity collection began, so totals are partial.'),
      ]),
    );
  }

  Widget _tabs(AppTheme t) => Wrap(spacing: 8, children: [
    for (final (id, label) in [('users', 'Users'), ('ranking', 'User ranking'), ('modules', 'Module analytics')])
      _Pill(theme: t, selected: _panel == id, label: label, onTap: () => setState(() => _panel = id)),
  ]);

  Widget _coverageBadge(String c) {
    final col = switch (c) { 'Tracked' => const Color(0xFF16A34A), 'Partial' => const Color(0xFFD97706), _ => const Color(0xFF6B7280) };
    return Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5), decoration: BoxDecoration(color: col.withOpacity(0.12), borderRadius: BorderRadius.circular(20)), child: Text(c, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: col)));
  }

  Widget _userCell(AppTheme t, ActUser u) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
    Text(u.name, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: t.textPri)),
    Text(u.code, style: TextStyle(fontSize: 12, color: t.textMuted)),
  ]);

  String _last(ActUser u) => u.last == null ? '—' : DateFormat.yMMMd().add_jm().format(u.last!);

  Widget _usersTable(AppTheme t) {
    if (_users.isEmpty) return DashStateBlock(theme: t, icon: Icons.people_outline_rounded, message: 'No users match these filters.');
    return DashDataTable<ActUser>(
      theme: t, items: _users, mobileBreakpoint: 640,
      columns: [
        DashCol(label: 'User / Employee code', flex: 2.4, minWidth: 220, sortValue: (u) => u.name.toLowerCase(), cell: (u) => _userCell(t, u)),
        DashCol(label: 'Logins', flex: 1, minWidth: 80, sortValue: (u) => u.logins, cell: (u) => Text('${u.logins}', style: TextStyle(fontSize: 13, color: t.textPri))),
        DashCol(label: 'Recorded time', flex: 1.3, minWidth: 110, sortValue: (u) => u.seconds, cell: (u) => Text(fmtDuration(u.seconds), style: TextStyle(fontSize: 13, color: t.textPri))),
        DashCol(label: 'Most used module', flex: 1.6, minWidth: 140, sortValue: (u) => moduleLabel(u.module), cell: (u) => Text(moduleLabel(u.module), style: TextStyle(fontSize: 13, color: t.textSec))),
        DashCol(label: 'Last activity', flex: 1.8, minWidth: 150, sortValue: (u) => u.last?.millisecondsSinceEpoch ?? 0, cell: (u) => Text(_last(u), style: TextStyle(fontSize: 13, color: t.textSec))),
        DashCol(label: 'Coverage', flex: 1.2, minWidth: 110, sortValue: (u) => u.coverage, cell: (u) => _coverageBadge(u.coverage)),
      ],
      mobileCard: (u) => Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [Expanded(child: _userCell(t, u)), _coverageBadge(u.coverage)]),
        const SizedBox(height: 8),
        Text('${u.logins} logins · ${fmtDuration(u.seconds)} · ${moduleLabel(u.module)}', style: TextStyle(fontSize: 12.5, color: t.textSec)),
        Text('Last activity: ${_last(u)}', style: TextStyle(fontSize: 12, color: t.textMuted)),
      ])),
    );
  }

  Widget _bar(AppTheme t, double frac, Color c) => LayoutBuilder(builder: (_, bc) => Stack(children: [
    Container(height: 8, decoration: BoxDecoration(color: t.bgSurface, borderRadius: BorderRadius.circular(8))),
    Container(height: 8, width: bc.maxWidth * frac.clamp(0.0, 1.0), decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(8))),
  ]));

  Widget _ranking(AppTheme t) {
    final ranked = [..._users.where((u) => u.seconds > 0)]..sort((a, b) => b.seconds.compareTo(a.seconds));
    if (ranked.isEmpty) return DashStateBlock(theme: t, icon: Icons.leaderboard_rounded, message: 'No recorded usage in this period.');
    final max = ranked.first.seconds;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: t.bgCard, borderRadius: BorderRadius.circular(16), border: Border.all(color: t.border)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Recorded application usage by user', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: t.textPri)),
        const SizedBox(height: 4),
        Text('Ranked by foreground time in the Centralised App. Not a measure of productivity.', style: TextStyle(fontSize: 12, color: t.textMuted)),
        const SizedBox(height: 14),
        for (var i = 0; i < ranked.length; i++) Padding(
          padding: const EdgeInsets.symmetric(vertical: 7),
          child: Row(children: [
            SizedBox(width: 26, child: Text('${i + 1}', style: TextStyle(fontWeight: FontWeight.w800, color: t.accentFg))),
            Expanded(flex: 3, child: _userCell(t, ranked[i])),
            const SizedBox(width: 12),
            Expanded(flex: 4, child: _bar(t, ranked[i].seconds / max, AppTheme.accent1)),
            const SizedBox(width: 12),
            SizedBox(width: 70, child: Text(fmtDuration(ranked[i].seconds), textAlign: TextAlign.right, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: t.textPri))),
          ]),
        ),
      ]),
    );
  }

  Widget _modules(AppTheme t) {
    if (_mods.isEmpty) return DashStateBlock(theme: t, icon: Icons.bar_chart_rounded, message: 'No module activity in this period.');
    final max = _mods.map((e) => e.visits).fold<int>(1, (a, b) => b > a ? b : a);
    return Column(children: [
      Container(
        padding: const EdgeInsets.all(16), width: double.infinity,
        decoration: BoxDecoration(color: t.bgCard, borderRadius: BorderRadius.circular(16), border: Border.all(color: t.border)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Visits by module', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: t.textPri)),
          const SizedBox(height: 12),
          for (final e in _mods) Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Row(children: [
            SizedBox(width: 130, child: Text(moduleLabel(e.module), overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: t.textSec))),
            Expanded(child: _bar(t, e.visits / max, AppTheme.accent2)),
            const SizedBox(width: 12),
            SizedBox(width: 36, child: Text('${e.visits}', textAlign: TextAlign.right, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: t.textPri))),
          ])),
        ]),
      ),
      const SizedBox(height: 12),
      DashDataTable<ModStat>(
        theme: t, items: _mods, mobileBreakpoint: 640,
        columns: [
          DashCol(label: 'Module', flex: 2, minWidth: 150, sortValue: (e) => moduleLabel(e.module), cell: (e) => Text(moduleLabel(e.module), style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: t.textPri))),
          DashCol(label: 'Visits', flex: 1, minWidth: 80, sortValue: (e) => e.visits, cell: (e) => Text('${e.visits}', style: TextStyle(fontSize: 13, color: t.textPri))),
          DashCol(label: 'Recorded time', flex: 1.3, minWidth: 110, sortValue: (e) => e.seconds, cell: (e) => Text(fmtDuration(e.seconds), style: TextStyle(fontSize: 13, color: t.textPri))),
          DashCol(label: 'Launch authorizations', flex: 2, minWidth: 190, sortValue: (e) => e.launches, cell: (e) => Text('${e.launches}', style: TextStyle(fontSize: 13, color: t.textPri))),
          DashCol(label: 'Users', flex: 1, minWidth: 70, sortValue: (e) => e.users, cell: (e) => Text('${e.users}', style: TextStyle(fontSize: 13, color: t.textSec))),
        ],
        mobileCard: (e) => Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(moduleLabel(e.module), style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: t.textPri)),
          const SizedBox(height: 4),
          Text('${e.visits} visits · ${fmtDuration(e.seconds)} · ${e.launches} launches · ${e.users} users', style: TextStyle(fontSize: 12.5, color: t.textSec)),
        ])),
      ),
    ]);
  }
}

/// Selectable pill used for the date range and panel tabs.
class _Pill extends StatelessWidget {
  final AppTheme theme;
  final bool selected;
  final String label;
  final VoidCallback onTap;
  const _Pill({required this.theme, required this.selected, required this.label, required this.onTap});
  @override
  Widget build(BuildContext context) {
    final t = theme;
    final bg = selected ? (t.isDark ? AppTheme.accent1.withOpacity(0.30) : t.accentSoft) : t.bgSurface;
    final fg = selected ? (t.isDark ? Colors.white : t.accentFg) : t.textSec;
    return Semantics(
      button: true, selected: selected, label: label,
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10), border: Border.all(color: selected ? AppTheme.accent1.withOpacity(0.55) : t.border)),
          child: ExcludeSemantics(child: Text(label, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: fg))),
        ),
      ),
    );
  }
}
