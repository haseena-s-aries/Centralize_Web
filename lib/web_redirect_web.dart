import 'dart:html' as html;

class WebRedirect {
  static void redirect(String url) {
    html.window.location.href = url;
  }
}
