import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

/// Text that is laid out once and kept (2026-12-23), by what it says, its
/// style and its scaler: while a sentence moves, most of its words only
/// change their place, and laying a word out takes far longer than drawing
/// it again.
///
/// It keeps the [most] it used last; what it lets go is disposed of. A text
/// that fades is a new one for each strength of its ink: fade in [step]s.
class LaidText {
  LaidText({this.most = 300});

  /// The one every stage draws with.
  static final shared = LaidText();

  final int most;

  /// The least recently used first.
  final _kept = <(String, TextStyle, TextScaler), TextPainter>{};

  /// How many texts it has had to lay out.
  @visibleForTesting
  int laidOut = 0;

  /// [text] on one line, ready to paint. It stays this object's: don't
  /// dispose of it, and don't keep it.
  TextPainter of(String text, TextStyle style, TextScaler scaler) {
    final key = (text, style, scaler);
    final known = _kept.remove(key);
    if (known != null) return _kept[key] = known;
    if (_kept.length >= most) _kept.remove(_kept.keys.first)!.dispose();
    laidOut++;
    return _kept[key] = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
      maxLines: 1,
    )..layout();
  }

  /// [strength] (0–1) in steps no eye can tell apart.
  static double step(double strength) => (strength * 24).round() / 24;
}
