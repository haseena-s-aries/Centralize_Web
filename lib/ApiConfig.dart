import 'dart:html' as html;

class ApiConfig {
  static bool get isProd {
    final host = html.window.location.hostname;
    return host != 'localhost' && host != '127.0.0.1';
  }

  static String get baseUrl {
    return isProd
        ? 'https://oneapps-api.aries-engg.com:443' // 🔥 PRODUCTION
        : 'https://localhost:7069'; // 🧪 LOCAL
  }

  static String get djangoUrl {
    return isProd
        ? 'https://mailextraction.aries-engg.com'
        : 'http://localhost:8000';
  }

  // Flutter Web URL (for redirect)
  static String get plasmaUrl {
    return isProd ? 'https://139.5.189.155:448' : 'https://localhost:7261';
  }

  static String get padeyeUrl =>
      isProd ? 'http://139.5.189.155:9090' : 'http://localhost:8000';
}
