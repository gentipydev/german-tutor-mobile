import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:sensors_plus/sensors_plus.dart';

import 'tutor_look.dart';

/// Feeds device tilt into a [TutorLook] as a subtle parallax (Phase 5).
///
/// Uses the accelerometer's gravity vector, low-passed, relative to how the
/// phone was held when [start] ran, so a phone lying flat or held upright
/// both start centred. Call [stop] (or [dispose]) to release the sensor;
/// the app should not start it with reduce motion on.
class TutorTilt {
  TutorTilt(this.look, {this.events});

  final TutorLook look;

  /// The sensor stream; null uses the device accelerometer (tests pass one).
  final Stream<AccelerometerEvent>? events;

  /// Low-pass time constant: hand shake shouldn't move the face.
  static const smoothing = Duration(milliseconds: 300);

  /// Tilt (radians) that gives a full −1/1 before [TutorLook.maxTilt].
  static const fullTilt = 0.35;

  StreamSubscription<AccelerometerEvent>? _sub;
  Offset? _origin;
  Offset _smoothed = Offset.zero;
  DateTime? _last;

  bool get running => _sub != null;

  void start() {
    if (_sub != null) return;
    _origin = null;
    _last = null;
    _sub = (events ?? accelerometerEventStream()).listen(
      _onEvent,
      onError: (_) => stop(),
      cancelOnError: true,
    );
  }

  void stop() {
    _sub?.cancel();
    _sub = null;
    look.tilt(null);
  }

  void dispose() => stop();

  void _onEvent(AccelerometerEvent e) {
    // Roll (left/right) and pitch (toward/away), from gravity.
    final roll = math.atan2(e.x, math.sqrt(e.y * e.y + e.z * e.z));
    final pitch = math.atan2(e.z, e.y.abs() + 1e-6);
    final angles = Offset(roll, pitch);
    _origin ??= angles;

    final now = DateTime.now();
    final dt = _last == null ? 0 : now.difference(_last!).inMicroseconds;
    _last = now;
    final k = 1 - math.exp(-dt / smoothing.inMicroseconds);
    _smoothed += (angles - _origin! - _smoothed) * k;

    look.tilt(
      Offset(
        (-_smoothed.dx / fullTilt).clamp(-1.0, 1.0),
        (_smoothed.dy / fullTilt).clamp(-1.0, 1.0),
      ),
    );
  }
}
