import 'dart:convert';
import 'package:centraliseapp/ApiConfig.dart';
import 'package:centraliseapp/role_options.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

class RegisterPage extends StatefulWidget {
  const RegisterPage({super.key});

  @override
  State<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage> {
  final _fullNameController = TextEditingController();
  final _emailController = TextEditingController();
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  final _empNumberController = TextEditingController(); // only the number part
  final _fieldNameController = TextEditingController();

  bool _isLoading = false;
  bool _showAppValidation = false;

  // ── Employee ID prefix list — easily extendable ────────────────────────────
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

  String _selectedPrefix = 'AG0000'; // default

  /// Full employee ID = prefix + number typed by user
  String get _fullEmployeeId {
    final num = _empNumberController.text.trim();
    return num.isEmpty ? _selectedPrefix : '$_selectedPrefix$num';
  }

  // ── Role list ──────────────────────────────────────────────────────────────
  List<String> roles = appRoleOptions;
  final Map<String, bool> _selectedApps = {
    'hiring': false,
    'travel': false,
    'plasma_phase2': false,
    'padeye': false,
    'emailcontacts': false,
    'developerdocs': false,
    'visitingcard': false,
    'itteam': false,
  };
  final Map<String, String?> _selectedAppRoles = {
    'hiring': null,
    'travel': null,
    'plasma_phase2': null,
    'padeye': null,
    'emailcontacts': null,
    'developerdocs': null,
    'visitingcard': null,
    'itteam': null,
  };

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

  bool get _hasSelectedApp => _selectedApps.values.any((selected) => selected);

  bool get _hasRoleForEverySelectedApp => _selectedApps.entries
      .where((entry) => entry.value)
      .every((entry) => (_selectedAppRoles[entry.key] ?? '').trim().isNotEmpty);

  bool get _isAppAccessValid => _hasSelectedApp && _hasRoleForEverySelectedApp;

  bool get _requiredFieldsFilled =>
      _emailController.text.trim().isNotEmpty &&
      _usernameController.text.trim().isNotEmpty &&
      _passwordController.text.isNotEmpty &&
      _confirmPasswordController.text.isNotEmpty;

  bool get _canRegister => !_isLoading && _requiredFieldsFilled && _isAppAccessValid;

  @override
  void initState() {
    super.initState();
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
          setState(() => roles = loaded.isEmpty ? appRoleOptions : loaded);
        }
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _fullNameController.dispose();
    _emailController.dispose();
    _usernameController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    _empNumberController.dispose();
    _fieldNameController.dispose();
    super.dispose();
  }

  // ── Register call ──────────────────────────────────────────────────────────
  Future<void> _register() async {
    // ── 1. Required field check ──────────────────────────────────────────
    if (_emailController.text.isEmpty ||
        _usernameController.text.isEmpty ||
        _passwordController.text.isEmpty ||
        _confirmPasswordController.text.isEmpty) {
      _showSnack("Please fill all required fields");
      return;
    }

    if (!_isAppAccessValid) {
      setState(() => _showAppValidation = true);
      _showSnack(
        !_hasSelectedApp
            ? "Please select at least one application to continue."
            : "Please select a role for every selected application.",
      );
      return;
    }

    // ── 2. Employee number blank warning (BEFORE setState loading) ────────
    if (_empNumberController.text.trim().isEmpty) {
      final confirm = await showDialog<bool>(
        context: context,
        builder: (_) => AlertDialog(
          backgroundColor: const Color(0xFF111327),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: const Row(
            children: [
              Icon(Icons.warning_amber_rounded, color: Color(0xFFF59E0B)),
              SizedBox(width: 10),
              Text(
                'No Employee Number?',
                style: TextStyle(color: Colors.white, fontSize: 16),
              ),
            ],
          ),
          content: Text(
            'You selected a prefix but left the number blank.\n\n'
            'If you\'re an existing employee, enter your full employee '
            'code to avoid duplicate accounts.',
            style: TextStyle(
              color: Colors.white.withOpacity(0.6),
              fontSize: 13.5,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text(
                'Go Back',
                style: TextStyle(color: Color(0xFF6C63FF)),
              ),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF4f46e5),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: () => Navigator.pop(context, true),
              child: const Text(
                'Continue Anyway',
                style: TextStyle(color: Colors.white),
              ),
            ),
          ],
        ),
      );
      if (confirm != true) return; // user pressed Go Back — stop here
    }

    // ── 3. Start loading AFTER all guards pass ────────────────────────────
    setState(() => _isLoading = true);

