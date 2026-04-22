// lib/config.dart
import 'dart:convert';

// const String authBaseUrl = 'https://localhost:7069';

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

String extractRoleFromJwt(String token) {
  final payload = decodeJwtPayload(token);

  // backend sets "role" in claims
  final role =
      payload['role'] ??
      payload['Role'] ??
      payload['http://schemas.microsoft.com/ws/2008/06/identity/claims/role'];

  return (role ?? '').toString();
}
