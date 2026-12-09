// Software Domains — admin module (embedded in the dashboard shell).
// All reads/writes go to the /software-domains API, which authorises admins itself.
import 'dart:convert';
import 'package:centraliseapp/ApiConfig.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import 'dash_data_table.dart';
import 'dash_theme.dart';

class SoftwareDomain {
  final int id;
  final String name, url, storedStatus, status;
  final DateTime? expiry;
  SoftwareDomain.fromJson(Map<String, dynamic> j)
    : id = j['id'] as int,
      name = (j['softwareName'] ?? '').toString(),
      url = (j['domainUrl'] ?? '').toString(),
      storedStatus = (j['storedStatus'] ?? 'Active').toString(),
      status = (j['status'] ?? 'Active').toString(),
      expiry = j['expiryDate'] == null ? null : DateTime.tryParse(j['expiryDate'].toString());
}

/// Same rules as the API (which re-validates): required, absolute http(s) URL with a host.
String? validateDomainUrl(String? v) {
  final raw = (v ?? '').trim();
  if (raw.isEmpty) return 'Domain URL is required';
  final withScheme = raw.contains('://') ? raw : 'https://$raw';
  final u = Uri.tryParse(withScheme);
  if (u == null || !(u.scheme == 'https' || u.scheme == 'http') || u.host.isEmpty ||
      (!u.host.contains('.') && u.host != 'localhost') || raw.contains(' ') || u.userInfo.isNotEmpty) {
    return 'Enter a valid http(s) domain URL';
  }
  return null;
}

Color statusColor(String s) => switch (s) {
  'Active' => const Color(0xFF16A34A),
  'Expiring Soon' => const Color(0xFFD97706),
  'Expired' => const Color(0xFFDC2626),
  _ => const Color(0xFF6B7280),
};

class SoftwareDomainsView extends StatefulWidget {
  final String jwt;
  final AppTheme theme;
  final bool isMobile;
  const SoftwareDomainsView({super.key, required this.jwt, required this.theme, required this.isMobile});
  @override
  State<SoftwareDomainsView> createState() => _SoftwareDomainsViewState();
}

class _SoftwareDomainsViewState extends State<SoftwareDomainsView> {
  final _search = TextEditingController();
  List<SoftwareDomain> _all = [];
  bool _loading = true;
  String? _error;
  String _q = '';

  Map<String, String> get _h => {
    'Authorization': 'Bearer ${widget.jwt}',
    'Accept': 'application/json',
    'Content-Type': 'application/json',
  };
  Uri _u([String p = '']) => Uri.parse('${ApiConfig.baseUrl}/software-domains$p');

  @override
  void initState() {
    super.initState();
    _search.addListener(() { final q = _search.text.trim().toLowerCase(); if (q != _q) setState(() => _q = q); });
    _load();
  }

  @override
  void dispose() { _search.dispose(); super.dispose(); }

