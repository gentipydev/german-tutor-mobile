// The grammar cards' own three exercises (2026-12-21): words into columns, a
// table of endings, a sentence to change. How they go, right and wrong; that
// nothing else on the page moves; what a screen reader gets; how they look.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/grammar/scene.dart';
import 'package:german_tutor_mobile/pieces/pieces.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';
import 'package:german_tutor_mobile/widgets/ambient_backdrop.dart';
import 'package:german_tutor_mobile/widgets/grammar/endings_view.dart';
import 'package:german_tutor_mobile/widgets/grammar/stage/stage_painter.dart';
import 'package:german_tutor_mobile/widgets/notebook/notebook_parts.dart';

import '../course/course_harness.dart';
import '../topics/topic_harness.dart';
import 'answered_sentence_test.dart' show open;
import 'delivery.dart' show practiceAt, skipped;

const _plural = {
  'type': 'grammar.sort',
  'prompt': 'Wie ist der Plural?',
  'en': 'How is the plural made?',
  'columns': [
    {'de': '-e'},
    {'de': '-er'},
    {'de': '-s'},
  ],
  'items': [
    {'de': 'Tag', 'en': 'day', 'then': 'die Tage', 'column': 0},
    {'de': 'Kind', 'en': 'child', 'then': 'die Kinder', 'column': 1},
    {'de': 'Auto', 'en': 'car', 'then': 'die Autos', 'column': 2},
    {'de': 'Bild', 'en': 'picture', 'then': 'die Bilder', 'column': 1},
  ],
  'why': {
    'de': 'Den Plural lernt man am besten mit.',
    'en': 'Learn the plural along with the noun.',
  },
};
const _articles = {
  'type': 'grammar.sort',
  'prompt': 'der, die oder das?',
  'en': 'Which article?',
  'columns': [
    {'de': 'der', 'article': 'der'},
    {'de': 'die', 'article': 'die'},
    {'de': 'das', 'article': 'das'},
  ],
  'items': [
    {'de': 'Tisch', 'en': 'table', 'column': 0},
    {'de': 'Lampe', 'en': 'lamp', 'column': 1},
    {'de': 'Krankenhaus', 'en': 'hospital', 'column': 2},
    {'de': 'Bett', 'en': 'bed', 'column': 2},
  ],
};
const _lernen = {
  'type': 'grammar.endings',
  'word': 'lernen',
  'en': 'to learn',
  'rows': [
    {'who': 'ich', 'form': 'lern[e]'},
    {'who': 'du', 'form': 'lern[st]'},
    {'who': 'er, sie, es', 'form': 'lern[t]'},
    {'who': 'wir', 'form': 'lern[en]'},
  ],
  'offer': ['e', 'st', 't', 'en'],
  'why': {'de': 'Der Stamm bleibt: lern-', 'en': 'The stem stays: lern-'},
};
const _heute = {
  'type': 'grammar.change',
  'prompt': 'Beginne mit „Heute“: Was kommt dann?',
  'prompt_en': 'Start with Heute: what comes next?',
  'from': [
    {'id': 's', 't': 'Ich'},
    {'id': 'v', 't': 'trinke'},
    {'id': 't', 't': 'heute'},
    {'id': 'n', 't': 'Tee.'},
  ],
  'to': [
    {'id': 't', 't': 'Heute'},
    {'id': 'v', 't': 'trinke'},
    {'id': 's', 't': 'ich'},
    {'id': 'n', 't': 'Tee.'},
  ],
  'tap': 'v',
  'en': 'Today I\'m having tea.',
  'show': {
    'sign': 'place',
    'words': [
      {'at': 1, 'word': 'trinke', 'tag': '2'},
    ],
    'de': 'Das Verb steht auf Position 2.',
    'en': 'The verb stands in second place.',
  },
};

Finder _column(int i) => find.byKey(ValueKey('column-$i'));
Finder _ending(int i) => find.byKey(ValueKey('ending-$i'));
Finder _word(String id) => find.byKey(ValueKey('change-$id'));
Finder get _weiter => find.text('Weiter').hitTestable();

