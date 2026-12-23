// How a sentence with gaps stands on an exercise's paper (2026-12-23), for the
// sentences of the bank, whatever is put in their gaps.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/placement/placement_items.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/widgets/exercise/exercise_flow.dart';
import 'package:german_tutor_mobile/widgets/exercise/exercise_metrics.dart';

/// The papers of a small, a usual and a large phone, and text scales.
const _widths = [232.0, 302.0, 352.0];
const _scales = [1.0, 1.3, 1.6, 2.0];

final _items = [
  for (final item in PlacementItems.all)
    if (item.sentence != null) item,
];

List<String> _answers(PlacementItem item) => [
  for (final option in item.options) option.text,
];

ExerciseFlow _flow(
  PlacementItem item, {
  double width = 302,
  double scale = 1,
  bool hangs = false,
}) {
  final text = AppTheme.light.textTheme;
  return ExerciseFlow.of(
    item.sentence!,
    _answers(item),
    plain: (size) => ExerciseMetrics.givenStyle(text, size),
    bold: (size) => ExerciseMetrics.answerStyle(text, size),
    scaler: TextScaler.linear(scale),
    width: width,
    hangs: hangs,
  );
}

/// Every filling an item can be in: a gap's words, or none; a build's tiles
/// from the first gap on, in any order.
Iterable<List<String?>> _fillings(PlacementItem item, int slots) sync* {
  Iterable<List<String?>> go(List<String> placed, List<String> left) sync* {
    yield [...placed, for (var i = placed.length; i < slots; i++) null];
    if (placed.length == slots) return;
    for (final (i, next) in left.indexed) {
      yield* go([...placed, next], [...left]..removeAt(i));
    }
  }

  yield* go(const [], _answers(item));
}

void main() {
  // (The fonts are there: test/flutter_test_config.dart.)
  test('no word changes its line, whatever lands and in whichever order; and '
      'nothing is wider than the paper or over its neighbour', () {
    for (final item in _items) {
      for (final width in _widths) {
        for (final scale in _scales) {
          final flow = _flow(item, width: width, scale: scale);
          final why = '${item.id} on $width at $scale';
          List<int>? lines;
          for (final fills in _fillings(item, flow.slots)) {
            final runs = flow.layout(fills).runs;
            final on = [for (final run in runs) run.line];
            expect(on, lines ??= on, reason: '$why: $fills');
            for (final (i, run) in runs.indexed) {
              expect(run.rect.left, greaterThanOrEqualTo(-0.01), reason: why);
              expect(
                run.rect.right,
                lessThanOrEqualTo(width + 0.02),
                reason: '$why: $fills',
              );
              if (i > 0 && runs[i - 1].line == run.line) {
                expect(
                  run.rect.left,
                  greaterThanOrEqualTo(runs[i - 1].rect.right),
                  reason: why,
                );
              }
            }
          }
          expect(lines!.last + 1, flow.lines, reason: why);
        }
      }
    }
  });

  test('as large as it can be at two lines, and never under 20 pt without '
      'large text', () {
    for (final item in _items) {
      for (final width in _widths) {
        final flow = _flow(item, width: width);
        expect(ExerciseMetrics.sentence, contains(flow.size));
        // (Only the smallest may need a third line, or more.)
        if (flow.size > ExerciseMetrics.sentence.last) {
          expect(flow.lines, lessThanOrEqualTo(ExerciseMetrics.lines));
        }
        for (final scale in _scales.skip(1)) {
          final large = _flow(item, width: width, scale: scale);
          expect(large.size * scale, greaterThanOrEqualTo(20), reason: item.id);
        }
      }
    }
    // A short one is set as large as any.
    expect(
      _flow(_items.first, width: 900).size,
      ExerciseMetrics.sentence.first,
    );
  });

  test('a rule\'s line has its room between two lines and under the last', () {
    for (final item in _items) {
      final plain = _flow(item), hangs = _flow(item, hangs: true);
      expect(hangs.pitch, greaterThan(plain.pitch));
      final layout = hangs.layout([..._answers(item).take(hangs.slots)]);
      final low = layout.slots.map((r) => r.bottom).reduce(math.max);
      // (The line hangs 12 pt under a word: RuleLines.)
      expect(hangs.height - layout.slots.last.bottom, greaterThan(12));
      expect(low, lessThan(hangs.height));
      expect(hangs.pitch - hangs.slotHeight, greaterThan(12));
    }
  });
}
