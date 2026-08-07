// lib/admin_register_page.dart
import 'dart:convert';
import 'package:centraliseapp/ApiConfig.dart';
import 'package:centraliseapp/admin_users_page.dart' as AppConfig;
import 'package:centraliseapp/role_options.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'config.dart';

class AdminRegisterPage extends StatefulWidget {
  final String jwt;
  const AdminRegisterPage({super.key, required this.jwt});

  @override
  State<AdminRegisterPage> createState() => _AdminRegisterPageState();
}

class _AdminRegisterPageState extends State<AdminRegisterPage> {
  final _fullNameController = TextEditingController();
  final _emailController = TextEditingController();
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  final _fieldNameController = TextEditingController();

  bool _showPassword = false;
  bool _showConfirmPassword = false;
  bool _isLoading = false;
  final List<String> roles = appRoleOptions;

  // Role accent colors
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

  final Map<String, bool> _appAccess = {
    'hiring': false,
    'travel': false,
    'plasma_phase2': false,
    'padeye': false,
    'emailcontacts': false,
    'developerdocs': false,
    'visitingcard': false,
    'centraladmin': false, // NEW — tick this to give admin panel access
  };
  @override
  void dispose() {
    _fullNameController.dispose();
    _emailController.dispose();
    _usernameController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();

    _fieldNameController.dispose();
    super.dispose();
  }

  static const List<String> _empPrefixes = [
    'AG0000',
    'AES',
    'EC',
    'EP',
    'FC',
    'FL',
    'MV',
    'PC',
    'PT',
    'ST',
    'TC',
    'TR',
  ];

  String _selectedPrefix = 'AG0000';
  final _empNumberController = TextEditingController(); // number part only

  String get _fullEmployeeId {
    final num = _empNumberController.text.trim();
    return num.isEmpty ? _selectedPrefix : '$_selectedPrefix$num';
  }

  Future<void> _registerUserAsAdmin() async {
    final body = {
      'fullName': _fullNameController.text.trim(),
      'email': _emailController.text.trim(),
      'username': _usernameController.text.trim(),
      'password': _passwordController.text,
      'confirmPassword': _confirmPasswordController.text,
      'employeeId': _fullEmployeeId,
      'fieldName': _fieldNameController.text.trim(),
      // NEW: send list of enabled app keys instead of role
      'enabledApps': _appAccess.entries
          .where((e) => e.value)
          .map((e) => e.key)
          .toList(),
    };

    setState(() => _isLoading = true);

    try {
      final resp = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/auth/admin-register'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer ${widget.jwt}',
        },
        body: json.encode(body),
      );

      setState(() => _isLoading = false);

