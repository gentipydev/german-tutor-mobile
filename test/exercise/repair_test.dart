// What was wrong becomes right in front of the learner (2026-12-23): first the
// reason, then the learner's own word turns into the right one with the row of
// its forms under the paper, another word steps down for the right one, and in a
// sentence in the wrong order the word that stands wrong is carried to its
// place.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/grammar/rule_task.dart';
import 'package:german_tutor_mobile/pieces/pieces.dart';
import 'package:german_tutor_mobile/widgets/exercise/answer_pill.dart';
import 'package:german_tutor_mobile/widgets/exercise/exercise_metrics.dart';
import 'package:german_tutor_mobile/widgets/exercise/exercise_parts.dart';
import 'package:german_tutor_mobile/widgets/exercise/form_strip.dart';
import 'package:german_tutor_mobile/widgets/exercise/set_sentence.dart';
import 'package:german_tutor_mobile/widgets/exercise/turning_word.dart';
import 'package:german_tutor_mobile/widgets/exercise/verdict.dart';
import 'package:german_tutor_mobile/widgets/grammar/task_views.dart';
import 'package:german_tutor_mobile/widgets/placement/answer_card.dart';
import 'package:german_tutor_mobile/widgets/topics/choice_view.dart';
import 'package:german_tutor_mobile/widgets/topics/single_step.dart';

import '../topics/topic_harness.dart';

Map<String, Object?> _gap(
  String sentence,
  List<String> options,
  List<Map<String, Object?>> words,
  String de,
) => {
  'type': 'gap',
  'sentence': sentence,
  'options': options,
  'en': '…',
  'show': {'sign': 'link', 'words': words, 'de': de, 'en': '…'},
};

final _mit = _gap(
  'Ich fahre mit ___ Bus zur Arbeit.',
  ['dem', 'den', 'der'],
  [
    {'at': 2, 'word': 'mit'},
    {'at': 3, 'word': 'd[em]'},
  ],
  'mit + Dativ',
);
final _geht = _gap(
  'Er ___ heute ins Kino.',
  ['geht', 'gehst', 'gehen'],
  [
    {'at': 0, 'word': 'Er'},
    {'at': 1, 'word': 'geh[t]'},
  ],
  'gehen: er geht',
);
final _warte = _gap(
  'Ich warte ___ den Bus.',
  ['auf', 'für', 'an'],
  [
    {'at': 1, 'word': 'warte'},
    {'at': 2, 'word': 'auf'},
  ],
  'warten auf + Akkusativ',
);
const _schwester = {
  'type': 'article',
  'noun': 'Schwester',
  'article': 'die',
  'en': 'the sister',
};
const _heute = {
  'type': 'choice',
  'prompt': 'Was ist richtig?',
  'options': [
    'Heute gehe ich ins Kino.',
    'Heute ich gehe ins Kino.',
    'Ich gehe morgen früh in den Zoo.',
  ],
  'en': 'Today I’m going to the cinema.',
  'show': {
    'sign': 'place',
    'words': [
      {'at': 1, 'word': 'gehe', 'tag': '2'},
    ],
    'de': 'Das Verb steht auf Position 2.',
    'en': 'The verb stands in second place.',
  },
};
const _kann = {
  'type': 'build',
  'sentence': 'Meine Schwester ___ ___ ___ ___.',
  'tiles': ['kann', 'schon', 'gut', 'schwimmen'],
  'en': 'My sister can already swim well.',
  'show': {
    'sign': 'bracket',
    'words': [
      {'at': 2, 'word': 'kann'},
      {'at': 5, 'word': 'schwimmen'},
    ],
    'de': 'Der Infinitiv steht am Ende.',
    'en': 'The infinitive goes to the end.',
  },
};

