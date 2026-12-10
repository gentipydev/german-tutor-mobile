import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/placement/placement_items.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/widgets/placement/placement_metrics.dart';
import 'package:german_tutor_mobile/widgets/placement/sentence_flow.dart';

const _widths = [360.0, 375.0, 390.0, 440.0];
const _scales = [1.0, 1.3, 1.6, 2.0, 3.0];

final _sentences = [
  for (final item in PlacementItems.all)
    if (item.sentence != null) item,
];

/// Every filling an item can be in: a gap's four words (or none); a build's
/// tiles from the first slot on, in any order.
Iterable<List<double?>> _fillings(PlacementItem item, SentenceFlow flow) sync* {
  if (item.kind == PlacementKind.gap) {
    yield [null];
    for (final w in flow.cardWidths) {
      yield [w];
    }
    return;
  }
  final placed = <double>[];
  final used = List<bool>.filled(flow.cardWidths.length, false);
  Iterable<List<double?>> go() sync* {
    yield [...placed, for (var i = placed.length; i < flow.slots; i++) null];
    if (placed.length == flow.slots) return;
    for (var i = 0; i < flow.cardWidths.length; i++) {
      if (used[i]) continue;
      used[i] = true;
      placed.add(flow.cardWidths[i]);
      yield* go();
      placed.removeLast();
      used[i] = false;
    }
  }

  yield* go();
}

void main() {
  late TextTheme text;

  Future<void> theme(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Builder(
          builder: (context) {
            text = Theme.of(context).textTheme;
            return const SizedBox();
          },
        ),
      ),
    );
  }

  test('the bank: a build item has a tile per slot, and every slot stands '
      'between spaces, punctuation or the ends', () {
    for (final item in _sentences) {
      final sentence = item.sentence!;
      final slots = PlacementItem.slot.allMatches(sentence).length;
      expect(slots, greaterThan(0), reason: item.id);
      if (item.kind == PlacementKind.build) {
        expect(item.options.length, slots, reason: item.id);
      } else {
        expect(slots, 1, reason: item.id);
      }
      for (final match in PlacementItem.slot.allMatches(sentence)) {
        final before = match.start == 0 ? ' ' : sentence[match.start - 1];
        final after = match.end == sentence.length ? ' ' : sentence[match.end];
        expect(before, ' ', reason: '${item.id}: before a slot');
        expect(' .,?!'.contains(after), isTrue, reason: '${item.id}: $after');
      }
    }
  });

  testWidgets('every sentence, on every screen, at every text size, however '
      'it is filled: all of it on the paper, nothing overlapping, no line '
      'starting with punctuation, inside the room kept for it', (tester) async {
    await theme(tester);
    for (final item in _sentences) {
      for (final width in _widths) {
        for (final scale in _scales) {
          final flow = SentenceFlow.of(
            item,
            text: text,
            scaler: TextScaler.linear(scale),
            screenWidth: width,
          );
          final why = '${item.id} at $width ×$scale';
          expect(
            flow.slots,
            PlacementItem.slot.allMatches(item.sentence!).length,
          );
          List<int>? lines;
          for (final fills in _fillings(item, flow)) {
            final laid = flow.layout(fills);
            final paper = Offset.zero & laid.size;
            final all = [...laid.words, ...laid.slots];
            for (final r in all) {
              expect(
                paper.inflate(0.01).contains(r.topLeft) &&
                    paper.inflate(0.01).contains(r.bottomRight),
                isTrue,
                reason: '$why $fills: $r in $paper',
              );
            }
            for (var a = 0; a < all.length; a++) {
              for (var b = a + 1; b < all.length; b++) {
                expect(
                  all[a].deflate(0.01).overlaps(all[b].deflate(0.01)),
                  isFalse,
                  reason: '$why $fills: ${all[a]} over ${all[b]}',
                );
              }
            }
            // The room kept for it covers it.
            expect(
              laid.size.width,
              lessThanOrEqualTo(flow.reserve.width + 0.01),
              reason: '$why $fills',
            );
            expect(
              laid.size.height,
              lessThanOrEqualTo(flow.reserve.height + 0.01),
              reason: '$why $fills',
            );
            // No wider than the page lets it be, unless one piece alone is.
            final widest = [
              ...laid.words.map((r) => r.width),
              ...laid.slots.map((r) => r.width),
            ].reduce(math.max);
            final inner =
                laid.size.width - PlacementMetrics.sentencePadding.horizontal;
            if (widest + 60 < flow.maxWidth) {
              expect(inner, lessThanOrEqualTo(flow.maxWidth + 1), reason: why);
            }
            // A word that is only punctuation never starts a line: it comes
            // straight after its slot.
            for (final (i, word) in flow.words.indexed) {
              if (RegExp(r'^[.,?!]+$').hasMatch(word)) {
                final slotBefore = laid.slots.where(
                  (s) =>
                      (s.right - laid.words[i].left).abs() <=
                          SentenceFlow.glue + 0.01 &&
                      (s.center.dy - laid.words[i].center.dy).abs() < 0.01,
                );
                expect(slotBefore, isNotEmpty, reason: '$why: "$word" alone');
              }
            }
            // A gap's sentence never re-wraps.
            if (item.kind == PlacementKind.gap) {
              lines ??= laid.lineOf;
              expect(laid.lineOf, lines, reason: why);
            }
          }
        }
      }
    }
  });

  testWidgets('words written with a non-breaking space stay together', (
    tester,
  ) async {
    await theme(tester);
    for (final item in _sentences) {
      final flow = SentenceFlow.of(
        item,
        text: text,
        scaler: TextScaler.noScaling,
        screenWidth: 375,
      );
      expect(
        flow.words.join(' ').replaceAll(RegExp(r' ?___ ?'), ' '),
        isNot(contains('___')),
      );
      final plain = item.sentence!.split(' ').length;
      // One unit per space-separated chunk: lineOf has that many entries.
      expect(
        flow.layout([for (var i = 0; i < flow.slots; i++) null]).lineOf,
        hasLength(plain),
        reason: item.id,
      );
    }
  });

  testWidgets('a filled slot is as wide as its card, an empty one rests', (
    tester,
  ) async {
    await theme(tester);
    final item = PlacementItems.all.firstWhere((i) => i.id == 'b_morgen');
    final flow = SentenceFlow.of(
      item,
      text: text,
      scaler: TextScaler.noScaling,
      screenWidth: 440,
    );
    final empty = flow.layout([null, null, null]);
    expect(empty.slots.map((s) => s.width), everyElement(SentenceFlow.rest));
    final one = flow.layout([flow.cardWidths[2], null, null]);
    expect(one.slots.first.width, flow.cardWidths[2]);
    // Empty, it is one line; the paper is narrower than the room kept.
    expect(empty.lineOf.toSet(), {0});
    expect(empty.size.width, lessThan(flow.reserve.width));
  });
}
