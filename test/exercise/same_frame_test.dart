// Nothing jumps as an answer lands (2026-12-29): the frame it lands in looks like the one
// before it, and only from there on something moves, comes or goes. By what is drawn, a
// thousandth of a second apart. Until then the docks of a loose word were gone in that
// frame, and the keys over the keyboard with the line that was written on; a card that was
// pressed was as large as the others again; and on a small phone with large text a word was
// gone whose place is out of sight, and the paper stood where the answers still were.
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/lab/exercise_kinds.dart' show RoundFrame;
import 'package:german_tutor_mobile/lab/lab_hand.dart';
import 'package:german_tutor_mobile/widgets/exercise/exercise_page.dart';

import '../topics/topic_harness.dart';
import 'exercise_kinds.dart';

void main() {
  for (final kind in kinds) {
    testWidgets(kind.name, (tester) async {
      for (final (size, scale) in const [
        (Size(390, 844), 1.0),
        (Size(320, 568), 1.0),
        (Size(320, 568), 1.6),
      ]) {
        for (final how in LabAnswer.values.skip(1)) {
          /// Opens it and answers, and [look]s after every [step] until it is answered.
          Future<int> answer(
            Duration Function(int ms) step,
            Future<void> Function(int ms) look,
          ) async {
            await openKind(tester, kind, size: size, scale: scale);
            final stage = tester.element(find.byType(RoundFrame));
            var answers = true;
            final done = LabHand(() => stage).answer(how)
              ..whenComplete(() => answers = false);
            var ms = 0;
            while (!_page(tester).answered && ms < 9000) {
              await look(ms);
              final next = step(ms);
              await tester.pump(next);
              ms += next.inMilliseconds;
            }
            expect(ms, lessThan(9000), reason: '$size at $scale, ${how.name}');
            await look(ms);
            while (answers) {
              await tester.pump(const Duration(milliseconds: 16));
            }
            await done;
            await tester.pumpWidget(const SizedBox());
            await frames(tester, 300);
            return ms;
          }

          const four = Duration(milliseconds: 4),
              one = Duration(milliseconds: 1);
          final lands = await answer((_) => four, (_) async {});
          final seen = <Uint8List>[];
          Rect? caret;
          await answer((ms) => ms < lands - 8 ? four : one, (ms) async {
            if (ms < lands - 8) return;
            seen.add(await _drawn(tester));
            if (!_page(tester).answered) caret = _caret(tester);
          });
          final [..., first, last, now] = seen;
          final jumps = _changes(size, last, now)
            // (What was on its way before goes on.)
            ..removeAll(_changes(size, first, last))
            ..removeWhere(
              (at) =>
                  // (The bar at the page's edge says how much there is now.)
                  at.right > size.width - 6 || (caret?.overlaps(at) ?? false),
            );
          // (A tile's shadow sets off with it. Tests draw it as if it were a thing.)
          expect(
            jumps,
            hasLength(lessThan(4)),
            reason: '$size at $scale, ${how.name}',
          );
        }
      }
    });
  }
}

ExercisePage _page(WidgetTester tester) =>
    tester.widget(find.byType(ExercisePage));

/// Every point of the page as it was drawn last, from dark to light.
Future<Uint8List> _drawn(WidgetTester tester) async {
  final view = tester.binding.renderViews.first;
  final all = Offset.zero & tester.view.physicalSize;
  return (await tester.runAsync(() async {
    final image = await (view.debugLayer! as OffsetLayer).toImage(
      all,
      pixelRatio: 1 / tester.view.devicePixelRatio,
    );
    final data = await image.toByteData();
    image.dispose();
    final rgba = data!.buffer.asUint8List();
    return Uint8List.fromList([
      for (var i = 0; i < rgba.length; i += 4)
        (rgba[i] * 3 + rgba[i + 1] * 6 + rgba[i + 2]) ~/ 10,
    ]);
  }))!;
}

/// Where the two are different, in squares of this size.
const _square = 12;
Set<Rect> _changes(Size size, Uint8List was, Uint8List now) {
  final wide = size.width.toInt(), tall = size.height.toInt();
  return {
    for (var top = 0; top + _square <= tall; top += _square)
      for (var left = 0; left + _square <= wide; left += _square)
        if (_differ(was, now, wide, left, top))
          Rect.fromLTWH(
            left.toDouble(),
            top.toDouble(),
            _square.toDouble(),
            _square.toDouble(),
          ),
  };
}

bool _differ(Uint8List was, Uint8List now, int wide, int left, int top) {
  var by = 0;
  for (var y = top; y < top + _square; y++) {
    for (var x = left; x < left + _square; x++) {
      by += math.max(_off(was, now, wide, x, y), _off(now, was, wide, x, y));
    }
  }
  return by > _seen * _square * _square;
}

/// How far a point of [one] is from everything round it in the [other]. (What only moved
/// by a point, or by less, as a sentence does that another widget draws from now on, isn't
/// far from it.)
int _off(Uint8List one, Uint8List other, int wide, int x, int y) {
  final its = one[y * wide + x];
  var low = 255, high = 0;
  for (var v = math.max(0, y - 1); v <= y + 1; v++) {
    for (var u = math.max(0, x - 1); u <= math.min(wide - 1, x + 1); u++) {
      final at = v * wide + u;
      if (at >= other.length) continue;
      if (other[at] < low) low = other[at];
      if (other[at] > high) high = other[at];
    }
  }
  return math.max(0, math.max(its - high, low - its));
}

/// So much of 255 a square may change on the average, and no one sees it.
const _seen = 5;

/// Where the caret stands. (It blinks, and is gone with the keyboard.)
Rect? _caret(WidgetTester tester) {
  final field = find.byType(EditableText);
  if (field.evaluate().isEmpty) return null;
  final its = tester.state<EditableTextState>(field).renderEditable;
  final at = its.getLocalRectForCaret(
    TextPosition(offset: its.selection?.extentOffset ?? 0),
  );
  return at.shift(its.localToGlobal(Offset.zero)).inflate(2);
}