Future<StepRecorder> _open(
  WidgetTester tester,
  Map<String, Object?> data, {
  required String? rule,
  bool explains = true,
  bool help = true,
  bool reduceMotion = false,
  double scale = 1,
  Size size = const Size(390, 844),
}) async {
  final log = StepRecorder();
  await show(
    tester,
    page(
      SingleStepView(
        step: Pieces.parse(data),
        help: help,
        seed: 3,
        rule: rule,
        explains: explains,
        cues: log.cues,
        onAnswer: (right) => log.answer(0, right),
      ),
    ),
    reduceMotion: reduceMotion,
    textScale: scale,
    size: size,
  );
  await frames(tester, 1300);
  return log;
}

/// All of it, but for the last hair of its way.
final _full = closeTo(1, 0.01);

/// How much of [found] can be seen.
double _seen(WidgetTester tester, Finder found) => found.evaluate().isEmpty
    ? 0
    : [
        for (final e
            in find
                .ancestor(
                  of: found.first,
                  matching: find.byType(FadeTransition),
                )
                .evaluate())
          (e.widget as FadeTransition).opacity.value,
        for (final e
            in find
                .ancestor(of: found.first, matching: find.byType(Opacity))
                .evaluate())
          (e.widget as Opacity).opacity,
      ].fold(1, (all, o) => all * o);

FormStrip _strip(WidgetTester tester) => tester.widget(find.byType(FormStrip));

/// The words of the strip's cells, by where they stand.
List<String> _cells(WidgetTester tester) => [
  for (final cell in _strip(tester).row.cells) cell.form,
];

Rect _paper(WidgetTester tester) => tester.getRect(find.byType(PagePaper));

bool _turning() => find.byType(TurningWord).evaluate().isNotEmpty;

Finder _struck() =>
    find.byWidgetPredicate((w) => w is AnswerPill && w.look == CardLook.struck);

