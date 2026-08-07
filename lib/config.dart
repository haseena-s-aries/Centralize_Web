// lib/config.dart
import 'dart:convert';

Map<String, dynamic> decodeJwtPayload(String token) {
  final parts = token.split('.');
  if (parts.length != 3) {
    throw Exception('Invalid JWT');
  }
  final payload = parts[1];
  final normalized = base64Url.normalize(payload);
  final decoded = utf8.decode(base64Url.decode(normalized));
  return json.decode(decoded) as Map<String, dynamic>;
}

// ── NEW: replaces extractRoleFromJwt ──
List<String> extractEnabledApps(String token) {
  final payload = decodeJwtPayload(token);
  final raw = payload['enabled_apps'];
  if (raw is List) return raw.cast<String>();
  if (raw is String) {
    // Backend sends comma-separated: "hiring,travel,plasma_phase2"
    if (raw.isEmpty) return [];
    return raw.split(',').map((s) => s.trim()).toList();
  }
  return [];
}

// ── NEW: check if user is admin in centralized app ──
bool extractIsAdmin(String token) {
  final payload = decodeJwtPayload(token);
  final val = payload['is_admin'];
  if (val is bool) return val;
  if (val is String) return val.toLowerCase() == 'true';
  return false;
}