/// What a screen reader is given anywhere on the page.
List<String> _said(WidgetTester tester) => [
  for (final s in tester.widgetList<Semantics>(find.byType(Semantics)))
    ?s.properties.attributedLabel?.string,
];

void main() {
  group('Sortieren', () {
    /// Sorts the word on the paper: into its column, or [wrong].
    Future<String> sort(
      WidgetTester tester,
      SortStep step, {
      bool wrong = false,
    }) async {
      await until(tester, _column(0));
      final now = sortedNow(tester);
      final right = step.items.firstWhere((i) => i.de == now).column;
      await tester.tap(
        _column(wrong ? (right + 1) % step.columns.length : right),
      );
      await tester.pump();
      return now;
    }

    testWidgets('one word after the other, each into its finished form; the '
        'page waits at the end, and says what decides', (tester) async {
      final step = Pieces.parse(_plural) as SortStep;
      final log = await open(tester, step);
      expect(find.text('Wie ist der Plural?'), findsOneWidget);
      final columns = [for (var c = 0; c < 3; c++) tester.getRect(_column(c))];
      final came = <String>[];
      for (var n = 0; n < 4; n++) {
        came.add(await sort(tester, step));
        // Nothing but the words moves, however many a column holds.
        for (var t = 0; t < 30; t++) {
          await tester.pump(const Duration(milliseconds: 60));
          expect([
            for (var c = 0; c < 3; c++) tester.getRect(_column(c)),
          ], columns);
        }
      }
      expect(came.toSet(), {'Tag', 'Kind', 'Auto', 'Bild'});
      expect(log.answers, {0: true});
      expect(_said(tester), containsAll(['-e: die Tage', '-s: die Autos']));
      expect(
        _said(tester),
        contains(
          anyOf('-er: die Kinder, die Bilder', '-er: die Bilder, die Kinder'),
        ),
      );
      expect(find.text('Den Plural lernt man am besten mit.'), findsOneWidget);
      await frames(tester, 9000);
      expect(log.nexts, isEmpty);
      await tester.tap(_weiter);
      expect(log.firsts, [true]);
      expect(tester.takeException(), isNull);
    });

    testWidgets('one wrong: it still lands in its own column, and the answer '
        'is not right', (tester) async {
      final step = Pieces.parse(_articles) as SortStep;
      final log = await open(tester, step);
      final first = await sort(tester, step, wrong: true);
      await frames(tester, 2000);
      final column = step.items.firstWhere((i) => i.de == first).column;
      // (And its column says that it was.)
      expect(
        _said(tester),
        contains('${step.columns[column].de}. Noch nicht: $first'),
      );
      expect(log.answers, isEmpty);
      for (var n = 1; n < 4; n++) {
        await sort(tester, step);
        await frames(tester, 1500);
      }
      expect(log.answers, {0: false});
      await frames(tester, 800);
      expect(_weiter, findsOneWidget);
    });

    testWidgets('"Weiß nicht" shows the word its place; a second tap within '
        '250 ms changes nothing, one after 300 ms counts', (tester) async {
      final step = Pieces.parse(_articles) as SortStep;
      final log = await open(tester, step);
      await until(tester, _column(0));
      // (What the columns hold: "das: Bett. Noch nicht: Auto".)
      List<String> sorted() => [
        for (final s in _said(tester))
          if (RegExp(r'^(der|die|das)[:.] ').hasMatch(s))
            ...s
                .substring(3)
                .split(RegExp(r'[:.,] (?:Noch nicht: )?'))
                .where((word) => word.isNotEmpty),
      ];
      await tester.tap(find.text('Weiß nicht').hitTestable());
      // At once again, before the next word can be read: that was a slip.
      for (var t = 0; t < 240; t += 40) {
        await tester.tap(_column(t ~/ 40 % 3));
        await tester.pump(const Duration(milliseconds: 40));
      }
      expect(sorted(), hasLength(1));
      // Now it can, though the first is still on its way.
      await tester.pump(const Duration(milliseconds: 60));
      await sort(tester, step);
      expect(sorted(), hasLength(2));
      for (var n = 2; n < 4; n++) {
        await tester.pump(const Duration(milliseconds: 300));
        await sort(tester, step);
      }
      expect(log.answers, {0: false});
      await frames(tester, 1500);
      expect(find.text('Weiß nicht').hitTestable(), findsNothing);
    });

    testWidgets('a column is called what the exercise calls it, in the colour '
        'of its article', (tester) async {
      await open(
        tester,
        Pieces.parse({
          ..._articles,
          'prompt': 'Ich brauche …: den, die oder das?',
          'columns': const [
            {'de': 'den', 'article': 'der'},
            {'de': 'die', 'article': 'die'},
            {'de': 'das', 'article': 'das'},
          ],
        }),
      );
      expect(
        [
          for (final chip in tester.widgetList<ArticleChip>(
            find.byType(ArticleChip),
          ))
            (chip.article, chip.text),
        ],
        [('der', 'den'), ('die', 'die'), ('das', 'das')],
      );
      expect(find.text('den'), findsOneWidget);
      expect(find.text('der'), findsNothing);
    });

    testWidgets('with reduce motion a word stands in its column at once', (
      tester,
    ) async {
      final step = Pieces.parse(_plural) as SortStep;
      final log = await open(tester, step, reduceMotion: true);
      for (var n = 0; n < 4; n++) {
        await sort(tester, step);
        await tester.pump();
      }
      expect(log.answers, {0: true});
      expect(tester.binding.transientCallbackCount, 0);
    });
  });

  group('Endungen', () {
    Future<void> pick(WidgetTester tester, int i) async {
      await tester.tap(_ending(i));
      await tester.pump();
    }

    testWidgets('row by row; an ending can be used again; the whole table '
        'stands at the end', (tester) async {
      final step = Pieces.parse(_lernen) as EndingsStep;
      final log = await open(tester, step);
      expect(find.text('Welche Endung passt?'), findsOneWidget);
      expect(_said(tester), contains('ich: lern … '));
      final chip = tester.getRect(_ending(0));
      for (var i = 0; i < 4; i++) {
        await pick(tester, i);
        // (Another tap while it is on its way isn't taken.)
        await tester.tap(_ending(0), warnIfMissed: false);
        await frames(tester, 900);
        if (i < 3) expect(tester.getRect(_ending(0)), chip);
      }
      expect(log.answers, {0: true});
      expect(
        _said(tester),
        containsAll([
          'ich: lerne',
          'du: lernst',
          'er, sie, es: lernt',
          'wir: lernen',
        ]),
      );
      expect(find.text('Der Stamm bleibt: lern-'), findsOneWidget);
      await frames(tester, 9000);
      expect(log.nexts, isEmpty);
      await tester.tap(_weiter);
      expect(log.firsts, [true]);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a wrong one rolls over into the right one; "Weiß nicht" '
        'shows it', (tester) async {
      final step = Pieces.parse(_lernen) as EndingsStep;
      final log = await open(tester, step);
      await pick(tester, 2);
      await frames(tester, 700);
      // (Not yet: the wrong one is still being taken in.)
      expect(_said(tester), isNot(contains(startsWith('ich: lerne'))));
      await frames(tester, 1200);
      expect(_said(tester), contains('ich: lerne, noch nicht'));
      await tester.tap(find.text('Weiß nicht').hitTestable());
      await frames(tester, 1200);
      expect(_said(tester), contains('du: lernst, noch nicht'));
      await pick(tester, 2);
      await frames(tester, 900);
      await pick(tester, 3);
      await frames(tester, 900);
      expect(log.answers, {0: false});
    });

    test('what it asks, by what is missing', () {
      (String, String) of(List<String> forms, List<String> offer) =>
          EndingsStepView.headingOf(
            Pieces.parse({
              ..._lernen,
              'rows': [
                for (final (i, f) in forms.indexed) {'who': '$i', 'form': f},
              ],
              'offer': offer,
            }) as EndingsStep,
          );
      expect(
        of(['schl[a]fe', 'schl[ä]fst', 'schl[ä]ft'], ['a', 'ä']).$1,
        'Welcher Vokal passt?',
      );
      expect(
        of(['[bin]', '[bist]', '[ist]'], ['bin', 'bist', 'ist']).$1,
        'Welche Form passt?',
      );
      expect(
        of(
          ['freue [mich]', 'freust [dich]', 'freut [sich]'],
          ['mich', 'dich', 'sich'],
        ).$1,
        'Welche Form passt?',
      );
      expect(
        of(
          ['[mein] Bruder', '[dein] Bruder', '[sein] Bruder'],
          ['mein', 'dein', 'sein'],
        ).$1,
        'Welche Form passt?',
      );
      expect(
        of(
          ['ein neu[er] Tisch', 'eine neu[e] Uhr', 'ein neu[es] Bett'],
          ['er', 'e', 'es'],
        ).$1,
        'Welche Endung passt?',
      );
    });

    testWidgets('with reduce motion an ending stands at once', (tester) async {
      final step = Pieces.parse(_lernen) as EndingsStep;
      final log = await open(tester, step, reduceMotion: true);
      for (final i in [0, 1, 0, 3]) {
        await pick(tester, i);
        await tester.pump(const Duration(milliseconds: 300));
      }
      expect(log.answers, {0: false});
      expect(_said(tester), contains('er, sie, es: lernt, noch nicht'));
    });
  });

  group('Satz umbauen', () {
    StagePainter? stage(WidgetTester tester) => tester
        .widgetList<CustomPaint>(find.byType(CustomPaint))
        .map((p) => p.painter)
        .whereType<StagePainter>()
        .firstOrNull;

    testWidgets('the right word: the others change places around it, "2" comes '
        'in under it, and the page goes on by itself', (tester) async {
      final step = Pieces.parse(_heute) as ChangeStep;
      final log = await open(tester, step);
      expect(stage(tester)!.pose.tags, isEmpty);
      // ("heute" isn't among them: the task has put it at the beginning.)
      expect(_said(tester), containsAll(['Ich', 'trinke', 'Tee']));
      expect(_word('t'), findsNothing);
      await tester.tap(_word('v'));
      await frames(tester, 520 + 420 + 100);
      expect(log.answers, {0: true});
      // The verb stands still from here on, whatever passes it.
      double verb() =>
          stage(tester)!.pose.letters
              .firstWhere((l) => l.text == 'trinke')
              .at
              .dx;
      final at = verb();
      for (var t = 0; t < 36; t++) {
        await tester.pump(const Duration(milliseconds: 50));
        expect(verb(), closeTo(at, 0.01));
      }
      final pose = stage(tester)!.pose;
      expect(pose.tags.single.text, '2');
      expect(_said(tester), contains('Heute trinke ich Tee.'));
      expect(find.text('Das Verb steht auf Position 2.'), findsOneWidget);
      expect(_weiter, findsOneWidget);
      await frames(tester, 5000);
      expect(log.firsts, [true]);
    });

    testWidgets('a wrong word fades, the right one lights, and the sentence '
        'changes all the same; the page waits', (tester) async {
      final step = Pieces.parse(_heute) as ChangeStep;
      final log = await open(tester, step);
      await tester.tap(_word('s'));
      await frames(tester, 400);
      expect(log.answers, {0: false});
      expect(stage(tester)!.pose.tags, isEmpty);
      await frames(tester, 4000);
      expect(_said(tester), contains('Heute trinke ich Tee.'));
      await frames(tester, 9000);
      expect(log.nexts, isEmpty);
      await tester.tap(_weiter);
      expect(log.firsts, [false]);
    });

    testWidgets('"Weiß nicht", and with reduce motion: the new sentence '
        'stands there at once', (tester) async {
      final step = Pieces.parse(_heute) as ChangeStep;
      final log = await open(tester, step, reduceMotion: true);
      await tester.tap(find.text('Weiß nicht').hitTestable());
      await frames(tester, 400);
      expect(log.answers, {0: false});
      final pose = stage(tester)!.pose;
      expect(pose.letters.map((l) => l.text), contains('trinke'));
      expect(pose.tags.single.opacity, 1);
    });

    group('what the task says itself of a word is no answer to it:', () {
      ChangeStep step(String prompt, String from, String to, String tap) {
        final before = sentenceWords(from), after = sentenceWords(to);
        List<Json> words(List<String> its) => [
          for (final word in its)
            {'id': bareWord(word).toLowerCase(), 't': word},
        ];
        return ChangeStep.fromJson({
          'prompt': prompt,
          'from': words(before),
          'to': words(after),
          'tap': tap,
        });
      }

      List<String> offered(ChangeStep step) => [
        for (final word in step.offered) bareWord(word.text),
      ];

      test('it is at the beginning already', () {
        expect(
          offered(
            step(
              'Beginne mit „Heute“: Was kommt dann?',
              'Es ist heute heiß.',
              'Heute ist es heiß.',
              'ist',
            ),
          ),
          ['Es', 'ist', 'heiß'],
        );
      });

      test('two words of it, and only there', () {
        final ask = ChangeStep.fromJson({
          'prompt': 'Beginne mit „Im Sommer“: Was kommt dann?',
          'from': [
            for (final (i, word) in sentenceWords(
              'Wir laufen im Sommer öfter als im Winter.',
            ).indexed)
              {'id': 'w$i', 't': word},
          ],
          'to': [
            for (final (id, word) in [
              (2, 'Im'), (3, 'Sommer'), (1, 'laufen'), (0, 'wir'), //
              (4, 'öfter'), (5, 'als'), (6, 'im'), (7, 'Winter.'),
            ])
              {'id': 'w$id', 't': word},
          ],
          'tap': 'w1',
        });
        expect(offered(ask), ['Wir', 'laufen', 'öfter', 'als', 'im', 'Winter']);
      });

      test('it isn\'t there any more', () {
        expect(
          offered(
            step(
              'Sag es ohne „muss“: Welcher Teil geht ans Ende?',
              'Ich muss früh auf stehen.',
              'Ich stehe früh auf.',
              'auf',
            ),
          ),
          ['Ich', 'früh', 'auf', 'stehen'],
        );
      });

      test('a word that is new says nothing of the others', () {
        expect(
          offered(
            step(
              'Verneine den Satz: Vor welches Wort kommt „nicht“?',
              'Er ist hungrig.',
              'Er ist nicht hungrig.',
              'hungrig',
            ),
          ),
          ['Er', 'ist', 'hungrig'],
        );
      });

      test('what is asked for always is; and never is there only one', () {
        final asked = step(
          'Beginne mit „kommt“: Und jetzt?',
          'Er kommt heute.',
          'Kommt er heute?',
          'kommt',
        );
        expect(offered(asked), ['Er', 'kommt', 'heute']);
        final short = step(
          'Beginne mit „Heute“: Was kommt dann?',
          'Regnet heute?',
          'Heute regnet?',
          'regnet',
        );
        expect(offered(short), ['Regnet', 'heute']);
      });

      test('over the real delivery', () {
        var asked = 0, named = 0;
        for (final level in [TopicLevel.a0, TopicLevel.a1, TopicLevel.a2]) {
          for (final item in practiceAt(level).values.expand((i) => i)) {
            if (item.step case final ChangeStep step) {
              asked++;
              final names = [
                for (final name in RegExp('„([^“]+)“').allMatches(step.prompt))
                  ...sentenceWords(name[1]!.toLowerCase()),
              ];
              final all = step.from.words, left = step.offered;
              expect(left.map((w) => w.id), contains(step.tap));
              expect(left.length, greaterThan(1));
              for (final word in all.toSet().difference(left.toSet())) {
                expect(names, contains(bareWord(word.text).toLowerCase()));
                expect(word.id, isNot(step.tap));
              }
              // (The first word is never the one that comes after itself.)
              if (step.prompt.startsWith('Beginne mit')) {
                named++;
                expect(
                  left.map((w) => w.id),
                  isNot(contains(step.to.words.first.id)),
                  reason: step.to.text,
                );
              }
            }
          }
        }
        expect(asked, greaterThan(70));
        expect(named, greaterThan(7));
      }, skip: skipped);
    });

    testWidgets('a part of a word is a button of its own', (tester) async {
      final step = Pieces.parse({
        ..._heute,
        'prompt': 'Sag es ohne „muss“: Welcher Teil geht ans Ende?',
        'from': [
          {'id': 's', 't': 'Ich'},
          {'id': 'm', 't': 'muss'},
          {'id': 'p', 't': 'auf', 'join': true},
          {'id': 'v', 't': 'stehen.'},
        ],
        'to': [
          {'id': 's', 't': 'Ich'},
          {'id': 'v', 't': 'stehe'},
          {'id': 'p', 't': 'auf.'},
        ],
        'tap': 'p',
        'show': null,
      }) as ChangeStep;
      await open(tester, step);
      final part = tester.getRect(_word('p')),
          rest = tester.getRect(_word('v'));
      expect(part.top, rest.top);
      expect(rest.left - part.right, inInclusiveRange(0, 12));
      await tester.tap(_word('p'));
      await frames(tester, 3500);
      expect(_said(tester), contains('Ich stehe auf.'));
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('each fits a small phone at large text', (tester) async {
    for (final data in [_plural, _articles, _lernen, _heute]) {
      final step = Pieces.parse(data);
      await open(
        tester,
        step,
        textScale: 1.8,
        size: const Size(320, 568),
        reduceMotion: true,
      );
      expect(tester.takeException(), isNull);
      await answer(tester, step, wrong: true);
      await frames(tester, 300);
      expect(tester.takeException(), isNull, reason: '${data['type']}');
      await tester.pumpWidget(const SizedBox());
    }
  });

  for (final (name, data, theme, scale, part) in [
    ('sort_light', _plural, AppTheme.light, 1.0, 2),
    ('sort_dark', _articles, AppTheme.dark, 1.0, 4),
    ('sort_light_large', _articles, AppTheme.light, 1.5, 4),
    ('endings_light', _lernen, AppTheme.light, 1.0, 2),
    ('endings_dark_large', _lernen, AppTheme.dark, 1.5, 4),
    ('change_open_light', _heute, AppTheme.light, 1.0, 0),
    ('change_dark', _heute, AppTheme.dark, 1.0, 1),
  ]) {
    testWidgets('looks: $name', (tester) async {
      final step = Pieces.parse(data);
      await open(tester, step, theme: theme, textScale: scale);
      switch (step) {
        // Its first word wrong, then right ones, as many as asked.
        case SortStep(:final items, :final columns):
          for (var n = 0; n < part; n++) {
            await until(tester, _column(0));
            final now = sortedNow(tester);
            final c = items.firstWhere((i) => i.de == now).column;
            await tester.tap(_column(n == 0 ? (c + 1) % columns.length : c));
            await frames(tester, 2300);
          }
        case EndingsStep(:final rows, :final offer):
          for (var n = 0; n < part; n++) {
            final i = offer.indexOf(rows[n].ending);
            await pickEnding(tester, n == 1 ? (i + 1) % offer.length : i);
          }
        default:
          if (part > 0) {
            await answer(tester, step);
            await frames(tester, 2600);
          }
      }
      await frames(tester, 800);
      await expectLater(
        find.byType(AmbientWash),
        matchesGoldenFile('goldens/exercise_$name.png'),
      );
    });
  }
}

Future<void> pickEnding(WidgetTester tester, int i) async {
  await tester.tap(_ending(i));
  await tester.pump();
  await frames(tester, 1700);
}
