import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/widgets/topics/topic_card_layout.dart';
import 'package:german_tutor_mobile/widgets/topics/topic_drawing.dart';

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

void main() {
  group('the drawings', () {
    for (final drawing in TopicDrawings.ids) {
      test('$drawing: fine strokes inside their box', () {
        final strokes = TopicDrawings.strokes(drawing)!;
        expect(strokes.length, greaterThanOrEqualTo(5));
        for (final s in strokes) {
          expect(_length(s), greaterThan(0));
          final b = s.getBounds();
          expect(
            const Offset(0, 0) & TopicDrawings.box,
            isA<Rect>().having(
              (r) =>
                  r.inflate(0.5).contains(b.topLeft) &&
                  r.inflate(0.5).contains(b.bottomRight),
              'holds it',
              isTrue,
            ),
          );
        }
      });

      test('$drawing: nothing at 0, all at 1, a part between', () {
        TopicDrawingPainter at(double t) => TopicDrawingPainter(
          drawing: drawing,
          progress: AlwaysStoppedAnimation(t),
          color: const Color(0xFF3B4CCA),
        );
        final none = _Canvas();
        at(0).paint(none, const Size(120, 80));
        expect(none.paths, isEmpty);

        final all = _Canvas();
        at(1).paint(all, const Size(240, 160));
        expect(all.paths, hasLength(TopicDrawings.strokes(drawing)!.length));
        // Thin on screen whatever the size: 1.4 pt at twice the box.
        expect(all.width! * 2, closeTo(1.4, 1e-6));

        final half = _Canvas();
        at(0.5).paint(half, const Size(120, 80));
        final drawn = half.paths.fold(0.0, (a, p) => a + _length(p));
        expect(drawn, closeTo(TopicDrawings.lengths(drawing)!.total / 2, 1));
      });
    }
  });

  test('a drawing the app doesn\'t know draws nothing', () {
    expect(TopicDrawings.strokes('not_drawn_yet'), isNull);
    expect(TopicDrawings.strokes(null), isNull);
    final canvas = _Canvas();
    TopicDrawingPainter(
      drawing: 'not_drawn_yet',
      progress: const AlwaysStoppedAnimation(1),
      color: const Color(0xFF3B4CCA),
    ).paint(canvas, const Size(120, 80));
    expect(canvas.paths, isEmpty);
  });

  group('the cards\' layout', () {
    const unsure = Size(96, 48);

    test('words in a smile under their sentence, "Weiß nicht" under them', () {
      final layout = TopicCardLayout.layout(
        width: 390,
        top: 0,
        bottom: 600,
        prompt: const Size(240, 80),
        cards: const [Size(80, 48), Size(70, 48), Size(90, 48)],
        unsure: unsure,
      );
      expect(layout.template, 'arc');
      expect(layout.scale, 1);
      expect(layout.prompt.center.dx, 195);
      for (final c in layout.cards) {
        expect(c.top, greaterThan(layout.prompt.bottom));
        expect(c.left, greaterThanOrEqualTo(TopicCardLayout.side));
        expect(c.right, lessThanOrEqualTo(390 - TopicCardLayout.side));
      }
      // The middle one a little lower: a smile.
      expect(layout.cards[1].top, greaterThan(layout.cards[0].top));
      expect(layout.unsure.top, greaterThan(layout.cards[1].bottom));
      expect(layout.unsure.center.dx, 195);
    });

    test('too wide for one row: rows of two', () {
      final layout = TopicCardLayout.layout(
        width: 390,
        top: 0,
        bottom: 600,
        cards: const [Size(150, 48), Size(140, 48), Size(130, 48)],
        unsure: unsure,
      );
      expect(layout.template, 'brick');
      expect(layout.cards[2].top, greaterThan(layout.cards[0].bottom));
    });

    // (A dialogue's replies were a centred stack until 2026-12-18: now
    // they stand on the learner's side.)
    test('a dialogue\'s replies: one under the other on the learner\'s '
        'side, their right edges on one line, "Weiß nicht" last', () {
      final layout = TopicCardLayout.learnerReplies(
        right: 366,
        top: 100,
        bottom: 700,
        cards: const [Size(300, 48), Size(200, 72), Size(250, 48)],
        unsure: unsure,
      );
      expect(layout.template, 'learner');
      expect(layout.scale, 1);
      expect(layout.cards.first.top, 100);
      for (var i = 1; i < 3; i++) {
        expect(
          layout.cards[i].top,
          layout.cards[i - 1].bottom + TopicCardLayout.replyGap,
        );
      }
      for (final c in [...layout.cards, layout.unsure]) {
        expect(c.right, 366);
      }
      expect(layout.cards.map((c) => c.width), [300, 200, 250]);
      expect(layout.unsure.top, greaterThan(layout.cards.last.bottom));
    });

    test('a dialogue\'s replies with no room: shrunk alike, never past the '
        'bottom, still on their line', () {
      final layout = TopicCardLayout.learnerReplies(
        right: 366,
        top: 0,
        bottom: 250,
        cards: const [Size(300, 96), Size(200, 96), Size(250, 96)],
        unsure: unsure,
      );
      expect(layout.scale, lessThan(1));
      expect(layout.unsure.bottom, lessThanOrEqualTo(250.01));
      for (final c in [...layout.cards, layout.unsure]) {
        expect(c.right, closeTo(366, 0.001));
      }
      expect(layout.cards.first.width, closeTo(300 * layout.scale, 0.01));
    });

    test('no room: shrunk alike, never past the bottom', () {
      final layout = TopicCardLayout.layout(
        width: 390,
        top: 0,
        bottom: 220,
        prompt: const Size(300, 120),
        cards: const [Size(120, 60), Size(120, 60), Size(120, 60)],
        unsure: unsure,
      );
      expect(layout.scale, lessThan(1));
      expect(layout.unsure.bottom, lessThanOrEqualTo(220));
      expect(layout.prompt.width, closeTo(300 * layout.scale, 0.01));
    });
  });
}
