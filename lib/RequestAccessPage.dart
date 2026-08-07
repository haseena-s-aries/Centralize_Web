import 'dart:convert';
import 'package:centraliseapp/ApiConfig.dart';
import 'package:centraliseapp/role_options.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

class RequestAccessPage extends StatefulWidget {
  final String jwt;
  final List<String> enabledApps;
  const RequestAccessPage({
    super.key,
    required this.jwt,
    required this.enabledApps,
  });

  @override
  State<RequestAccessPage> createState() => _RequestAccessPageState();
}

class _RequestAccessPageState extends State<RequestAccessPage> {
  final _reasonController = TextEditingController();
  bool _isLoading = false;
  bool _showValidation = false;

  final Map<String, bool> _selectedApps = {};
  final Map<String, String?> _selectedRoles = {};
  List<String> _roles = appRoleOptions;

  static const _appDefinitions = {
    'hiring': (1, 'Hiring App', Icons.work_rounded, Color(0xFF0EA5E9)),
    'travel': (2, 'Travel App', Icons.flight_rounded, Color(0xFF10B981)),
    'plasma_phase2': (3, 'Plasma', Icons.calendar_month_rounded, Color(0xFF16A34A)),
    'padeye': (4, 'Calculations', Icons.calculate_rounded, Color(0xFFEC4899)),
    'emailcontacts': (5, 'Email Extraction', Icons.mark_email_read_rounded, Color(0xFFF59E0B)),
    'developerdocs': (6, 'Developer Docs', Icons.description_rounded, Color(0xFF7C6EF7)),
    'visitingcard': (7, 'VisitingCard', Icons.badge_rounded, Color(0xFF14B8A6)),
    'itteam': (8, 'IT Team', Icons.computer_rounded, Color(0xFF0891B2)),
  };

  bool get _hasSelection => _selectedApps.values.any((selected) => selected);

  bool get _hasRoleForEverySelectedApp => _selectedApps.entries
      .where((entry) => entry.value)
      .every((entry) => (_selectedRoles[entry.key] ?? '').trim().isNotEmpty);

  bool get _isValid => _hasSelection && _hasRoleForEverySelectedApp;

  @override
  void initState() {
    super.initState();
    for (final key in _appDefinitions.keys) {
      if (!widget.enabledApps.map((a) => a.toLowerCase()).contains(key)) {
        _selectedApps[key] = false;
        _selectedRoles[key] = null;
      }
    }
    _loadRoles();
  }

