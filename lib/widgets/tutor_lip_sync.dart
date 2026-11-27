import 'dart:math' as math;

import 'package:flutter/foundation.dart';

/// Mouth shapes the tutor face can make. The names are the Rive enum's
/// (`TutorViseme`) value names.
///
/// - [rest]: lip sync is off; the mood's own mouth shows (talking cycle, grin).
/// - [open]: a dropped-jaw vowel (*a*), opened by the level.
/// - [wide]: spread lips, teeth showing (*i*, *e*), opened by the level.
/// - [round]: rounded, pulled-in lips (*o*, *u*, *ö*, *ü*), opened by the level.
/// - [closed]: pressed lips (*m*, *b*, *p*); the level is ignored.
enum TutorViseme { rest, open, wide, round, closed }

/// Live lip-sync input for `TutorCharacter`: a mouth [viseme] and how far it
/// is open, [level] 0–1, usually the voice's loudness.
///
/// Feed it from the voice stream with [pushLoudness] (smoothed) or set
/// [level] directly. With only loudness (no phoneme timing) use
/// [TutorViseme.open] while speaking and [TutorViseme.rest] after.
///
/// [held] marks a deliberate pose for the student to copy, e.g. the rounded
/// mouth for *ü* in a pronunciation drill. With reduce motion on, the face
/// only shows held poses; live lip movement is skipped.
class TutorLipSync extends ChangeNotifier {
  TutorLipSync({TutorViseme viseme = TutorViseme.rest, double level = 0}) {
    _viseme = viseme;
    _level = level.clamp(0.0, 1.0);
  }

  /// Rise time constant: the mouth opens quickly on a syllable.
  static const attack = Duration(milliseconds: 35);

  /// Fall time constant: it closes a little slower, so it doesn't chatter.
  static const release = Duration(milliseconds: 90);

  TutorViseme _viseme = TutorViseme.rest;
  double _level = 0;
  bool _held = false;

  TutorViseme get viseme => _viseme;
  double get level => _level;
  bool get held => _held;

  set viseme(TutorViseme value) {
    if (value == _viseme) return;
    _viseme = value;
    notifyListeners();
  }

  set level(double value) {
    final clamped = value.clamp(0.0, 1.0);
    if (clamped == _level) return;
    _level = clamped;
    notifyListeners();
  }

  /// Sets everything at once, notifying once.
  void set({TutorViseme? viseme, double? level, bool? held}) {
    final v = viseme ?? _viseme;
    final l = (level ?? _level).clamp(0.0, 1.0);
    final h = held ?? _held;
    if (v == _viseme && l == _level && h == _held) return;
    _viseme = v;
    _level = l;
    _held = h;
    notifyListeners();
  }

  /// Follows a raw loudness sample (0–1, e.g. normalised RMS) taken [elapsed]
  /// after the previous one, with a fast attack and a slower release.
  void pushLoudness(double loudness, Duration elapsed) {
    final target = loudness.clamp(0.0, 1.0);
    final tau = target > _level ? attack : release;
    final dt = elapsed.inMicroseconds / tau.inMicroseconds;
    level = _level + (target - _level) * (1 - math.exp(-dt));
  }

  /// Back to the mood's own mouth.
  void stop() => set(viseme: TutorViseme.rest, level: 0, held: false);
}
