import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/widgets/topics/word_sort.dart';

/// How a topic's words come (2026-12-27), as the pure functions it is made of:
/// scattered in the middle first, then der, die, das and the rest one after the
/// other; first the colour, then the way; and home without a jump.
void main() {
  const window = Size(390, 540);

  /// Three columns and a line under them, as the page has them.
  List<Rect> homesOf(List<int> groups) {
    final count = <int, int>{};
    return [
      for (final g in groups)
        () {
          final n = count.update(g, (n) => n + 1, ifAbsent: () => 0);
          return g < 3
              ? Rect.fromCenter(
                  center: Offset(75.0 + 120 * g, 90.0 + 84 * n),
                  width: 92,
                  height: 70,
                )
              : Rect.fromLTWH(60.0 + 110 * n, 440, 100, 70);
        }(),
    ];
  }

  WordSort sortOf(List<int> groups, {int seed = 7}) => WordSort(
    times: SortTimes(groups),
    homes: homesOf(groups),
    window: Offset.zero & window,
    seed: seed,
  );

  const some = {
    'eight words': [0, 0, 1, 1, 1, 2, 3, 3],
    'nine words': [0, 0, 1, 2, 2, 2, 2, 3],
    'two groups': [1, 1, 2, 3, 3, 3],
    'one group': [0, 0, 0, 0, 0, 0],
    'one word': [0],
  };

  group('the times', () {
    for (final MapEntry(key: name, value: groups) in some.entries) {
      test('$name: seen first, then called group by group, the colour before '
          'the way; over in less than four seconds', () {
        final times = SortTimes(groups);
        // The last of them has come, and all lie there a while.
        final come = SortTimes.come + SortTimes.comeEach * (groups.length - 1);
        expect(times.sorts, greaterThan(come));
        for (var i = 0; i < groups.length; i++) {
          final called = times.called(groups[i]);
          expect(times.off(i), greaterThan(called));
          // Its colour is as good as there when it sets off.
          expect(
            called + SortTimes.colourAfter + SortTimes.colour,
            lessThan(times.off(i) + SortTimes.fly * 0.1),
          );
          expect(times.landsAt(groups[i]), greaterThan(times.off(i)));
        }
        for (final g in {...groups}) {
          expect(times.headOf(g, times.called(g)), 0);
          expect(times.lightOf(g, times.called(g)), 0);
          expect(times.headOf(g, times.total), 1);
          expect(times.lightOf(g, times.total + 400), closeTo(1, 1e-9));
          if (g > groups.first) {
            expect(times.called(g), greaterThan(times.called(g - 1)));
          }
        }
        expect(times.landed, lessThan(times.total));
        expect(times.total, lessThan(4000));
      });
    }
  });

  group('the way', () {
    for (final MapEntry(key: name, value: groups) in some.entries) {
      final sort = sortOf(groups), times = sort.times;
      final frames = [for (var ms = 0.0; ms <= times.total + 16; ms += 8) ms];

      test('$name: from nothing in the middle to lying in their places', () {
        for (var i = 0; i < groups.length; i++) {
          final first = sort.poseOf(i, 0), last = sort.poseOf(i, times.total);
          expect(first.shown, 0);
          expect((first.centre - sort.middle).distance, lessThan(100));
          expect(last.centre, sort.homes[i].center);
          expect(
            (last.turn, last.scale, last.shown, last.tint, last.lift),
            (0, 1, 1, 1, 0),
          );
          expect(sort.homeOf(i).centre, sort.homes[i].center);
        }
      });

      test('$name: each comes once and stays, takes its colour once, and goes '
          'without a jump, inside the page', () {
        for (var i = 0; i < groups.length; i++) {
          var before = sort.poseOf(i, 0);
          for (final ms in frames.skip(1)) {
            final now = sort.poseOf(i, ms);
            final at = '$i at $ms ms';
            expect(now.shown, greaterThanOrEqualTo(before.shown), reason: at);
            expect(now.tint, greaterThanOrEqualTo(before.tint), reason: at);
            expect(now.lift, lessThanOrEqualTo(before.lift), reason: at);
            expect(
              (now.centre - before.centre).distance,
              lessThan(14),
              reason: at,
            );
            expect((now.turn - before.turn).abs(), lessThan(0.03), reason: at);
            expect(
              (Offset.zero & window).contains(now.centre),
              isTrue,
              reason: at,
            );
            before = now;
          }
        }
      });
    }

    test('one that has set off passes over those that still lie there', () {
      final groups = some['eight words']!;
      final times = SortTimes(groups);
      expect(times.stackedAt(0), [0, 1, 2, 3, 4, 5, 6, 7]);
      for (var ms = 0.0; ms < times.total; ms += 20) {
        final order = times.stackedAt(ms);
        expect([...order]..sort(), [0, 1, 2, 3, 4, 5, 6, 7]);
        final flies = [for (final i in order) ms >= times.off(i)];
        // (None that lies there is over one on its way.)
        expect(
          flies,
          orderedEquals(
            [...flies]..sort(
              (a, b) => a == b
                  ? 0
                  : a
                  ? 1
                  : -1,
            ),
          ),
        );
      }
    });
  });

  group('the pile', () {
    /// The corners of the card as it lies.
    List<Offset> cornersOf(WordSort sort, int i) {
      final lying = sort.pile[i], size = sort.homes[i].size * lying.scale;
      final c = math.cos(lying.turn), s = math.sin(lying.turn);
      return [
        for (final (x, y) in const [(-1, -1), (1, -1), (1, 1), (-1, 1)])
          lying.centre +
              Offset(
                x * size.width / 2 * c - y * size.height / 2 * s,
                x * size.width / 2 * s + y * size.height / 2 * c,
              ),
      ];
    }

    for (final MapEntry(key: name, value: groups) in some.entries) {
      test(
        '$name: about the middle, turned this way and that, inside the page, '
        'every word to be read',
        () {
          for (var seed = 0; seed < 40; seed++) {
            final sort = sortOf(groups, seed: seed);
            final all = [
              for (var i = 0; i < groups.length; i++) cornersOf(sort, i),
            ];
            for (final corner in all.expand((c) => c)) {
              expect(
                (Offset.zero & window).inflate(0.5).contains(corner),
                isTrue,
                reason: 'seed $seed: $corner',
              );
            }
            if (groups.length < 3) continue;
            final mean =
                sort.pile.fold(Offset.zero, (a, p) => a + p.centre) /
                groups.length.toDouble();
            expect(
              (mean - sort.middle).distance,
              lessThan(60),
              reason: '$seed',
            );
            // Some to the left, some to the right, no two alike.
            expect(sort.pile.where((p) => p.turn > 0.02), isNotEmpty);
            expect(sort.pile.where((p) => p.turn < -0.02), isNotEmpty);
            expect({
              for (final p in sort.pile) p.turn,
            }, hasLength(groups.length));
            expect({
              for (final p in sort.pile) p.scale,
            }, hasLength(groups.length));
            // No card's middle, where its word is, is under another card.
            for (var a = 0; a < groups.length; a++) {
              for (var b = 0; b < groups.length; b++) {
                if (a == b) continue;
                final way = sort.pile[a].centre - sort.pile[b].centre;
                final over = sort.homes[b].size * sort.pile[b].scale;
                expect(
                  way.dx.abs() > over.width / 2 ||
                      way.dy.abs() > over.height / 2,
                  isTrue,
                  reason: 'seed $seed: $a lies under $b',
                );
              }
            }
          }
        },
      );
    }

    test('the groups lie mixed: most words have one of another group beside '
        'them', () {
      for (final groups in [some['eight words']!, some['nine words']!]) {
        var mixed = 0, words = 0;
        for (var seed = 0; seed < 40; seed++) {
          final pile = sortOf(groups, seed: seed).pile;
          for (var a = 0; a < groups.length; a++) {
            final near =
                [
                  for (var b = 0; b < groups.length; b++)
                    if (b != a) b,
                ]..sort(
                  (x, y) => (pile[x].centre - pile[a].centre).distance
                      .compareTo((pile[y].centre - pile[a].centre).distance),
                );
            words++;
            if (groups[near.first] != groups[a]) mixed++;
          }
        }
        expect(mixed / words, greaterThan(0.7), reason: '$groups');
      }
    });

    test('the same words lie the same way every time, others don\'t', () {
      final groups = some['eight words']!;
      int seedOf(String words) => WordSort.seedOf(words.split(' '));
      expect(seedOf('Apfel Käse Milch'), seedOf('Apfel Käse Milch'));
      expect(seedOf('Apfel Käse Milch'), isNot(seedOf('Brot Kuchen Tüte')));
      expect(
        sortOf(groups, seed: 3).pile,
        orderedEquals(sortOf(groups, seed: 3).pile),
      );
      expect(sortOf(groups, seed: 3).pile, isNot(sortOf(groups, seed: 4).pile));
    });
  });
}
