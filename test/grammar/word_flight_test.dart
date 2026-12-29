// How the words of a sentence get to their places in the next one
// (2026-12-23): who stays, who flies and on which side, with whom; that in
// every change of every live scene no word ever runs into another; that a tap
// in the middle of a change makes nothing jump; and that text is laid out
// once.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/grammar/scene.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';
import 'package:german_tutor_mobile/widgets/exercise/exercise_metrics.dart';
import 'package:german_tutor_mobile/widgets/exercise/exercise_parts.dart';
import 'package:german_tutor_mobile/widgets/exercise/set_sentence.dart';
import 'package:german_tutor_mobile/widgets/grammar/change_view.dart';
import 'package:german_tutor_mobile/widgets/grammar/stage/laid_text.dart';
import 'package:german_tutor_mobile/widgets/grammar/stage/rule_scene_view.dart';
import 'package:german_tutor_mobile/widgets/grammar/stage/stage_change.dart';
import 'package:german_tutor_mobile/widgets/grammar/stage/stage_layout.dart';
import 'package:german_tutor_mobile/widgets/grammar/stage/stage_pose.dart';
import 'package:german_tutor_mobile/widgets/grammar/stage/stage_timing.dart';
import 'package:german_tutor_mobile/widgets/grammar/stage/word_flight.dart';

import 'delivery.dart' show practiceAt, skipped;
import 'fake_grammar.dart';
import 'ink.dart';

final _text = AppTheme.light.textTheme;
final _style = RuleSceneView.styleOf(_text);
final _tag = _text.labelMedium!.copyWith(height: 1.2);

/// The live scenes, by their rule.
final _scenes = {for (final c in fixtureStages().cards) c.key: c.scene!};

/// A sentence's room on its paper, on screens 320, 375 and 390 wide.
const _widths = [236.0, 291.0, 306.0];

StageMeasure _measure([double scale = 1, TextStyle? style]) =>
    StageMeasure(style: style ?? _style, scaler: TextScaler.linear(scale));

StageLayout _lay(RuleScene scene, StageMeasure measure, double width) =>
    FlightPlan.layOut(
      scene.frames,
      measure: measure,
      maxWidth: width,
      head: 26,
      pin: scene.pin,
    );

/// The change of the live scene [rule] from its state [a] to [b].
StageChange _change(String rule, int a, int b, {double width = 306}) {
  final measure = _measure();
  final frames = _lay(_scenes[rule]!, measure, width).frames;
  return StageChange(frames[a], frames[b], measure);
}

/// Each flight's words, and whether it goes over the line.
List<(String, bool)> _flights(StageChange change) => [
  for (final f in change.plan!.flights)
    (f.words.map((id) => change.to[id]!.text).join(' '), f.side < 0),
];

