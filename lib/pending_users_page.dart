// lib/pending_users_page.dart
import 'dart:convert';
import 'package:centraliseapp/ApiConfig.dart';
import 'package:centraliseapp/role_options.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

class PendingUsersPage extends StatefulWidget {
  final String jwt;
  const PendingUsersPage({super.key, required this.jwt});

  @override
  State<PendingUsersPage> createState() => _PendingUsersPageState();
}

class _PendingUsersPageState extends State<PendingUsersPage> {
  bool _loading = true;
  List<dynamic> _pendingUsers = [];
  String? _error;
  final Map<int, bool> _processing = {};
  final Map<int, Map<String, bool>> _appAccess = {};
  final Map<int, Map<String, String?>> _appRoles = {};
  List<String> roles = appRoleOptions;

  Color _roleColor(String role) {
    switch (role) {
      case 'Admin':
        return const Color(0xFF6366F1);
      case 'Sr Manager':
        return const Color(0xFF8B5CF6);
      case 'Manager':
        return const Color(0xFF0EA5E9);
      case 'User':
        return const Color(0xFF10B981);
      default:
        return const Color(0xFF6B7280);
    }
  }

  String _initials(String name) {
    final parts = name.trim().split(' ');
    if (parts.length >= 2) return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    return name.isNotEmpty ? name[0].toUpperCase() : '?';
  }

