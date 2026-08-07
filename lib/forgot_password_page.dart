// lib/forgot_flow_page.dart
import 'dart:convert';
import 'dart:ui';
import 'package:centraliseapp/ApiConfig.dart';
import 'package:centraliseapp/role_options.dart';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

class ForgotFlowPage extends StatefulWidget {
  final String? prefilledEmail;
  const ForgotFlowPage({
    super.key,
    this.prefilledEmail,
    this.isNewEmployee = false,
    this.otpAlreadySent = false,
  });
  final bool isNewEmployee;
  final bool otpAlreadySent;
  @override
  State<ForgotFlowPage> createState() => _ForgotFlowPageState();
}

class _ForgotFlowPageState extends State<ForgotFlowPage>
    with SingleTickerProviderStateMixin {
  final TextEditingController _emailCtrl = TextEditingController();
  final TextEditingController _otpCtrl = TextEditingController();
  final TextEditingController _newCtrl = TextEditingController();
  final TextEditingController _confirmCtrl = TextEditingController();

  bool _sending = false;
  bool _verifying = false;
  bool _resetting = false;

  bool _otpSent = false;
  bool _otpVerified = false;

  String _email = '';
  List<String> _roles = appRoleOptions;

  late final AnimationController _animController;
  late final Animation<double> _scaleAnim;

  @override
  void initState() {
    super.initState();

    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 450),
    );
    _scaleAnim = CurvedAnimation(
      parent: _animController,
      curve: Curves.easeOutBack,
    );
    _animController.forward();

    // ── If email prefilled (coming from login flow) ──────────────────────
    // Prefill the field and auto-send OTP after first frame
    // Do NOT set _otpSent = true manually — wait for server confirmation
    if (widget.prefilledEmail != null && widget.prefilledEmail!.isNotEmpty) {
      _email = widget.prefilledEmail!;
      _emailCtrl.text = widget.prefilledEmail!;
      if (widget.otpAlreadySent) {
        _otpSent = true;
      } else {
        WidgetsBinding.instance.addPostFrameCallback((_) => _sendOtp());
      }
    }
    _loadRoles();
    // If no prefilledEmail → user came directly via "Forgot password?"
    // Email field is empty, user types it and clicks Send OTP manually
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
    _animController.dispose();
    _emailCtrl.dispose();
    _otpCtrl.dispose();
    _newCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  void _showAppAccessRequestDialog(String email) {
    final Map<String, bool> appAccess = {
      'hiring': false,
      'travel': false,
      'plasma_phase2': false,
      'padeye': false,
      'emailcontacts': false,
      'developerdocs': false,
      'visitingcard': false,
      'itteam': false,
    };
    final Map<String, String?> appRoles = {
      for (final key in appAccess.keys) key: null,
    };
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
      'itteam': ('IT Team', Icons.computer_rounded, Color(0xFF0891B2)),
    };
    String? validationMessage;

    Future<void> submitSelected(
      BuildContext dialogContext,
      StateSetter setDialogState,
    ) async {
      final selectedApps = appAccess.entries
          .where((entry) => entry.value)
          .map((entry) => entry.key)
          .toList();
      if (selectedApps.isEmpty) {
        setDialogState(() {
          validationMessage =
              'Please select at least one application to continue.';
        });
        return;
      }
      if (selectedApps.any(
        (appKey) => (appRoles[appKey] ?? '').trim().isEmpty,
      )) {
        setDialogState(() {
          validationMessage =
              'Please select a role for every selected application.';
        });
        return;
      }
      Navigator.pop(dialogContext);
      await _submitAppRequest(email, appAccess, appRoles, appIds);
    }

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final viewportHeight = MediaQuery.of(ctx).size.height;
          final dialogHeight =
              (viewportHeight - 48).clamp(420.0, 620.0).toDouble();

          return Dialog(
            backgroundColor: Colors.transparent,
            child: Container(
              width: 460,
              height: dialogHeight,
              constraints: const BoxConstraints(maxWidth: 460),
              padding: const EdgeInsets.all(28),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.15),
                    blurRadius: 40,
                    offset: const Offset(0, 16),
                  ),
                ],
              ),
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
                    const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Request App Access',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF111827),
                          ),
                        ),
                        Text(
                          'Select the apps you need',
                          style: TextStyle(
                            fontSize: 12,
                            color: Color(0xFF9CA3AF),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                // Info box
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF6366F1).withOpacity(0.07),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: const Color(0xFF6366F1).withOpacity(0.2),
                    ),
                  ),
                  child: const Row(
                    children: [
                      Icon(
                        Icons.info_outline_rounded,
                        size: 15,
                        color: Color(0xFF6366F1),
                      ),
                      SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Your request will be reviewed by an admin. You can only access apps once approved.',
                          style: TextStyle(
                            fontSize: 12,
                            color: Color(0xFF4B5563),
                            height: 1.45,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                // Checkboxes
                Expanded(
                  child: SingleChildScrollView(
                    child: Container(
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
                                onChanged: (v) => setDialogState(() {
                                  validationMessage = null;
                                  appAccess[entry.key] = v!;
                                  if (!v) appRoles[entry.key] = null;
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
                                      child: Icon(
                                        info.$2,
                                        size: 13,
                                        color: info.$3,
                                      ),
                                    ),
                                    const SizedBox(width: 9),
                                    Expanded(
                                      child: Text(
                                        info.$1,
                                        style: const TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w500,
                                          color: Color(0xFF111827),
                                        ),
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
                              if (entry.value)
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    16,
                                    0,
                                    16,
                                    12,
                                  ),
                                  child: DropdownButtonFormField<String>(
                                    value: appRoles[entry.key],
                                    decoration: InputDecoration(
                                      labelText: 'Requested Role *',
                                      isDense: true,
                                      border: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      contentPadding:
                                          const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 10,
                                      ),
                                    ),
                                    items: _roles
                                        .map(
                                          (role) => DropdownMenuItem(
                                            value: role,
                                            child: Text(role),
                                          ),
                                        )
                                        .toList(),
                                    onChanged: (role) => setDialogState(() {
                                      validationMessage = null;
                                      appRoles[entry.key] = role;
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
                  ),
                ),
                const SizedBox(height: 20),
                if (validationMessage != null) ...[
                  Text(
                    validationMessage!,
                    style: const TextStyle(
                      color: Color(0xFFEF4444),
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
                // Buttons
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 46,
                        child: ElevatedButton.icon(
                          onPressed: () => submitSelected(ctx, setDialogState),
                          icon: const Icon(Icons.send_rounded, size: 15),
                          label: const Text(
                            'Submit Request',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13.5,
                            ),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF6366F1),
                            foregroundColor: Colors.white,
                            elevation: 6,
                            shadowColor:
                                const Color(0xFF6366F1).withOpacity(0.35),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(11),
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
          );
        },
      ),
    );
  }

  Future<void> _submitAppRequest(
    String email,
    Map<String, bool> appAccess,
    Map<String, String?> appRoles,
    Map<String, int> appIds,
  ) async {
    final selectedApps = appAccess.entries
        .where((e) => e.value)
        .map((e) => e.key)
        .toList();

    if (selectedApps.isEmpty) {
      await _showGlassMessage(
        title: 'Select App',
        message: 'Please select at least one application to continue.',
        success: false,
      );
      _showAppAccessRequestDialog(email);
      return;
    }

    if (selectedApps.any((appKey) => (appRoles[appKey] ?? '').trim().isEmpty)) {
      await _showGlassMessage(
        title: 'Select Role',
        message: 'Please select a role for every selected application.',
        success: false,
      );
      _showAppAccessRequestDialog(email);
      return;
    }

    final appAccessRequests = selectedApps
        .map((appKey) => {
              'appId': appIds[appKey],
              'appKey': appKey,
              'requestedRole': appRoles[appKey],
            })
        .toList();

    try {
      final resp = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/auth/request-apps'),
        headers: const {'Content-Type': 'application/json'},
        body: json.encode({'email': email, 'appAccessRequests': appAccessRequests}),
      );

      if (resp.statusCode != 200) {
        String msg = 'Failed to submit app request.';
        try {
          final body = json.decode(resp.body);
          msg = body['error'] ?? body['message'] ?? msg;
        } catch (_) {}
        await _showGlassMessage(title: 'Request Failed', message: msg, success: false);
        _showAppAccessRequestDialog(email);
        return;
      }
    } catch (e) {
      await _showGlassMessage(
        title: 'Connection Error',
        message: 'Unable to submit the request. Please check your connection and try again.',
        success: false,
      );
      _showAppAccessRequestDialog(email);
      return;
    }

    await _showGlassMessage(
      title: 'Request Submitted',
      message: 'Your app access request is waiting for admin approval.',
      success: true,
    );
    _showSuccessAndGoToLogin();
  }

  void _showSuccessAndGoToLogin() {
    // Navigate back to login — replace with however your app goes to login
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  // ── Helpers: Glass Dialog ──────────────────────────────────────────────
  Future<void> _showGlassMessage({
    required String title,
    required String message,
    bool success = true,
  }) {
    return showDialog(
      context: context,
      barrierDismissible: true,
      builder: (ctx) {
        return BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
          child: Dialog(
            backgroundColor: Colors.white.withOpacity(0.14),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    success ? Icons.check_circle_outline : Icons.error_outline,
                    size: 56,
                    color: success ? Colors.greenAccent : Colors.redAccent,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    message,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white70),
                  ),
                  const SizedBox(height: 14),
                  ElevatedButton(
                    onPressed: () => Navigator.pop(ctx),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.white.withOpacity(0.22),
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 10,
                      ),
                      child: Text(
                        'OK',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  // ── API: Send OTP ──────────────────────────────────────────────────────
  // Called both manually (direct forgot-password) and auto (prefilled email)
  // Backend handles:
  //   - User exists → send OTP
  //   - User not in DB but email in EmployeeMaster → auto-create User + send OTP
  //   - Unknown email → silent OK
  Future<void> _sendOtp() async {
    final email = _emailCtrl.text.trim();
    if (email.isEmpty) {
      await _showGlassMessage(
        title: 'Validation',
        message: 'Please enter your email.',
        success: false,
      );
      return;
    }

    setState(() {
      _sending = true;
      _email = email;
    });

    try {
      final resp = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/auth/forgot-password'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({'email': email}),
      );

      setState(() => _sending = false);

      if (resp.statusCode == 200) {
        // OTP sent (or silently skipped for unknown email — same 200)
        setState(() => _otpSent = true);
        await _showGlassMessage(
          title: 'OTP Sent',
          message: 'Check your email for the OTP.',
          success: true,
        );
      } else {
        // e.g. 400 "An OTP was recently sent. Please wait."
        String msg = 'Failed: ${resp.statusCode}';
        try {
          final body = json.decode(resp.body);
          msg = body['error'] ?? body['message'] ?? msg;
        } catch (_) {}

        // Even on resend-guard error, still move to OTP input
        // (OTP was already sent earlier — user just needs to enter it)
        if (resp.statusCode == 400 && msg.contains('recently sent')) {
          setState(() => _otpSent = true);
          await _showGlassMessage(
            title: 'OTP Already Sent',
            message:
                'An OTP was already sent to your email. Please check your inbox.',
            success: true,
          );
        } else {
          await _showGlassMessage(title: 'Error', message: msg, success: false);
        }
      }
    } catch (e) {
      setState(() => _sending = false);
      await _showGlassMessage(
        title: 'Connection Error',
        message: 'Unable to send OTP. Please check your connection and try again.',
        success: false,
      );
    }
  }

  // ── API: Verify OTP ────────────────────────────────────────────────────
  Future<void> _verifyOtp() async {
    final otp = _otpCtrl.text.trim();
    if (otp.isEmpty) {
      await _showGlassMessage(
        title: 'Validation',
        message: 'Please enter the OTP.',
        success: false,
      );
      return;
    }

    setState(() => _verifying = true);

    try {
      final resp = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/auth/verify-otp'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({'email': _email, 'otp': otp}),
      );

      setState(() => _verifying = false);

      if (resp.statusCode == 200) {
        setState(() => _otpVerified = true);
        await _showGlassMessage(
          title: 'Verified',
          message: 'OTP verified. Now set a new password.',
          success: true,
        );
      } else {
        String msg = 'Failed: ${resp.statusCode}';
        try {
          final body = json.decode(resp.body);
          msg = body['error'] ?? body['message'] ?? msg;
        } catch (_) {}
        await _showGlassMessage(
          title: 'OTP Failed',
          message: msg,
          success: false,
        );
      }
    } catch (e) {
      setState(() => _verifying = false);
      await _showGlassMessage(
        title: 'Connection Error',
        message: 'Unable to verify OTP. Please check your connection and try again.',
        success: false,
      );
    }
  }

  // ── API: Reset Password ────────────────────────────────────────────────
  Future<void> _resetPassword() async {
    final newP = _newCtrl.text;
    final confirmP = _confirmCtrl.text;

    if (newP.isEmpty || confirmP.isEmpty) {
      await _showGlassMessage(
        title: 'Validation',
        message: 'Please fill both password fields.',
        success: false,
      );
      return;
    }
    if (newP != confirmP) {
      await _showGlassMessage(
        title: 'Validation',
        message: 'Passwords do not match.',
        success: false,
      );
      return;
    }

    setState(() => _resetting = true);

    try {
      final resp = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/auth/reset-password'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          'email': _email,
          'otp': _otpCtrl.text.trim(),
          'newPassword': newP,
          'confirmPassword': confirmP,
        }),
      );

      setState(() => _resetting = false);

      if (resp.statusCode == 200) {
        setState(() {
          _otpSent = false;
          _otpVerified = false;
          _emailCtrl.clear();
          _otpCtrl.clear();
          _newCtrl.clear();
          _confirmCtrl.clear();
        });
        await _showGlassMessage(
          title: 'Success',
          message: 'Password updated successfully.',
          success: true,
        );
        if (!mounted) return;
        if (widget.isNewEmployee) {
          _showAppAccessRequestDialog(_email);
        } else {
          Navigator.pop(context);
        }
      } else {
        String msg = 'Failed: ${resp.statusCode}';
        try {
          final body = json.decode(resp.body);
          msg = body['error'] ?? body['message'] ?? msg;
        } catch (_) {}
        await _showGlassMessage(
          title: 'Reset Failed',
          message: msg,
          success: false,
        );
      }
    } catch (e) {
      setState(() => _resetting = false);
      await _showGlassMessage(
        title: 'Connection Error',
        message: 'Unable to reset password. Please check your connection and try again.',
        success: false,
      );
    }
  }

  // ── UI Helpers ─────────────────────────────────────────────────────────
  InputDecoration _inputDecoration(String label, {IconData? icon}) {
    return InputDecoration(
      prefixIcon: icon != null ? Icon(icon, color: Colors.white70) : null,
      labelText: label,
      labelStyle: const TextStyle(color: Colors.white70),
      filled: true,
      fillColor: Colors.white.withOpacity(0.06),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: Colors.white.withOpacity(0.12)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: Colors.white.withOpacity(0.26)),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
    );
  }

  Widget _glassCard({required Widget child}) {
    return ScaleTransition(
      scale: _scaleAnim,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
        child: Container(
          width: 420,
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.12),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.white.withOpacity(0.14)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.22),
                blurRadius: 18,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: child,
        ),
      ),
    );
  }

  Widget _primaryButton({
    required String label,
    required VoidCallback onTap,
    bool enabled = true,
  }) {
    return SizedBox(
      width: double.infinity,
      height: 52,
      child: ElevatedButton(
        onPressed: enabled ? onTap : null,
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.white.withOpacity(0.20),
          foregroundColor: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        child: Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
      ),
    );
  }

  Widget _loadingSpinner() {
    return const SizedBox(
      height: 52,
      child: Center(child: CircularProgressIndicator(color: Colors.white)),
    );
  }

  // ── Build ──────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFF00E1D6), Color(0xFF0084FF)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: Center(
          child: _glassCard(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Reset your password',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Enter your email and follow the steps',
                  style: TextStyle(color: Colors.white70),
                ),
                const SizedBox(height: 18),

                // ── STEP 1: Email + Send OTP ─────────────────────────────
                if (!_otpSent) ...[
                  TextField(
                    controller: _emailCtrl,
                    keyboardType: TextInputType.emailAddress,
                    style: const TextStyle(color: Colors.white),
                    // Read-only if prefilled from login flow
                    readOnly:
                        widget.prefilledEmail != null &&
                        widget.prefilledEmail!.isNotEmpty,
                    decoration: _inputDecoration('Email', icon: Icons.email),
                  ),
                  const SizedBox(height: 14),
                  _sending
                      ? _loadingSpinner()
                      : _primaryButton(label: 'Send OTP', onTap: _sendOtp),
                ],

                // ── STEP 2: OTP input ────────────────────────────────────
                if (_otpSent && !_otpVerified) ...[
                  // Show which email OTP was sent to
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    margin: const EdgeInsets.only(bottom: 12),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.08),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.white.withOpacity(0.15)),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.email_outlined,
                          color: Colors.white70,
                          size: 15,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'OTP sent to: $_email',
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 12.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  TextField(
                    controller: _otpCtrl,
                    keyboardType: TextInputType.number,
                    style: const TextStyle(color: Colors.white),
                    decoration: _inputDecoration(
                      'Enter OTP',
                      icon: Icons.lock_outline,
                    ),
                  ),
                  const SizedBox(height: 12),
                  _verifying
                      ? _loadingSpinner()
                      : _primaryButton(label: 'Verify OTP', onTap: _verifyOtp),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      TextButton(
                        onPressed: _sending ? null : _sendOtp,
                        child: const Text(
                          'Resend OTP',
                          style: TextStyle(color: Colors.white70),
                        ),
                      ),
                      const SizedBox(width: 12),
                      TextButton(
                        onPressed: () => setState(() {
                          _otpSent = false;
                          _otpVerified = false;
                          _otpCtrl.clear();
                        }),
                        child: const Text(
                          'Cancel',
                          style: TextStyle(color: Colors.white70),
                        ),
                      ),
                    ],
                  ),
                ],

                // ── STEP 3: Set new password ─────────────────────────────
                if (_otpVerified) ...[
                  TextField(
                    controller: _newCtrl,
                    obscureText: true,
                    style: const TextStyle(color: Colors.white),
                    decoration: _inputDecoration(
                      'New password',
                      icon: Icons.key,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _confirmCtrl,
                    obscureText: true,
                    style: const TextStyle(color: Colors.white),
                    decoration: _inputDecoration(
                      'Confirm password',
                      icon: Icons.key,
                    ),
                  ),
                  const SizedBox(height: 12),
                  _resetting
                      ? _loadingSpinner()
                      : _primaryButton(
                          label: 'Set password',
                          onTap: _resetPassword,
                        ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: () => setState(() {
                      _otpSent = false;
                      _otpVerified = false;
                      _otpCtrl.clear();
                      _newCtrl.clear();
                      _confirmCtrl.clear();
                    }),
                    child: const Text(
                      'Start over',
                      style: TextStyle(color: Colors.white70),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
