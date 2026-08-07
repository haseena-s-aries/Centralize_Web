// lib/admin_users_page.dart
import 'dart:convert';
import 'package:centraliseapp/ApiConfig.dart';
import 'package:centraliseapp/role_options.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

class AdminUsersPage extends StatefulWidget {
  final String jwt;
  const AdminUsersPage({super.key, required this.jwt});

  @override
  State<AdminUsersPage> createState() => _AdminUsersPageState();
}

class _AdminUsersPageState extends State<AdminUsersPage> {
  List<dynamic> users = [];
  bool loading = true;
  String _search = '';

  // ── Role colors ─────────────────────────────────────────────────────────────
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

  Map<int, List<String>> _userAppAccess = {};
  static const _appChipInfo = {
    'hiring': ('HR', Color(0xFF0EA5E9)),
    'travel': ('TRAVEL', Color(0xFF10B981)),
    'plasma_phase2': ('PLASMA', Color(0xFF16A34A)),
    'padeye': ('CALC', Color(0xFFEC4899)),
    'emailcontacts': ('EMAIL', Color(0xFFF59E0B)),
    'developerdocs': ('DOCS', Color(0xFF7C6EF7)),
    'visitingcard': ('VCARD', Color(0xFF14B8A6)),
    'centraladmin': ('ADMIN', Color(0xFF6366F1)),
    'itteam': ('IT', Color(0xFF0891B2)), // ✅ ADD
  };
  String _initials(String name) {
    final parts = name.trim().split(' ');
    if (parts.length >= 2) return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    return name.isNotEmpty ? name[0].toUpperCase() : '?';
  }

  @override
  void initState() {
    super.initState();
    _loadUsers();
  }

