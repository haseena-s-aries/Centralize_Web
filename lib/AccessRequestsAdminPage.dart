import 'dart:convert';
import 'package:centraliseapp/ApiConfig.dart';
import 'package:centraliseapp/role_options.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

class AccessRequestsAdminPage extends StatefulWidget {
  final String jwt;
  final VoidCallback? onChanged;
  const AccessRequestsAdminPage({super.key, required this.jwt, this.onChanged});

  @override
  State<AccessRequestsAdminPage> createState() =>
      _AccessRequestsAdminPageState();
}

class _AccessRequestsAdminPageState extends State<AccessRequestsAdminPage>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  List<dynamic> _pending = [];
  List<dynamic> _history = [];
  bool _loading = true;
  final Map<int, bool> _processing = {};
  final Map<String, Map<String, bool>> _selectedAppsByUser = {};
  final Map<int, String?> _approvalRolesByRequest = {};
  List<String> _roles = appRoleOptions;

  static const _appLabels = {
    'hiring': ('Hiring App', Icons.work_rounded, Color(0xFF0EA5E9)),
    'travel': ('Travel App', Icons.flight_rounded, Color(0xFF10B981)),
    'plasma_phase2': (
      'Plasma',
      Icons.calendar_month_rounded,
      Color(0xFF16A34A),
    ),
    'padeye': ('Calculations', Icons.calculate_rounded, Color(0xFFEC4899)),
    'emailcontacts': (
      'Email Extraction',
      Icons.mark_email_read_rounded,
      Color(0xFFF59E0B),
    ),
    'developerdocs': (
      'Developer Docs',
      Icons.description_rounded,
      Color(0xFF7C6EF7),
    ),
    'visitingcard': (
      'VisitingCard',
      Icons.badge_rounded,
      Color(0xFF14B8A6),
    ),
    'itteam': ('IT Team', Icons.computer_rounded, Color(0xFF0891B2)),
  };

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _loadRoles();
    _loadRequests();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadRequests() async {
    setState(() => _loading = true);
    try {
      final pendingResp = await http.get(
        Uri.parse(
          '${ApiConfig.baseUrl}/auth/admin/access-requests?status=Pending',
        ),
        headers: {
          'Authorization': 'Bearer ${widget.jwt}',
          'Accept': 'application/json',
        },
      );
      final historyResp = await http.get(
        Uri.parse('${ApiConfig.baseUrl}/auth/admin/access-requests?status=All'),
        headers: {
          'Authorization': 'Bearer ${widget.jwt}',
          'Accept': 'application/json',
        },
      );
      setState(() {
        _pending = pendingResp.statusCode == 200
            ? json.decode(pendingResp.body)
            : [];
        final all = historyResp.statusCode == 200
            ? json.decode(historyResp.body) as List
            : [];
        _history = all.where((r) => r['status'] != 'Pending').toList();
        _hydrateSelections();
        _loading = false;
      });
    } catch (_) {
      setState(() => _loading = false);
    }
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

  void _hydrateSelections() {
    _selectedAppsByUser.clear();
    _approvalRolesByRequest.clear();
    for (final group in _groupPendingRequests()) {
      _selectedAppsByUser[group.key] = {
        for (final key in _appLabels.keys)
          key: group.requestIdsByApp.containsKey(key),
      };
      for (final entry in group.requestIdsByApp.entries) {
        _approvalRolesByRequest[entry.value] =
            group.requestedRolesByApp[entry.key] ?? 'User';
      }
    }
  }

  Future<bool> _syncPlasmaUsersFromCentral() async {
    try {
      final syncUsersResp = await http.post(
        Uri.parse('${ApiConfig.plasmaUrl}/api/Sync/users-from-central'),
        headers: {
          'Authorization': 'Bearer ${widget.jwt}',
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
      );

      final syncEmployeeIdsResp = await http.post(
        Uri.parse('${ApiConfig.plasmaUrl}/api/Auth/sync-employee-ids'),
        headers: {
          'Authorization': 'Bearer ${widget.jwt}',
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
      );

      return syncUsersResp.statusCode >= 200 &&
          syncUsersResp.statusCode < 300 &&
          syncEmployeeIdsResp.statusCode >= 200 &&
          syncEmployeeIdsResp.statusCode < 300;
    } catch (e) {
      debugPrint('Plasma user sync failed after access approval: $e');
      return false;
    }
  }

  Future<bool> _approveRequest(int id, String approvedRole) async {
    final resp = await http.post(
      Uri.parse('${ApiConfig.baseUrl}/auth/admin/access-requests/$id/approve'),
      headers: {
        'Authorization': 'Bearer ${widget.jwt}',
        'Content-Type': 'application/json',
      },
      body: json.encode({'approvedRole': approvedRole}),
    );
    return resp.statusCode == 200;
  }

  Future<String?> _rejectRequest(int id) async {
    try {
      final resp = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/auth/admin/access-requests/$id/reject'),
        headers: {
          'Authorization': 'Bearer ${widget.jwt}',
          'Content-Type': 'application/json',
        },
        body: json.encode({}),
      );

      if (resp.statusCode == 200) return null;

      try {
        final data = json.decode(resp.body);
        return (data['error'] ?? data['message'] ?? 'Rejection failed')
            .toString();
      } catch (_) {
        return 'Rejection failed (${resp.statusCode})';
      }
    } catch (e) {
      debugPrint('Reject access request failed: $e');
      return 'Unable to reject request. Please try again.';
    }
  }

  Future<void> _approveGroup(_AccessRequestGroup group) async {
    final selected = _selectedAppsByUser[group.key] ?? {};
    final selectedIds = group.requestIdsByApp.entries
        .where((entry) => selected[entry.key] == true)
        .map((entry) => entry.value)
        .toList();

    if (selectedIds.isEmpty) {
      _showToast('Select at least one app to approve', success: false);
      return;
    }

    setState(() => _processing[group.userId] = true);
    var success = 0;
    for (final id in selectedIds) {
      final approvedRole = (_approvalRolesByRequest[id] ?? '').trim();
      if (approvedRole.isEmpty) {
        _showToast('Please select a role for every selected application.', success: false);
        setState(() => _processing.remove(group.userId));
        return;
      }
      if (await _approveRequest(id, approvedRole)) success++;
    }
    setState(() => _processing.remove(group.userId));

    if (success > 0) {
      _showToast(
        '$success access request${success == 1 ? '' : 's'} approved',
        success: true,
      );
      await _syncPlasmaUsersFromCentral();
      widget.onChanged?.call();
      await _loadRequests();
    } else {
      _showToast('Approval failed', success: false);
    }
  }

  Future<void> _rejectGroup(_AccessRequestGroup group) async {
    setState(() => _processing[group.userId] = true);
    var success = 0;
    final errors = <String>[];
    for (final id in group.requestIdsByApp.values) {
      final error = await _rejectRequest(id);
      if (error == null) {
        success++;
      } else {
        errors.add(error);
      }
    }
    setState(() => _processing.remove(group.userId));

    if (success > 0) {
      _showToast('Request rejected', success: true);
      widget.onChanged?.call();
      await _loadRequests();
    } else {
      _showToast(errors.isNotEmpty ? errors.first : 'Rejection failed', success: false);
    }
  }

  void _showToast(String msg, {required bool success}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(
              success ? Icons.check_circle_rounded : Icons.error_rounded,
              color: Colors.white,
              size: 18,
            ),
            const SizedBox(width: 10),
            Expanded(child: Text(msg, style: const TextStyle(fontSize: 13))),
          ],
        ),
        backgroundColor: success
            ? const Color(0xFF10B981)
            : const Color(0xFFEF4444),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        margin: const EdgeInsets.all(16),
      ),
    );
  }

  String _initials(String name) {
    final parts = name.trim().split(' ');
    if (parts.length >= 2) return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    return name.isNotEmpty ? name[0].toUpperCase() : '?';
  }

  @override
  Widget build(BuildContext context) {
    final pendingGroups = _groupPendingRequests();
    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FC),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: Color(0xFF111827)),
          onPressed: () => Navigator.pop(context),
        ),
        title: Row(
          children: [
            const Text(
              'Access Requests',
              style: TextStyle(
                color: Color(0xFF111827),
                fontWeight: FontWeight.w700,
                fontSize: 17,
                letterSpacing: -0.3,
              ),
            ),
            if (_pending.isNotEmpty) ...[
              const SizedBox(width: 8),
              _CountPill(count: _pending.length),
            ],
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded, color: Color(0xFF6B7280)),
            onPressed: _loadRequests,
          ),
          const SizedBox(width: 8),
        ],
        bottom: TabBar(
          controller: _tabController,
          labelColor: const Color(0xFF6366F1),
          unselectedLabelColor: const Color(0xFF9CA3AF),
          indicatorColor: const Color(0xFF6366F1),
          labelStyle: const TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: 13,
          ),
          tabs: [
            Tab(text: 'Pending (${_pending.length})'),
            Tab(text: 'History (${_history.length})'),
          ],
        ),
      ),
      body: _loading
          ? const Center(
              child: CircularProgressIndicator(
                color: Color(0xFF6366F1),
                strokeWidth: 2.5,
              ),
            )
          : TabBarView(
              controller: _tabController,
              children: [
                _buildPendingGroups(pendingGroups),
                _buildHistoryList(_history),
              ],
            ),
    );
  }

  List<_AccessRequestGroup> _groupPendingRequests() {
    final map = <String, _AccessRequestGroup>{};
    for (final raw in _pending) {
      final row = raw as Map;
      final userId = (row['userId'] as num?)?.toInt() ?? 0;
      final userEmail = (row['userEmail'] ?? '').toString();
      final key = userId > 0 ? '$userId' : userEmail.toLowerCase();
      final appKey = (row['appKey'] ?? '').toString().toLowerCase();
      final id = (row['id'] as num?)?.toInt() ?? 0;
      if (id == 0 || appKey.isEmpty) continue;

      final group = map.putIfAbsent(
        key,
        () => _AccessRequestGroup(
          key: key,
          userId: userId,
          userName: (row['userName'] ?? 'Unknown').toString(),
          userEmail: userEmail,
          requestedAt: row['requestedAt'] != null
              ? DateTime.tryParse(row['requestedAt'].toString())
              : null,
        ),
      );
      group.requestIdsByApp[appKey] = id;
      group.requestedRolesByApp[appKey] =
          (row['requestedRole'] ?? 'User').toString();
      final reason = (row['reason'] ?? '').toString();
      if (reason.isNotEmpty) group.reasons.add(reason);
    }
    final groups = map.values.toList()
      ..sort((a, b) {
        final ad = a.requestedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        final bd = b.requestedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        return bd.compareTo(ad);
      });
    return groups;
  }

  Widget _buildPendingGroups(List<_AccessRequestGroup> groups) {
    if (groups.isEmpty) return _emptyState();
    return RefreshIndicator(
      color: const Color(0xFF6366F1),
      onRefresh: _loadRequests,
      child: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: groups.length,
        separatorBuilder: (_, __) => const SizedBox(height: 12),
        itemBuilder: (_, i) => _buildGroupedCard(groups[i]),
      ),
    );
  }

  Widget _buildGroupedCard(_AccessRequestGroup group) {
    _selectedAppsByUser.putIfAbsent(
      group.key,
      () => {
        for (final key in _appLabels.keys)
          key: group.requestIdsByApp.containsKey(key),
      },
    );
    final selected = _selectedAppsByUser[group.key]!;
    final isProcessing = _processing[group.userId] == true;

    return Container(
      decoration: _cardDecoration(),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _userHeader(group.userName, group.userEmail, '${group.requestIdsByApp.length} pending'),
          const SizedBox(height: 14),
          const Divider(height: 1, color: Color(0xFFF3F4F6)),
          const SizedBox(height: 14),
          const Text(
            'APP ACCESS',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: Color(0xFF9CA3AF),
              letterSpacing: 1.0,
            ),
          ),
          const SizedBox(height: 8),
          Container(
            decoration: BoxDecoration(
              color: const Color(0xFFF8F9FC),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFEEF0F6)),
            ),
            child: Column(
              children: _appLabels.entries.map((entry) {
                final appKey = entry.key;
                final info = entry.value;
                final requested = group.requestIdsByApp.containsKey(appKey);
                final isLast = appKey == _appLabels.keys.last;
                return Column(
                  children: [
                    CheckboxListTile(
                      value: selected[appKey] == true,
                      onChanged: requested && !isProcessing
                          ? (value) => setState(
                                () => selected[appKey] = value ?? false,
                              )
                          : null,
                      title: Row(
                        children: [
                          Container(
                            width: 26,
                            height: 26,
                            decoration: BoxDecoration(
                              color: info.$3.withOpacity(requested ? 0.12 : 0.05),
                              borderRadius: BorderRadius.circular(7),
                              border: Border.all(
                                color: info.$3.withOpacity(requested ? 0.25 : 0.12),
                              ),
                            ),
                            child: Icon(
                              info.$2,
                              size: 13,
                              color: requested ? info.$3 : const Color(0xFFCBD5E1),
                            ),
                          ),
                          const SizedBox(width: 9),
                          Text(
                            info.$1,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              color: requested
                                  ? const Color(0xFF111827)
                                  : const Color(0xFF9CA3AF),
                            ),
                          ),
                        ],
                      ),
                      controlAffinity: ListTileControlAffinity.leading,
                      activeColor: info.$3,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                      dense: true,
                    ),
                    if (requested) ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            'Requested role: ${group.requestedRolesByApp[appKey] ?? 'User'}',
                            style: const TextStyle(
                              fontSize: 11,
                              color: Color(0xFF6B7280),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                        child: DropdownButtonFormField<String>(
                          value: _approvalRolesByRequest[group.requestIdsByApp[appKey]],
                          decoration: InputDecoration(
                            labelText: 'Approval Role *',
                            isDense: true,
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          ),
                          items: _roles
                              .map((role) => DropdownMenuItem(value: role, child: Text(role)))
                              .toList(),
                          onChanged: isProcessing
                              ? null
                              : (role) => setState(() {
                                    final requestId = group.requestIdsByApp[appKey];
                                    if (requestId != null) {
                                      _approvalRolesByRequest[requestId] = role;
                                    }
                                  }),
                        ),
                      ),
                    ],
                    if (!isLast)
                      const Divider(
                        height: 1,
                        indent: 12,
                        color: Color(0xFFEEF0F6),
                      ),
                  ],
                );
              }).toList(),
            ),
          ),
          if (group.reasons.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFF8F9FC),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFEEF0F6)),
              ),
              child: Text(
                group.reasons.toSet().join('\n'),
                style: const TextStyle(
                  fontSize: 13,
                  color: Color(0xFF4B5563),
                  fontStyle: FontStyle.italic,
                ),
              ),
            ),
          ],
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _ActionButton(
                  label: 'Reject',
                  icon: Icons.close_rounded,
                  processing: false,
                  danger: true,
                  onTap: isProcessing ? null : () => _rejectGroup(group),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: _ActionButton(
                  label: 'Approve',
                  icon: Icons.check_rounded,
                  processing: isProcessing,
                  onTap: isProcessing ? null : () => _approveGroup(group),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildHistoryList(List<dynamic> items) {
    if (items.isEmpty) return _emptyState();
    return RefreshIndicator(
      color: const Color(0xFF6366F1),
      onRefresh: _loadRequests,
      child: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: items.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (_, i) {
          final r = items[i];
          final userName = r['userName'] ?? 'Unknown';
          final userEmail = r['userEmail'] ?? '';
          final appKey = (r['appKey'] ?? '').toString().toLowerCase();
          final reason = r['reason'] ?? '';
          final status = r['status'] ?? 'Pending';
          final requestedRole = (r['requestedRole'] ?? 'User').toString();
          final approvedRole = (r['approvedRole'] ?? '').toString();
          final requestedAt = r['requestedAt'] != null
              ? DateTime.tryParse(r['requestedAt'])
              : null;

          final appInfo = _appLabels[appKey];
          final appName = appInfo?.$1 ?? appKey;
          final appColor = appInfo?.$3 ?? const Color(0xFF6B7280);

          final statusColor = status == 'Approved'
              ? const Color(0xFF10B981)
              : status == 'Rejected'
                  ? const Color(0xFFEF4444)
                  : const Color(0xFFF59E0B);
          final statusIcon = status == 'Approved'
              ? Icons.check_circle_rounded
              : status == 'Rejected'
                  ? Icons.cancel_rounded
                  : Icons.hourglass_top_rounded;

          return Container(
            decoration: _cardDecoration(),
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _userHeader(userName, userEmail, status, statusColor: statusColor, statusIcon: statusIcon),
                const SizedBox(height: 12),
                const Divider(height: 1, color: Color(0xFFF3F4F6)),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: appColor.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: appColor.withOpacity(0.25)),
                      ),
                      child: Text(
                        appName,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: appColor,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    if (requestedAt != null)
                      Text(
                        '${requestedAt.day}/${requestedAt.month}/${requestedAt.year}',
                        style: const TextStyle(
                          fontSize: 11,
                          color: Color(0xFF9CA3AF),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  approvedRole.isNotEmpty
                      ? 'Requested role: $requestedRole | Approved role: $approvedRole'
                      : 'Requested role: $requestedRole',
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF4B5563),
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (reason.toString().isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(
                    '"$reason"',
                    style: const TextStyle(
                      fontSize: 13,
                      color: Color(0xFF4B5563),
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                ],
                if (r['reviewedBy'] != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    'Reviewed by: ${r['reviewedBy']}',
                    style: const TextStyle(
                      fontSize: 11,
                      color: Color(0xFF9CA3AF),
                    ),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  BoxDecoration _cardDecoration() {
    return BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: const Color(0xFFEEF0F6)),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withOpacity(0.03),
          blurRadius: 8,
          offset: const Offset(0, 2),
        ),
      ],
    );
  }

  Widget _userHeader(
    String userName,
    String userEmail,
    String badge, {
    Color statusColor = const Color(0xFFF59E0B),
    IconData? statusIcon,
  }) {
    return Row(
      children: [
        Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: const Color(0xFFFFF7ED),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Center(
            child: Text(
              _initials(userName),
              style: const TextStyle(
                color: Color(0xFFB45309),
                fontWeight: FontWeight.w700,
                fontSize: 14,
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                userName,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                  color: Color(0xFF111827),
                ),
              ),
              Text(
                userEmail,
                style: const TextStyle(
                  fontSize: 12,
                  color: Color(0xFF9CA3AF),
                ),
              ),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: statusColor.withOpacity(0.1),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (statusIcon != null) ...[
                Icon(statusIcon, size: 12, color: statusColor),
                const SizedBox(width: 5),
              ],
              Text(
                badge,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: statusColor,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _emptyState() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: const Color(0xFFF0F0FE),
              borderRadius: BorderRadius.circular(16),
            ),
            child: const Icon(
              Icons.inbox_rounded,
              size: 30,
              color: Color(0xFF6366F1),
            ),
          ),
          const SizedBox(height: 14),
          const Text(
            'No requests here',
            style: TextStyle(
              fontWeight: FontWeight.w600,
              fontSize: 15,
              color: Color(0xFF111827),
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Nothing to review right now.',
            style: TextStyle(fontSize: 13, color: Color(0xFF9CA3AF)),
          ),
        ],
      ),
    );
  }
}

class _AccessRequestGroup {
  final String key;
  final int userId;
  final String userName;
  final String userEmail;
  final DateTime? requestedAt;
  final Map<String, int> requestIdsByApp = {};
  final Map<String, String> requestedRolesByApp = {};
  final List<String> reasons = [];

  _AccessRequestGroup({
    required this.key,
    required this.userId,
    required this.userName,
    required this.userEmail,
    required this.requestedAt,
  });
}

class _CountPill extends StatelessWidget {
  final int count;
  const _CountPill({required this.count});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: const Color(0xFF6366F1),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        '$count',
        style: const TextStyle(
          color: Colors.white,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool danger;
  final bool processing;
  final VoidCallback? onTap;

  const _ActionButton({
    required this.label,
    required this.icon,
    required this.onTap,
    this.danger = false,
    this.processing = false,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        height: 44,
        decoration: BoxDecoration(
          color: danger ? const Color(0xFFFEF2F2) : null,
          gradient: danger
              ? null
              : const LinearGradient(
                  colors: [Color(0xFF10B981), Color(0xFF34D399)],
                ),
          borderRadius: BorderRadius.circular(11),
          border: danger ? Border.all(color: const Color(0xFFFECACA)) : null,
        ),
        child: processing
            ? const Center(
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    color: Colors.white,
                    strokeWidth: 2,
                  ),
                ),
              )
            : Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    icon,
                    size: 16,
                    color: danger ? const Color(0xFFEF4444) : Colors.white,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    label,
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                      color: danger ? const Color(0xFFEF4444) : Colors.white,
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}