  String _problem(http.Response r) {
    if (r.statusCode == 403) return 'You do not have permission to manage software domains.';
    if (r.statusCode == 401) return 'Your session has ended. Please sign in again.';
    try { final m = json.decode(r.body); if (m is Map && m['error'] != null) return m['error'].toString(); } catch (_) {}
    return 'Request failed (${r.statusCode}).';
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final r = await http.get(_u(), headers: _h);
      if (!mounted) return;
      if (r.statusCode == 200) {
        setState(() { _all = (json.decode(r.body) as List).map((e) => SoftwareDomain.fromJson(e as Map<String, dynamic>)).toList(); _loading = false; });
      } else {
        setState(() { _error = _problem(r); _loading = false; });
      }
    } catch (_) {
      if (mounted) setState(() { _error = 'Could not reach the server. Check your connection and try again.'; _loading = false; });
    }
  }

  void _toast(String m, {bool ok = true}) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(
    content: Text(m), behavior: SnackBarBehavior.floating, backgroundColor: ok ? const Color(0xFF16A34A) : const Color(0xFFDC2626)));

  Future<void> _edit([SoftwareDomain? d]) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _DomainDialog(theme: widget.theme, existing: d, onSubmit: (body) async {
        final r = d == null ? await http.post(_u(), headers: _h, body: json.encode(body)) : await http.put(_u('/${d.id}'), headers: _h, body: json.encode(body));
        return (r.statusCode == 200 || r.statusCode == 201) ? null : _problem(r);
      }),
    );
    if (saved == true) { _toast(d == null ? 'Domain added' : 'Domain updated'); _load(); }
  }

  Future<void> _delete(SoftwareDomain d) async {
    final t = widget.theme;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: t.bgCard,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text('Delete domain?', style: TextStyle(color: t.textPri, fontWeight: FontWeight.w700)),
        content: Text('"${d.name}" (${d.url}) will be removed from the register. This cannot be undone.', style: TextStyle(color: t.textSec, height: 1.4)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), style: FilledButton.styleFrom(backgroundColor: const Color(0xFFDC2626)), child: const Text('Delete')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final r = await http.delete(_u('/${d.id}'), headers: _h);
      if (r.statusCode == 204 || r.statusCode == 200) { _toast('Domain deleted'); _load(); }
      else { _toast(_problem(r), ok: false); }
    } catch (_) { _toast('Could not reach the server.', ok: false); }
  }

  Future<void> _open(String url) async {
    final u = Uri.tryParse(url);
    if (u != null) await launchUrl(u, mode: LaunchMode.externalApplication);
  }

  List<SoftwareDomain> get _filtered => _q.isEmpty ? _all : _all.where((d) => d.name.toLowerCase().contains(_q) || d.url.toLowerCase().contains(_q)).toList();

  @override
  Widget build(BuildContext context) {
    final t = widget.theme;
    final m = widget.isMobile;
    return ListView(
      padding: EdgeInsets.fromLTRB(m ? 16 : 28, m ? 20 : 28, m ? 16 : 28, 32),
      children: [
        DashModuleHeader(
          theme: t, compact: m,
          title: 'Software Domains',
          subtitle: 'Manage and monitor the domains for your software applications.',
          action: DashPrimaryButton(label: 'Add Domain', icon: Icons.add_rounded, onPressed: () => _edit()),
        ),
        const SizedBox(height: 20),
        Row(children: [
          Flexible(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 420), child: TextField(controller: _search, style: TextStyle(fontSize: 13.5, color: t.textPri), decoration: dashInput(t, hint: 'Search software or domains…', icon: Icons.search_rounded)))),
          const SizedBox(width: 10),
          Tooltip(message: 'Refresh', child: IconButton(onPressed: _loading ? null : _load, icon: Icon(Icons.refresh_rounded, color: t.textSec))),
        ]),
        const SizedBox(height: 16),
        if (_loading && _all.isEmpty)
          DashStateBlock(theme: t, loading: true, message: 'Loading domains…')
        else if (_error != null)
          DashStateBlock(theme: t, icon: Icons.cloud_off_rounded, message: _error!, actionLabel: 'Try again', onAction: _load)
        else if (_all.isEmpty)
          DashStateBlock(theme: t, icon: Icons.language_rounded, message: 'No domains registered yet.', actionLabel: 'Add the first domain', onAction: () => _edit())
        else if (_filtered.isEmpty)
          DashStateBlock(theme: t, icon: Icons.search_off_rounded, message: 'No domains match "${_search.text.trim()}".', actionLabel: 'Clear search', onAction: _search.clear)
        else
          DashDataTable<SoftwareDomain>(
            theme: t,
            items: _filtered,
            mobileBreakpoint: 640,
            columns: [
              DashCol(label: 'Software name', flex: 2.2, minWidth: 200, sortValue: (d) => d.name.toLowerCase(), cell: (d) => _nameCell(t, d)),
              DashCol(label: 'Domain name', flex: 3, minWidth: 240, sortValue: (d) => d.url.toLowerCase(), cell: (d) => _urlCell(t, d)),
              DashCol(label: 'Status', flex: 1.4, minWidth: 130, sortValue: (d) => d.status, cell: (d) => StatusBadge(status: d.status)),
              DashCol(label: 'Expiry date', flex: 1.4, minWidth: 120, sortValue: (d) => d.expiry?.millisecondsSinceEpoch ?? (1 << 60), cell: (d) => Text(d.expiry == null ? '—' : DateFormat.yMMMd().format(d.expiry!), style: TextStyle(fontSize: 13, color: t.textSec))),
              DashCol(label: 'Actions', flex: 1.1, minWidth: 100, cell: (d) => _actions(t, d)),
            ],
            mobileCard: (d) => Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [Expanded(child: _nameCell(t, d)), StatusBadge(status: d.status)]),
                const SizedBox(height: 8),
                _urlCell(t, d),
                const SizedBox(height: 6),
                Row(children: [
                  Text(d.expiry == null ? 'No expiry date' : 'Expires ${DateFormat.yMMMd().format(d.expiry!)}', style: TextStyle(fontSize: 12.5, color: t.textMuted)),
                  const Spacer(),
                  _actions(t, d),
                ]),
              ]),
            ),
          ),
      ],
    );
  }

  Widget _nameCell(AppTheme t, SoftwareDomain d) {
    final palette = [const Color(0xFF6C63FF), const Color(0xFF0EA5E9), const Color(0xFF10B981), const Color(0xFFF59E0B), const Color(0xFFEC4899), const Color(0xFF14B8A6)];
    final c = palette[d.name.codeUnits.fold<int>(0, (a, b) => a + b) % palette.length];
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Container(width: 38, height: 38, decoration: BoxDecoration(color: c.withOpacity(t.isDark ? 0.2 : 0.12), borderRadius: BorderRadius.circular(11)), child: Icon(Icons.apps_rounded, size: 19, color: c)),
      const SizedBox(width: 12),
      Flexible(child: Text(d.name, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: t.textPri))),
    ]);
  }

  Widget _urlCell(AppTheme t, SoftwareDomain d) => InkWell(
    onTap: () => _open(d.url),
    child: Tooltip(message: 'Open ${d.url}', child: Text(d.url, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: t.accentFg, decoration: TextDecoration.underline, decorationColor: t.accentFg.withOpacity(0.4)))),
  );

  Widget _actions(AppTheme t, SoftwareDomain d) => Row(mainAxisSize: MainAxisSize.min, children: [
    IconButton(tooltip: 'Edit', visualDensity: VisualDensity.compact, onPressed: () => _edit(d), icon: const Icon(Icons.edit_outlined, size: 19, color: Color(0xFF3B82F6))),
    IconButton(tooltip: 'Delete', visualDensity: VisualDensity.compact, onPressed: () => _delete(d), icon: const Icon(Icons.delete_outline_rounded, size: 19, color: Color(0xFFEF4444))),
  ]);
}

