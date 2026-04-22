// lib/forgot_flow_page.dart
import 'dart:convert';
import 'dart:ui';
import 'package:centraliseapp/ApiConfig.dart';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

class ForgotFlowPage extends StatefulWidget {
  final String? prefilledEmail;
  const ForgotFlowPage({super.key, this.prefilledEmail});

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
      WidgetsBinding.instance.addPostFrameCallback((_) => _sendOtp());
    }
    // If no prefilledEmail → user came directly via "Forgot password?"
    // Email field is empty, user types it and clicks Send OTP manually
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
        title: 'Network Error',
        message: e.toString(),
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
        title: 'Network Error',
        message: e.toString(),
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
          message: 'Password updated successfully. You can now log in.',
          success: true,
        );
        if (mounted) Navigator.pop(context); // go back to login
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
        title: 'Network Error',
        message: e.toString(),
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