    final appAccessRequests = _selectedApps.entries
        .where((entry) => entry.value)
        .map((entry) {
          final app = _appDefinitions[entry.key]!;
          return {
            'appId': app.$1,
            'appKey': entry.key,
            'requestedRole': _selectedAppRoles[entry.key],
          };
        })
        .toList();

    final body = {
      'fullName': _fullNameController.text.trim(),
      'email': _emailController.text.trim(),
      'username': _usernameController.text.trim(),
      'password': _passwordController.text,
      'confirmPassword': _confirmPasswordController.text,
      'employeeId': _fullEmployeeId,
      'fieldName': _fieldNameController.text.trim(),
      'appAccessRequests': appAccessRequests,
    };

    try {
      final resp = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/auth/register'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode(body),
      );

      setState(() => _isLoading = false);

      if (resp.statusCode == 200) {
        _showSnack("Registered. Wait for admin approval.");
        Navigator.pop(context);
      } else {
        String msg = "Failed (${resp.statusCode})";
        try {
          final data = json.decode(resp.body);
          msg = data["error"] ?? msg;
        } catch (_) {}

        // ── Employee conflict → dialog with Go to Login button ────────────
        final isEmpConflict =
            msg.toLowerCase().contains('employee id') ||
            msg.toLowerCase().contains('employee code');

        if (isEmpConflict) {
          _showEmployeeConflictDialog(msg);
        } else {
          _showSnack(msg);
        }
      }
    } catch (e) {
      setState(() => _isLoading = false);
      _showSnack("Error: $e");
    }
  }

  void _showSnack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: const Color(0xFF2D1040),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        margin: const EdgeInsets.all(16),
      ),
    );
  }

  void _showEmployeeConflictDialog(String message) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: const Color(0xFF111327),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: Color(0xFFF59E0B)),
            SizedBox(width: 10),
            Flexible(
              child: Text(
                'Employee Account Found',
                style: TextStyle(color: Colors.white, fontSize: 16),
              ),
            ),
          ],
        ),
        content: Text(
          message,
          style: TextStyle(
            color: Colors.white.withOpacity(0.65),
            fontSize: 13.5,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(
              'Stay Here',
              style: TextStyle(color: Colors.white.withOpacity(0.4)),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF4f46e5),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: () {
              Navigator.pop(context); // close dialog
              Navigator.pop(context); // go back to login
            },
            child: const Text(
              'Go to Login',
              style: TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }

  // ── Build ──────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0D0F1A),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF0D0F1A), Color(0xFF1a1035)],
          ),
        ),
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(vertical: 32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 20),
                padding: const EdgeInsets.symmetric(
                  horizontal: 28,
                  vertical: 32,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.04),
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: Colors.white.withOpacity(0.09)),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.45),
                      blurRadius: 40,
                      offset: const Offset(0, 16),
                    ),
                    BoxShadow(
                      color: const Color(0xFF6C63FF).withOpacity(0.08),
                      blurRadius: 60,
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // ── Header ───────────────────────────────────────────
                    Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [Color(0xFF6C63FF), Color(0xFF3ECFFF)],
                            ),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(
                            Icons.person_add_rounded,
                            color: Colors.white,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Create Account',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 20,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.4,
                              ),
                            ),
                            Text(
                              'Register for workspace access',
                              style: TextStyle(
                                color: Colors.white.withOpacity(0.38),
                                fontSize: 12.5,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),

                    const SizedBox(height: 28),

                    // ── Basic fields ─────────────────────────────────────
                    _buildLabel('Full Name'),
                    const SizedBox(height: 6),
                    _buildTextField(
                      'Your full name',
                      _fullNameController,
                      icon: Icons.badge_outlined,
                    ),

                    const SizedBox(height: 14),
                    _buildLabel('Email *'),
                    const SizedBox(height: 6),
                    _buildTextField(
                      'you@company.com',
                      _emailController,
                      icon: Icons.email_outlined,
                      keyboardType: TextInputType.emailAddress,
                    ),

                    const SizedBox(height: 14),
                    _buildLabel('Username *'),
                    const SizedBox(height: 6),
                    _buildTextField(
                      'Choose a username',
                      _usernameController,
                      icon: Icons.alternate_email_rounded,
                    ),

                    // ── Employee ID — prefix dropdown + number input ──────
                    const SizedBox(height: 14),
                    _buildLabel('Employee ID'),
                    const SizedBox(height: 6),
                    _buildEmployeeIdField(),

                    const SizedBox(height: 14),
                    _buildLabel('Department'),
                    const SizedBox(height: 6),
                    _buildTextField(
                      'Your department',
                      _fieldNameController,
                      icon: Icons.business_outlined,
                    ),

                    // ── Role dropdown ────────────────────────────────────
                    const SizedBox(height: 14),
                    _buildLabel('Application Access *'),
                    const SizedBox(height: 6),
                    _buildAppAccessSelector(),

                    // ── Password fields ──────────────────────────────────
                    const SizedBox(height: 14),
                    _buildLabel('Password *'),
                    const SizedBox(height: 6),
                    _buildTextField(
                      'Create a password',
                      _passwordController,
                      icon: Icons.lock_outline_rounded,
                      obscure: true,
                    ),

                    const SizedBox(height: 14),
                    _buildLabel('Confirm Password *'),
                    const SizedBox(height: 6),
                    _buildTextField(
                      'Repeat your password',
                      _confirmPasswordController,
                      icon: Icons.lock_outline_rounded,
                      obscure: true,
                    ),

                    const SizedBox(height: 28),

                    // ── Submit button ────────────────────────────────────
                    GestureDetector(
                      onTap: _canRegister ? _register : () {
                        setState(() => _showAppValidation = true);
                        _register();
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 150),
                        padding: const EdgeInsets.symmetric(vertical: 15),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: !_canRegister
                                ? [
                                    const Color(0xFF4f46e5).withOpacity(0.5),
                                    const Color(0xFF3b82f6).withOpacity(0.5),
                                  ]
                                : [
                                    const Color(0xFF4f46e5),
                                    const Color(0xFF3b82f6),
                                  ],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.circular(12),
                          boxShadow: _isLoading
                              ? []
                              : [
                                  BoxShadow(
                                    color: const Color(
                                      0xFF4f46e5,
                                    ).withOpacity(0.4),
                                    blurRadius: 16,
                                    offset: const Offset(0, 6),
                                  ),
                                ],
                        ),
                        child: Center(
                          child: _isLoading
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    color: Colors.white,
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Text(
                                  'Create Account',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 15,
                                    letterSpacing: 0.3,
                                  ),
                                ),
                        ),
                      ),
                    ),

                    const SizedBox(height: 18),
                    Center(
                      child: TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: Text(
                          'Already have an account? Sign in',
                          style: TextStyle(
                            fontSize: 13,
                            color: const Color(0xFF6C63FF).withOpacity(0.85),
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ── Employee ID field: prefix dropdown + number text field ─────────────────
  Widget _buildEmployeeIdField() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.06),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.white.withOpacity(0.09)),
          ),
          child: Row(
            children: [
              // ── Prefix dropdown ──────────────────────────────────────
              Container(
                decoration: BoxDecoration(
                  color: const Color(0xFF6C63FF).withOpacity(0.12),
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(11),
                    bottomLeft: Radius.circular(11),
                  ),
                  border: Border(
                    right: BorderSide(color: Colors.white.withOpacity(0.09)),
                  ),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: _selectedPrefix,
                    dropdownColor: const Color(0xFF1a1035),
                    style: const TextStyle(
                      color: Color(0xFF9B8FFF),
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.3,
                    ),
                    icon: Icon(
                      Icons.expand_more_rounded,
                      color: Colors.white.withOpacity(0.35),
                      size: 16,
                    ),
                    isDense: true,
                    menuMaxHeight: 260,
                    items: _empPrefixes.map((prefix) {
                      return DropdownMenuItem<String>(
                        value: prefix,
                        child: Text(prefix),
                      );
                    }).toList(),
                    onChanged: (val) {
                      if (val != null) {
                        setState(() => _selectedPrefix = val);
                      }
                    },
                  ),
                ),
              ),

              // ── Number input ─────────────────────────────────────────
              Expanded(
                child: TextField(
                  controller: _empNumberController,
                  keyboardType: TextInputType.number,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w500,
                  ),
                  onChanged: (_) => setState(() {}), // refresh preview
                  cursorColor: const Color(0xFF6C63FF),
                  decoration: InputDecoration(
                    hintText: '1001',
                    hintStyle: TextStyle(
                      color: Colors.white.withOpacity(0.22),
                      fontSize: 14,
                    ),
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(
                      vertical: 15,
                      horizontal: 14,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),

        // ── Live preview ─────────────────────────────────────────────────
        const SizedBox(height: 6),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 200),
          child: _empNumberController.text.trim().isNotEmpty
              ? Row(
                  key: ValueKey(_fullEmployeeId),
                  children: [
                    Icon(
                      Icons.badge_rounded,
                      size: 12,
                      color: const Color(0xFF34D399).withOpacity(0.8),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      'Employee ID: $_fullEmployeeId',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: const Color(0xFF34D399).withOpacity(0.85),
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.3,
                      ),
                    ),
                  ],
                )
              : Row(
                  key: const ValueKey('hint'),
                  children: [
                    Icon(
                      Icons.info_outline_rounded,
                      size: 12,
                      color: Colors.white.withOpacity(0.25),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      'Select prefix, then enter your number (e.g. \u20071001)',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: Colors.white.withOpacity(0.28),
                      ),
                    ),
                  ],
                ),
        ),
      ],
    );
  }

  // ── Role dropdown ──────────────────────────────────────────────────────────
  Widget _buildAppAccessSelector() {
    return Column(
      children: [
        ..._appDefinitions.entries.map((entry) {
          final appKey = entry.key;
          final app = entry.value;
          final selected = _selectedApps[appKey] == true;
          final color = app.$4;
          return Container(
            margin: const EdgeInsets.only(bottom: 8),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.06),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: selected ? color.withOpacity(0.7) : Colors.white.withOpacity(0.09),
              ),
            ),
            child: Column(
              children: [
                CheckboxListTile(
                  value: selected,
                  onChanged: _isLoading
                      ? null
                      : (value) => setState(() {
                            _selectedApps[appKey] = value ?? false;
                            if (value != true) _selectedAppRoles[appKey] = null;
                          }),
                  title: Row(
                    children: [
                      Icon(app.$3, color: color, size: 18),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          app.$2,
                          style: const TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                  controlAffinity: ListTileControlAffinity.leading,
                  activeColor: color,
                  dense: true,
                ),
                if (selected)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                    child: DropdownButtonFormField<String>(
                      value: _selectedAppRoles[appKey],
                      dropdownColor: const Color(0xFF1a1035),
                      decoration: InputDecoration(
                        labelText: 'Requested Role *',
                        labelStyle: TextStyle(color: Colors.white.withOpacity(0.55), fontSize: 12),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide(color: Colors.white.withOpacity(0.14)),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide(color: color),
                        ),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      ),
                      style: const TextStyle(color: Colors.white, fontSize: 13.5),
                      items: roles
                          .map((role) => DropdownMenuItem(
                                value: role,
                                child: Text(role, style: const TextStyle(color: Colors.white)),
                              ))
                          .toList(),
                      onChanged: _isLoading ? null : (value) => setState(() => _selectedAppRoles[appKey] = value),
                    ),
                  ),
              ],
            ),
          );
        }),
        if (_showAppValidation && !_hasSelectedApp)
          _inlineValidation('Please select at least one application to continue.'),
        if (_showAppValidation && _hasSelectedApp && !_hasRoleForEverySelectedApp)
          _inlineValidation('Please select a role for every selected application.'),
      ],
    );
  }

  Widget _inlineValidation(String message) {
    return Padding(
      padding: const EdgeInsets.only(top: 2),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Text(
          message,
          style: const TextStyle(color: Color(0xFFFCA5A5), fontSize: 12, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }

  // ── Helpers ────────────────────────────────────────────────────────────────
  Widget _buildLabel(String text) {
    return Text(
      text,
      style: TextStyle(
        fontSize: 12.5,
        fontWeight: FontWeight.w600,
        color: Colors.white.withOpacity(0.55),
        letterSpacing: 0.2,
      ),
    );
  }

  Widget _buildTextField(
    String hint,
    TextEditingController controller, {
    IconData? icon,
    bool obscure = false,
    TextInputType? keyboardType,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.06),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withOpacity(0.09)),
      ),
      child: TextField(
        controller: controller,
        obscureText: obscure,
        keyboardType: keyboardType,
        onChanged: (_) => setState(() {}),
        style: const TextStyle(
          color: Colors.white,
          fontSize: 14.5,
          fontWeight: FontWeight.w500,
        ),
        cursorColor: const Color(0xFF6C63FF),
        decoration: InputDecoration(
          prefixIcon: icon != null
              ? Icon(icon, color: Colors.white.withOpacity(0.3), size: 18)
              : null,
          hintText: hint,
          hintStyle: TextStyle(
            color: Colors.white.withOpacity(0.22),
            fontSize: 14,
          ),
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(
            vertical: 15,
            horizontal: 14,
          ),
        ),
      ),
    );
  }
}
