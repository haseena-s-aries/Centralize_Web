// Records verified foreground use of the Centralised App only.
// A second counts when the tab is visible, the window is focused and there was
// user input in the last minute. Idle/background time and time spent inside
// external applications are never recorded. Failures are silent and never
// affect the session or the UI.
import 'dart:async';
import 'dart:convert';
import 'dart:html' as html;
import 'package:centraliseapp/ApiConfig.dart';
import 'package:http/http.dart' as http;

class ActivityTracker {
  final String Function() jwt;
  ActivityTracker(this.jwt);

  static const _tick = Duration(seconds: 5);
  static const _flushEvery = 30; // seconds of foreground time per report
  static const _idleLimit = Duration(seconds: 60);

  Timer? _timer;
  DateTime _lastInput = DateTime.now();
  String _module = 'dashboard';
  int _pending = 0;
  bool _started = false;
  bool _focused = true;
  final List<StreamSubscription> _subs = [];

  void start(String module) {
    _module = module;
    if (_started) return;
    _started = true;
    void touch(html.Event _) => _lastInput = DateTime.now();
    for (final s in [html.document.onMouseMove, html.document.onKeyDown, html.document.onTouchStart, html.document.onClick, html.window.onScroll]) {
      _subs.add(s.listen(touch));
    }
    _subs.add(html.document.onVisibilityChange.listen((_) { if (!_visible) _flush(); }));
    _subs.add(html.window.onFocus.listen((_) { _focused = true; _lastInput = DateTime.now(); }));
    _subs.add(html.window.onBlur.listen((_) { _focused = false; _flush(); }));
    _timer = Timer.periodic(_tick, (_) => _onTick());
    _send('visit', module, null);
  }

  bool get _visible => html.document.visibilityState == 'visible' && (html.document.documentElement != null) && _focused;

  void setModule(String module) {
    if (module == _module) return;
    _flush();
    _module = module;
    _send('visit', module, null);
  }

  void _onTick() {
    if (!_visible) return;
    if (DateTime.now().difference(_lastInput) > _idleLimit) return;
    _pending += _tick.inSeconds;
    if (_pending >= _flushEvery) _flush();
  }

  void _flush() {
    if (_pending <= 0) return;
    final s = _pending > 60 ? 60 : _pending;
    _pending = 0;
    _send('foreground', _module, s);
  }

  Future<void> _send(String kind, String module, int? seconds) async {
    final token = jwt();
    if (token.isEmpty) return;
    try {
      await http.post(
        Uri.parse('${ApiConfig.baseUrl}/user-activity/event'),
        headers: {'Authorization': 'Bearer $token', 'Content-Type': 'application/json'},
        body: json.encode({'kind': kind, 'module': module, if (seconds != null) 'seconds': seconds}),
      );
    } catch (_) {/* best effort */}
  }

  /// Asks the server to authorise (and record) a launch of an external app.
  /// Returns false only when the server explicitly refuses (403); network
  /// problems never block a launch.
  Future<bool> authorizeLaunch(String appKey) async {
    try {
      final r = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/user-activity/launch'),
        headers: {'Authorization': 'Bearer ${jwt()}', 'Content-Type': 'application/json'},
        body: json.encode({'appKey': appKey}),
      );
      return r.statusCode != 403;
    } catch (_) {
      return true;
    }
  }

  void dispose() {
    _flush();
    _timer?.cancel();
    for (final s in _subs) { s.cancel(); }
    _subs.clear();
    _started = false;
  }
}
