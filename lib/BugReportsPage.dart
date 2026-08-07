import 'dart:convert';

import 'package:centraliseapp/ApiConfig.dart';
import 'package:centraliseapp/DashboardPage.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import 'package:intl/intl.dart';

class BugReportsPage extends StatefulWidget {
  final String jwt;
  final bool isAdmin;

  const BugReportsPage({super.key, required this.jwt, required this.isAdmin});

  @override
  State<BugReportsPage> createState() => _BugReportsPageState();
}

class _BugReportsPageState extends State<BugReportsPage> {
  static const _knownApps = [
    _BugApp('OneApp'),
    _BugApp('Hiring App'),
    _BugApp('Travel App'),
    _BugApp('Plasma'),
    _BugApp('Calculations'),
    _BugApp('Email Extraction'),
    _BugApp('Developer Docs'),
  ];

  final _moduleCtrl = TextEditingController();
  final _descriptionCtrl = TextEditingController();
  final _finalDescriptionCtrl = TextEditingController();

  List<_BugApp> _apps = [];
  List<_BugTicket> _tickets = [];
  final Map<int, _BugDetail> _details = {};
  final Map<int, String> _statusByTicket = {};

  String _selectedApp = '';
  String _statusFilter = 'All';
  int? _expandedTicketId;
  PlatformFile? _attachment;
  bool _loading = true;
  bool _saving = false;

  Map<String, String> get _headers => {
    'Authorization': 'Bearer ${widget.jwt}',
    'Content-Type': 'application/json',
    'Accept': 'application/json',
  };

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _moduleCtrl.dispose();
    _descriptionCtrl.dispose();
    _finalDescriptionCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    await Future.wait([_loadApps(), _loadTickets()]);
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _loadApps() async {
    final appsByName = <String, _BugApp>{
      for (final app in _knownApps) app.name.toLowerCase(): app,
    };

    try {
      final resp = await http.get(
        Uri.parse('${ApiConfig.baseUrl}/bug-reports/applications'),
        headers: _headers,
      );
      if (resp.statusCode == 200) {
        for (final item in jsonDecode(resp.body) as List) {
          final app = _BugApp.fromJson(item);
          if (app.name.trim().isNotEmpty &&
              app.name.toLowerCase() != 'centraladmin' &&
              app.name.toLowerCase() != 'itteam') {
            appsByName[app.name.toLowerCase()] = app;
          }
        }
      }
    } catch (_) {}

    _apps = appsByName.values.toList()
      ..sort((a, b) => a.name.compareTo(b.name));
    if (_selectedApp.isEmpty) _selectedApp = _apps.first.name;
  }

  Future<void> _loadTickets() async {
    try {
      final params = <String, String>{};
      if (_statusFilter != 'All') params['status'] = _statusFilter;
      final uri = Uri.parse(
        '${ApiConfig.baseUrl}/bug-reports',
      ).replace(queryParameters: params.isEmpty ? null : params);

      final resp = await http.get(uri, headers: _headers);
      if (resp.statusCode == 200) {
        final body = jsonDecode(resp.body) as Map<String, dynamic>;
        _tickets = (body['items'] as List)
            .map((e) => _BugTicket.fromJson(e))
            .toList();
        for (final ticket in _tickets) {
          _statusByTicket.putIfAbsent(ticket.id, () => ticket.status);
        }
      }
    } catch (_) {}
  }

  Future<void> _loadDetail(int id) async {
    if (_details.containsKey(id)) return;
    try {
      final resp = await http.get(
        Uri.parse('${ApiConfig.baseUrl}/bug-reports/$id'),
        headers: _headers,
      );
      if (resp.statusCode == 200) {
        setState(() => _details[id] = _BugDetail.fromJson(jsonDecode(resp.body)));
      }
    } catch (_) {}
  }

  Future<void> _pickAttachment() async {
    final result = await FilePicker.platform.pickFiles(
      withData: true,
      type: FileType.custom,
      allowedExtensions: ['png', 'jpg', 'jpeg', 'mp4'],
    );
    if (result != null && result.files.isNotEmpty) {
      setState(() => _attachment = result.files.first);
    }
  }

