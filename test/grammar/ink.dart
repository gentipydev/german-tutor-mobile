import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

/// Where texts of one style have their ink, from their top left corner: each
/// is painted large once, and what shows of it is boxed in. A text's own box
/// is a whole line high, and says little about what covers what.
class TextInk {
  TextInk(this.style);

  final TextStyle style;
  final _boxes = <String, Rect>{};
  static const _zoom = 4.0, _pad = 12.0;

  /// The ink of [text], if it was looked at.
  Rect? operator [](String text) => _boxes[text];

  Future<Rect> look(String text) async {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: style.copyWith(color: const Color(0xFF000000)),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final w = ((painter.width + 2 * _pad) * _zoom).ceil(),
        h = ((painter.height + 2 * _pad) * _zoom).ceil();
    final recorder = ui.PictureRecorder();
    painter
      ..paint(Canvas(recorder)..scale(_zoom), const Offset(_pad, _pad))
      ..dispose();
    final picture = recorder.endRecording();
    final image = await picture.toImage(w, h);
    final bytes = (await image.toByteData())!.buffer.asUint8List();
    picture.dispose();
    image.dispose();
    var left = w, top = h, right = 0, bottom = 0;
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        if (bytes[4 * (y * w + x) + 3] < 100) continue;
        left = math.min(left, x);
        right = math.max(right, x + 1);
        top = math.min(top, y);
        bottom = math.max(bottom, y + 1);
      }
    }
    return _boxes[text] = Rect.fromLTRB(
      left / _zoom - _pad,
      top / _zoom - _pad,
      right / _zoom - _pad,
      bottom / _zoom - _pad,
    );
  }
}

/// How much of the smaller one of two inks the other covers, 0–1. (Less than
/// a point across is a touch, not a cover.)
double covers(Rect a, Rect b) {
  final both = a.intersect(b);
  if (both.width <= 1 || both.height <= 1) return 0;
  return both.width *
      both.height /
      math.min(a.width * a.height, b.width * b.height);
}
