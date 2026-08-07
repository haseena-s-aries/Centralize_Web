import 'package:flutter/foundation.dart';

class AppUrls {
  static const bool isProd = kReleaseMode;

  static const String _plasmaPhase2Override = String.fromEnvironment(
    'PLASMA_PHASE2_URL',
  );

  static String get plasmaPhase2BaseUrl => _plasmaPhase2Override.isNotEmpty
      ? _plasmaPhase2Override
      : (isProd ? 'https://plasma.aries-engg.com' : 'http://localhost:5173');

  static String get visitingCardBaseUrl =>
      isProd ? 'https://vcard.aries-engg.com' : 'http://localhost:8000';

  static String get travelSsoBase =>
      isProd ? 'https://139.5.189.155:441' : 'http://localhost:5208';

  static String get hiringSsoBase =>
      isProd ? 'https://139.5.189.155:444' : 'http://:5208';
}
