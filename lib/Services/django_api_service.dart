import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:centraliseapp/ApiConfig.dart';
import 'session_service.dart';

class DjangoApiService {
  // ─── Auth header using stored JWT ───────────────────
  static Future<Map<String, String>> _headers() async {
    final token = await SessionService.getToken();
    return {
      'Content-Type': 'application/json',
      'Authorization': 'Bearer $token',
    };
  }

  // ─── GET /api/mails/ ─────────────────────────────────
  static Future<List<dynamic>> getMails() async {
    try {
      final response = await http.get(
        Uri.parse('${ApiConfig.djangoUrl}/api/mails/'),
        headers: await _headers(),
      );

      if (response.statusCode == 200) {
        final body = jsonDecode(response.body);
        return body['data'] as List<dynamic>;
      } else if (response.statusCode == 401) {
        throw Exception('Unauthorized — please login again');
      }
      throw Exception('Failed to load mails: ${response.statusCode}');
    } catch (e) {
      rethrow;
    }
  }

  // ─── GET /api/contacts/ ──────────────────────────────
  static Future<List<dynamic>> getContacts() async {
    try {
      final response = await http.get(
        Uri.parse('${ApiConfig.djangoUrl}/api/contacts/'),
        headers: await _headers(),
      );

      if (response.statusCode == 200) {
        final body = jsonDecode(response.body);
        return body['data'] as List<dynamic>;
      }
      throw Exception('Failed to load contacts: ${response.statusCode}');
    } catch (e) {
      rethrow;
    }
  }

  // ─── GET /api/combined/ ──────────────────────────────
  static Future<List<dynamic>> getCombinedContacts() async {
    try {
      final response = await http.get(
        Uri.parse('${ApiConfig.djangoUrl}/api/combined/'),
        headers: await _headers(),
      );

      if (response.statusCode == 200) {
        final body = jsonDecode(response.body);
        return body['data'] as List<dynamic>;
      }
      throw Exception('Failed to load combined: ${response.statusCode}');
    } catch (e) {
      rethrow;
    }
  }

  // ─── GET /api/me/ ────────────────────────────────────
  static Future<Map<String, dynamic>> getMe() async {
    try {
      final response = await http.get(
        Uri.parse('${ApiConfig.djangoUrl}/api/me/'),
        headers: await _headers(),
      );

      if (response.statusCode == 200) {
        return jsonDecode(response.body);
      }
      throw Exception('Failed to get user info');
    } catch (e) {
      rethrow;
    }
  }
}