  Future<void> _loadRoles() async {
    try {
      final resp = await http.get(Uri.parse('${ApiConfig.baseUrl}/auth/roles'));
      if (resp.statusCode == 200) {
        final data = json.decode(resp.body);
        if (data is List && mounted) {
          final loaded = data
              .map((r) => normalizeAppRole(r?.toString()))
              .where((r) => appRoleOptions.contains(r))
              .toSet()
              .toList();
          setState(() => _roles = loaded.isEmpty ? appRoleOptions : loaded);
        }
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _reasonController.dispose();
    super.dispose();
  }

  Future<void> _submitRequest() async {
    if (!_isValid) {
      setState(() => _showValidation = true);
      _showToast(
        !_hasSelection
            ? 'Please select at least one application to continue.'
            : 'Please select a role for every selected application.',
        success: false,
      );
      return;
    }

    final appAccessRequests = _selectedApps.entries
        .where((entry) => entry.value)
        .map((entry) {
          final app = _appDefinitions[entry.key]!;
          return {
            'appId': app.$1,
            'appKey': entry.key,
            'requestedRole': _selectedRoles[entry.key],
          };
        })
        .toList();

    setState(() => _isLoading = true);

    try {
      final resp = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/auth/access-requests'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer ${widget.jwt}',
        },
        body: json.encode({
          'appAccessRequests': appAccessRequests,
          'reason': _reasonController.text.trim(),
        }),
      );

      if (mounted) setState(() => _isLoading = false);

      if (resp.statusCode == 200) {
        _showToast('Request submitted! Admin will review it.', success: true);
        await Future.delayed(const Duration(milliseconds: 800));
        if (mounted) Navigator.pop(context);
      } else {
        String msg = 'Failed (${resp.statusCode})';
        try {
          final body = json.decode(resp.body);
          msg = body['error'] ?? body['message'] ?? msg;
        } catch (_) {}
        _showToast(msg, success: false);
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
      _showToast('Connection error. Please try again.', success: false);
    }
  }

  void _showToast(String msg, {required bool success}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(success ? Icons.check_circle_rounded : Icons.error_rounded, color: Colors.white, size: 18),
            const SizedBox(width: 10),
            Expanded(child: Text(msg, style: const TextStyle(fontSize: 13))),
          ],
        ),
        backgroundColor: success ? const Color(0xFF10B981) : const Color(0xFFEF4444),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        margin: const EdgeInsets.all(16),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final requestableApps = _selectedApps.keys.toList();

    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FC),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: Color(0xFF111827)),
          onPressed: _isLoading ? null : () => Navigator.pop(context),
        ),
        title: const Text(
          'Request App Access',
          style: TextStyle(color: Color(0xFF111827), fontWeight: FontWeight.w700, fontSize: 17),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: const Color(0xFFEEF0F6)),
        ),
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _header(),
                const SizedBox(height: 20),
                if (requestableApps.isEmpty)
                  _allAppsMessage()
                else ...[
                  const Text(
                    'SELECT APPS AND ROLES *',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF9CA3AF), letterSpacing: 1),
                  ),
                  const SizedBox(height: 10),
                  ...requestableApps.map(_appCard),
                  if (_showValidation && !_hasSelection) _validationText('Please select at least one application to continue.'),
                  if (_showValidation && _hasSelection && !_hasRoleForEverySelectedApp)
                    _validationText('Please select a role for every selected application.'),
                  const SizedBox(height: 20),
                  _reasonBox(),
                  const SizedBox(height: 28),
                  _submitButton(),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _header() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)]),
        borderRadius: BorderRadius.circular(16),
      ),
      child: const Row(
        children: [
          Icon(Icons.add_circle_rounded, color: Colors.white, size: 36),
          SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Request Access', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 16)),
                SizedBox(height: 2),
                Text('Select each app and the role you need', style: TextStyle(color: Colors.white70, fontSize: 12)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _appCard(String appKey) {
    final app = _appDefinitions[appKey]!;
    final selected = _selectedApps[appKey] == true;
    final color = app.$4;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: selected ? color.withOpacity(0.5) : const Color(0xFFEEF0F6)),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.03), blurRadius: 8, offset: const Offset(0, 2))],
      ),
      child: Column(
        children: [
          CheckboxListTile(
            value: selected,
            onChanged: _isLoading
                ? null
                : (value) => setState(() {
                      _selectedApps[appKey] = value ?? false;
                      if (value != true) _selectedRoles[appKey] = null;
                    }),
            title: Row(
              children: [
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: color.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: color.withOpacity(0.25)),
                  ),
                  child: Icon(app.$3, size: 15, color: color),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(app.$2, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Color(0xFF111827))),
                ),
              ],
            ),
            controlAffinity: ListTileControlAffinity.leading,
            activeColor: color,
            contentPadding: EdgeInsets.zero,
            dense: true,
          ),
          if (selected) ...[
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              value: _selectedRoles[appKey],
              decoration: InputDecoration(
                labelText: 'Requested Role *',
                isDense: true,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              ),
              items: _roles.map((role) => DropdownMenuItem(value: role, child: Text(role))).toList(),
              onChanged: _isLoading ? null : (value) => setState(() => _selectedRoles[appKey] = value),
            ),
          ],
        ],
      ),
    );
  }

  Widget _reasonBox() {
    return TextField(
      controller: _reasonController,
      maxLines: 3,
      decoration: InputDecoration(
        labelText: 'Reason (optional)',
        hintText: 'Why do you need this app?',
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFEEF0F6))),
      ),
    );
  }

  Widget _submitButton() {
    final enabled = !_isLoading && _isValid;
    return SizedBox(
      width: double.infinity,
      height: 50,
      child: ElevatedButton.icon(
        onPressed: enabled ? _submitRequest : () => _submitRequest(),
        icon: _isLoading
            ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
            : const Icon(Icons.send_rounded, size: 18),
        label: Text(_isLoading ? 'Submitting...' : 'Submit Request'),
        style: ElevatedButton.styleFrom(
          backgroundColor: enabled ? const Color(0xFF6366F1) : const Color(0xFFCBD5E1),
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
    );
  }

  Widget _validationText(String text) {
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 8),
      child: Text(text, style: const TextStyle(color: Color(0xFFEF4444), fontSize: 12, fontWeight: FontWeight.w600)),
    );
  }

  Widget _allAppsMessage() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFFF0FDF4),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF10B981).withOpacity(0.3)),
      ),
      child: const Row(
        children: [
          Icon(Icons.check_circle_rounded, color: Color(0xFF10B981), size: 24),
          SizedBox(width: 12),
          Expanded(child: Text('You already have access to all apps!', style: TextStyle(fontWeight: FontWeight.w600, color: Color(0xFF065F46)))),
        ],
      ),
    );
  }
}
