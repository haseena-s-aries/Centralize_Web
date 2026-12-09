// Design tokens + small helpers shared by the dashboard widgets.
import 'dart:convert';
import 'package:flutter/material.dart';

final themeNotifier = ValueNotifier<ThemeMode>(ThemeMode.light);

String formatPersonName(String value) {
  final base = value.trim().split('@').first;
  final words = base
      .split(RegExp(r'[._\-\s]+'))
      .where((part) => part.trim().isNotEmpty)
      .toList();
  if (words.isEmpty) return 'User';
  return words
      .map((w) => w[0].toUpperCase() + w.substring(1).toLowerCase())
      .join(' ');
}

// ── Design Tokens ─────────────────────────────────────────────────────────────
// Kept source-compatible with the previous AppTheme (other pages use it).
class AppTheme {
  final bool isDark;
  const AppTheme(this.isDark);

  Color get bg => isDark ? const Color(0xFF0D0F1A) : const Color(0xFFF5F6FC);
  Color get bgCard =>
      isDark ? const Color(0xFF13162A) : const Color(0xFFFFFFFF);
  Color get bgSurface =>
      isDark ? const Color(0xFF181C35) : const Color(0xFFF1F2FA);
  Color get bgElevated =>
      isDark ? const Color(0xFF1E2340) : const Color(0xFFE8EAF7);
  Color get border =>
      isDark ? const Color(0xFF252A4A) : const Color(0xFFE3E5F3);
  Color get borderLight =>
      isDark ? const Color(0xFF2E3559) : const Color(0xFFD3D6EC);
  Color get textPri =>
      isDark ? const Color(0xFFFFFFFF) : const Color(0xFF0D0F1A);
  Color get textSec =>
      isDark ? const Color(0xFFC3C9FF) : const Color(0xFF2B3158);
  Color get textMuted =>
      isDark ? const Color(0xFF8B93BE) : const Color(0xFF5B6391);

  /// Soft indigo wash used for active / hover states.
  Color get accentSoft => AppTheme.accent1.withOpacity(isDark ? 0.18 : 0.10);
  Color get shadow => Colors.black.withOpacity(isDark ? 0.35 : 0.06);

  static const accent1 = Color(0xFF6C63FF);
  static const accent2 = Color(0xFF3ECFFF);
  static const accentText = Color(0xFF4F46E5);
  static const sidebarW = 256.0;
  static const sidebarCollapsedW = 76.0;

  Color get accentFg => isDark ? const Color(0xFFA5A0FF) : accentText;
}

/// Identity details read from the access token (display only — never used to
/// grant anything; the API decides what the caller may do).
class DashClaims {
  final String name;
  final String employeeCode;
  final String email;

  const DashClaims({
    required this.name,
    required this.employeeCode,
    required this.email,
  });

  factory DashClaims.fromJwt(String jwt, String fallbackEmail) {
    String name = '', code = '', email = fallbackEmail;
    try {
      final parts = jwt.split('.');
      if (parts.length == 3) {
        final p =
            json.decode(
                  utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
                )
                as Map<String, dynamic>;
        name = (p['name'] ?? '').toString().trim();
        final username = (p['username'] ?? '').toString().trim();
        // Only show a code when it looks like one (not an e-mail style username).
        if (username.isNotEmpty && !username.contains('@')) code = username;
        final e = (p['email'] ?? '').toString().trim();
        if (e.isNotEmpty) email = e;
      }
    } catch (_) {}
    if (name.isEmpty) name = formatPersonName(fallbackEmail);
    return DashClaims(name: name, employeeCode: code, email: email);
  }

  String get firstName => name.split(' ').first;

  String get initials {
    final parts = name.split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.length >= 2) return (parts[0][0] + parts[1][0]).toUpperCase();
    return parts.isEmpty ? '?' : parts[0][0].toUpperCase();
  }
}

String greetingFor(DateTime now) {
  final h = now.hour;
  if (h < 12) return 'Good morning';
  if (h < 17) return 'Good afternoon';
  return 'Good evening';
}
