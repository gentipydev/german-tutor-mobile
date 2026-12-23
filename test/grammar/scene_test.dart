// The stage of a grammar rule (2026-12-21), its pure half: what the app reads
// of a scene and of a sign, how one word turns into another, where every word
// stands and how it gets there.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/grammar/scene.dart';
import 'package:german_tutor_mobile/widgets/grammar/stage/stage_change.dart';
import 'package:german_tutor_mobile/widgets/grammar/stage/stage_layout.dart';
import 'package:german_tutor_mobile/widgets/grammar/stage/stage_pose.dart';
import 'package:german_tutor_mobile/grammar/word_change.dart';

const _root = 'catalog/types/grammar.scene/v1/examples';

Map<String, dynamic> _json(String name) =>
    (jsonDecode(File('$_root/$name.json').readAsStringSync())
            as Map<String, dynamic>)['data']
        as Map<String, dynamic>;

RuleScene scene(String name) => RuleScene.fromJson(_json('valid/$name'));

/// Every scene the catalog has for an example.
Map<String, RuleScene> allScenes() => {
  for (final file in Directory('$_root/valid').listSync().whereType<File>())
    file.uri.pathSegments.last.replaceAll('.json', ''): scene(
      file.uri.pathSegments.last.replaceAll('.json', ''),
    ),
};

final measure = StageMeasure(
  style: const TextStyle(fontFamily: 'AtkinsonHyperlegibleNext', fontSize: 21),
);

StageLayout lay(RuleScene s, {double width = 306}) =>
    StageLayout.of(s.frames, measure: measure, maxWidth: width, pin: s.pin);

/// What a change keeps, as words: "wohn", or "gr·er" for two runs.
String kept(String a, String b) => WordChange.of(
  a,
  b,
).kept.map((k) => b.substring(k.to, k.to + k.length)).join('·');