  Future<void> _submitIssue() async {
    final module = _moduleCtrl.text.trim();
    final description = _descriptionCtrl.text.trim();
    if (_selectedApp.isEmpty || module.isEmpty || description.isEmpty) {
      _toast('Application, module/screen name and bug description are required.');
      return;
    }

    setState(() => _saving = true);
    try {
      final resp = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/bug-reports'),
        headers: _headers,
        body: jsonEncode({
          'appName': _selectedApp,
          'location': module,
          'title': '$module issue',
          'description': description,
          'priority': 'Medium',
        }),
      );

      if (resp.statusCode == 201) {
        final body = jsonDecode(resp.body) as Map<String, dynamic>;
        final id = body['reportId'] as int?;
        if (id != null && _attachment != null) await _uploadAttachment(id);
        _moduleCtrl.clear();
        _descriptionCtrl.clear();
        setState(() => _attachment = null);
        await _loadTickets();
        _toast('Issue submitted ${body['ticketId'] ?? ''}');
      } else {
        _toast('Submit failed (${resp.statusCode}).');
      }
    } catch (e) {
      _toast('Unable to submit the issue. Please check your connection and try again.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _uploadAttachment(int reportId) async {
    final file = _attachment;
    if (file == null || file.bytes == null) return;

    final req = http.MultipartRequest(
      'POST',
      Uri.parse('${ApiConfig.baseUrl}/bug-reports/$reportId/attachments'),
    );
    req.headers['Authorization'] = 'Bearer ${widget.jwt}';
    req.files.add(
      http.MultipartFile.fromBytes(
        'file',
        file.bytes!,
        filename: file.name,
        contentType: _mediaType(file.name),
      ),
    );
    await req.send();
  }

  Future<void> _submitAdminStatus(_BugTicket ticket) async {
    final status = _statusByTicket[ticket.id] ?? ticket.status;
    final finalDescription = _finalDescriptionCtrl.text.trim();
    if (finalDescription.isEmpty) {
      _toast('Final description is required.');
      return;
    }

    final resp = await http.patch(
      Uri.parse('${ApiConfig.baseUrl}/bug-reports/${ticket.id}/status'),
      headers: _headers,
      body: jsonEncode({'status': status, 'note': finalDescription}),
    );

    if (resp.statusCode == 200) {
      _finalDescriptionCtrl.clear();
      _details.remove(ticket.id);
      await _loadTickets();
      _toast('Ticket updated.');
    } else {
      _toast('Update failed (${resp.statusCode}).');
    }
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final isDark = themeNotifier.value == ThemeMode.dark;
    final t = AppTheme(isDark);

    return Scaffold(
      backgroundColor: t.bg,
      appBar: AppBar(
        title: Text(widget.isAdmin ? 'Issue Management' : 'Report an Issue'),
        backgroundColor: t.bgCard,
        foregroundColor: t.textPri,
        elevation: 0,
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : widget.isAdmin
          ? _buildAdminView(t)
          : _buildUserView(t),
    );
  }

  Widget _buildUserView(AppTheme t) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Container(
            padding: const EdgeInsets.all(22),
            decoration: _panel(t),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Report an Issue', style: _title(t)),
                const SizedBox(height: 18),
                _select(
                  t,
                  'Application',
                  _selectedApp,
                  _apps.map((a) => a.name).toList(),
                  (v) => setState(() => _selectedApp = v),
                ),
                _field(t, 'Module / Screen Name', _moduleCtrl),
                _field(t, 'Bug Description', _descriptionCtrl, lines: 5),
                OutlinedButton.icon(
                  onPressed: _pickAttachment,
                  icon: const Icon(Icons.attach_file_rounded),
                  label: Text(
                    _attachment == null
                        ? 'Attach image or video'
                        : _attachment!.name,
                  ),
                ),
                const SizedBox(height: 18),
                FilledButton.icon(
                  onPressed: _saving ? null : _submitIssue,
                  icon: _saving
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.send_rounded),
                  label: const Text('Submit'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildAdminView(AppTheme t) {
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Container(
        decoration: _panel(t),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(18),
              child: Row(
                children: [
                  Text('All Reported Issues', style: _title(t)),
                  const Spacer(),
                  SizedBox(
                    width: 170,
                    child: _select(
                      t,
                      'Filter Status',
                      _statusFilter,
                      _statusOptions(includeAll: true),
                      (v) async {
                        setState(() => _statusFilter = v);
                        await _loadTickets();
                      },
                    ),
                  ),
                  IconButton(
                    tooltip: 'Refresh',
                    onPressed: _loadTickets,
                    icon: const Icon(Icons.refresh_rounded),
                  ),
                ],
              ),
            ),
            Expanded(
              child: _tickets.isEmpty
                  ? Center(
                      child: Text(
                        'No issues found.',
                        style: TextStyle(color: t.textMuted),
                      ),
                    )
                  : ListView.builder(
                      itemCount: _tickets.length,
                      itemBuilder: (_, i) => _adminTicket(t, _tickets[i]),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _adminTicket(AppTheme t, _BugTicket ticket) {
    final expanded = _expandedTicketId == ticket.id;
    final detail = _details[ticket.id];

    return Container(
      decoration: BoxDecoration(border: Border(top: BorderSide(color: t.border))),
      child: Column(
        children: [
          ListTile(
            onTap: () async {
              setState(() => _expandedTicketId = expanded ? null : ticket.id);
              if (!expanded) await _loadDetail(ticket.id);
            },
            leading: CircleAvatar(
              backgroundColor: _statusColor(ticket.status).withOpacity(0.14),
              child: Icon(Icons.bug_report_rounded, color: _statusColor(ticket.status)),
            ),
            title: Text(
              ticket.title,
              style: TextStyle(color: t.textPri, fontWeight: FontWeight.w700),
            ),
            subtitle: Text(
              '${ticket.ticketId} • ${ticket.appName} • ${DateFormat('dd MMM yyyy').format(ticket.createdAt)}',
              style: TextStyle(color: t.textMuted),
            ),
            trailing: _badge(ticket.status, _statusColor(ticket.status)),
          ),
          if (expanded)
            Padding(
              padding: const EdgeInsets.fromLTRB(72, 0, 22, 22),
              child: detail == null
                  ? const Padding(
                      padding: EdgeInsets.all(18),
                      child: CircularProgressIndicator(),
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _detailLine(t, 'Application', detail.appName),
                        _detailLine(t, 'Module / Screen', detail.moduleName),
                        _detailLine(t, 'Reported By', detail.reportedBy),
                        _detailLine(t, 'Created', DateFormat('dd MMM yyyy, hh:mm a').format(detail.createdAt)),
                        const SizedBox(height: 10),
                        Text('Bug Description', style: _label(t)),
                        const SizedBox(height: 6),
                        Text(detail.description, style: TextStyle(color: t.textSec, height: 1.45)),
                        if (detail.attachments.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          Text('Attachments', style: _label(t)),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: detail.attachments
                                .map((a) => _badge(a, AppTheme.accent1))
                                .toList(),
                          ),
                        ],
                        const SizedBox(height: 16),
                        SizedBox(
                          width: 240,
                          child: _select(
                            t,
                            'Status',
                            _statusByTicket[ticket.id] ?? ticket.status,
                            _statusOptions(),
                            (v) => setState(() => _statusByTicket[ticket.id] = v),
                          ),
                        ),
                        _field(t, 'Final Description', _finalDescriptionCtrl, lines: 4),
                        FilledButton.icon(
                          onPressed: () => _submitAdminStatus(ticket),
                          icon: const Icon(Icons.check_circle_rounded),
                          label: const Text('Submit'),
                        ),
                      ],
                    ),
            ),
        ],
      ),
    );
  }

  Widget _field(
    AppTheme t,
    String label,
    TextEditingController controller, {
    int lines = 1,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: TextField(
        controller: controller,
        minLines: lines,
        maxLines: lines,
        style: TextStyle(color: t.textPri),
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
        ),
      ),
    );
  }

  Widget _select(
    AppTheme t,
    String label,
    String value,
    List<String> values,
    ValueChanged<String> onChanged,
  ) {
    final safeValues = values.isEmpty ? [value] : values;
    final safeValue = safeValues.contains(value) ? value : safeValues.first;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: DropdownButtonFormField<String>(
        value: safeValue,
        items: safeValues
            .map((v) => DropdownMenuItem(value: v, child: Text(_statusLabel(v))))
            .toList(),
        onChanged: (v) {
          if (v != null) onChanged(v);
        },
        decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
      ),
    );
  }

  Widget _detailLine(AppTheme t, String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 120, child: Text(label, style: _label(t))),
          Expanded(child: Text(value, style: TextStyle(color: t.textSec))),
        ],
      ),
    );
  }

  BoxDecoration _panel(AppTheme t) => BoxDecoration(
    color: t.bgCard,
    borderRadius: BorderRadius.circular(12),
    border: Border.all(color: t.border),
  );

  TextStyle _title(AppTheme t) =>
      TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: t.textPri);

  TextStyle _label(AppTheme t) =>
      TextStyle(color: t.textPri, fontWeight: FontWeight.w700, fontSize: 12.5);

  Widget _badge(String text, Color color) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
    decoration: BoxDecoration(
      color: color.withOpacity(0.12),
      borderRadius: BorderRadius.circular(99),
      border: Border.all(color: color.withOpacity(0.25)),
    ),
    child: Text(
      _statusLabel(text),
      style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w700),
    ),
  );

  List<String> _statusOptions({bool includeAll = false}) => [
    if (includeAll) 'All',
    'Open',
    'InProgress',
    'Testing',
    'Resolved',
    'Rejected',
    'Closed',
  ];

  String _statusLabel(String value) =>
      value == 'InProgress' ? 'In Progress' : value;

  Color _statusColor(String value) => switch (value) {
    'Open' => const Color(0xFF0EA5E9),
    'InProgress' => const Color(0xFF7C3AED),
    'Testing' => const Color(0xFFF59E0B),
    'Resolved' => const Color(0xFF10B981),
    'Rejected' => const Color(0xFFEF4444),
    'Closed' => const Color(0xFF64748B),
    _ => const Color(0xFF64748B),
  };

  MediaType _mediaType(String name) {
    final ext = name.split('.').last.toLowerCase();
    return switch (ext) {
      'png' => MediaType('image', 'png'),
      'jpg' || 'jpeg' => MediaType('image', 'jpeg'),
      'mp4' => MediaType('video', 'mp4'),
      _ => MediaType('image', 'png'),
    };
  }
}