void main() {
  group('another form of the same word', () {
    testWidgets('first the reason under the row of forms, then the letters '
        'turn, and the paper stays where it is', (tester) async {
      final log = await _open(tester, _mit, rule: 'case.dative_preposition');
      await tester.tap(cardOf('den'));
      await tester.pump();
      expect(log.answers, {0: false});
      // Judged: the way on is there, and the forms.
      await frames(tester, 400);
      expect(weiter(), findsOneWidget);
      expect(_strip(tester).shown, isTrue);
      expect(_strip(tester).mended, isFalse);
      expect(_cells(tester), ['der', 'den', 'dem']);
      final paper = _paper(tester);
      // The reason comes under it, and can be read by the time anything changes.
      await frames(tester, 450);
      expect(
        _seen(tester, find.text('„den Bus“ ist Akkusativ.')),
        greaterThan(0.95),
      );
      expect(_seen(tester, find.text('mit + Dativ')), 0);
      // It still says what the learner said.
      expect(cardOf('den'), findsOneWidget);
      expect(lookOf(tester, 'den'), CardLook.chosen);
      expect(_strip(tester).mended, isFalse);
      // The letters turn where they are, the marker goes along.
      await frames(tester, 150);
      expect(cardOf('den'), findsNothing);
      expect(_turning(), isTrue);
      expect(_strip(tester).mended, isTrue);
      final gap = tester.getRect(cardOf('dem').first);
      // Then it is sage, and the rule shows itself.
      await frames(tester, 1800);
      expect(_turning(), isFalse);
      expect(lookOf(tester, 'dem'), CardLook.reveal);
      expect(_seen(tester, find.text('mit + Dativ')), _full);
      expect(_seen(tester, find.text('„den Bus“ ist Akkusativ.')), _full);
      expect(tester.getRect(cardOf('dem')).left, closeTo(gap.left, 0.5));
      expect(_struck(), findsNothing);
      expect(_paper(tester), paper);
      expect(log.firsts, isEmpty, reason: 'it waits for "Weiter"');
      await tester.tap(weiter());
      expect(log.firsts, [false]);
    });

    testWidgets('der, die, das in their colours; the person of a verb', (
      tester,
    ) async {
      await _open(tester, _schwester, rule: 'gender.noun');
      await tester.tap(cardOf('der'));
      await frames(tester, 3400);
      expect(_cells(tester), ['der', 'die', 'das']);
      expect(
        [for (final c in _strip(tester).row.cells) c.article],
        ['der', 'die', 'das'],
      );
      expect(lookOf(tester, 'die'), CardLook.reveal);
      await tester.pumpWidget(const SizedBox());

      await _open(tester, _geht, rule: 'conjugation.ending');
      await tester.tap(cardOf('gehst'));
      await frames(tester, 3400);
      expect(_cells(tester), ['gehst', 'geht', 'gehen']);
      expect(
        [for (final c in _strip(tester).row.cells) c.label],
        ['du', 'er, sie, ihr', 'wir, sie, Sie'],
      );
      expect(_seen(tester, find.text('„gehst“ gehört zu du.')), _full);
    });

    testWidgets('"Weiß nicht": the right word comes in, its form is marked', (
      tester,
    ) async {
      await _open(tester, _mit, rule: 'case.dative_preposition');
      await tester.tap(cardOf(null));
      await frames(tester, 2200);
      expect(lookOf(tester, 'dem'), CardLook.reveal);
      expect(_strip(tester).shown, isTrue);
      expect(_strip(tester).row.picked, isEmpty);
      expect(_cells(tester)[_strip(tester).row.right], 'dem');
      expect(_seen(tester, find.text('mit + Dativ')), _full);
    });

    testWidgets('a right answer gets no strip; from the tap to the sentence '
        'with its sign at most 1.6 s', (tester) async {
      await _open(tester, _mit, rule: 'case.dative_preposition');
      await tester.tap(cardOf('dem'));
      await tester.pump();
      await frames(tester, 1600);
      expect(lookOf(tester, 'dem'), CardLook.right);
      expect(_seen(tester, find.byType(FormStrip)), anyOf(0, 1));
      expect(
        find
            .byType(FormStrip)
            .evaluate()
            .every((e) => !(e.widget as FormStrip).shown),
        isTrue,
      );
      expect(_seen(tester, find.text('mit + Dativ')), _full);
      expect(tester.hasRunningAnimations, isFalse);
      await tester.pump(const Duration(seconds: 9));
    });

    testWidgets('without reasons (from B1 on) the letters still turn, once '
        'what decides has shown itself, and there is no strip', (tester) async {
      await _open(
        tester,
        _mit,
        rule: 'case.dative_preposition',
        explains: false,
        help: false,
      );
      await tester.tap(cardOf('den'));
      await tester.pump();
      await frames(tester, 800);
      expect(cardOf('den'), findsOneWidget);
      await frames(tester, 250);
      expect(_turning(), isTrue);
      expect(find.byType(FormStrip), findsNothing);
      await frames(tester, 1500);
      expect(lookOf(tester, 'dem'), CardLook.reveal);
      expect(_struck(), findsNothing);
    });

    testWidgets('the row says itself to a screen reader', (tester) async {
      final semantics = tester.ensureSemantics();
      await _open(tester, _mit, rule: 'case.dative_preposition');
      const said = 'Nominativ: der; Akkusativ: den; Dativ: dem';
      expect(find.bySemanticsLabel(said), findsNothing);
      await tester.tap(cardOf('den'));
      await frames(tester, 1000);
      expect(find.bySemanticsLabel(said), findsOneWidget);
      semantics.dispose();
    });
  });

  group('another word', () {
    testWidgets('steps down, struck through, once the reason could be read; '
        'then the right one comes in, and never over the reason', (
      tester,
    ) async {
      await _open(tester, _warte, rule: 'preposition.verb');
      await tester.tap(cardOf('für'));
      await tester.pump();
      await frames(tester, 850);
      expect(lookOf(tester, 'für'), CardLook.chosen);
      expect(find.byType(FormStrip), findsNothing);
      final why = find.textContaining('gehört zu anderen Verben');
      expect(_seen(tester, why), greaterThan(0.95));
      final reason = tester.getRect(why);
      for (var t = 0; t < 2000; t += 50) {
        await tester.pump(const Duration(milliseconds: 50));
        final right = cardOf('auf');
        if (right.evaluate().isEmpty || _seen(tester, right) < 0.05) continue;
        expect(tester.getRect(right).overlaps(reason), isFalse, reason: '$t');
      }
      expect(lookOf(tester, 'für'), CardLook.struck);
      expect(lookOf(tester, 'auf'), CardLook.reveal);
      expect(tester.getRect(cardOf('für')).overlaps(reason), isFalse);
      expect(_seen(tester, find.text('warten auf + Akkusativ')), _full);
    });
  });

  group('a sentence in the wrong order', () {
    testWidgets('of a choice stands on the paper, and becomes right there', (
      tester,
    ) async {
      final log = await _open(tester, _heute, rule: 'word_order.verb_second');
      await tester.tap(replyOf('Heute ich gehe ins Kino.'));
      await tester.pump();
      expect(log.answers, {0: false});
      // (It was read on its card: it stands only until it is seen that it is wrong.)
      await frames(tester, 750);
      MendingSentence mending() =>
          tester.widget(find.byType(MendingSentence).last);
      expect(mending().says, 'Heute ich gehe ins Kino.');
      expect(mending().progress.value, 0);
      // The verb is lifted, carried and set down; why, can be read meanwhile.
      await frames(tester, 400);
      expect(
        _seen(tester, find.textContaining('bei dir zwei Teile')),
        greaterThan(0.95),
      );
      final change = mending().change;
      expect([for (final f in change.plan!.flights) ...f.words], ['w1']);
      expect(change.poseAt(mending().progress.value).flying, isNotEmpty);
      await frames(tester, 1800);
      expect(mending().says, 'Heute gehe ich ins Kino.');
      expect(mending().progress.value, 1);
      expect(_seen(tester, find.text('Das Verb steht auf Position 2.')), _full);
      expect(find.byType(OptionCard).hitTestable(), findsNothing);
    });

    testWidgets('another sentence steps down, and the right one comes in', (
      tester,
    ) async {
      await _open(tester, _heute, rule: 'word_order.verb_second');
      await tester.tap(replyOf('Ich gehe morgen früh in den Zoo.'));
      Finder stands(String sentence) => find.descendant(
        of: find.byType(PagePaper),
        matching: find.byWidgetPredicate(
          (w) => w is SentenceWords && w.sentence.text == sentence,
        ),
      );
      final wrong = stands('Ich gehe morgen früh in den Zoo.');
      final right = stands('Heute gehe ich ins Kino.');
      for (var t = 0; t < 3400; t += 16) {
        await tester.pump(const Duration(milliseconds: 16));
        // (The one has left before the other can be read: never through each other.)
        expect(
          math.min(_seen(tester, wrong), _seen(tester, right)),
          lessThan(0.15),
          reason: '$t ms',
        );
      }
      expect(_seen(tester, right), _full);
      expect(find.byType(MendingSentence), findsNothing);
      expect([
        for (final w in tester.widgetList(find.byType(SentenceWords)))
          (w as SentenceWords).sentence.text,
      ], contains('Heute gehe ich ins Kino.'));
    });

    Future<void> build(WidgetTester tester, List<String> tiles) async {
      for (final tile in tiles) {
        await tester.tap(cardOf(tile));
        await tester.pump();
        await frames(tester, 700);
      }
      await tester.tap(pruefen());
      await tester.pump();
    }

    testWidgets(
      'of a built one: the tile that stands wrong is carried over the '
      'others, which make room, and covers none that stands',
      (tester) async {
        await _open(tester, _kann, rule: 'word_order.verb_final');
        await build(tester, ['kann', 'schwimmen', 'schon', 'gut']);
        await frames(tester, 450);
        expect(lookOf(tester, 'schwimmen'), CardLook.chosen);
        // (The pill as it is drawn: a finger's reach is larger.)
        Rect at(String tile) => tester.getRect(
          find
              .descendant(
                of: cardOf(tile),
                matching: find.byType(AnimatedContainer),
              )
              .first,
        );
        final stood = at('schwimmen');
        var highest = 0.0;
        for (var t = 0; t < 1400; t += 50) {
          await tester.pump(const Duration(milliseconds: 50));
          final flies = at('schwimmen');
          if (stood.top - flies.top > highest) highest = stood.top - flies.top;
          final kann = at('kann').intersect(flies);
          expect(
            kann.width <= 1 || kann.height <= 1,
            isTrue,
            reason: 'over "kann" by ${kann.size} at $t',
          );
          // (What makes room may pass under it: it lies on top of all.)
          if (stood.top - flies.top > 1) {
            expect(
              tester.widgetList<AnswerPill>(find.byType(AnswerPill)).last.text,
              'schwimmen',
            );
          }
        }
        // (On its way to the next line, too, it goes up first.)
        expect(highest, greaterThan(8));
        await frames(tester, 1200);
        double place(String tile) => at(tile).center.dx + 1000 * at(tile).top;
        expect(
          [
            for (final t in ['kann', 'schon', 'gut', 'schwimmen']) place(t),
          ],
          isA<List<double>>().having((all) => [...all]..sort(), 'in order', [
            for (final t in ['kann', 'schon', 'gut', 'schwimmen']) place(t),
          ]),
        );
        for (final tile in ['kann', 'schon', 'gut', 'schwimmen']) {
          expect(lookOf(tester, tile), CardLook.reveal, reason: tile);
        }
        expect(_struck(), findsNothing);
        expect(_seen(tester, find.text('Der Infinitiv steht am Ende.')), _full);
      },
    );

    testWidgets(
      'of a built one that is longer than its window: what is carried is '
      'seen as far as that shows it',
      (tester) async {
        await _open(
          tester,
          _kann,
          rule: 'word_order.verb_final',
          scale: 1.6,
          size: const Size(320, 568),
        );
        await build(tester, ['kann', 'schwimmen', 'schon', 'gut']);
        final flies = cardOf('schwimmen');
        final stood = tester.getCenter(flies);
        var way = 0.0;
        for (var t = 0; t < 2400; t += 16) {
          await tester.pump(const Duration(milliseconds: 16));
          // ("kann" stands. Until 2026-12-29 the other was cut as if it had been where it
          // was going, and was gone in the frame it set off.)
          expect(
            windowOf(tester, flies),
            rectMoreOrLessEquals(windowOf(tester, cardOf('kann'))!, epsilon: 1),
            reason: '$t ms',
          );
          way = math.max(way, (tester.getCenter(flies) - stood).distance);
        }
        expect(way, greaterThan(100));
      },
    );
  });

  group('written', () {
    Future<void> write(
      WidgetTester tester,
      Map<String, Object?> data,
      String rule,
      String text,
    ) async {
      await show(
        tester,
        page(
          WriteTaskView(
            task: RuleTask.of(Pieces.parse(data), rule: rule)!,
            rule: rule,
            help: true,
            seed: 3,
            cues: StepRecorder().cues,
            onAnswer: (_) {},
          ),
        ),
      );
      await frames(tester, 1500);
      await tester.enterText(find.byType(TextField), text);
      await tester.pump();
      await tester.tap(find.text(WriteTaskView.check).hitTestable());
      await tester.pump();
    }

    testWidgets('a form of the word stands in the sentence and turns', (
      tester,
    ) async {
      await write(tester, _mit, 'case.dative_preposition', 'den');
      await frames(tester, 850);
      expect(cardOf('den'), findsOneWidget);
      expect(_cells(tester), ['der', 'den', 'dem']);
      await frames(tester, 2400);
      expect(cardOf('den'), findsNothing);
      expect(lookOf(tester, 'dem'), CardLook.reveal);
      expect(_strip(tester).mended, isTrue);
    });

    testWidgets('a sentence in the wrong order becomes right on the paper, '
        'which still says that it was missed', (tester) async {
      await write(
        tester,
        _heute,
        'word_order.verb_second',
        'heute ich gehe ins kino',
      );
      await frames(tester, 600);
      MendingSentence mending() =>
          tester.widget(find.byType(MendingSentence).last);
      // (Written as it is meant: with its capital and its full stop.)
      expect(mending().says, 'Heute ich gehe ins Kino.');
      expect(verdictOf(tester), Verdict.missed);
      await frames(tester, 2600);
      expect(mending().says, 'Heute gehe ich ins Kino.');
      expect(verdictOf(tester), Verdict.missed);
      expect(_seen(tester, find.text('Das Verb steht auf Position 2.')), _full);
    });

    testWidgets('anything else is struck through under the paper', (
      tester,
    ) async {
      await write(tester, _warte, 'preposition.verb', 'mit');
      await frames(tester, 3400);
      expect(lookOf(tester, 'auf'), CardLook.reveal);
      expect(find.text('mit'), findsOneWidget);
      expect(find.byType(FormStrip), findsNothing);
    });
  });

  group('with reduce motion', () {
    testWidgets('the same words and signs, each at once', (tester) async {
      await _open(
        tester,
        _mit,
        rule: 'case.dative_preposition',
        reduceMotion: true,
      );
      await tester.tap(cardOf('den'));
      await tester.pump();
      await tester.pump(ExerciseTiming.takeIn);
      await tester.pump();
      expect(_strip(tester).shown, isTrue);
      await tester.pump(ExerciseTiming.why);
      await tester.pump();
      expect(_seen(tester, find.text('„den Bus“ ist Akkusativ.')), _full);
      // (It stands long enough to be seen, 0.7 s, and then the right one is there.)
      await tester.pump(const Duration(milliseconds: 560));
      expect(lookOf(tester, 'dem'), CardLook.dimmed);
      expect(lookOf(tester, 'den'), CardLook.chosen);
      await tester.pump(const Duration(milliseconds: 40));
      await tester.pump();
      expect(_turning(), isFalse);
      expect(lookOf(tester, 'dem'), CardLook.reveal);
      expect(_seen(tester, find.text('mit + Dativ')), _full);
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('a sentence in the wrong order, too', (tester) async {
      await _open(
        tester,
        _heute,
        rule: 'word_order.verb_second',
        reduceMotion: true,
      );
      await tester.tap(replyOf('Heute ich gehe ins Kino.'));
      MendingSentence mending() =>
          tester.widget(find.byType(MendingSentence).last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 680));
      expect(mending().says, 'Heute ich gehe ins Kino.');
      expect(mending().progress.value, 0);
      await tester.pump(const Duration(milliseconds: 40));
      await tester.pump();
      expect(mending().says, 'Heute gehe ich ins Kino.');
      expect(mending().progress.value, 1);
      expect(tester.hasRunningAnimations, isFalse);
    });
  });

  for (final (size, scale) in [
    (const Size(320, 568), 1.0),
    (const Size(320, 568), 1.6),
    (const Size(390, 844), 1.6),
  ]) {
    testWidgets('all of it fits, $size, text at $scale', (tester) async {
      for (final (data, rule, pick) in [
        (_mit, 'case.dative_preposition', 'den'),
        (_geht, 'conjugation.ending', 'gehst'),
        (_schwester, 'gender.noun', 'der'),
      ]) {
        await _open(tester, data, rule: rule, size: size, scale: scale);
        await tester.tap(cardOf(pick));
        await frames(tester, 3400);
        final strip = tester.getRect(find.byType(FormStrip));
        final paper = _paper(tester);
        // (On the sheet, like all that is said under the sentence.)
        expect(strip.left, closeTo(paper.left + ExerciseMetrics.inset, 0.5));
        expect(strip.right, closeTo(paper.right - ExerciseMetrics.inset, 0.5));
        expect(strip.top, greaterThan(paper.bottom));
        expect(weiter(), findsOneWidget);
        // None of its words is wider than its cell.
        final cell = (strip.width - 2 * FormStrip.gap) / 3;
        for (final e
            in find
                .descendant(
                  of: find.byType(FormStrip),
                  matching: find.byType(Text),
                )
                .evaluate()) {
          expect(e.size!.width, lessThanOrEqualTo(cell), reason: '${e.widget}');
        }
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      }
    });
  }
}