  Future<void> _loadUsers() async {
    setState(() => loading = true);
    try {
      final resp = await http.get(
        Uri.parse('${ApiConfig.baseUrl}/auth/admin/users'),
        headers: {
          'Authorization': 'Bearer ${widget.jwt}',
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
      );
      if (!mounted) return;

      if (resp.statusCode == 200) {
        final loadedUsers = jsonDecode(resp.body) as List;
        final access = <int, List<String>>{};

        for (final raw in loadedUsers) {
          final u = raw as Map;
          final id = u['id'] as int;
          final enabledApps = (u['enabledApps'] as List? ?? const [])
              .map((a) => a.toString())
              .where((a) => a.trim().isNotEmpty)
              .toList();
          access[id] = enabledApps;
        }

        setState(() {
          users = loadedUsers;
          _userAppAccess = access;
          loading = false;
        });
      } else {
        setState(() => loading = false);
        _showToast('Unable to load users (${resp.statusCode})', success: false);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => loading = false);
      _showToast('Unable to load users. Please check your connection.', success: false);
    }
  }

  Widget _buildAppChips(List<String> appKeys) {
    if (appKeys.isEmpty) {
      return const Text(
        'No apps assigned',
        style: TextStyle(
          fontSize: 10,
          color: Color(0xFFD1D5DB),
          fontStyle: FontStyle.italic,
        ),
      );
    }

    return Wrap(
      spacing: 4,
      runSpacing: 4,
      children: appKeys.map((key) {
        final info = _appChipInfo[key];
        if (info == null) return const SizedBox.shrink();
        final label = info.$1;
        final color = info.$2;
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
          decoration: BoxDecoration(
            color: color.withOpacity(0.10),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: color.withOpacity(0.25)),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w700,
              color: color,
              letterSpacing: 0.4,
            ),
          ),
        );
      }).toList(),
    );
  }

  Future<void> _deleteUser(int id, String name) async {
    final confirmed = await _confirmDialog(
      title: 'Delete User',
      message: 'Are you sure you want to delete $name? This cannot be undone.',
      confirmLabel: 'Delete',
      danger: true,
    );
    if (!confirmed) return;

    final resp = await http.delete(
      Uri.parse('${ApiConfig.baseUrl}/auth/admin/users/$id'), // ✅ comma added
      headers: {
        'Authorization': 'Bearer ${widget.jwt}',
        'Accept': 'application/json',
      },
    );
    if (resp.statusCode == 200 || resp.statusCode == 204) {
      _showToast('User deleted', success: true);
      _loadUsers();
    } else {
      _showToast('Delete failed: ${resp.statusCode}', success: false);
    }
  }

  Future<Map<String, bool>> _loadUserAppAccess(int userId) async {
    final allApps = {
      'hiring': false,
      'travel': false,
      'plasma_phase2': false,
      'padeye': false,
      'emailcontacts': false,
      'developerdocs': false,
      'visitingcard': false,
      'centraladmin': false,
      'itteam': false, // ✅ ADD
    };

    try {
      final resp = await http.get(
        Uri.parse('${ApiConfig.baseUrl}/auth/admin/users/$userId/app-access'),
        headers: {
          'Authorization': 'Bearer ${widget.jwt}',
          'Accept': 'application/json',
        },
      );
      if (resp.statusCode == 200) {
        final list = jsonDecode(resp.body) as List;
        for (final item in list) {
          final key = item['appKey'] as String;
          if (allApps.containsKey(key)) {
            allApps[key] = item['isEnabled'] as bool;
          }
        }
      }
    } catch (_) {}
    return allApps;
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
      debugPrint('Plasma user sync failed after app access update: $e');
      return false;
    }
  }

  Future<void> _updateUserAppAccess(
    int userId,
    Map<String, bool> appAccess,
  ) async {
    final enabledApps = appAccess.entries
        .where((e) => e.value)
        .map((e) => e.key)
        .toList();

    final resp = await http.put(
      Uri.parse('${ApiConfig.baseUrl}/auth/admin/users/$userId/app-access'),
      headers: {
        'Authorization': 'Bearer ${widget.jwt}',
        'Content-Type': 'application/json',
      },
      body: jsonEncode({'enabledApps': enabledApps}),
    );

    if (resp.statusCode == 200) {
      if (enabledApps.contains('plasma_phase2')) {
        final synced = await _syncPlasmaUsersFromCentral();
        _showToast(
          synced
              ? 'App access updated and Plasma users synced'
              : 'App access updated. Plasma sync failed; run sync in Plasma.',
          success: synced,
        );
      } else {
        _showToast('App access updated', success: true);
      }
    } else {
      _showToast('Failed to update app access', success: false);
    }
  }

  void _openAppAccessDialog(Map user) async {
    final userId = user['id'] as int;
    final name = user['fullName'] ?? '';

    // Show loading indicator while fetching
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(
        child: CircularProgressIndicator(color: Color(0xFF6366F1)),
      ),
    );

    final appAccess = await _loadUserAppAccess(userId);
    if (!mounted) return;
    if (mounted) Navigator.of(context, rootNavigator: true).pop();

    const appLabels = {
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
      'centraladmin': (
        'Admin Panel',
        Icons.admin_panel_settings_rounded,
        Color(0xFF6366F1),
      ),
      'itteam': (
        'IT Team',
        Icons.computer_rounded,
        Color(0xFF0891B2),
      ), // ✅ ADD// ✅ ADD
    };

    showDialog(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (ctx, setDialogState) => Dialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          child: Container(
            width: 420,
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header
                Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)],
                        ),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.apps_rounded,
                        color: Colors.white,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'App Access',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 16,
                              color: Color(0xFF111827),
                            ),
                          ),
                          Text(
                            name,
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFF9CA3AF),
                            ),
                          ),
                        ],
                      ),
                    ),
                    GestureDetector(
                      onTap: () => Navigator.pop(ctx),
                      child: const Icon(
                        Icons.close_rounded,
                        color: Color(0xFF9CA3AF),
                        size: 20,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // Checkboxes
                Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8F9FC),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFEEF0F6)),
                  ),
                  child: Column(
                    children: appAccess.entries.map((entry) {
                      final info = appLabels[entry.key]!;
                      final isLast = entry.key == appAccess.keys.last;
                      return Column(
                        children: [
                          CheckboxListTile(
                            value: entry.value,
                            onChanged: (v) =>
                                setDialogState(() => appAccess[entry.key] = v!),
                            title: Row(
                              children: [
                                Container(
                                  width: 28,
                                  height: 28,
                                  decoration: BoxDecoration(
                                    color: info.$3.withOpacity(0.12),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                      color: info.$3.withOpacity(0.25),
                                    ),
                                  ),
                                  child: Icon(
                                    info.$2,
                                    size: 14,
                                    color: info.$3,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Text(
                                  info.$1,
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w500,
                                    color: Color(0xFF111827),
                                  ),
                                ),
                              ],
                            ),
                            controlAffinity: ListTileControlAffinity.leading,
                            activeColor: info.$3,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 8,
                            ),
                            dense: true,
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
                const SizedBox(height: 20),

                // Buttons
                Row(
                  children: [
                    Expanded(
                      child: GestureDetector(
                        onTap: () => Navigator.pop(ctx),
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
                      flex: 2,
                      child: GestureDetector(
                        onTap: () async {
                          Navigator.pop(ctx);
                          await _updateUserAppAccess(userId, appAccess);
                        },
                        child: Container(
                          height: 44,
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)],
                            ),
                            borderRadius: BorderRadius.circular(10),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFF6366F1).withOpacity(0.3),
                                blurRadius: 8,
                                offset: const Offset(0, 3),
                              ),
                            ],
                          ),
                          child: const Center(
                            child: Text(
                              'Save Access',
                              style: TextStyle(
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
      ),
    );
  }

  Future<void> _toggleStatus(int id, bool isApproved) async {
    final resp = await http.patch(
      Uri.parse('${ApiConfig.baseUrl}/auth/admin/users/$id/status'), // ✅ fixed
      headers: {
        'Authorization': 'Bearer ${widget.jwt}',
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      },
      body: jsonEncode({'isApproved': !isApproved}),
    );
    if (resp.statusCode == 200) {
      _loadUsers();
    } else {
      _showToast('Update failed (${resp.statusCode})', success: false);
    }
  }

  Future<void> _updateUser(int id, String fullName, String role) async {
    final normalizedRole = normalizeAppRole(role);
    // Step 1: Update fullName + isAdmin
    final resp = await http.put(
      Uri.parse('${ApiConfig.baseUrl}/auth/admin/users/$id'),
      headers: {
        'Authorization': 'Bearer ${widget.jwt}',
        'Content-Type': 'application/json',
      },
      body: jsonEncode({
        'fullName': fullName,
        'isAdmin': normalizedRole == 'Admin',
        'isApproved': true,
      }),
    );

    if (resp.statusCode != 200) {
      _showToast('Update failed: ${resp.statusCode}', success: false);
      return;
    }

    // Step 2: Fetch current app access
    final currentAccess = await _loadUserAppAccess(id);

    // Step 3: Wire Admin role to centralized admin access. IT Team remains app access, not a role.
    currentAccess['centraladmin'] = normalizedRole == 'Admin';

    // Step 4: Save updated app access
    final enabledApps = currentAccess.entries
        .where((e) => e.value)
        .map((e) => e.key)
        .toList();

    final accessResp = await http.put(
      Uri.parse('${ApiConfig.baseUrl}/auth/admin/users/$id/app-access'),
      headers: {
        'Authorization': 'Bearer ${widget.jwt}',
        'Content-Type': 'application/json',
      },
      body: jsonEncode({
        'enabledApps': enabledApps,
        'approvedRole': normalizedRole,
      }),
    );

    if (accessResp.statusCode == 200) {
      _showToast('User updated', success: true);
      await _loadUsers();
    } else {
      _showToast('User saved but app access update failed', success: false);
      await _loadUsers();
    }
  }

  void _openEditDialog(Map user) {
    final nameCtrl = TextEditingController(text: user['fullName']);

    // ✅ Derive initial role from isAdmin + itteam app access
    String selectedRole = normalizeAppRole(user['role']?.toString());

    final roles = appRoleOptions;
    showDialog(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (ctx, setS) => Dialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          child: Container(
            width: 400,
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: const Color(0xFFF0F0FE),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        Icons.edit_rounded,
                        size: 20,
                        color: Color(0xFF6366F1),
                      ),
                    ),
                    const SizedBox(width: 12),
                    const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Edit User',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 16,
                            color: Color(0xFF111827),
                          ),
                        ),
                        Text(
                          'Update user details',
                          style: TextStyle(
                            fontSize: 12,
                            color: Color(0xFF9CA3AF),
                          ),
                        ),
                      ],
                    ),
                    const Spacer(),
                    GestureDetector(
                      onTap: () => Navigator.pop(ctx),
                      child: const Icon(
                        Icons.close_rounded,
                        color: Color(0xFF9CA3AF),
                        size: 20,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),

                // Name field
                Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8F9FC),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFEEF0F6)),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 4,
                  ),
                  child: TextField(
                    controller: nameCtrl,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Full Name',
                      labelStyle: TextStyle(
                        fontSize: 13,
                        color: Color(0xFF9CA3AF),
                      ),
                      border: InputBorder.none,
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(height: 12),

                // Role dropdown
                Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8F9FC),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFEEF0F6)),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 4,
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: selectedRole,
                      isExpanded: true,
                      icon: const Icon(
                        Icons.keyboard_arrow_down_rounded,
                        color: Color(0xFF9CA3AF),
                        size: 20,
                      ),
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: Color(0xFF111827),
                      ),
                      items: roles
                          .map(
                            (r) => DropdownMenuItem(
                              value: r,
                              child: Row(
                                children: [
                                  Container(
                                    width: 8,
                                    height: 8,
                                    decoration: BoxDecoration(
                                      color: _roleColor(r),
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Text(r),
                                ],
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: (v) => setS(() => selectedRole = v!),
                    ),
                  ),
                ),
                const SizedBox(height: 24),

                Row(
                  children: [
                    Expanded(
                      child: GestureDetector(
                        onTap: () => Navigator.pop(ctx),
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
                        // AFTER (fixed) — pop first, then update + reload
                        onTap: () {
                          final roleToSave =
                              selectedRole; // capture current value before pop
                          Navigator.pop(ctx);
                          _updateUser(user['id'], nameCtrl.text, roleToSave);
                        },
                        child: Container(
                          height: 44,
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)],
                            ),
                            borderRadius: BorderRadius.circular(10),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFF6366F1).withOpacity(0.3),
                                blurRadius: 8,
                                offset: const Offset(0, 3),
                              ),
                            ],
                          ),
                          child: const Center(
                            child: Text(
                              'Save Changes',
                              style: TextStyle(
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
          width: 360,
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: danger
                      ? const Color(0xFFFEF2F2)
                      : const Color(0xFFF0F0FE),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  danger ? Icons.delete_rounded : Icons.help_rounded,
                  color: danger
                      ? const Color(0xFFEF4444)
                      : const Color(0xFF6366F1),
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
                          color: danger
                              ? const Color(0xFFEF4444)
                              : const Color(0xFF6366F1),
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
            Text(msg, style: const TextStyle(fontSize: 13)),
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

  @override
  Widget build(BuildContext context) {
    final filtered = users.where((u) {
      final q = _search.toLowerCase();
      return q.isEmpty ||
          (u['fullName'] ?? '').toLowerCase().contains(q) ||
          (u['email'] ?? '').toLowerCase().contains(q) ||
          (u['role'] ?? '').toLowerCase().contains(q);
    }).toList();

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
          'User Management',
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
            onPressed: _loadUsers,
          ),
          const SizedBox(width: 8),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: const Color(0xFFEEF0F6)),
        ),
      ),
      body: loading
          ? const Center(
              child: CircularProgressIndicator(
                color: Color(0xFF6366F1),
                strokeWidth: 2.5,
              ),
            )
          : Column(
              children: [
                // Stats bar
                Container(
                  color: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 14,
                  ),
                  child: Row(
                    children: [
                      _StatChip(
                        label: 'Total',
                        count: users.length,
                        color: const Color(0xFF6366F1),
                      ),
                      const SizedBox(width: 10),
                      _StatChip(
                        label: 'Active',
                        count: users
                            .where((u) => u['isApproved'] == true)
                            .length,
                        color: const Color(0xFF10B981),
                      ),
                      const SizedBox(width: 10),
                      _StatChip(
                        label: 'Inactive',
                        count: users
                            .where((u) => u['isApproved'] != true)
                            .length,
                        color: const Color(0xFF9CA3AF),
                      ),
                      const Spacer(),
                      // Search box
                      Container(
                        width: 220,
                        height: 36,
                        decoration: BoxDecoration(
                          color: const Color(0xFFF3F4F6),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: TextField(
                          onChanged: (v) => setState(() => _search = v),
                          style: const TextStyle(fontSize: 13),
                          decoration: const InputDecoration(
                            hintText: 'Search users…',
                            hintStyle: TextStyle(
                              color: Color(0xFF9CA3AF),
                              fontSize: 13,
                            ),
                            prefixIcon: Icon(
                              Icons.search_rounded,
                              size: 18,
                              color: Color(0xFF9CA3AF),
                            ),
                            border: InputBorder.none,
                            isDense: true,
                            contentPadding: EdgeInsets.symmetric(vertical: 10),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Container(height: 1, color: const Color(0xFFEEF0F6)),

                // List
                Expanded(
                  child: filtered.isEmpty
                      ? Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.people_outline_rounded,
                                size: 48,
                                color: Colors.grey.shade300,
                              ),
                              const SizedBox(height: 12),
                              Text(
                                'No users found',
                                style: TextStyle(
                                  color: Colors.grey.shade400,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.all(16),
                          itemCount: filtered.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 8),
                          itemBuilder: (_, i) {
                            final u = filtered[i];
                            final name = u['fullName'] ?? '';
                            final email = u['email'] ?? '';
                            // ✅ Check itteam from app access
                            final appKeys = _userAppAccess[u['id']] ?? [];
                            final role = normalizeAppRole(u['role']?.toString());
                            final isApproved = u['isApproved'] ?? false;
                            final color = _roleColor(role);

                            return Container(
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: const Color(0xFFEEF0F6),
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withOpacity(0.03),
                                    blurRadius: 6,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 12,
                                ),
                                child: Row(
                                  children: [
                                    // Avatar
                                    Container(
                                      width: 42,
                                      height: 42,
                                      decoration: BoxDecoration(
                                        color: color.withOpacity(0.12),
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: Center(
                                        child: Text(
                                          _initials(name),
                                          style: TextStyle(
                                            color: color,
                                            fontWeight: FontWeight.w700,
                                            fontSize: 14,
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 14),

                                    // Info
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            name,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w600,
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
                                          const SizedBox(height: 5),
                                          _buildAppChips(
                                            _userAppAccess[u['id']] ?? [],
                                          ),
                                        ],
                                      ),
                                    ),

                                    // Role badge
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: color.withOpacity(0.10),
                                        borderRadius: BorderRadius.circular(20),
                                      ),
                                      child: Text(
                                        role,
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                          color: color,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 12),

                                    // Toggle
                                    GestureDetector(
                                      onTap: () =>
                                          _toggleStatus(u['id'], isApproved),
                                      child: AnimatedContainer(
                                        duration: const Duration(
                                          milliseconds: 200,
                                        ),
                                        width: 44,
                                        height: 24,
                                        decoration: BoxDecoration(
                                          color: isApproved
                                              ? const Color(0xFF10B981)
                                              : const Color(0xFFE5E7EB),
                                          borderRadius: BorderRadius.circular(
                                            12,
                                          ),
                                        ),
                                        child: AnimatedAlign(
                                          duration: const Duration(
                                            milliseconds: 200,
                                          ),
                                          alignment: isApproved
                                              ? Alignment.centerRight
                                              : Alignment.centerLeft,
                                          child: Container(
                                            margin: const EdgeInsets.all(3),
                                            width: 18,
                                            height: 18,
                                            decoration: const BoxDecoration(
                                              color: Colors.white,
                                              shape: BoxShape.circle,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),

                                    const SizedBox(width: 8),
                                    // App Access — NEW
                                    _IconBtn(
                                      icon: Icons.apps_rounded,
                                      color: const Color(0xFF8B5CF6),
                                      bg: const Color(0xFFF5F3FF),
                                      onTap: () => _openAppAccessDialog(u),
                                    ),
                                    const SizedBox(width: 6),

                                    // Edit
                                    _IconBtn(
                                      icon: Icons.edit_rounded,
                                      color: const Color(0xFF6366F1),
                                      bg: const Color(0xFFF0F0FE),
                                      onTap: () => _openEditDialog(u),
                                    ),
                                    const SizedBox(width: 6),

                                    // Delete
                                    _IconBtn(
                                      icon: Icons.delete_rounded,
                                      color: const Color(0xFFEF4444),
                                      bg: const Color(0xFFFEF2F2),
                                      onTap: () => _deleteUser(u['id'], name),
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
    );
  }
}

// ── Stat chip ─────────────────────────────────────────────────────────────────
class _StatChip extends StatelessWidget {
  final String label;
  final int count;
  final Color color;
  const _StatChip({
    required this.label,
    required this.count,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: color.withOpacity(0.08),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 7),
          Text(
            '$count $label',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

// ── Icon button ───────────────────────────────────────────────────────────────
class _IconBtn extends StatelessWidget {
  final IconData icon;
  final Color color;
  final Color bg;
  final VoidCallback onTap;
  const _IconBtn({
    required this.icon,
    required this.color,
    required this.bg,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(9),
        ),
        child: Icon(icon, color: color, size: 17),
      ),
    );
  }
}