class _BugApp {
  final String name;
  const _BugApp(this.name);
  factory _BugApp.fromJson(dynamic json) =>
      _BugApp((json['name'] ?? json['key'] ?? '').toString());
}

class _BugTicket {
  final int id;
  final String ticketId;
  final String title;
  final String status;
  final String appName;
  final DateTime createdAt;

  const _BugTicket({
    required this.id,
    required this.ticketId,
    required this.title,
    required this.status,
    required this.appName,
    required this.createdAt,
  });

  factory _BugTicket.fromJson(dynamic json) => _BugTicket(
    id: json['id'] as int,
    ticketId: (json['ticketId'] ?? 'BUG-${json['id']}').toString(),
    title: (json['title'] ?? '').toString(),
    status: _statusName(json['status']),
    appName: (json['appName'] ?? 'OneApp').toString(),
    createdAt:
        DateTime.tryParse((json['createdAt'] ?? '').toString()) ??
        DateTime.now(),
  );
}

class _BugDetail {
  final String appName;
  final String moduleName;
  final String description;
  final String reportedBy;
  final DateTime createdAt;
  final List<String> attachments;

  const _BugDetail({
    required this.appName,
    required this.moduleName,
    required this.description,
    required this.reportedBy,
    required this.createdAt,
    required this.attachments,
  });

  factory _BugDetail.fromJson(dynamic json) {
    final attachmentList = json['attachments'] is List
        ? (json['attachments'] as List)
              .map((a) => (a['fileName'] ?? '').toString())
              .where((a) => a.isNotEmpty)
              .toList()
        : <String>[];

    return _BugDetail(
      appName: (json['appName'] ?? 'OneApp').toString(),
      moduleName: (json['location'] ?? '').toString(),
      description: (json['description'] ?? '').toString(),
      reportedBy: (json['reportedByName'] ?? '').toString(),
      createdAt:
          DateTime.tryParse((json['createdAt'] ?? '').toString()) ??
          DateTime.now(),
      attachments: attachmentList,
    );
  }
}

String _statusName(dynamic value) {
  if (value is String) return value.split('.').last;
  const status = ['Open', 'InProgress', 'Testing', 'Resolved', 'Rejected', 'Closed'];
  if (value is int && value >= 0 && value < status.length) return status[value];
  return value?.toString() ?? '';
}
