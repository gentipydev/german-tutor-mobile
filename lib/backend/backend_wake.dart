import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;

import '../config/env.dart';

/// Wakes the backend before the learner needs it.
///
/// On Render's free plan the backend sleeps after 15 minutes without a
/// request and takes about a minute to wake. The first request the learner
/// waits for (`GET /v1/me`) comes after the carousel, the sign-in and the
/// welcome, so one quiet `GET /health` when the app opens, and again when
/// it comes back to the foreground, has the backend awake by then. Nothing
/// waits for the answer, nothing shows, a failure is only logged.
class BackendWake with WidgetsBindingObserver {
  BackendWake({
    http.Client? client,
    this._baseUrl,
    DateTime Function()? now,
    this.timeout = const Duration(seconds: 90),
    this.rest = const Duration(minutes: 5),
  }) : _client = client ?? http.Client(),
       _now = now ?? DateTime.now;

  final http.Client _client;

  /// The backend's HTTP base URL; null uses [Env.backendHttpUrl].
  final String? _baseUrl;
  final DateTime Function() _now;

  /// How long a ping may wait: a sleeping backend holds it while it wakes.
  final Duration timeout;

  /// How long after a ping coming back to the app sends none: a short trip
  /// away (the Google sign-in sheet, a glance at another app) finds the
  /// backend still awake.
  final Duration rest;

  DateTime? _sent;
  bool _inFlight = false;
  Future<void>? _ping;

  /// The ping on its way, if one is: a call to the backend may wait for it
  /// rather than fail while the backend wakes (lib/data/api_client.dart).
  Future<void>? get waking => _inFlight ? _ping : null;

  /// Where the ping goes: the backend's `/health`, which needs no sign-in.
  Uri get healthUrl {
    final base = (_baseUrl ?? Env.backendHttpUrl.toString()).replaceFirst(
      RegExp(r'/+$'),
      '',
    );
    return Uri.parse('$base/health');
  }

  /// Pings now and again each time the app comes back to the foreground.
  /// Call once, in `main`, after `Env.load`.
  void start() {
    WidgetsBinding.instance.addObserver(this);
    unawaited(ping());
  }

  void stop() => WidgetsBinding.instance.removeObserver(this);

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    final sent = _sent;
    if (sent != null && _now().difference(sent) < rest) return;
    unawaited(ping());
  }

  /// One `GET /health`, unless one is still on its way. Never throws.
  Future<void> ping() {
    // One waits already: this one doesn't (a call waits on [waking]).
    if (_inFlight) return Future.value();
    _inFlight = true;
    _sent = _now();
    return _ping = () async {
      try {
        await _client.get(healthUrl).timeout(timeout);
      } catch (e) {
        debugPrint('BackendWake: $healthUrl: $e');
      } finally {
        _inFlight = false;
      }
    }();
  }
}