      if (resp.statusCode == 200) {
        _showToast('User created successfully', success: true);
        Navigator.pop(context);
      } else {
        String msg = 'Failed (${resp.statusCode})';
        try {
          msg = json.decode(resp.body)['error'] ?? msg;
        } catch (_) {}
        _showToast(msg, success: false);
      }
    } catch (e) {
      setState(() => _isLoading = false);
      _showToast('Error: $e', success: false);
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
          'Create User',
          style: TextStyle(
            color: Color(0xFF111827),
            fontWeight: FontWeight.w700,
            fontSize: 17,
            letterSpacing: -0.3,
          ),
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
                // Header card
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.2),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(
                          Icons.person_add_rounded,
                          color: Colors.white,
                          size: 24,
                        ),
                      ),
                      const SizedBox(width: 14),
                      const Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'New Account',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                              fontSize: 16,
                              letterSpacing: -0.3,
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'Fill in the details below',
                            style: TextStyle(
                              color: Colors.white70,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 24),

                // Section: Personal Info
                _SectionLabel(label: 'Personal Information'),
                const SizedBox(height: 12),
                _buildCard([
                  _Field(
                    controller: _fullNameController,
                    label: 'Full Name',
                    icon: Icons.badge_rounded,
                  ),
                  _Field(
                    controller: _emailController,
                    label: 'Email Address',
                    icon: Icons.email_rounded,
                    keyboardType: TextInputType.emailAddress,
                  ),
                  _Field(
                    controller: _usernameController,
                    label: 'Username',
                    icon: Icons.alternate_email_rounded,
                  ),
                ]),

                const SizedBox(height: 20),

                // Section: Employment
                // Section: Employment
                _SectionLabel(label: 'Employment Details'),
                const SizedBox(height: 12),
                _buildCard([
                  _EmployeeIdPickerField(
                    selectedPrefix: _selectedPrefix,
                    prefixes: _empPrefixes,
                    numberController: _empNumberController,
                    onPrefixChanged: (val) =>
                        setState(() => _selectedPrefix = val),
                    onNumberChanged: () => setState(() {}),
                  ),
                  _Field(
                    controller: _fieldNameController,
                    label: 'Department',
                    icon: Icons.business_rounded,
                    isLast: true,
                  ),
                ]),

                const SizedBox(height: 20),

                _SectionLabel(label: 'App Access'),
                const SizedBox(height: 12),
                _buildAppAccessSection(),

                // Section: Security
                _SectionLabel(label: 'Security'),
                const SizedBox(height: 12),
                _buildCard([
                  _Field(
                    controller: _passwordController,
                    label: 'Password',
                    icon: Icons.lock_rounded,
                    obscure: !_showPassword,
                    suffix: IconButton(
                      icon: Icon(
                        _showPassword
                            ? Icons.visibility_off_rounded
                            : Icons.visibility_rounded,
                        size: 18,
                        color: const Color(0xFF9CA3AF),
                      ),
                      onPressed: () =>
                          setState(() => _showPassword = !_showPassword),
                    ),
                  ),
                  _Field(
                    controller: _confirmPasswordController,
                    label: 'Confirm Password',
                    icon: Icons.lock_outline_rounded,
                    obscure: !_showConfirmPassword,
                    isLast: true,
                    suffix: IconButton(
                      icon: Icon(
                        _showConfirmPassword
                            ? Icons.visibility_off_rounded
                            : Icons.visibility_rounded,
                        size: 18,
                        color: const Color(0xFF9CA3AF),
                      ),
                      onPressed: () => setState(
                        () => _showConfirmPassword = !_showConfirmPassword,
                      ),
                    ),
                  ),
                ]),

                const SizedBox(height: 28),

                // Submit button
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: _isLoading
                      ? Container(
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)],
                            ),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Center(
                            child: SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                color: Colors.white,
                                strokeWidth: 2.5,
                              ),
                            ),
                          ),
                        )
                      : GestureDetector(
                          onTap: _registerUserAsAdmin,
                          child: Container(
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                              borderRadius: BorderRadius.circular(12),
                              boxShadow: [
                                BoxShadow(
                                  color: const Color(
                                    0xFF6366F1,
                                  ).withOpacity(0.35),
                                  blurRadius: 12,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                            ),
                            child: const Center(
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.person_add_rounded,
                                    color: Colors.white,
                                    size: 18,
                                  ),
                                  SizedBox(width: 8),
                                  Text(
                                    'Create User',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 15,
                                      letterSpacing: -0.2,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                ),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildAppAccessSection() {
    final appLabels = {
      'hiring': ('Hiring App', Icons.work_rounded, const Color(0xFF0EA5E9)),
      'travel': ('Travel App', Icons.flight_rounded, const Color(0xFF10B981)),
      'plasma_phase2': (
        'Plasma',
        Icons.calendar_month_rounded,
        const Color(0xFF16A34A),
      ),
      'padeye': (
        'Calculations',
        Icons.calculate_rounded,
        const Color(0xFFEC4899),
      ),
      'emailcontacts': (
        'Email Extraction',
        Icons.mark_email_read_rounded,
        const Color(0xFFF59E0B),
      ),
      'developerdocs': (
        'Developer Docs',
        Icons.description_rounded,
        const Color(0xFF7C6EF7),
      ),
      'visitingcard': (
        'VisitingCard',
        Icons.badge_rounded,
        const Color(0xFF14B8A6),
      ),
      'centraladmin': (
        'Admin Panel',
        Icons.admin_panel_settings_rounded,
        const Color(0xFF6366F1),
      ), // NEW
    };

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFEEF0F6)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: Text(
              'Select which apps this user can access',
              style: TextStyle(
                fontSize: 12,
                color: const Color(0xFF9CA3AF),
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          const Divider(height: 1, color: Color(0xFFF3F4F6)),
          ..._appAccess.entries.map((entry) {
            final info = appLabels[entry.key]!;
            final isLast = entry.key == _appAccess.keys.last;
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  child: CheckboxListTile(
                    value: entry.value,
                    onChanged: (v) =>
                        setState(() => _appAccess[entry.key] = v!),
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
                          child: Icon(info.$2, size: 14, color: info.$3),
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
                    contentPadding: const EdgeInsets.symmetric(horizontal: 6),
                    dense: true,
                  ),
                ),
                if (!isLast)
                  const Divider(
                    height: 1,
                    indent: 16,
                    color: Color(0xFFF3F4F6),
                  ),
              ],
            );
          }),
          const SizedBox(height: 6),
        ],
      ),
    );
  }

  Widget _buildCard(List<Widget> children) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFEEF0F6)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(children: children),
    );
  }
}