class StatusBadge extends StatelessWidget {
  final String status;
  const StatusBadge({super.key, required this.status});
  @override
  Widget build(BuildContext context) {
    final c = statusColor(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: c.withOpacity(0.12), borderRadius: BorderRadius.circular(20)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 6, height: 6, decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
        const SizedBox(width: 6),
        Text(status, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: c)),
      ]),
    );
  }
}

class _DomainDialog extends StatefulWidget {
  final AppTheme theme;
  final SoftwareDomain? existing;
  final Future<String?> Function(Map<String, dynamic>) onSubmit; // returns an error message or null
  const _DomainDialog({required this.theme, required this.existing, required this.onSubmit});
  @override
  State<_DomainDialog> createState() => _DomainDialogState();
}

class _DomainDialogState extends State<_DomainDialog> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.existing?.name);
  late final _url = TextEditingController(text: widget.existing?.url);
  late String _status = widget.existing?.storedStatus ?? 'Active';
  late DateTime? _expiry = widget.existing?.expiry;
  bool _busy = false;
  String? _error;

  @override
  void dispose() { _name.dispose(); _url.dispose(); super.dispose(); }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() { _busy = true; _error = null; });
    String? err;
    try {
      err = await widget.onSubmit({
        'softwareName': _name.text.trim(),
        'domainUrl': _url.text.trim(),
        'status': _status,
        'expiryDate': _expiry == null ? null : DateFormat('yyyy-MM-dd').format(_expiry!),
      });
    } catch (_) { err = 'Could not reach the server.'; }
    if (!mounted) return;
    if (err == null) { Navigator.pop(context, true); } else { setState(() { _busy = false; _error = err; }); }
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.theme;
    return Dialog(
      backgroundColor: t.bgCard,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Form(
            key: _form,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(widget.existing == null ? 'Add domain' : 'Edit domain', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: t.textPri)),
                const SizedBox(height: 18),
                TextFormField(controller: _name, style: TextStyle(color: t.textPri), decoration: dashInput(t, label: 'Software name *'), validator: (v) => (v ?? '').trim().isEmpty ? 'Software name is required' : (v!.trim().length > 150 ? 'Max 150 characters' : null)),
                const SizedBox(height: 14),
                TextFormField(controller: _url, keyboardType: TextInputType.url, style: TextStyle(color: t.textPri), decoration: dashInput(t, label: 'Domain URL *', hint: 'https://example.aries-engg.com'), validator: validateDomainUrl),
                const SizedBox(height: 14),
                DropdownButtonFormField<String>(
                  value: _status, dropdownColor: t.bgCard, style: TextStyle(color: t.textPri, fontSize: 14),
                  decoration: dashInput(t, label: 'Status'),
                  items: const [DropdownMenuItem(value: 'Active', child: Text('Active')), DropdownMenuItem(value: 'Inactive', child: Text('Inactive'))],
                  onChanged: (v) => setState(() => _status = v ?? 'Active'),
                ),
                const SizedBox(height: 14),
                InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () async {
                    final now = DateTime.now();
                    final d = await showDatePicker(context: context, initialDate: _expiry ?? now, firstDate: DateTime(2000), lastDate: DateTime(2100));
                    if (d != null) setState(() => _expiry = d);
                  },
                  child: InputDecorator(
                    decoration: dashInput(t, label: 'Expiry date').copyWith(suffixIcon: _expiry == null ? Icon(Icons.calendar_today_rounded, size: 18, color: t.textMuted) : IconButton(tooltip: 'Clear date', icon: Icon(Icons.close_rounded, size: 18, color: t.textMuted), onPressed: () => setState(() => _expiry = null))),
                    child: Text(_expiry == null ? 'No expiry' : DateFormat.yMMMd().format(_expiry!), style: TextStyle(fontSize: 14, color: _expiry == null ? t.textMuted : t.textPri)),
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Container(width: double.infinity, padding: const EdgeInsets.all(10), decoration: BoxDecoration(color: const Color(0xFFEF4444).withOpacity(0.1), borderRadius: BorderRadius.circular(10)), child: Text(_error!, style: const TextStyle(color: Color(0xFFEF4444), fontSize: 13))),
                ],
                const SizedBox(height: 22),
                Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                  TextButton(onPressed: _busy ? null : () => Navigator.pop(context, false), child: const Text('Cancel')),
                  const SizedBox(width: 8),
                  DashPrimaryButton(label: _busy ? 'Saving…' : 'Save', icon: Icons.check_rounded, onPressed: _busy ? null : _submit),
                ]),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
