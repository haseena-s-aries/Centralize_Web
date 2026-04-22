// lib/admin_users_page.dart
import 'dart:convert';
import 'package:centraliseapp/ApiConfig.dart';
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
      case 'Manager':
        return const Color(0xFF0EA5E9);
      case 'HR':
        return const Color(0xFFEC4899);
      case 'Approver':
        return const Color(0xFF10B981);
      case 'Traveladmin':
        return const Color(0xFF14B8A6);
      case 'SeniorManager':
        return const Color(0xFF8B5CF6);
      case 'IT Team':
        return const Color(0xFFF59E0B);
      case 'Analysis Team':
        return const Color(0xFF8B5CF6);
      case 'Analysis User':
        return const Color(0xFF7C3AED);
      case 'Piping Team':
        return const Color(0xFF0891B2);
      case 'Piping User':
        return const Color(0xFF06B6D4);
      case 'MarketingPerson':
        return const Color.fromARGB(255, 53, 63, 65);
      case 'CommercialPerson':
        return const Color.fromARGB(255, 42, 96, 105);
      case 'DCC':
        return const Color.fromARGB(255, 0, 150, 177);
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
    _loadUsers();
  }

  Future<void> _loadUsers() async {
    setState(() => loading = true);
    final resp = await http.get(
      Uri.parse('${ApiConfig.baseUrl}/auth/admin/users'),
      headers: {
        'Authorization': 'Bearer ${widget.jwt}',
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      },
    );
    if (resp.statusCode == 200) {
      setState(() {
        users = jsonDecode(resp.body);
        loading = false;
      });
    } else {
      setState(() => loading = false);
    }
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
    final resp = await http.put(
      Uri.parse('${ApiConfig.baseUrl}/auth/admin/users/$id'), // ✅ fixed
      headers: {
        'Authorization': 'Bearer ${widget.jwt}',
        'Content-Type': 'application/json',
      },
      body: jsonEncode({'fullName': fullName, 'role': role}),
    );
    if (resp.statusCode == 200) {
      _showToast('User updated', success: true);
      _loadUsers();
    } else {
      _showToast('Update failed', success: false);
    }
  }

  void _openEditDialog(Map user) {
    final nameCtrl = TextEditingController(text: user['fullName']);
    String selectedRole = user['role'];

    final roles = [
      'User',
      'Manager',
      'Admin',
      'HR',
      'Approver',
      'SeniorManager',
      'Traveladmin',
      'IT Team',
      'Analysis Team',
      'Analysis User',
      'Piping Team',
      'Piping User',
      'MarketingPerson',
      'CommercialPerson',
      'DCC',
    ];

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
                        onTap: () async {
                          await _updateUser(
                            user['id'],
                            nameCtrl.text,
                            selectedRole,
                          );
                          Navigator.pop(ctx);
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
                            final role = u['role'] ?? 'User';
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
