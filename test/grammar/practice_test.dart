// A rule's practice (2026-12-21): which exercises a card holds, what is kept
// of the learner's answers, and the round of six drawn from both.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/grammar/practice.dart';
import 'package:german_tutor_mobile/review/review_scheduler.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';

/// Data every type takes, its answer [n].
Json _data(String type, int n) => switch (type) {
  'gap' => {
    'sentence': 'Das ist ___.',
    'options': ['wort$n', 'x', 'y'],
  },
  'article' => {
    'noun': 'Wort$n',
    'article': const ['der', 'die', 'das'][n % 3],
  },
  'build' => {
    'sentence': 'Ich ___ ___.',
    'tiles': ['bin', 'hier$n'],
  },
  'choice' => {
    'prompt': 'Was ist richtig?',
    'options': ['a$n', 'b', 'c'],
  },
  'grammar.sort' => {
    'prompt': 'der oder die?',
    'en': 'der or die?',
    'columns': [
      {'de': 'der'},
      {'de': 'die'},
    ],
    'items': [
      for (var i = 0; i < 4; i++) {'de': 'w$n$i', 'column': i % 2},
    ],
  },
  'grammar.place' => {
    'thing': 'ball',
    'place': 'table',
    'relation': 'unter',
    for (final (way, article) in const [('into', 'den'), ('inside', 'dem')])
      way: {
        'de': 'Ball $n rollt unter $article Tisch.',
        'en': '$way $n',
        'show': {
          'sign': 'link',
          'words': [
            {'at': 3, 'word': 'unter'},
            {'at': 4, 'word': article},
          ],
          'de': way == 'into' ? 'Akkusativ' : 'Dativ',
          'en': '',
        },
      },
    'ask': n.isEven ? 'picture' : 'article',
    'answer': n % 3 == 0 ? 'into' : 'inside',
  },
  'grammar.endings' => {
    'word': 'wort$n',
    'en': 'word',
    'rows': [
      {'who': 'ich', 'form': 'wort[e]'},
      {'who': 'du', 'form': 'wort[st]'},
      {'who': 'er', 'form': 'wort[t]'},
    ],
    'offer': ['e', 'st', 't'],
  },
  _ => {
    'prompt': 'Frag!',
    'prompt_en': 'Ask!',
    'from': [
      {'id': 'a', 't': 'Du'},
      {'id': 'b', 't': 'kommst$n.'},
    ],
    'to': [
      {'id': 'b', 't': 'Kommst$n'},
      {'id': 'a', 't': 'du?'},
    ],
    'tap': 'b',
    'en': '',
  },
};

PracticeItem _item(String type, int n, {String level = 'A1'}) =>
    PracticeItem.maybe({
      ..._data(type, n),
      'id': 'i.$level.$type.$n',
      'type': type,
      'v': 1,
      'rev': 1,
      'level': level,
    })!;

/// A rule's exercises: [counts] of each type.
List<PracticeItem> _pool(Map<String, int> counts, {String level = 'A1'}) => [
  for (final MapEntry(key: type, value: count) in counts.entries)
    for (var n = 0; n < count; n++) _item(type, n, level: level),
];

const _rich = {
  'gap': 9,
  'choice': 2,
  'build': 2,
  'grammar.sort': 1,
  'grammar.endings': 1,
  'grammar.change': 1,
};

/// The round's exercises answered, all right.
PracticeMarks _allRight(PracticeMarks marks, List<PracticeItem> round) => round
    .fold(marks, (m, item) => m.answered(item.mark, right: true))
    .finished();

