// The rail of "Satzbahn" (2026-12-23): the lines of a sentence with a loose
// word. Whatever place is open for it, no other word changes its line, nothing
// runs off the paper, and a finger finds every dock.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/grammar/loose_word.dart';
import 'package:german_tutor_mobile/grammar/scene.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/widgets/exercise/exercise_metrics.dart';
import 'package:german_tutor_mobile/widgets/exercise/in_hand.dart';
import 'package:german_tutor_mobile/widgets/grammar/word_rail.dart';

import 'rule_line.dart';

LooseWord _ask(String sentence, List<String> words) =>
    LooseWord.of(order(sentence, words), rule: 'word_order.verb_final')!;

/// Short and long, one clause and two, a loose word that is short or long.
final _asks = {
  for (final (sentence, words) in [
    ('Er soll morgen nicht fahren.', ['soll', 'fahren']),
    ('Heute spielen wir im Garten.', ['Heute=1', 'spielen=2']),
    ('Er schläft, weil er krank ist.', ['weil=0', 'ist=Ende']),
    ('Weil er krank ist, bleibt er im Bett.', ['Weil=0', 'ist=Ende']),
    ('Am Samstag kommt er früh in München an.', ['kommt', 'an']),
    (
      'Meine Schwester hat gestern in der Schule einen Brief geschrieben.',
      ['hat', 'geschrieben'],
    ),
    (
      'Die Kinder toben im Hof, obwohl es heute sehr stark regnet.',
      ['obwohl=0', 'regnet=Ende'],
    ),
    // (Too long for a line of a small phone at large text, with another word.)
    (
      'Unsere Nachbarin hat gestern weitergearbeitet.',
      ['hat', 'weitergearbeitet'],
    ),
  ])
    sentence: (sentence, words),
};

WordRail _rail(
  LooseWord ask, {
  double width = 302,
  double scale = 1,
  List<double> sizes = ExerciseMetrics.sentence,
}) => WordRail.of(
  ask,
  style: (size) => ExerciseMetrics.givenStyle(AppTheme.light.textTheme, size),
  bold: (size) => ExerciseMetrics.answerStyle(AppTheme.light.textTheme, size),
  tags: AppTheme.light.textTheme.labelMedium!.copyWith(height: 1.2),
  scaler: TextScaler.linear(scale),
  width: width,
  sizes: sizes,
);

/// Every one of them, on papers from the smallest phone's to a large one's, and
/// at text from the usual size to the largest.
Iterable<(WordRail, String)> get _rails sync* {
  for (final MapEntry(key: sentence, value: (_, words)) in _asks.entries) {
    final ask = _ask(sentence, words);
    for (final width in [232.0, 287.0, 302.0, 342.0]) {
      for (final (scale, sizes) in [
        (1.0, ExerciseMetrics.sentence),
        (1.3, ExerciseMetrics.sentence),
        (1.6, ExerciseMetrics.belowLeast(const TextScaler.linear(1.6))),
      ]) {
        yield (
          _rail(ask, width: width, scale: scale, sizes: sizes),
          '$sentence, $width wide, x$scale',
        );
      }
    }
  }
}

/// What a line may reach over its end, as long as a tile is on it.
double _spill(WordRail rail) =>
    rail.size <= ExerciseMetrics.sentence.last ? 12 : 0;