void main() {
  group('who stays, who flies', () {
    test('the heaviest run that keeps its order stays on the line', () {
      Set<String> run(String before, String after, {String? pin}) =>
          FlightPlan.heaviestRun(
            after.split(''),
            placeOf: before.indexOf,
            weightOf: (id) => id == pin ? 1.5 : 1,
          );
      expect(run('abcd', 'abcd'), {'a', 'b', 'c', 'd'});
      expect(run('abcd', 'dabc'), {'a', 'b', 'c'});
      expect(run('abcde', 'cabde'), {'a', 'b', 'd', 'e'});
      // Of two alike, the pinned one.
      expect(run('ab', 'ba', pin: 'a'), {'a'});
      expect(run('ab', 'ba', pin: 'b'), {'b'});
      expect(run('', ''), isEmpty);
    });

    test('weil: only the verb flies, over the others, to the end', () {
      final weil = _change('word_order.verb_final', 0, 1);
      expect(_flights(weil), [('bin.', true)]);
      expect(weil.plan!.fading, isEmpty);
      // The main clause stood where the clause begins from the start.
      expect(weil.from!['ich']!.line, 1);
      expect(weil.to['weil'] ?? weil.to['k']!, isA<PlacedWord>());
      expect(weil.to['k']!.line, 1);
      expect(weil.to['k']!.rect.left, 0);
    });

    test('two that trade places pass on both sides of the verb', () {
      final heute = _change('word_order.verb_second', 0, 1);
      expect(_flights(heute), [('ich', true), ('Heute', false)]);
      for (var t = 0.0; t <= 1; t += 0.05) {
        final verb = heute.poseAt(t).letters.where((l) => l.word == 'gehe');
        expect(verb.single.at, heute.to['gehe']!.rect.topLeft);
      }
    });

    test('words that stand together fly together, on one tile', () {
      final kino = _change('word_order.verb_second', 1, 2);
      expect(_flights(kino), [('heute.', true), ('Ins Kino', false)]);
      expect(kino.poseAt(0.3).flying, hasLength(2));
    });

    test('the word the sign is about has its way over the line first', () {
      // (Anna's way is the shorter one.)
      final wann = _change('question.word', 0, 2);
      expect(_flights(wann), [('Wann', true), ('Anna', false)]);
    });

    test('one that has to change its line leaves and comes in', () {
      final narrow = _change('separable.prefix', 0, 1, width: 170);
      expect(narrow.plan!.fading, {'morgen'});
      for (final id in narrow.plan!.fading) {
        expect(narrow.plan![id], isNull);
        Iterable<PosedLetters> at(double ms) => narrow
            .poseAt(ms / narrow.duration.inMilliseconds)
            .letters
            .where((l) => l.word == id);
        expect(at(20).first.at, narrow.from![id]!.rect.topLeft);
        expect(at(400), isEmpty);
        expect(at(1100).first.at, narrow.to[id]!.rect.topLeft);
      }
    });

    test('where words fly there is room: over the line, and under it', () {
      final measure = _measure();
      final scene = _scenes['question.word']!;
      final step = measure.height + StageLayout.underLine;
      // (Its signs only light: by themselves they need less.)
      expect(StageLayout.underFor(scene.frames.map((f) => f.show?.sign)), 8);
      final layout = _lay(scene, measure, 306);
      expect(layout.frames.first.words.first.rect.top, 4);
      expect(layout.size.height % step, closeTo(4, 1));
      // Where nothing flies, nothing changes.
      final still = _lay(_scenes['conjugation.ending']!, measure, 306);
      expect(still.frames.first.words.first.rect.top, 0);
    });
  });

  group('no word runs into another', () {
    late final ink = TextInk(_style), tagInk = TextInk(_tag);

    /// How much a word covers of another at the worst, over [moments] of
    /// [change]. (What lies under a word in the air, on its tile, is hidden,
    /// not run into.)
    Future<(double, String)> worst(
      StageChange change, {
      required double scale,
      TextInk? of,
      int moments = 100,
    }) async {
      final letters = of ?? ink;
      Rect scaled(Rect box) => Rect.fromLTRB(
        box.left * scale,
        box.top * scale,
        box.right * scale,
        box.bottom * scale,
      );
      var most = 0.0, who = '';
      for (var i = 0; i <= moments; i++) {
        final pose = change.poseAt(i / moments);
        final boxes = <String, Rect>{};
        Future<void> add(Iterable<PosedLetters> runs) async {
          for (final l in runs) {
            if (l.opacity <= 0.5) continue;
            final box = scaled(letters[l.text] ?? await letters.look(l.text))
                .shift(l.at);
            boxes[l.word] = boxes[l.word]?.expandToInclude(box) ?? box;
          }
        }

        await add(pose.letters);
        for (final f in pose.flying) {
          if (f.solid <= 0.5) await add(f.letters);
        }
        // (A tag goes as the words over it are lifted: only those that stay on
        // their line could run into it.)
        final up = {
          for (final f in pose.flying)
            for (final l in f.letters) l.word,
        };
        for (final (n, tag) in pose.tags.indexed) {
          if (tag.opacity <= 0.5) continue;
          final box = scaled(tagInk[tag.text] ?? await tagInk.look(tag.text));
          boxes['tag $n'] = box.shift(tag.at - Offset(box.center.dx, 0));
        }
        final all = boxes.entries.toList();
        for (var x = 1; x < all.length; x++) {
          for (var y = 0; y < x; y++) {
            if (all[x].key.startsWith('tag') && up.contains(all[y].key)) {
              continue;
            }
            final part = covers(all[x].value, all[y].value);
            if (part > most) {
              most = part;
              who = '${all[y].key} and ${all[x].key} at $i';
            }
          }
        }
        // Two in the air keep off each other's tiles.
        for (final f in pose.flying) {
          for (final other in pose.flying) {
            if (identical(f, other) || f.solid <= 0.5) continue;
            expect(
              // (Their corners are round.)
              f.tile.deflate(4).overlaps(other.tile.deflate(4)),
              isFalse,
              reason:
                  'two tiles at $i: ${f.letters.map((l) => l.text)} '
                  '${f.tile}, ${other.letters.map((l) => l.text)} '
                  '${other.tile}',
            );
          }
        }
      }
      return (most, who);
    }

    /// Whether [frames] stand as others did: then it was looked at.
    final seen = <String>{};
    bool isNew(String of, PlacedFrame a, PlacedFrame b) => seen.add(
      [
        of,
        for (final f in [a, b])
          for (final w in f.words) '${w.id}${w.text}${w.rect}',
      ].join('|'),
    );

    for (final scale in [1.0, 1.3, 1.6]) {
      test('in any change of the live scenes, text at $scale', () async {
        final measure = _measure(scale);
        var changes = 0;
        for (final width in _widths) {
          for (final MapEntry(key: rule, value: scene) in _scenes.entries) {
            final frames = _lay(scene, measure, width).frames;
            for (final a in frames) {
              for (final b in frames) {
                if (identical(a, b)) continue;
                changes++;
                if (!isNew('$scale', a, b)) continue;
                final (part, who) = await worst(
                  StageChange(a, b, measure),
                  scale: scale,
                );
                expect(
                  part,
                  lessThan(0.1),
                  reason:
                      '$rule at $width: ${a.words.map((w) => w.text)} to '
                      '${b.words.map((w) => w.text)}: $who',
                );
              }
            }
          }
        }
        expect(changes, 3 * 556);
      });
    }

    test('in any sentence to change, as large as its paper sets it', () async {
      var n = 0;
      for (final (level, scale) in [
        (TopicLevel.a0, 1.0),
        (TopicLevel.a1, 1.0),
        (TopicLevel.a2, 1.6),
        (TopicLevel.a2, 1.0),
      ]) {
        for (final item in practiceAt(level).values.expand((i) => i)) {
          if (item.step case final ChangeStep step) {
            // (The paper's line on a phone 390 wide, and on one 320 wide.)
            for (final width in [302.0, 232.0]) {
              final (:measure, :layout) = ChangeStepView.layOut(
                step,
                text: _text,
                scaler: TextScaler.linear(scale),
                width: width,
              );
              final [was, will] = layout.frames;
              final (part, who) = await worst(
                StageChange(was, will, measure),
                scale: scale,
                of: TextInk(measure.style),
                moments: 50,
              );
              expect(part, lessThan(0.1), reason: '${step.to.text}: $who');
            }
            n++;
          }
        }
      }
      expect(n, greaterThan(70));
    }, skip: skipped);

    test('in any wrong sentence that becomes the right one', () async {
      var n = 0;
      Future<void> look(String rule, TopicStep? step) async {
        if (step is! ChoiceStep) return;
        for (final (width, scale) in [
          (302.0, 1.0),
          (232.0, 1.0),
          (232.0, 1.6),
        ]) {
          final set = SetSentence.all(
            step.options,
            show: step.show?.under(rule),
            style: (size) => ExerciseMetrics.givenStyle(_text, size),
            scaler: TextScaler.linear(scale),
            width: width,
            mends: true,
            head: SentencePaper.top,
          );
          for (final wrong in set.skip(1).where((s) => s.mends)) {
            final (part, who) = await worst(
              wrong.into(set.first),
              scale: scale,
              of: TextInk(wrong.measure.style),
              moments: 40,
            );
            expect(part, lessThan(0.1), reason: '${wrong.text} $width: $who');
            n++;
          }
        }
      }

      for (final card in fixtureStages().cards) {
        for (final step in card.exercises) {
          await look(card.key, step);
        }
      }
      expect(n, 3 * 40);
      if (skipped != false) return;
      for (final level in [TopicLevel.a0, TopicLevel.a1, TopicLevel.a2]) {
        for (final MapEntry(:key, :value) in practiceAt(level).entries) {
          for (final item in value) {
            await look(key, item.step);
          }
        }
      }
      expect(n, greaterThan(3 * 150));
    });

    test('nor when a tap comes in the middle of a change', () async {
      final measure = _measure();
      for (final MapEntry(key: rule, value: scene) in _scenes.entries) {
        final frames = _lay(scene, measure, 306).frames;
        for (final (i, a) in frames.indexed) {
          for (final (j, b) in frames.indexed) {
            if (i == j) continue;
            final change = StageChange(a, b, measure);
            if (change.plan!.flights.isEmpty) continue;
            for (final t in [0.06, 0.2, 0.35, 0.5, 0.7]) {
              // Back again, and on to the one after it.
              for (final next in {a, frames[(j + 1) % frames.length]}) {
                final (part, who) = await worst(
                  StageChange(change.caughtAt(t), next, measure),
                  scale: 1,
                  moments: 30,
                );
                expect(part, lessThan(0.1), reason: '$rule $i $j $t: $who');
              }
            }
          }
        }
      }
    });
  });

  group('one thing after the other', () {
    /// Every change of every live scene.
    Iterable<(String, StageChange)> all() sync* {
      final measure = _measure();
      for (final MapEntry(key: rule, value: scene) in _scenes.entries) {
        final frames = _lay(scene, measure, 306).frames;
        for (final a in frames) {
          for (final b in frames) {
            if (!identical(a, b)) yield (rule, StageChange(a, b, measure));
          }
        }
      }
    }

    test('from a tap to the sentence with its sign: 1.6 seconds at most', () {
      for (final (rule, change) in all()) {
        expect(
          change.duration,
          lessThanOrEqualTo(const Duration(milliseconds: 1600)),
          reason: rule,
        );
        // Its words stand by then, and have had their time.
        expect(change.stands, inInclusiveRange(0.2, 0.85), reason: rule);
      }
    });

    test(
      'a sign fades as the change begins, and comes once its words stand',
      () {
        for (final (rule, change) in all()) {
          final ms = change.duration.inMicroseconds / 1000;
          final whole = StageTiming.change.inMilliseconds;
          for (var i = 0; i <= 40; i++) {
            final t = i / 40, w = t * ms / whole;
            final pose = change.poseAt(t);
            final signs = pose.lines.length + pose.tags.length;
            if (w >= 0.2 && w <= change.stands) expect(signs, 0, reason: rule);
            // Nothing is in the air any more when it comes.
            if (w > change.stands) expect(pose.flying, isEmpty, reason: rule);
          }
          final end = change.poseAt(1), shown = change.to.show?.words;
          expect(
            end.lines.every((l) => l.drawn == 1 && l.opacity == 1),
            isTrue,
          );
          expect(
            end.tags,
            hasLength(shown?.where((w) => w.tag != null).length ?? 0),
          );
        }
      },
    );

    test('a word in the air passes clear of those that stay, however large '
        'they are', () async {
      var most = 0.0, passed = 0;
      for (final size in [...ExerciseMetrics.sentence, 29.0, 32.0]) {
        for (final (right, wrong) in [
          ('Heute trinke ich Tee.', 'Ich trinke heute Tee.'),
          ('Heute gehe ich ins Kino.', 'Heute ich gehe ins Kino.'),
        ]) {
          final set = SetSentence.all(
            [right, wrong],
            style: (size) => ExerciseMetrics.givenStyle(_text, size),
            scaler: TextScaler.noScaling,
            width: 400,
            sizes: [size],
            mends: true,
            head: SentencePaper.top,
          );
          final change = set.last.into(set.first);
          final ink = TextInk(set.first.measure.style);
          for (var i = 0; i <= 100; i++) {
            final pose = change.poseAt(i / 100);
            for (final f in pose.flying.where((f) => f.solid > 0.95)) {
              for (final l in pose.letters.where((l) => l.opacity > 0.5)) {
                final box = (ink[l.text] ?? await ink.look(l.text)).shift(l.at);
                final both = box.intersect(f.tile);
                if (both.width <= 1) continue;
                passed++;
                most = math.max(most, both.height / box.height);
              }
            }
          }
        }
      }
      expect(passed, greaterThan(100));
      expect(most, lessThan(0.05));
    });

    test('a word is lifted 26 points, more with larger text', () {
      double highest(StageChange change) => [
        for (var i = 0; i <= 100; i++)
          for (final f in change.poseAt(i / 100).flying)
            if (f.letters.isNotEmpty) change.to['v']!.rect.top - f.tile.top,
      ].reduce(math.max);
      expect(highest(_change('word_order.verb_final', 0, 1)), closeTo(26, 0.1));
      final large = _measure(1.6);
      final frames = _lay(_scenes['word_order.verb_final']!, large, 306).frames;
      expect(
        highest(StageChange(frames[1], frames[0], large)),
        closeTo(26 * 1.6, 0.1),
      );
    });

    // (Where the text is large and the phone small, the window begins there: until
    // 2026-12-29 the word was cut by it.)
    test('but over the first line only as far as there is room', () {
      /// How far over the first line the word that is carried is at the most, on a
      /// paper so [wide].
      double highest(double wide, double room) {
        final [right, wrong] = SetSentence.all(
          const ['Heute gehe ich ins Kino.', 'Heute ich gehe ins Kino.'],
          style: (size) => ExerciseMetrics.givenStyle(_text, size),
          scaler: TextScaler.noScaling,
          width: wide,
          sizes: const [22],
          mends: true,
          head: SentencePaper.top,
        );
        final change = wrong.into(right, room: room);
        expect(change.plan!.flights, hasLength(1));
        final line = change.to.words.first.rect.top;
        return [
          for (var i = 0; i <= 100; i++)
            for (final f in change.poseAt(i / 100).flying) line - f.tile.top,
        ].reduce(math.max);
      }

      expect(highest(400, double.infinity), closeTo(26, 0.1));
      expect(highest(400, 40), closeTo(26, 0.1));
      expect(highest(400, 12), closeTo(12, 0.1));
      // (From one line to the other, it is on the first only at one end.)
      expect(highest(130, double.infinity), greaterThan(20));
      expect(highest(130, 12), inInclusiveRange(8, 12));
    });
  });

  group('a tap in the middle of a change', () {
    late StageMeasure measure;

    /// Everything that shows, letter by letter: what, and where and how much.
    List<(String, List<double>)> shownIn(StagePose pose) {
      final marks = [
        ...pose.marks,
        for (final f in pose.flying) ...f.marks,
      ].where((m) => m.strength > 0.03).toList();
      return [
        for (final l in [
          ...pose.letters,
          for (final f in pose.flying) ...f.letters,
        ])
          if (l.opacity > 0.03)
            for (var i = 0; i < l.text.length; i++)
              (
                '${l.word} ${l.text[i]}',
                [
                  l.at.dx + measure.before(l.text, i),
                  l.at.dy,
                  20 * l.opacity,
                  10 * l.lit,
                ],
              ),
        // (Two side by side look like one.)
        for (final m in marks) ...[
          if (!marks.any((o) => (o.rect.right - m.rect.left).abs() < 0.5))
            ('mark from', [m.rect.left, m.rect.top, 20 * m.strength]),
          if (!marks.any((o) => (o.rect.left - m.rect.right).abs() < 0.5))
            ('mark to', [m.rect.right, m.rect.top, 20 * m.strength]),
        ],
        for (final l in pose.lines)
          if (l.opacity > 0.03) ('line', [20 * l.drawn, 20 * l.opacity]),
        for (final tag in pose.tags)
          if (tag.opacity > 0.03)
            (tag.text, [tag.at.dx, tag.at.dy, 20 * tag.opacity]),
        for (final f in pose.flying)
          if (f.solid > 0.03)
            ('tile', [f.tile.left, f.tile.top, f.tile.right, 20 * f.solid]),
      ];
    }

    test('makes nothing jump: the next one starts from there', () {
      measure = _measure();
      var n = 0;
      for (final MapEntry(key: rule, value: scene) in _scenes.entries) {
        final frames = _lay(scene, measure, 306).frames;
        for (final (i, a) in frames.indexed) {
          for (final (j, b) in frames.indexed) {
            if (i == j) continue;
            final change = StageChange(a, b, measure);
            for (final t in [0.06, 0.15, 0.3, 0.5, 0.7, 0.9]) {
              final next = frames[(j + 1 + n++ % 2) % frames.length];
              if (identical(next, b)) continue;
              final was = shownIn(change.poseAt(t));
              final is_ = shownIn(
                StageChange(change.caughtAt(t), next, measure).poseAt(0),
              );
              bool has(
                List<(String, List<double>)> all,
                (String, List<double>) x,
              ) => all.any(
                (o) =>
                    o.$1 == x.$1 &&
                    Iterable<int>.generate(x.$2.length)
                        .every((k) => (o.$2[k] - x.$2[k]).abs() < 1.2),
              );
              for (final x in was) {
                expect(has(is_, x), isTrue, reason: '$rule $i $j $t: lost $x');
              }
              for (final x in is_) {
                expect(has(was, x), isTrue, reason: '$rule $i $j $t: new $x');
              }
            }
          }
        }
      }
    });

    test('a word in the air flies on, on its side of the line', () {
      final change = _change('word_order.verb_second', 0, 1);
      final caught = change.caughtAt(0.3);
      expect(caught['ich']!.up, lessThan(-0.9));
      expect(caught['heute']!.up, greaterThan(0.9));
      final back = StageChange(caught, change.from!, change.measure);
      expect(_flights(back), containsAll([('Ich', true), ('heute', false)]));
    });

    test('the pinned word stays where it is, whatever has to pass it', () {
      final measure = _measure();
      final frames = _lay(
        _scenes['word_order.verb_second']!,
        measure,
        306,
      ).frames;
      for (final a in frames) {
        for (final b in frames) {
          for (final next in frames) {
            if (identical(a, b) || identical(b, next)) continue;
            final on = StageChange(
              StageChange(a, b, measure).caughtAt(0.3),
              next,
              measure,
            );
            for (var t = 0.0; t <= 1; t += 0.05) {
              final verb = on.poseAt(t).letters.where((l) => l.word == 'gehe');
              expect(verb.single.opacity, 1);
              expect(
                (verb.single.at - next['gehe']!.rect.topLeft).distance,
                lessThan(0.01),
              );
            }
          }
        }
      }
    });

    test('a sign that never came doesn\'t flash', () {
      final change = _change('word_order.verb_final', 0, 1);
      // The words are still on their way: "Ende" hasn't come.
      final caught = change.caughtAt(0.4);
      final on = StageChange(
        caught,
        _change('word_order.verb_final', 0, 3).to,
        change.measure,
      );
      for (var t = 0.0; t < 0.5; t += 0.05) {
        expect(on.poseAt(t).tags, isEmpty);
      }
    });
  });

  group('text is laid out once and kept', () {
    const ink = TextStyle(fontSize: 20, color: Color(0xFF000000));

    test('by what it says, its style and its scaler', () {
      final kept = LaidText();
      final word = kept.of('Haus', ink, TextScaler.noScaling);
      expect(kept.of('Haus', ink, TextScaler.noScaling), same(word));
      expect(kept.laidOut, 1);
      kept
        ..of('Haus.', ink, TextScaler.noScaling)
        ..of('Haus', ink.copyWith(fontSize: 21), TextScaler.noScaling)
        ..of('Haus', ink, const TextScaler.linear(1.6));
      expect(kept.laidOut, 4);
    });

    test('of too many, the one that wasn\'t used for longest goes', () {
      final kept = LaidText(most: 2);
      final a = kept.of('a', ink, TextScaler.noScaling);
      final b = kept.of('b', ink, TextScaler.noScaling);
      expect(kept.of('a', ink, TextScaler.noScaling), same(a));
      kept.of('c', ink, TextScaler.noScaling);
      expect(kept.of('a', ink, TextScaler.noScaling), same(a));
      expect(b.debugDisposed, isTrue);
      expect(a.debugDisposed, isFalse);
    });
  });
}
