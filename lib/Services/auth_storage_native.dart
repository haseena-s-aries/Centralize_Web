import 'dart:async';

import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'auth_store.dart';

/// Android / iOS implementation backed by the platform keystore.
class PlatformAuthStore implements AuthStore {
  @override
  bool get usesCookies => false;

  static const _known = <String>[
    'centralised_remember_me',
    'centralised_email',
    'centralised_role',
    'centralised_apps',
    'centralised_device_id',
    'centralised_refresh_token',
    'centralised_pending_logout',
  ];

  final FlutterSecureStorage _secure;
  final Map<String, String> _cache = {};

  PlatformAuthStore([FlutterSecureStorage? secure])
    : _secure =
          secure ??
          const FlutterSecureStorage(
            aOptions: AndroidOptions(encryptedSharedPreferences: true),
            // Available after the first unlock so a restart/reboot with the
            // phone locked in a pocket does not look like a logout.
            iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock),
          );

  /// Loads everything into memory so reads can stay synchronous.
  @override
  Future<void> init() async {
    for (final k in _known) {
      final v = await _secure.read(key: k);
      if (v != null) _cache[k] = v;
    }
  }

  @override
  String? read(String key) => _cache[key];

  @override
  Future<void> write(String key, String value) async {
    _cache[key] = value;
    await _secure.write(key: key, value: value);
  }

  @override
  Future<void> delete(String key) async {
    _cache.remove(key);
    await _secure.delete(key: key);
  }

  /// No other tabs on native.
  @override
  Stream<String?> get onExternalChange => const Stream.empty();

  @override
  String get platform => switch (defaultTargetPlatform) {
    TargetPlatform.android => 'android',
    TargetPlatform.iOS => 'ios',
    _ => 'native',
  };
}
