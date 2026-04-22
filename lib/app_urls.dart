import 'package:flutter/foundation.dart';

class AppUrls {
  static const bool isProd = kReleaseMode;

  static const String plasmaBaseUrl = 'https://139.5.189.155:447';

  static String get travelSsoBase =>
      isProd ? 'https://139.5.189.155:441' : 'http://localhost:5208';

  static String get hiringSsoBase =>
      isProd ? 'https://139.5.189.155:444' : 'http://:5208';
}