  @override
  void initState() {
    super.initState();
    _loadRoles();
    _loadPendingUsers();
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
          setState(() => roles = loaded.isEmpty ? appRoleOptions : loaded);
        }
      }
    } catch (_) {}
  }

  Future<void> _loadPendingUsers() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final resp = await http.get(
        Uri.parse('${ApiConfig.baseUrl}/auth/pending-users'),
        headers: {
          'Authorization': 'Bearer ${widget.jwt}',
          'Accept': 'application/json',
        },
      );

      if (resp.statusCode == 200) {
        final users = json.decode(resp.body) as List<dynamic>;

        final newAppAccess = <int, Map<String, bool>>{};
        final newAppRoles = <int, Map<String, String?>>{};
        for (final u in users) {
          // ← change _pendingUsers to users
          final userId = u['id'] as int;
          final requestRows = (u['appAccessRequests'] as List?) ?? const [];
          final requested = requestRows
              .map((r) => (r['appKey'] ?? '').toString().trim())
              .where((key) => key.isNotEmpty)
              .toList();
          final roleByApp = <String, String?>{};
          for (final row in requestRows) {
            final appKey = (row['appKey'] ?? '').toString().trim();
            if (appKey.isNotEmpty) {
              roleByApp[appKey] = (row['requestedRole'] ?? 'User').toString();
            }
          }

          newAppAccess[userId] = {
            'hiring': requested.contains('hiring'),
            'travel': requested.contains('travel'),
            'plasma_phase2': requested.contains('plasma_phase2'),
            'padeye': requested.contains('padeye'),
            'emailcontacts': requested.contains('emailcontacts'),
            'developerdocs': requested.contains('developerdocs'),
            'visitingcard': requested.contains('visitingcard'),
            'itteam': requested.contains('itteam'), // ✅ ADD
          };
          newAppRoles[userId] = {
            'hiring': roleByApp['hiring'],
            'travel': roleByApp['travel'],
            'plasma_phase2': roleByApp['plasma_phase2'],
            'padeye': roleByApp['padeye'],
            'emailcontacts': roleByApp['emailcontacts'],
            'developerdocs': roleByApp['developerdocs'],
            'visitingcard': roleByApp['visitingcard'],
            'itteam': roleByApp['itteam'],
          };
        }

        for (final u in users) {
          final userId = u['id'] as int;
          final requestRows = (u['appAccessRequests'] as List?) ?? const [];
          final roleByApp = <String, String?>{};
          for (final row in requestRows) {
            final appKey = (row['appKey'] ?? '').toString().trim();
            if (appKey.isNotEmpty) {
              roleByApp[appKey] = (row['requestedRole'] ?? 'User').toString();
            }
          }
          newAppRoles[userId] = {
            'hiring': roleByApp['hiring'],
            'travel': roleByApp['travel'],
            'plasma_phase2': roleByApp['plasma_phase2'],
            'padeye': roleByApp['padeye'],
            'emailcontacts': roleByApp['emailcontacts'],
            'developerdocs': roleByApp['developerdocs'],
            'visitingcard': roleByApp['visitingcard'],
            'itteam': roleByApp['itteam'],
          };
        }

        setState(() {
          _pendingUsers = users;
          _appAccess.clear();
          _appAccess.addAll(newAppAccess);
          _appRoles.clear();
          _appRoles.addAll(newAppRoles);
          _loading = false;
        });
      } else {
        setState(() {
          _error = 'Error ${resp.statusCode}';
          _loading = false;
        });
      }
    } catch (e) {
      setState(() {
        _error = 'Error: $e';
        _loading = false;
      });
    }
  }

  Map<String, bool> _defaultAppAccess() => {
    'hiring': false,
    'travel': false,
    'plasma_phase2': false,
    'padeye': false,
    'emailcontacts': false,
    'developerdocs': false,
    'visitingcard': false,
    'itteam': false, // ✅ ADD
  };

  Map<String, String?> _defaultAppRoles() => {
    'hiring': null,
    'travel': null,
    'plasma_phase2': null,
    'padeye': null,
    'emailcontacts': null,
    'developerdocs': null,
    'visitingcard': null,
    'itteam': null,
  };

  Future<void> _approveUser(int id) async {
    setState(() => _processing[id] = true);

    final apps = _appAccess[id] ?? {};
    final enabledApps = apps.entries
        .where((e) => e.value)
        .map((e) => e.key)
        .toList();

    if (enabledApps.isEmpty) {
      setState(() => _processing.remove(id));
      _showToast('Please select at least one application to continue.', success: false);
      return;
    }

    final roleMap = _appRoles[id] ?? _defaultAppRoles();
    if (enabledApps.any((appKey) => (roleMap[appKey] ?? '').trim().isEmpty)) {
      setState(() => _processing.remove(id));
      _showToast('Please select a role for every selected application.', success: false);
      return;
    }

    const appIds = {
      'hiring': 1,
      'travel': 2,
      'plasma_phase2': 3,
      'padeye': 4,
      'emailcontacts': 5,
      'developerdocs': 6,
      'visitingcard': 7,
      'itteam': 8,
    };

    final appAccessRequests = enabledApps
        .map((appKey) => {
              'appId': appIds[appKey],
              'appKey': appKey,
              'requestedRole': roleMap[appKey],
            })
        .toList();

    final resp = await http.post(
      Uri.parse('${ApiConfig.baseUrl}/auth/users/$id/approve'),
      headers: {
        'Authorization': 'Bearer ${widget.jwt}',
        'Accept': 'application/json',
        'Content-Type': 'application/json',
      },
      body: jsonEncode({'appAccessRequests': appAccessRequests}),
    );
    setState(() => _processing.remove(id));
    if (resp.statusCode == 200) {
      _showToast('User approved successfully', success: true);
      _loadPendingUsers();
    } else {
      _showToast('Approval failed: ${resp.body}', success: false);
    }
  }

  Future<void> _rejectUser(int id, String name) async {
    final confirmed = await _confirmDialog(
      title: 'Reject User',
      message: 'Reject $name\'s registration request?',
      confirmLabel: 'Reject',
      danger: true,
    );
    if (!confirmed) return;

    setState(() => _processing[id] = true);
    final resp = await http.post(
      Uri.parse('${ApiConfig.baseUrl}/auth/users/$id/reject'),
      headers: {
        'Authorization': 'Bearer ${widget.jwt}',
        'Accept': 'application/json',
        'Content-Type': 'application/json',
      },
    );
    setState(() => _processing.remove(id));
    if (resp.statusCode == 200) {
      _showToast('User rejected', success: true);
      _loadPendingUsers();
    } else {
      _showToast('Error: ${resp.body}', success: false);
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

  Future<bool> _confirmDialog({
    required String title,
    required String message,
    required String confirmLabel,
    bool danger = false,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (_) => Dialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: Container(
          width: 340,
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF2F2),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.person_off_rounded,
                  color: Color(0xFFEF4444),
                  size: 24,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                title,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 16,
                  color: Color(0xFF111827),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                message,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 13,
                  color: Color(0xFF6B7280),
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 24),
              Row(
                children: [
                  Expanded(
                    child: GestureDetector(
                      onTap: () => Navigator.pop(context, false),
                      child: Container(
                        height: 44,
                        decoration: BoxDecoration(
                          color: const Color(0xFFF3F4F6),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Center(
                          child: Text(
                            'Cancel',
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF6B7280),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: GestureDetector(
                      onTap: () => Navigator.pop(context, true),
                      child: Container(
                        height: 44,
                        decoration: BoxDecoration(
                          color: const Color(0xFFEF4444),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Center(
                          child: Text(
                            confirmLabel,
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    return result ?? false;
  }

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
    'itteam': ('IT Team', Icons.computer_rounded, Color(0xFF0891B2)), // ✅ ADD
  };

  Widget _buildAppAccessTiles(int userId, Map<String, bool> userApps) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.only(bottom: 8),
          child: Text(
            'APP ACCESS',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: Color(0xFF9CA3AF),
              letterSpacing: 1.0,
            ),
          ),
        ),
        Container(
          decoration: BoxDecoration(
            color: const Color(0xFFF8F9FC),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFEEF0F6)),
          ),
          child: Column(
            children: userApps.entries.map((entry) {
              final info = _appLabels[entry.key]!;
              final isLast = entry.key == userApps.keys.last;
              return Column(
                children: [
                  CheckboxListTile(
                    value: entry.value,
                    onChanged: (v) => setState(() {
                      _appAccess[userId]![entry.key] = v!;
                      _appRoles.putIfAbsent(userId, _defaultAppRoles);
                      if (!v) _appRoles[userId]![entry.key] = null;
                    }),
                    title: Row(
                      children: [
                        Container(
                          width: 26,
                          height: 26,
                          decoration: BoxDecoration(
                            color: info.$3.withOpacity(0.12),
                            borderRadius: BorderRadius.circular(7),
                            border: Border.all(
                              color: info.$3.withOpacity(0.25),
                            ),
                          ),
                          child: Icon(info.$2, size: 13, color: info.$3),
                        ),
                        const SizedBox(width: 9),
                        Text(
                          info.$1,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: Color(0xFF111827),
                          ),
                        ),
                      ],
                    ),
                    controlAffinity: ListTileControlAffinity.leading,
                    activeColor: info.$3,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                    dense: true,
                  ),
                  if (entry.value)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                      child: DropdownButtonFormField<String>(
                        value: (_appRoles[userId] ?? _defaultAppRoles())[entry.key],
                        decoration: InputDecoration(
                          labelText: 'Approval Role *',
                          isDense: true,
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        ),
                        items: roles
                            .map((role) => DropdownMenuItem(value: role, child: Text(role)))
                            .toList(),
                        onChanged: (role) => setState(() {
                          _appRoles.putIfAbsent(userId, _defaultAppRoles);
                          _appRoles[userId]![entry.key] = role;
                        }),
                      ),
                    ),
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
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FC),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: Color(0xFF111827)),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          'Pending Approvals',
          style: TextStyle(
            color: Color(0xFF111827),
            fontWeight: FontWeight.w700,
            fontSize: 17,
            letterSpacing: -0.3,
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded, color: Color(0xFF6B7280)),
            onPressed: _loadPendingUsers,
          ),
          const SizedBox(width: 8),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: const Color(0xFFEEF0F6)),
        ),
      ),
      body: _loading
          ? const Center(
              child: CircularProgressIndicator(
                color: Color(0xFF6366F1),
                strokeWidth: 2.5,
              ),
            )
          : _error != null
          ? _ErrorView(error: _error!, onRetry: _loadPendingUsers)
          : _pendingUsers.isEmpty
          ? _EmptyView()
          : RefreshIndicator(
              color: const Color(0xFF6366F1),
              onRefresh: _loadPendingUsers,
              child: Column(
                children: [
                  // Count banner
                  Container(
                    color: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 12,
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFF7ED),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 7,
                                height: 7,
                                decoration: const BoxDecoration(
                                  color: Color(0xFFF59E0B),
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 7),
                              Text(
                                '${_pendingUsers.length} awaiting approval',
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFFB45309),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(height: 1, color: const Color(0xFFEEF0F6)),

                  Expanded(
                    child: ListView.builder(
                      padding: const EdgeInsets.all(16),
                      itemCount: _pendingUsers.length,
                      itemBuilder: (_, index) {
                        final u = _pendingUsers[index];
                        final userId = u['id'] as int;
                        final name = (u['fullName'] ?? 'Unknown').toString();
                        final email = (u['email'] ?? '').toString();
                        final isProcessing = _processing[userId] == true;

                        _appAccess.putIfAbsent(
                          userId,
                          () => _defaultAppAccess(),
                        );
                        final userApps = _appAccess[userId]!;
                        return Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          decoration: BoxDecoration(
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
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // ── Header ──────────────────────────────────
                                Row(
                                  children: [
                                    Container(
                                      width: 44,
                                      height: 44,
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFFFF7ED),
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: Center(
                                        child: Text(
                                          _initials(name),
                                          style: const TextStyle(
                                            color: Color(0xFFB45309),
                                            fontWeight: FontWeight.w700,
                                            fontSize: 15,
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            name,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w700,
                                              fontSize: 14,
                                              color: Color(0xFF111827),
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            email,
                                            style: const TextStyle(
                                              fontSize: 12,
                                              color: Color(0xFF9CA3AF),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),

                                const SizedBox(height: 14),
                                Container(
                                  height: 1,
                                  color: const Color(0xFFF3F4F6),
                                ),
                                const SizedBox(height: 14),

                                // ── Role assignment ──────────────────────────
                                _buildAppAccessTiles(userId, userApps),

                                const SizedBox(height: 16),

                                // ── Action buttons ───────────────────────────
                                Row(
                                  children: [
                                    // Reject
                                    Expanded(
                                      child: GestureDetector(
                                        onTap: isProcessing
                                            ? null
                                            : () => _rejectUser(userId, name),
                                        child: Container(
                                          height: 44,
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFFEF2F2),
                                            borderRadius: BorderRadius.circular(
                                              11,
                                            ),
                                            border: Border.all(
                                              color: const Color(0xFFFECACA),
                                            ),
                                          ),
                                          child: const Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
                                            children: [
                                              Icon(
                                                Icons.close_rounded,
                                                size: 16,
                                                color: Color(0xFFEF4444),
                                              ),
                                              SizedBox(width: 6),
                                              Text(
                                                'Reject',
                                                style: TextStyle(
                                                  fontWeight: FontWeight.w600,
                                                  fontSize: 13,
                                                  color: Color(0xFFEF4444),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    // Approve
                                    Expanded(
                                      flex: 2,
                                      child: GestureDetector(
                                        onTap: isProcessing
                                            ? null
                                            : () => _approveUser(
                                                userId,
                                              ), // UPDATED — no role argument
                                        child: AnimatedContainer(
                                          duration: const Duration(
                                            milliseconds: 150,
                                          ),
                                          height: 44,
                                          decoration: BoxDecoration(
                                            gradient: const LinearGradient(
                                              colors: [
                                                Color(0xFF10B981),
                                                Color(0xFF34D399),
                                              ],
                                              begin: Alignment.topLeft,
                                              end: Alignment.bottomRight,
                                            ),
                                            borderRadius: BorderRadius.circular(
                                              11,
                                            ),
                                            boxShadow: [
                                              BoxShadow(
                                                color: const Color(
                                                  0xFF10B981,
                                                ).withOpacity(0.3),
                                                blurRadius: 8,
                                                offset: const Offset(0, 3),
                                              ),
                                            ],
                                          ),
                                          child: isProcessing
                                              ? const Center(
                                                  child: SizedBox(
                                                    width: 20,
                                                    height: 20,
                                                    child:
                                                        CircularProgressIndicator(
                                                          color: Colors.white,
                                                          strokeWidth: 2,
                                                        ),
                                                  ),
                                                )
                                              : const Row(
                                                  mainAxisAlignment:
                                                      MainAxisAlignment.center,
                                                  children: [
                                                    Icon(
                                                      Icons.check_rounded,
                                                      size: 16,
                                                      color: Colors.white,
                                                    ),
                                                    SizedBox(width: 6),
                                                    Text(
                                                      'Approve',
                                                      style: TextStyle(
                                                        fontWeight:
                                                            FontWeight.w600,
                                                        fontSize: 13,
                                                        color: Colors.white,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

// ── Empty state ───────────────────────────────────────────────────────────────
class _EmptyView extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: const Color(0xFFF0FDF4),
              borderRadius: BorderRadius.circular(20),
            ),
            child: const Icon(
              Icons.how_to_reg_rounded,
              size: 36,
              color: Color(0xFF10B981),
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'All caught up!',
            style: TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 16,
              color: Color(0xFF111827),
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'No pending user approvals right now.',
            style: TextStyle(fontSize: 13, color: Color(0xFF9CA3AF)),
          ),
        ],
      ),
    );
  }
}

// ── Error state ───────────────────────────────────────────────────────────────
class _ErrorView extends StatelessWidget {
  final String error;
  final VoidCallback onRetry;
  const _ErrorView({required this.error, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: const Color(0xFFFEF2F2),
                borderRadius: BorderRadius.circular(16),
              ),
              child: const Icon(
                Icons.wifi_off_rounded,
                size: 30,
                color: Color(0xFFEF4444),
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Something went wrong',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 16,
                color: Color(0xFF111827),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              error,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12, color: Color(0xFF9CA3AF)),
            ),
            const SizedBox(height: 20),
            GestureDetector(
              onTap: onRetry,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)],
                  ),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Text(
                  'Try Again',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