void main() {
  group('how a word turns into another', () {
    test('what stays is what the two have in common', () {
      expect(kept('wohne', 'wohnst'), 'wohn');
      expect(kept('der', 'den'), 'de');
      expect(kept('der', 'die'), 'd');
      expect(kept('ein', 'kein'), 'ein');
      expect(kept('machen', 'gemacht'), 'mach');
      expect(kept('fahre', 'fährst'), 'f·hr');
      expect(kept('Kind', 'Kinder'), 'Kind');
      expect(kept('Baum', 'Bäume'), 'B·um');
      expect(kept('muss', 'musste'), 'muss');
      expect(kept('mein', 'dein'), 'ein');
      expect(kept('morgen.', 'morgen?'), 'morgen');
    });

    test('a capital that comes or goes stays where it is', () {
      expect(kept('heute', 'Heute'), 'Heute');
      expect(kept('Ich', 'ich'), 'ich');
    });

    test('two words with little in common roll over whole', () {
      expect(kept('bin', 'sind'), 'in');
      expect(kept('ist', 'sind'), '');
      expect(kept('gut', 'besser'), '');
      final change = WordChange.of('ist', 'sind');
      expect(change.kept, isEmpty);
      expect(change.gone, [(from: 0, to: 3)]);
      expect(change.come, [(from: 0, to: 4)]);
    });

    test('what goes, what stays and what comes make up both words', () {
      for (final (a, b) in [
        ('wohne', 'wohnst'),
        ('gehen', 'gegangen'),
        ('der', 'dem'),
        ('gleich', 'gleich'),
        ('kann', 'können'),
        ('x', 'yy'),
      ]) {
        final change = WordChange.of(a, b);
        int lengthOf(List<LetterRange> r) =>
            r.fold(0, (n, x) => n + x.to - x.from);
        final stays = change.kept.fold(0, (n, k) => n + k.length);
        expect(stays + lengthOf(change.gone), a.length, reason: '$a → $b');
        expect(stays + lengthOf(change.come), b.length, reason: '$a → $b');
        for (final k in change.kept) {
          expect(
            a.substring(k.from, k.from + k.length).toLowerCase(),
            b.substring(k.to, k.to + k.length).toLowerCase(),
          );
        }
      }
    });
  });

  group('a sign', () {
    Map<String, dynamic> link() => {
      'sign': 'link',
      'words': [
        {'at': 2, 'word': 'mit'},
        {'at': 3, 'word': 'd[em]'},
      ],
      'de': 'mit + Dativ',
      'en': 'mit takes the dative',
    };

    test('is read with the letters that light', () {
      final show = RuleShow.maybe(link(), 'Ich fahre mit dem Bus.')!;
      expect(show.sign, RuleSign.link);
      expect(show.words.last.bare, 'dem');
      expect(show.words.last.lit, [(from: 1, to: 3)]);
      expect(show.words.first.lit, [(from: 0, to: 3)]);
      expect(show.words.first.whole, isTrue);
    });

    test('counts words at every space, a no-break one too', () {
      expect(sentenceWords('Ich komme aus\u00A0Berlin.'), hasLength(4));
      expect(bareWord('„Berlin.“'), 'Berlin');
      expect(RuleShow.maybe(link(), 'Ich fahre mit\u00A0dem Bus.'), isNotNull);
    });

    test('that doesn\'t fit its sentence is left out, never misplaced', () {
      expect(RuleShow.maybe(link(), 'Ich fahre heute mit dem Bus.'), isNull);
      expect(RuleShow.maybe(link(), 'Ich fahre mit'), isNull);
      expect(RuleShow.maybe(null, 'Ich fahre mit dem Bus.'), isNull);
      expect(
        RuleShow.maybe({...link(), 'sign': 'arrow'}, 'Ich fahre mit dem Bus.'),
        isNull,
      );
      expect(
        RuleShow.maybe({...link(), 'words': 'mit'}, 'Ich fahre mit dem Bus.'),
        isNull,
      );
      // Brackets that aren't closed light nothing.
      for (final word in ['d[em', 'dem]', 'd[]em']) {
        final open = {
          ...link(),
          'words': [
            {'at': 2, 'word': 'mit'},
            {'at': 3, 'word': word},
          ],
        };
        expect(RuleShow.maybe(open, 'Ich fahre mit dem Bus.'), isNull);
      }
      // A place needs its tag, an article its colour.
      expect(
        RuleShow.maybe({...link(), 'sign': 'place'}, 'Ich fahre mit dem Bus.'),
        isNull,
      );
      // A bracket holds two words, the first before the second.
      final back = {
        ...link(),
        'sign': 'bracket',
        'words': [
          {'at': 3, 'word': 'dem'},
          {'at': 2, 'word': 'mit'},
        ],
      };
      expect(RuleShow.maybe(back, 'Ich fahre mit dem Bus.'), isNull);
    });
  });

  group('a scene', () {
    test('every example of the catalog is read, its signs with it', () {
      for (final MapEntry(key: name, value: s) in allScenes().entries) {
        final json = _json('valid/$name');
        expect(s.frames, hasLength((json['frames'] as List).length));
        expect(s.pin, json['pin'], reason: name);
        for (final (i, f) in s.frames.indexed) {
          final raw = (json['frames'] as List)[i] as Map<String, dynamic>;
          expect(f.show != null, raw['show'] != null, reason: '$name $i');
          expect(f.text, isNot(contains('  ')));
        }
      }
    });

    test('words that are written together are one word of the sentence', () {
      final first = scene('a1_separable').frames.first;
      expect(first.text, 'dich morgen anrufen');
      expect(first.whole, [
        [0],
        [1],
        [2, 3],
      ]);
    });

    test('data that can\'t be played says so', () {
      for (final broken in [
        <String, dynamic>{},
        {'frames': <dynamic>[]},
        {
          'frames': [
            {
              'chip': 'a',
              'words': [
                {'id': 'a', 't': 'a'},
              ],
            },
          ],
        },
        {
          'frames': [
            for (var i = 0; i < 2; i++)
              {
                'words': [
                  {'id': 'a', 't': 'a'},
                ],
              },
          ],
        },
        {
          'frames': [
            for (final chip in ['a', 'b'])
              {
                'chip': chip,
                'words': [
                  {'id': 'a'},
                ],
              },
          ],
        },
      ]) {
        expect(() => RuleScene.fromJson(broken), throwsFormatException);
      }
    });
  });

  group('where the words stand', () {
    test('the pinned word stands at the same place in every state', () {
      for (final name in ['a1_verb_second', 'a0_ending']) {
        final s = scene(name);
        final layout = lay(s);
        expect(layout.pinned, isTrue, reason: name);
        final lefts = {for (final f in layout.frames) f[s.pin!]!.rect.left};
        expect(lefts, hasLength(1), reason: name);
        // Nothing stands left of the room.
        for (final f in layout.frames) {
          expect(f.words.first.rect.left, greaterThanOrEqualTo(0));
        }
      }
    });

    test('where it doesn\'t fit so, the pin is let go and lines break', () {
      final s = scene('a1_verb_second');
      final layout = lay(s, width: 150);
      expect(layout.pinned, isFalse);
      for (final f in layout.frames) {
        expect(f.words.first.rect.left, 0);
        expect(f.words.last.line, greaterThan(0));
        for (final w in f.words) {
          expect(w.rect.right, lessThanOrEqualTo(150.01));
        }
      }
      // Room for the state with the most lines.
      final rows = layout.frames.map((f) => f.words.last.line + 1);
      expect(
        layout.size.height,
        greaterThanOrEqualTo(
          rows.reduce((a, b) => a > b ? a : b) * measure.height,
        ),
      );
    });

    test('what is written together touches, and never breaks apart', () {
      final s = scene('a1_separable');
      final f = lay(s).frames.first;
      expect(f['rufe']!.rect.left, closeTo(f['an']!.rect.right, 0.01));
      for (var width = 80.0; width < 320; width += 10) {
        final narrow = lay(s, width: width).frames.first;
        expect(narrow['an']!.line, narrow['rufe']!.line, reason: '$width');
      }
    });

    test('every scene fits a small phone', () {
      for (final MapEntry(key: name, value: s) in allScenes().entries) {
        final layout = lay(s, width: 280);
        expect(layout.size.width, lessThanOrEqualTo(280.01), reason: name);
      }
    });
  });

  group('from one state to the next', () {
    StageChange change(
      RuleScene s,
      int a,
      int b, {
      double width = 306,
      String? rule,
    }) {
      final layout = StageLayout.of(
        [for (final frame in s.frames) frame.under(rule)],
        measure: measure,
        maxWidth: width,
        pin: s.pin,
      );
      return StageChange(layout.frames[a], layout.frames[b], measure);
    }

    /// Where each word's first letter is.
    Map<String, Offset> placesIn(StagePose p) {
      final out = <String, Offset>{};
      for (final l in [...p.letters, for (final f in p.flying) ...f.letters]) {
        final at = out[l.word];
        if (at == null || l.at.dx < at.dx) out[l.word] = l.at;
      }
      return out;
    }

    String read(StagePose p) =>
        (p.letters.toList()..sort((a, b) => a.at.dx.compareTo(b.at.dx)))
            .map((l) => l.text)
            .join();

    test('it starts as it was and ends as it will be', () {
      for (final MapEntry(key: name, value: s) in allScenes().entries) {
        for (var i = 1; i < s.frames.length; i++) {
          final way = change(s, i - 1, i, width: 1000);
          final end = way.poseAt(1);
          expect(
            read(end),
            s.frames[i].text.replaceAll(' ', ''),
            reason: '$name $i',
          );
          expect(end.letters.every((l) => l.opacity == 1), isTrue);
          expect(end.flying, isEmpty);
          expect(placesIn(end), {
            for (final w in way.to.words) w.id: w.rect.topLeft,
          }, reason: name);
          expect(placesIn(way.poseAt(0)), {
            for (final w in way.from!.words) w.id: w.rect.topLeft,
          }, reason: name);
        }
      }
    });

    test('words that trade places are carried over and under the others', () {
      final way = change(scene('a1_verb_second'), 0, 1);
      var over = 0.0, under = 0.0;
      for (var t = 0.0; t <= 1; t += 0.02) {
        final at = placesIn(way.poseAt(t));
        over = [over, at['ich']!.dy].reduce((x, y) => x < y ? x : y);
        under = [under, at['heute']!.dy].reduce((x, y) => x > y ? x : y);
        // The verb doesn't move at all.
        expect(
          (at['gehe']! - way.from!['gehe']!.rect.topLeft).distance,
          lessThan(0.001),
        );
        // What only makes room stays on its line.
        expect(at['kino']!.dy, 0);
      }
      expect(over, closeTo(-26, 0.1));
      expect(under, closeTo(26, 0.1));
    });

    test('an ending rolls inside its mark; the stem doesn\'t move', () {
      final way = change(scene('a0_ending'), 0, 1);
      expect(way.plan!.flights, isEmpty);
      final stem = {
        for (var t = 0.0; t <= 1; t += 0.05)
          way.poseAt(t).letters.firstWhere((l) => l.text == 'lern').at,
      };
      expect(stem, hasLength(1));
      // Its mark is there all along, from "e" to "st".
      for (var t = 0.0; t <= 1; t += 0.05) {
        expect(way.poseAt(t).marks.where((m) => m.strength == 1), hasLength(2));
      }
    });

    test('a part of a word travels to its place by itself', () {
      final way = change(scene('a1_separable'), 0, 1);
      final from = way.from!['an']!.rect.left, to = way.to['an']!.rect.left;
      final half = placesIn(way.poseAt(0.3))['an']!.dx;
      expect(
        half,
        inExclusiveRange(from < to ? from : to, from < to ? to : from),
      );
      expect(way.poseAt(1).lines.single.end, LineEnd.none);
    });

    test('the sign comes once the words stand: word, line, word', () {
      final way = change(scene('a2_dative'), 0, 1, rule: 'case.dative_verb');
      final early = way.poseAt(0.3);
      expect(early.lines, isEmpty);
      final late = way.poseAt(1);
      expect(late.lines.single.drawn, 1);
      expect(late.lines.single.end, LineEnd.point);
      expect(late.marks, hasLength(2));
      // The word that decides is marked softer than what it decides.
      expect(late.marks.first.strength, lessThan(late.marks.last.strength));
    });

    test('the first state only gets its sign: its words stand already', () {
      final stands = StageChange(
        null,
        lay(scene('a1_accusative')).frames[0],
        measure,
      );
      for (final t in [0.0, 0.5, 1.0]) {
        final p = stands.poseAt(t);
        expect(read(p), 'IchsehedenHund.');
        expect(p.letters.every((l) => l.opacity == 1), isTrue);
      }
      expect(stands.poseAt(0).marks, isEmpty);
    });

    test('caught on the way, the next change starts from there', () {
      final way = change(scene('a1_verb_second'), 0, 1);
      final at = placesIn(way.poseAt(0.3));
      final back = StageChange(way.caughtAt(0.3), way.from!, measure);
      for (final MapEntry(key: id, value: place) in placesIn(
        back.poseAt(0),
      ).entries) {
        expect((place - at[id]!).distance, lessThan(0.1), reason: id);
      }
    });

    test('an article\'s colour flows into the next', () {
      final marks = change(scene('a1_article'), 0, 1).poseAt(0.3).marks;
      expect(marks, hasLength(2));
      for (final m in marks) {
        expect(m.before, 'der');
        expect(m.article, 'die');
        expect(m.turn, inExclusiveRange(0, 1));
      }
    });
  });

  group('the lines', () {
    const mit = Rect.fromLTWH(10, 0, 30, 28),
        dem = Rect.fromLTWH(90, 0, 24, 28);

    test('a link is an open curve under the words', () {
      final box = RuleLines.link(mit, dem, sameLine: true).getBounds();
      expect(box.left, closeTo(mit.center.dx, 0.5));
      expect(box.right, closeTo(dem.center.dx, 0.5));
      expect(box.top, greaterThan(28));
      expect(box.bottom, lessThan(28 + 22));
      // Long ones don't dip out of their room.
      final far = RuleLines.link(
        mit,
        dem.translate(200, 0),
        sameLine: true,
      ).getBounds();
      expect(far.bottom, lessThan(28 + 22));
    });

    test('a bracket over two lines runs out and comes in again', () {
      final below = dem.translate(-60, 50);
      final path = RuleLines.bracket(
        mit,
        below,
        sameLine: false,
        left: 0,
        right: 200,
      );
      expect(path.computeMetrics(), hasLength(2));
      expect(path.getBounds().right, 200);
      expect(path.getBounds().left, 0);
    });
  });
}