void main() {
  group('its lines', () {
    test(
      'have the room for the pill wherever it goes: nothing reaches over the '
      'paper, and no word lies on another',
      () {
        for (final (rail, why) in _rails) {
          final others = rail.ask.others;
          for (final (s, spot) in rail.spots.indexed) {
            final set = rail.lay(open: s, gap: rail.seated.width);
            final seat = Rect.fromCenter(
              center: Offset(set.middles[s], rail.middleOf(spot.line)),
              width: rail.seated.width,
              height: rail.seated.height,
            );
            expect(seat.left, greaterThanOrEqualTo(-0.01), reason: why);
            expect(
              seat.right,
              lessThanOrEqualTo(rail.width + _spill(rail) + 0.01),
              reason: why,
            );
            for (var line = 0; line < rail.lines; line++) {
              var x = 0.0;
              for (var i = 0; i < others.length; i++) {
                if (rail.lineOf(i) != line) continue;
                final width = rail.measure.width(rail.otherAt(i, spot.place));
                expect(
                  set.lefts[i],
                  greaterThanOrEqualTo(x - 0.01),
                  reason: why,
                );
                x = set.lefts[i] + width;
                expect(
                  x,
                  lessThanOrEqualTo(rail.width + _spill(rail) + 0.01),
                  reason: why,
                );
                if (line == spot.line) {
                  final word = Rect.fromLTWH(
                    set.lefts[i],
                    rail.topOf(line),
                    width,
                    rail.measure.height,
                  );
                  expect(
                    word.deflate(0.5).overlaps(seat),
                    isFalse,
                    reason: why,
                  );
                }
              }
            }
          }
        }
      },
    );

    test('the finished sentence stands within the paper, one space between '
        'its words', () {
      for (final (rail, why) in _rails) {
        final frame = rail.finished(rail.right);
        for (final word in frame.words) {
          expect(
            word.rect.right,
            lessThanOrEqualTo(rail.width + 0.01),
            reason: why,
          );
        }
        for (var i = 1; i < frame.words.length; i++) {
          final a = frame.words[i - 1], b = frame.words[i];
          if (a.line != b.line) {
            expect(b.rect.left, 0, reason: why);
            continue;
          }
          final part = b.id == WordRail.mark;
          expect(
            b.rect.left - a.rect.right,
            moreOrLessEquals(part ? 0 : rail.measure.space, epsilon: 0.01),
            reason: '$why: ${a.text} ${b.text}',
          );
        }
        expect(
          [
            for (final whole in frame.whole)
              whole.map((i) => frame.words[i].text).join(),
          ].join(' '),
          rail.ask.sentence,
        );
      }
    });

    test('the loose word\'s clause has lines of its own where that takes no '
        'more of them', () {
      final rail = _rail(
        _ask('Er schläft, weil er krank ist.', ['weil=0', 'ist=Ende']),
      );
      expect(rail.lines, 2);
      expect([for (var i = 0; i < 5; i++) rail.lineOf(i)], [0, 0, 1, 1, 1]);
      expect({for (final spot in rail.spots) spot.line}, {1});
    });

    test('two of them, or three with small letters', () {
      for (final (rail, why) in _rails) {
        if (rail.size > ExerciseMetrics.sentence.last) {
          expect(
            rail.lines,
            lessThanOrEqualTo(ExerciseMetrics.lines),
            reason: why,
          );
        }
      }
    });
  });

  group('its places', () {
    test(
      'are each there once, and at a line\'s end and the next one\'s start',
      () {
        for (final (rail, why) in _rails) {
          final LooseWord(:from, :to) = rail.ask;
          expect(
            {for (final spot in rail.spots) spot.place},
            {for (var place = from; place <= to; place++) place},
            reason: why,
          );
          for (var place = from; place <= to; place++) {
            final its = rail.spots.where((s) => s.place == place).toList();
            expect(its.length, lessThanOrEqualTo(2), reason: why);
            expect(its.where((s) => s.docks), hasLength(1), reason: why);
            if (its case [final a, final b]) {
              expect((a.ends, b.opens, b.line - a.line), (true, true, 1));
            }
          }
          expect(rail.spots[rail.right].place, rail.ask.at);
        }
      },
    );

    test('each has a dock on the rail, 48 pt from the next one, and none under '
        'a word', () {
      expect(WordRail.touch, 48);
      for (final (rail, why) in _rails) {
        final set = rail.lay(docks: true), docks = rail.docks.entries.toList();
        expect(docks, hasLength(rail.ask.places.length));
        for (final MapEntry(:key, :value) in docks) {
          final line = rail.spots
              .firstWhere((s) => s.docks && s.place == key)
              .line;
          expect(value.dy, rail.railOf(line), reason: why);
          // (It may lie a little over the line's end, never near the edge.)
          expect(value.dx - WordRail.dot / 2, greaterThanOrEqualTo(0));
          expect(
            value.dx + WordRail.dot / 2,
            lessThanOrEqualTo(rail.width + ExerciseMetrics.inset - 8),
            reason: why,
          );
          for (final other in docks) {
            if (other.key == key || other.value.dy != value.dy) continue;
            expect(
              (other.value.dx - value.dx).abs(),
              greaterThanOrEqualTo(WordRail.touch - 0.01),
              reason: why,
            );
          }
          // The dot lies between the words, not under one.
          for (var i = 0; i < rail.ask.others.length; i++) {
            if (rail.lineOf(i) != line) continue;
            final left = set.lefts[i];
            final right = left + rail.measure.width(rail.otherAt(i, null));
            final free =
                value.dx + WordRail.dot / 2 <= left + 0.01 ||
                value.dx - WordRail.dot / 2 >= right - 0.01;
            expect(free, isTrue, reason: '$why: ${rail.ask.others[i]}');
          }
        }
      }
    });

    test('a finger\'s magnet finds each of them over its own stretch of the '
        'line', () {
      for (final (rail, why) in _rails) {
        final magnet = Magnet(rail.places, rest: Offset(rail.width / 2, 400));
        for (final (s, spot) in rail.spots.indexed) {
          final stretch = rail.places[s];
          for (final x in [stretch.left + 9, stretch.right - 9]) {
            if (stretch.width < 18) continue;
            expect(
              magnet.nearest(Offset(x, rail.middleOf(spot.line)), now: null),
              s,
              reason: why,
            );
          }
        }
      }
    });
  });

  group('its pill', () {
    test('is wide enough for the word in bold, with a capital letter, too', () {
      for (final (rail, why) in _rails) {
        final wide = rail.bold.width(LooseWord.opening(rail.ask.word));
        expect(
          rail.seated.width,
          greaterThanOrEqualTo(wide + 2 * rail.pad),
          reason: why,
        );
        // On its line it leaves the one above and the one below alone.
        expect(rail.seated.height, lessThan(rail.topOf(1)), reason: why);
      }
    });

    test('lifted between two lines it is clear of the letters above it', () {
      for (final (rail, why) in _rails) {
        final top = rail.middleOf(1) - rail.lift - rail.seated.height / 2;
        // (The letters end a little over their box.)
        expect(top, greaterThan(rail.measure.height - 6), reason: why);
      }
    });
  });

  group('the sentence before', () {
    WordRail of(
      String from,
      String to,
      List<String> words,
      Map<String, String> same, {
      double width = 302,
    }) => _rail(
      LooseWord.of(change(from, to, words, same: same), rule: 'x')!,
      width: width,
    );

    String lines(WordRail rail) {
      final out = List.filled(rail.lines, '');
      for (final word in rail.was!.words) {
        out[word.line] = '${out[word.line]} ${word.text}'.trim();
      }
      return out.join(' / ');
    }

    test('stands on the same lines, one space between its words', () {
      final kann = of(
        'Ich esse heute nichts.',
        'Ich kann heute nichts essen.',
        ['kann', 'essen'],
        {'esse': 'v', 'essen': 'v'},
        width: 232,
      );
      expect(lines(kann), 'Ich esse / heute nichts');
      final weil = of(
        'Er schläft, denn er ist krank.',
        'Er schläft, weil er krank ist.',
        ['weil=0', 'ist=Ende'],
        {'denn': 'c', 'weil': 'c'},
      );
      expect(lines(weil), 'Er schläft, / denn er ist krank');
      for (final rail in [kann, weil]) {
        final was = rail.was!;
        for (final word in was.words) {
          final line = [
            for (final w in was.words)
              if (w.line == word.line) w,
          ];
          final i = line.indexOf(word);
          expect(
            word.left,
            i == 0
                ? 0
                : moreOrLessEquals(
                    line[i - 1].left +
                        rail.measure.width(line[i - 1].text) +
                        rail.measure.space,
                    epsilon: 0.01,
                  ),
          );
          if (word.other case final other?) {
            expect(word.line, rail.lineOf(other));
          }
        }
        // The full stop, too, behind the last of them.
        final last = was.words.last;
        expect(
          was.mark,
          moreOrLessEquals(
            last.left + rail.measure.width(last.text),
            epsilon: 0.01,
          ),
        );
      }
    });

    test('isn\'t there where nothing changed', () {
      expect(
        _rail(_ask('Er soll morgen nicht fahren.', ['soll', 'fahren'])).was,
        isNull,
      );
    });
  });

  group('a row that slides', () {
    testWidgets('goes to its places and is there after 610 ms', (tester) async {
      final row = SprungRow(tester);
      addTearDown(row.dispose);
      row.stand([0, 40, 90]);
      expect(row.moving, isFalse);
      row.go([0, 100, 150]);
      expect(row.moving, isTrue);
      await tester.pump();
      var before = row.at;
      for (var t = 0; t < ExerciseTiming.way.inMilliseconds; t += 16) {
        await tester.pump(const Duration(milliseconds: 16));
        final now = row.at;
        // (Never back, never past it, and the distance between the two stays.)
        expect(now[0], 0);
        expect(now[1], greaterThanOrEqualTo(before[1] - 0.001));
        expect(now[1], lessThanOrEqualTo(100.001));
        expect(now[2] - now[1], moreOrLessEquals(50, epsilon: 0.001));
        before = now;
      }
      expect(row.at[1], moreOrLessEquals(100, epsilon: 0.3));
      await tester.pumpAndSettle();
      expect(row.at, [0, 100, 150]);
      expect(row.moving, isFalse);
    });

    testWidgets('sent elsewhere on the way, it goes on from where it is and as '
        'fast as it is', (tester) async {
      final row = SprungRow(tester);
      addTearDown(row.dispose);
      row.stand([0]);
      row.go([100]);
      await tester.pump();
      final at = <double>[];
      for (var i = 0; i < 40; i++) {
        if (i == 8) row.go([-40]);
        await tester.pump(const Duration(milliseconds: 16));
        at.add(row.at.single);
      }
      // No jump: from one frame to the next its speed changes only little.
      for (var i = 2; i < at.length; i++) {
        final was = at[i - 1] - at[i - 2], now = at[i] - at[i - 1];
        expect((now - was).abs(), lessThan(8), reason: 'frame $i');
      }
      // (It goes a little farther before it turns.)
      expect(at[8], greaterThan(at[7]));
      await tester.pumpAndSettle();
      expect(row.at, [-40]);
    });

    testWidgets('that is sent to where it is stays still', (tester) async {
      final row = SprungRow(tester);
      addTearDown(row.dispose);
      row.stand([10, 20]);
      row.go([10, 20]);
      expect(row.moving, isFalse);
    });
  });

  test('the rule\'s sign is drawn in the finished sentence', () {
    final rail = _rail(
      _ask('Er schläft, weil er krank ist.', ['weil=0', 'ist=Ende']),
    );
    final frame = rail.finished(rail.right);
    expect(frame.show!.sign, RuleSign.place);
    expect([for (final w in frame.show!.words) w.tag], ['0', 'Ende']);
  });
}
