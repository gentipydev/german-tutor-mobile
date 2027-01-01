import 'dart:ui';

import 'package:flutter/animation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/widgets/topics/svg_path.dart';
import 'package:german_tutor_mobile/widgets/topics/topic_drawing.dart';
import 'package:german_tutor_mobile/widgets/topics/word_drawings.dart';

/// Records what a painter draws.
class _Canvas implements Canvas {
  final paths = <Path>[];
  double? width;

  @override
  void drawPath(Path path, Paint paint) {
    paths.add(path);
    width = paint.strokeWidth;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

double _length(Path p) =>
    p.computeMetrics().fold(0.0, (sum, m) => sum + m.length);

Rect _bounds(Path p) => p.getBounds();

void main() {
  group('SVG path data', () {
    test('absolute and relative moves, lines and curves', () {
      final a = SvgPath.parse('M10 10 L20 10 L20 20');
      expect(_length(a), closeTo(20, 1e-6));
      final b = SvgPath.parse('m10 10 l10 0 l0 10');
      expect(_length(b), closeTo(20, 1e-6));
      expect(_bounds(b), const Rect.fromLTRB(10, 10, 20, 20));
      // Numbers after a move draw lines.
      expect(_length(SvgPath.parse('M0 0 10 0 10 10')), closeTo(20, 1e-6));
      expect(_length(SvgPath.parse('M0 0 H10 V10 h-10 z')), closeTo(40, 1e-6));
      final c = SvgPath.parse('M0 0 C0 10 10 10 10 0 S20 -10 20 0');
      expect(_bounds(c).width, closeTo(20, 1e-6));
      expect(_length(SvgPath.parse('M0 0 Q5 10 10 0 T20 0')), greaterThan(20));
    });

    test('arcs, as SVG reads them', () {
      // A half circle of radius 10, clockwise on screen: it bulges down.
      final half = SvgPath.parse('M0 0 A 10 10 0 0 0 20 0');
      expect(
        _length(half),
        closeTo(10 * 3.14159265, 0.4),
      ); // (measured as conics)
      expect(_bounds(half).bottom, closeTo(10, 0.05));
      final up = SvgPath.parse('M0 0 A 10 10 0 0 1 20 0');
      expect(_bounds(up).top, closeTo(-10, 0.05));
    });

    test('the drawings\' own shorthands: circle, ellipse, round box', () {
      expect(
        _bounds(SvgPath.parse('O 10 10 5')),
        const Rect.fromLTRB(5, 5, 15, 15),
      );
      expect(
        _bounds(SvgPath.parse('E 10 10 6 3')),
        const Rect.fromLTRB(4, 7, 16, 13),
      );
      final box = SvgPath.parse('R 2 4 20 10 3');
      expect(_bounds(box), const Rect.fromLTRB(2, 4, 22, 14));
    });

    test('what it can\'t read is refused', () {
      expect(() => SvgPath.parse(''), throwsFormatException);
      expect(() => SvgPath.parse('O 1 2'), throwsFormatException);
      expect(() => SvgPath.parse('10 10 L 20 20'), throwsFormatException);
      expect(() => SvgPath.parse('M0 0 L5'), throwsFormatException);
    });
  });

  group('drawn as a hand would', () {
    test('each stroke in its own time, the pen lifting between', () {
      final times = handTimes([30, 10, 60]);
      expect(times.first.start, 0);
      expect(times.last.end, 1);
      for (var i = 0; i < times.length - 1; i++) {
        expect(times[i].end, lessThan(times[i + 1].start)); // a lift
      }
      // Longer strokes take longer.
      double span(int i) => times[i].end - times[i].start;
      expect(span(2), greaterThan(span(0)));
      expect(span(0), greaterThan(span(1)));
    });

    test('a short stroke never too little time', () {
      final times = handTimes([200, 1]);
      expect(times[1].end - times[1].start, greaterThan(0.02));
    });

    test(
      'nothing at 0, all at 1, some strokes whole and one partly between',
      () {
        final strokes = WordDrawings.strokes('pretzel')!;
        final lengths = WordDrawings.lengths('pretzel')!;
        StrokesPainter at(double t) => StrokesPainter(
          strokes: strokes,
          lengths: lengths,
          box: WordDrawings.box,
          progress: AlwaysStoppedAnimation(t),
          color: const Color(0xFF3B4CCA),
          pacing: StrokePacing.hand,
        );
        final none = _Canvas();
        at(0).paint(none, const Size(64, 64));
        expect(none.paths, isEmpty);
        final all = _Canvas();
        at(1).paint(all, const Size(128, 128));
        expect(all.paths, hasLength(strokes.length));
        // Thin on screen whatever the size.
        expect(all.width! * 2, closeTo(1.4, 1e-6));
        final some = _Canvas();
        at(0.5).paint(some, const Size(64, 64));
        expect(some.paths.length, inInclusiveRange(1, strokes.length));
        final drawn = some.paths.fold(0.0, (a, p) => a + _length(p));
        expect(drawn, greaterThan(0));
        expect(drawn, lessThan(lengths.total));
      },
    );

    test('a word finds its drawing by its dictionary form', () {
      expect(WordDrawings.of('Brötchen'), 'roll');
      expect(WordDrawings.of('bezahlen'), 'pay');
      expect(WordDrawings.of('Nachbar'), isNull);
      // Tomorrow is no sunrise, and a menu no bank card.
      expect(WordDrawings.of('Morgen'), 'sunrise');
      expect(WordDrawings.of('morgen'), isNull);
      expect(WordDrawings.of('Karte'), isNull);
      // Every other drawing is some word's.
      expect(
        WordDrawings.ids.toSet().difference(WordDrawings.ofWords.toSet()),
        {
          'card',
          'prescription',
          'counter',
          'order',
          'search',
          'board',
          'excuse_me',
          'order_food',
          'heavy',
          'size',
          'exchange',
          'tight',
          'floor',
          'notice',
          'handover',
          'damage',
          'paint_wall',
        },
      );
      expect(WordDrawings.ofWords, everyElement(predicate(WordDrawings.knows)));
    });

    test('a drawing the app doesn\'t know draws nothing', () {
      expect(WordDrawings.strokes('not_drawn_yet'), isNull);
      expect(WordDrawings.knows(null), isFalse);
      expect(WordDrawings.drawTime('not_drawn_yet').inMilliseconds, 900);
    });
  });

  group('every drawing', () {
    for (final id in WordDrawings.ids) {
      test('word "$id": strokes inside the 64 × 64 box', () {
        final strokes = WordDrawings.strokes(id)!;
        expect(strokes.length, inInclusiveRange(1, 16));
        for (final s in strokes) {
          expect(_length(s), greaterThan(0));
          final b = _bounds(s);
          const box = Rect.fromLTRB(0, 0, 64, 64);
          expect(box.inflate(0.5).contains(b.topLeft), isTrue, reason: '$b');
          expect(
            box.inflate(0.5).contains(b.bottomRight),
            isTrue,
            reason: '$b',
          );
        }
        final ms = WordDrawings.drawTime(id).inMilliseconds;
        expect(ms, inInclusiveRange(900, 1800));
      });
    }

    for (final id in TopicDrawings.ids) {
      test('topic "$id": strokes inside the 120 × 80 box', () {
        final strokes = TopicDrawings.strokes(id)!;
        expect(strokes.length, inInclusiveRange(1, 20));
        for (final s in strokes) {
          expect(_length(s), greaterThan(0));
          final b = _bounds(s);
          const box = Rect.fromLTRB(0, 0, 120, 80);
          expect(box.inflate(0.5).contains(b.topLeft), isTrue, reason: '$b');
          expect(
            box.inflate(0.5).contains(b.bottomRight),
            isTrue,
            reason: '$b',
          );
        }
      });
    }
  });
}