void main() {
  group('an exercise', () {
    test(
      'of a type a card doesn\'t ask, or without its level, is left out',
      () {
        Json json(String type, [Object? level = 'A1']) => {
          ..._data('gap', 1),
          'id': 'x',
          'type': type,
          'v': 1,
          'rev': 1,
          'level': level,
        };
        expect(PracticeItem.maybe(json('gap')), isNotNull);
        expect(PracticeItem.maybe(json('hear_pick')), isNull);
        expect(PracticeItem.maybe(json('crossword')), isNull);
        expect(PracticeItem.maybe(json('gap', null)), isNull);
        expect(PracticeItem.maybe({...json('gap'), 'v': 2}), isNull);
        expect(PracticeItem.maybe({..._data('gap', 1), 'level': 'A1'}), isNull);
      },
    );

    test('whose data is incomplete is never drawn', () {
      final broken = PracticeItem.maybe({
        'sentence': 'Ohne Wörter ___.',
        'id': 'x',
        'type': 'gap',
        'v': 1,
        'rev': 1,
        'level': 'A1',
      })!;
      expect(broken.step, isNull);
      final round = PracticeRound.draw(
        [broken, _item('gap', 1), _item('gap', 2)],
        level: TopicLevel.a1,
        seed: 1,
      );
      expect(round, hasLength(2));
      expect(round, isNot(contains(broken)));
    });

    test('its mark is six letters of its id, always the same', () {
      expect(PracticeItem.markOf('i.grammar-a0.gap.048a901d81'), '9l2vyp');
      expect(PracticeItem.markOf(''), hasLength(6));
      final marks = {
        for (var i = 0; i < 2000; i++)
          PracticeItem.markOf('i.grammar-a1.gap.$i'),
      };
      expect(marks, hasLength(2000));
      expect(marks, everyElement(matches(RegExp(r'^[0-9a-z]{6}$'))));
    });
  });

  group('what is kept', () {
    test('the last answer to an exercise counts, right or missed', () {
      final marks = PracticeMarks.none
          .answered('a', right: false)
          .answered('b', right: true)
          .answered('a', right: true)
          .answered('b', right: false);
      expect(marks.right, {'a'});
      expect(marks.missed, {'b'});
      expect(marks.times, 0);
      expect(marks.practised, isFalse);
      expect(marks.finished().practised, isTrue);
    });

    test('it goes into the card\'s state and comes back', () {
      final marks = const PracticeMarks(
        times: 2,
        right: {'aaaaaa', 'cccccc'},
        missed: {'bbbbbb'},
      );
      final state = marks.toState();
      expect(state, {'n': 2, 'r': 'aaaaaa cccccc', 'm': 'bbbbbb'});
      expect(
        PracticeMarks.fromState(
          jsonDecode(jsonEncode(state)) as Map<String, dynamic>,
        ),
        marks,
      );
      // A card from before the marks named exercises, and none at all.
      expect(PracticeMarks.fromState({'n': 3}).times, 3);
      expect(PracticeMarks.fromState({'n': 3}).unnamed, isTrue);
      expect(PracticeMarks.fromState(null), PracticeMarks.none);
      expect(PracticeMarks.fromState({'n': 'x', 'r': 7}), PracticeMarks.none);
    });

    test('never more than the backend takes (2,000 letters)', () {
      var marks = PracticeMarks.none;
      for (var i = 0; i < 600; i++) {
        marks = marks.answered(PracticeItem.markOf('$i'), right: i.isEven);
      }
      expect(marks.right, hasLength(PracticeMarks.keep));
      expect(marks.missed, hasLength(PracticeMarks.keep));
      expect(jsonEncode(marks.toState()).length, lessThan(2000));
      // The newest stay.
      expect(marks.missed, contains(PracticeItem.markOf('599')));
    });
  });

  group('a round', () {
    test('is six at the learner\'s own level, the same for the same seed', () {
      final all = [..._pool(_rich), ..._pool(_rich, level: 'A2')];
      for (var seed = 0; seed < 30; seed++) {
        final round = PracticeRound.draw(all, level: TopicLevel.a1, seed: seed);
        expect(round, hasLength(6));
        expect(round.toSet(), hasLength(6));
        expect(round.every((i) => i.level == TopicLevel.a1), isTrue);
        expect(
          PracticeRound.draw(all, level: TopicLevel.a1, seed: seed),
          round,
        );
      }
    });

    test(
      'where a rule has none at the level: the nearest below, else above',
      () {
        final all = [
          ..._pool({'gap': 3}),
          ..._pool({'gap': 3}, level: 'A2'),
        ];
        TopicLevel? at(TopicLevel l) => PracticeRound.levelFor(all, l);
        expect(at(TopicLevel.a0), TopicLevel.a1);
        expect(at(TopicLevel.a2), TopicLevel.a2);
        expect(at(TopicLevel.b2), TopicLevel.a2);
        expect(PracticeRound.levelFor(const [], TopicLevel.a1), isNull);
        expect(
          PracticeRound.draw(const [], level: TopicLevel.a1, seed: 1),
          isEmpty,
        );
      },
    );

    test('mixes its kinds: three longer ones at most while there are gaps, '
        'never a table first, never two alike side by side', () {
      const short = {'gap', 'article'};
      const tables = {'grammar.sort', 'grammar.endings'};
      for (var seed = 0; seed < 60; seed++) {
        final kinds = [
          for (final i in PracticeRound.draw(
            _pool(_rich),
            level: TopicLevel.a1,
            seed: seed,
          ))
            i.kind,
        ];
        expect(kinds.where((k) => !short.contains(k)), hasLength(3));
        expect(tables, isNot(contains(kinds.first)));
        for (var i = 1; i < kinds.length; i++) {
          expect(kinds[i], isNot(kinds[i - 1]), reason: '$kinds');
        }
      }
    });

    test('Wohin oder wo? is one of the longer kinds: one picture in a round, '
        'and never a table to the round', () {
      final all = _pool({..._rich, 'grammar.place': 3});
      for (final item in all.where((i) => i.kind == 'grammar.place')) {
        expect(item.step, isA<PlaceStep>());
        expect(item.table, isFalse);
        expect(item.answer, isNull);
      }
      var met = 0;
      for (var seed = 0; seed < 60; seed++) {
        final round = PracticeRound.draw(all, level: TopicLevel.a1, seed: seed);
        expect(round, hasLength(6));
        final places = round.where((i) => i.kind == 'grammar.place');
        expect(places.length, lessThanOrEqualTo(1), reason: 'seed $seed');
        met += places.length;
      }
      expect(met, greaterThan(10));
    });

    test('a rule without gaps gets its other kinds, each table once', () {
      final all = _pool({
        'choice': 6,
        'build': 6,
        'grammar.sort': 2,
        'grammar.change': 2,
      });
      for (var seed = 0; seed < 30; seed++) {
        final round = PracticeRound.draw(all, level: TopicLevel.a1, seed: seed);
        expect(round, hasLength(6));
        expect(round.where((i) => i.kind == 'grammar.sort'), hasLength(1));
        expect({for (final i in round) i.kind}, hasLength(4));
      }
    });

    test('what was missed comes back, four of them at most', () {
      final all = _pool(_rich);
      final missed = [for (final i in all.take(5)) i.mark];
      final marks = PracticeMarks(times: 1, missed: {...missed});
      for (var seed = 0; seed < 30; seed++) {
        final round = PracticeRound.draw(
          all,
          level: TopicLevel.a1,
          marks: marks,
          seed: seed,
        );
        expect(round, hasLength(6));
        expect(round.where((i) => missed.contains(i.mark)), hasLength(4));
      }
      // Two missed: both, and four others.
      final two = PracticeRound.draw(
        all,
        level: TopicLevel.a1,
        marks: PracticeMarks(times: 1, missed: {...missed.take(2)}),
        seed: 3,
      );
      expect([for (final i in two) i.mark], containsAll(missed.take(2)));
    });

    test('goes through them all before any comes again', () {
      for (final counts in [
        _rich, // 16
        {'gap': 12, 'grammar.sort': 2},
        {'gap': 6, 'article': 5, 'grammar.sort': 2, 'choice': 3},
      ]) {
        final all = _pool(counts);
        for (var seed = 0; seed < 20; seed++) {
          var marks = PracticeMarks.none;
          final met = <String>{};
          for (var n = 0; n < all.length ~/ 6; n++) {
            final round = PracticeRound.draw(
              all,
              level: TopicLevel.a1,
              marks: marks,
              seed: seed + n,
            );
            for (final i in round) {
              expect(met.add(i.mark), isTrue, reason: 'round $n of $counts');
            }
            marks = _allRight(marks, round);
          }
          // And with one more round, none is left out.
          for (var n = 0; n < 2; n++) {
            final round = PracticeRound.draw(
              all,
              level: TopicLevel.a1,
              marks: marks,
              seed: seed + 50 + n,
            );
            met.addAll(round.map((i) => i.mark));
            marks = _allRight(marks, round);
          }
          expect(met, hasLength(all.length), reason: '$counts');
        }
      }
    });

    test('doesn\'t ask for the same word twice while there are others', () {
      final all = [
        for (var n = 0; n < 12; n++) _item('gap', n % 6, level: 'A1'),
      ];
      // (Two exercises each for six answers.)
      final twins = [
        for (final (i, item) in all.indexed)
          PracticeItem.maybe({
            ..._data('gap', i % 6),
            'id': 'twin.$i',
            'type': 'gap',
            'v': 1,
            'rev': 1,
            'level': item.level.code,
          })!,
      ];
      for (var seed = 0; seed < 30; seed++) {
        final round = PracticeRound.draw(
          twins,
          level: TopicLevel.a1,
          seed: seed,
        );
        expect({for (final i in round) i.answer}, hasLength(6));
      }
    });
  });

  group('how much is practised', () {
    final all = [
      ..._pool(_rich),
      ..._pool({'gap': 8}, level: 'A2'),
    ];
    double share(PracticeMarks marks, [TopicLevel level = TopicLevel.a1]) =>
        PracticeRound.share(all, level: level, marks: marks);
    PracticeMarks right(Iterable<PracticeItem> items) =>
        PracticeMarks(times: 1, right: {for (final i in items) i.mark});

    test('twelve different ones right close the ring, or all there are', () {
      expect(share(PracticeMarks.none), 0);
      final a1 = all.where((i) => i.level == TopicLevel.a1);
      expect(share(right(a1.take(6))), 0.5);
      expect(share(right(a1.take(12))), 1);
      expect(share(right(a1)), 1);
      final a2 = all.where((i) => i.level == TopicLevel.a2);
      expect(share(right(a2.take(4)), TopicLevel.a2), 0.5);
      expect(share(right(a2), TopicLevel.a2), 1);
    });

    test('another level begins anew', () {
      final a1 = all.where((i) => i.level == TopicLevel.a1);
      expect(share(right(a1), TopicLevel.a2), 0);
    });

    test('a round from before counts a third; a card without practice is '
        'practised or not', () {
      expect(share(const PracticeMarks(times: 1)), closeTo(1 / 3, 1e-9));
      expect(share(const PracticeMarks(times: 5)), 1);
      expect(
        PracticeRound.share(
          const [],
          level: TopicLevel.a1,
          marks: const PracticeMarks(times: 1),
        ),
        1,
      );
    });
  });

  test('how a round went: at most one of six missed is known, half of it '
      'nearly', () {
    Recall how(int right, int of) =>
        PracticeRound.outcome(right: right, of: of);
    expect(
      [for (var r = 0; r <= 6; r++) how(r, 6)],
      [
        Recall.notYet,
        Recall.notYet,
        Recall.notYet,
        Recall.nearly,
        Recall.nearly,
        Recall.knew,
        Recall.knew,
      ],
    );
    expect(how(3, 4), Recall.nearly);
    expect(how(4, 4), Recall.knew);
  });
}
