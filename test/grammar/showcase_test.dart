// What a rule's showcase does (2026-12-23), as data: every entry of the table
// fits the scene that is live, word for word; what a scene that was changed
// gets instead; and the pictures' drawings.
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/grammar/scene.dart';
import 'package:german_tutor_mobile/grammar/showcase.dart';
import 'package:german_tutor_mobile/grammar/showcase_table.g.dart';
import 'package:german_tutor_mobile/widgets/grammar/showcase/rule_picture.dart';

import 'fake_grammar.dart';
import 'scene_test.dart' as pure;

/// A frame of its own, for the general rule.
SceneFrame frame(
  String chip,
  String text, {
  String? sign,
  List<(int, String)> words = const [],
  String de = '',
}) => RuleScene.fromJson({
  'frames': [
    for (var i = 0; i < 2; i++)
      {
        'chip': chip,
        'en': '',
        'words': [
          for (final (i, w) in text.split(' ').indexed) {'t': w, 'id': 'w$i'},
        ],
        if (sign != null)
          'show': {
            'sign': sign,
            'words': [
              for (final (at, word) in words) {'at': at, 'word': word},
            ],
            'de': de,
            'en': '',
          },
      },
  ],
}).frames.first;

void main() {
  final cards = {for (final c in fixtureStages().cards) c.key: c};
  List<String> wordsOf(SceneFrame f) => [
    for (final w in sentenceWords(f.text)) bareWord(w),
  ];
  String plain(String s) => s.replaceAll(RegExp(r'[\[\]]'), '');

  /// What flies, as "Hund 3".
  List<String> given(StateCast state) => [
    for (final g in state.give) '${g.word} ${g.at.join(' ')}',
  ];

  group('the table', () {
    test('has an entry for each of the 42 rules, and no other', () {
      expect(showcaseTable.keys.toSet(), cards.keys.toSet());
      expect(showcaseTable, hasLength(42));
      expect(showcaseTable.values.fold(0, (n, c) => n + c.states.length), 169);
    });

    for (final MapEntry(key: rule, value: cast) in showcaseTable.entries) {
      test('$rule fits its scene, state by state', () {
        final scene = cards[rule]!.scene!;
        expect(cast.states, hasLength(scene.frames.length));
        // Nothing of it was put aside for the general rule.
        expect(RuleCast.of(rule, scene), same(cast));
        for (final (i, state) in cast.states.indexed) {
          final f = scene.frames[i], words = wordsOf(f);
          final why = '$rule, ${f.chip}: ${f.text}';
          expect(state.fits(f), isTrue, reason: why);
          // Each place it names is in the sentence, and in what it checks.
          final places = {
            for (final g in state.give) ...g.at,
            for (final l in state.lines) ...[l.from, l.to],
            ...state.keep.values.expand((at) => at),
          };
          for (final at in places) {
            expect(at, inInclusiveRange(0, words.length - 1), reason: why);
          }
          expect(
            state.words.keys,
            containsAll({
              for (final g in state.give) ...g.at,
              for (final l in state.lines) ...[l.from, l.to],
            }),
            reason: why,
          );
          // No place gets two words.
          final taken = [for (final g in state.give) ...g.at];
          expect(taken.toSet(), hasLength(taken.length), reason: why);
          for (final l in state.lines) {
            expect(l.from, isNot(l.to), reason: why);
          }
          // What comes back to the key is in the sentence, in its order.
          expect(state.form, isNotEmpty, reason: why);
          var after = -1;
          for (final word in state.form) {
            if (word == '…') continue;
            final at = words.indexWhere(
              (w) => w.toLowerCase() == plain(word).toLowerCase(),
              after + 1,
            );
            expect(at, greaterThan(after), reason: '$why: $word');
            after = at;
          }
          // A word that stays stood there in another state of the scene.
          for (final MapEntry(key: before, value: at) in state.keep.entries) {
            expect(before, isNot(i), reason: why);
            final was = wordsOf(scene.frames[before]);
            for (final at in at) {
              expect(was[at], isNot(words[at]), reason: why);
              expect(taken, contains(at), reason: why);
            }
          }
        }
        if (cast.picture case final picture?) {
          expect(picture.states, scene.frames.length);
        }
      });
    }

    test('ends a line as the list of 2026-12-23 has it: an arrow only at an '
        'accusative or a place one goes to, a point only at a dative', () {
      for (final MapEntry(key: rule, value: cast) in showcaseTable.entries) {
        for (final (i, state) in cast.states.indexed) {
          final f = cards[rule]!.scene!.frames[i];
          for (final l in state.lines) {
            if (l.bracket) expect(l.end, LineEnd.none, reason: f.text);
            if (l.end == LineEnd.point) {
              expect(f.show!.de, contains('Dativ'), reason: '$rule: ${f.text}');
            }
          }
        }
      }
    });
  });

  group('a scene that was changed', () {
    final scene = cards['conjugation.ending']!.scene!;
    RuleScene other(int i, String was, String now) => RuleScene.fromJson({
      'pin': scene.pin,
      'frames': [
        for (final (n, f) in scene.frames.indexed)
          {
            'chip': f.chip,
            'en': f.en,
            'words': [
              for (final (j, w) in f.text.split(' ').indexed)
                {'t': n == i && w == was ? now : w, 'id': 'w$j'},
            ],
            'show': {
              'sign': f.show!.sign.name,
              'words': [
                for (final w in f.show!.words)
                  {
                    'at': w.at,
                    'word': n == i ? w.word.replaceAll('wohn', 'leb') : w.word,
                  },
              ],
              'de': f.show!.de,
              'en': f.show!.en,
            },
          },
      ],
    });

    test('keeps its entries where they still fit, gets the general rule where '
        'not, and no picture', () {
      final cast = RuleCast.of(
        'conjugation.ending',
        other(1, 'wohnst', 'lebst'),
      );
      final live = showcaseTable['conjugation.ending']!;
      for (var i = 0; i < live.states.length; i++) {
        if (i != 1) expect(cast.states[i], same(live.states[i]));
      }
      expect(given(cast.states[1]), ['du 0']);
      expect(cast.states[1].form, ['Du', 'leb[st]']);
      expect(cast.byColumn, isTrue);
      expect(cast.picture, isNull);
      expect(live.picture, isNotNull);
    });

    test('with another number of states is the general rule\'s alone', () {
      final fewer = RuleScene.fromJson({
        'frames': [
          for (final f in scene.frames.take(3))
            {
              'chip': f.chip,
              'en': f.en,
              'words': [
                for (final (j, w) in f.text.split(' ').indexed)
                  {'t': w, 'id': 'w$j'},
              ],
            },
        ],
      });
      final cast = RuleCast.of('conjugation.ending', fewer);
      expect(cast.states, hasLength(3));
      expect(cast.picture, isNull);
      expect(cast.byColumn, isFalse);
      expect(cast.states[0].give.single.at, [0]);
    });

    test('and one that is no rule\'s gets it too', () {
      final cast = RuleCast.of(null, scene);
      expect(cast.states, hasLength(scene.frames.length));
      expect(cast.picture, isNull);
      expect(given(cast.states[1]), ['du 0']);
    });
  });

  group('the general rule', () {
    test('a word of the key that stands in the sentence, as it is or with the '
        'same first three letters', () {
      final s = StateCast.general(frame('heute', 'Heute lerne ich.'));
      expect(given(s), ['heute 0']);
      final t = StateCast.general(frame('fahren', 'Er kann gut fahrend.'));
      expect(given(t), ['fahren 3']);
      expect(
        StateCast.general(frame('gehen', 'Er ging nach Hause.')).give,
        isEmpty,
      );
    });

    test('an article goes with its noun', () {
      final s = StateCast.general(
        frame('der Hund', 'Ich sehe den Hund und den Ball.'),
      );
      expect(given(s), ['der 2', 'Hund 3']);
      // Without its noun in the sentence neither goes.
      expect(
        StateCast.general(frame('der Hund', 'Ich sehe den Ball.')).give,
        isEmpty,
      );
    });

    test('a line starts at the word that decides, whichever was pressed', () {
      final s = StateCast.general(
        frame(
          'der Hund',
          'Ich sehe den Hund.',
          sign: 'link',
          words: [(1, 'sehe'), (2, 'd[en]')],
          de: 'Im Akkusativ wird aus der den.',
        ),
        rule: 'case.accusative',
      );
      expect(s.lines, [const CastLine(1, 2, end: LineEnd.arrow, back: true)]);
      expect(s.lines.single.cause, 2);
      final t = StateCast.general(
        frame(
          'mit',
          'Ich fahre mit dem Bus.',
          sign: 'link',
          words: [(2, 'mit'), (3, 'd[em]')],
          de: 'mit + Dativ',
        ),
        rule: 'case.dative_preposition',
      );
      expect(t.lines, [const CastLine(2, 3, end: LineEnd.point)]);
      expect(t.lines.single.cause, 2);
    });

    test('an article comes back in its colour, with its noun', () {
      final f = pure.scene('a1_article').frames.first;
      final s = StateCast.general(f);
      expect(s.form, ['[Der]', '[Tisch]']);
    });

    test('finds nothing: nothing flies, and what the sign is about comes back, '
        'with the rest left out', () {
      final s = StateCast.general(
        frame(
          'Frage',
          'Kommst du heute mit?',
          sign: 'bracket',
          words: [(0, 'Kommst'), (3, 'mit')],
          de: 'kommst … mit',
        ),
      );
      expect(s.give, isEmpty);
      expect(s.lines.single.bracket, isTrue);
      expect(s.form, ['Kommst', '…', 'mit']);
    });
  });

  group('the pictures', () {
    test('draw what there is a drawing of', () {
      final known = ShowcaseDrawings.names.toSet();
      for (final MapEntry(key: rule, value: cast) in showcaseTable.entries) {
        final names = switch (cast.picture) {
          ThingPicture(:final things) => {for (final t in things) t.drawing},
          PairPicture(:final pairs) => {
            for (final p in pairs) ...[p.a, p.b],
          },
          _ => const <String>{},
        };
        expect(known, containsAll(names), reason: rule);
      }
      for (final name in known) {
        final strokes = ShowcaseDrawings.strokes(name);
        expect(strokes, isNotEmpty, reason: name);
        for (final path in strokes) {
          // (Along the stroke: its bounds count a curve's control points.)
          for (final metric in path.computeMetrics()) {
            for (var i = 0; i <= 20; i++) {
              final at = metric
                  .getTangentForOffset(metric.length * i / 20)!
                  .position;
              expect(at.dx, inInclusiveRange(0, 24), reason: name);
              expect(at.dy, inInclusiveRange(0, 24), reason: name);
            }
          }
        }
      }
      expect(ShowcaseDrawings.strokes('unicorn'), isEmpty);
    });

    test('with a line of time stand in the accent\'s light alone', () {
      for (final MapEntry(key: rule, value: cast) in showcaseTable.entries) {
        if (cast.picture is! DayPicture) continue;
        final scene = cards[rule]!.scene!;
        for (var i = 0; i < scene.frames.length; i++) {
          expect(cast.lightOf(scene, i), isNull, reason: rule);
        }
      }
    });

    test('show what their drawing can', () {
      for (final MapEntry(key: rule, value: cast) in showcaseTable.entries) {
        switch (cast.picture) {
          case WhoPicture(:final meant, :final says):
            expect(says, hasLength(meant.length), reason: rule);
            expect(
              meant.expand((m) => m),
              everyElement(inInclusiveRange(0, 4)),
            );
          case CastPicture(:final meant):
            expect(
              meant.expand((m) => m),
              everyElement(inInclusiveRange(0, 3)),
            );
          case GiftPicture(:final to):
            expect(to, everyElement(inInclusiveRange(0, 2)));
          case DayPicture(:final day):
            expect(day, everyElement(inInclusiveRange(0, 1)));
          case ClockPicture(:final shows):
            expect(shows, everyElement(inInclusiveRange(0, 4)));
          case SizePicture(:final heights):
            expect(heights, everyElement(hasLength(3)));
          case CountPicture(:final many):
            for (final m in many) {
              expect(m.what, inInclusiveRange(0, 2));
              expect(m.count, inInclusiveRange(1, 2));
            }
          case FacePicture(:final mouth):
            expect(mouth, everyElement(inInclusiveRange(-1, 1.5)));
          case PlacePicture(:final at):
            for (final a in at) {
              expect(a.place, inInclusiveRange(0, 1));
            }
          case PairPicture() || ThingPicture() || null:
            break;
        }
      }
    });
  });
}