// ── Section label ─────────────────────────────────────────────────────────────
class _SectionLabel extends StatelessWidget {
  final String label;
  const _SectionLabel({required this.label});

  @override
  Widget build(BuildContext context) {
    return Text(
      label.toUpperCase(),
      style: const TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w700,
        color: Color(0xFF9CA3AF),
        letterSpacing: 1.0,
      ),
    );
  }
}

// ── Individual field row ──────────────────────────────────────────────────────
class _Field extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final IconData icon;
  final bool obscure;
  final bool isLast;
  final TextInputType keyboardType;
  final Widget? suffix;

  const _Field({
    required this.controller,
    required this.label,
    required this.icon,
    this.obscure = false,
    this.isLast = false,
    this.keyboardType = TextInputType.text,
    this.suffix,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: const Color(0xFFF0F0FE),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icon, size: 16, color: const Color(0xFF6366F1)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: controller,
                  obscureText: obscure,
                  keyboardType: keyboardType,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: Color(0xFF111827),
                  ),
                  decoration: InputDecoration(
                    labelText: label,
                    labelStyle: const TextStyle(
                      fontSize: 13,
                      color: Color(0xFF9CA3AF),
                      fontWeight: FontWeight.w500,
                    ),
                    border: InputBorder.none,
                    suffixIcon: suffix,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                ),
              ),
            ],
          ),
        ),
        if (!isLast)
          const Divider(height: 1, indent: 60, color: Color(0xFFF3F4F6)),
      ],
    );
  }
}

class _EmployeeIdPickerField extends StatelessWidget {
  final String selectedPrefix;
  final List<String> prefixes;
  final TextEditingController numberController;
  final ValueChanged<String> onPrefixChanged;
  final VoidCallback onNumberChanged;

  const _EmployeeIdPickerField({
    required this.selectedPrefix,
    required this.prefixes,
    required this.numberController,
    required this.onPrefixChanged,
    required this.onNumberChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Employee ID',
            style: TextStyle(
              color: Color(0xFF9CA3AF),
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          Container(
            decoration: BoxDecoration(
              color: const Color(0xFFF3F4F6),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFE5E7EB)),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    color: const Color(0xFF6366F1).withOpacity(0.08),
                    borderRadius: const BorderRadius.only(
                      topLeft: Radius.circular(9),
                      bottomLeft: Radius.circular(9),
                    ),
                    border: Border(
                      right: BorderSide(color: const Color(0xFFE5E7EB)),
                    ),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: selectedPrefix,
                      isDense: true,
                      style: const TextStyle(
                        color: Color(0xFF4338CA),
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                      icon: const Icon(Icons.expand_more_rounded, size: 16),
                      items: prefixes
                          .map(
                            (p) => DropdownMenuItem(value: p, child: Text(p)),
                          )
                          .toList(),
                      onChanged: (val) {
                        if (val != null) onPrefixChanged(val);
                      },
                    ),
                  ),
                ),
                Expanded(
                  child: TextField(
                    controller: numberController,
                    keyboardType: TextInputType.number,
                    onChanged: (_) => onNumberChanged(),
                    style: const TextStyle(fontSize: 14.5),
                    decoration: const InputDecoration(
                      hintText: '1001',
                      border: InputBorder.none,
                      contentPadding: EdgeInsets.symmetric(
                        vertical: 13,
                        horizontal: 12,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
