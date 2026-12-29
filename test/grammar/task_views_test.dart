// Writing and saying a rule's sentence (2026-12-21): what each try does, the
// letters for a keyboard that hides them, a small phone with its keyboard up
// at large text, a screen reader; whole rounds at every stage; how it looks.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/data/course_state_repository.dart';
import 'package:german_tutor_mobile/grammar/gap_build.dart';
import 'package:german_tutor_mobile/grammar/rule_ask.dart';
import 'package:german_tutor_mobile/grammar/rule_memory.dart';
import 'package:german_tutor_mobile/grammar/rule_practice.dart';
import 'package:german_tutor_mobile/grammar/rule_task.dart';
import 'package:german_tutor_mobile/grammar/scene.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/review/review_cards.dart';
import 'package:german_tutor_mobile/review/review_scheduler.dart';
import 'package:german_tutor_mobile/review/review_session.dart';
import 'package:german_tutor_mobile/screens/review_screen.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';
import 'package:german_tutor_mobile/widgets/ambient_backdrop.dart';
import 'package:german_tutor_mobile/widgets/course/course_page.dart';
import 'package:german_tutor_mobile/widgets/exercise/answer_pill.dart';
import 'package:german_tutor_mobile/widgets/exercise/exercise_metrics.dart';
import 'package:german_tutor_mobile/widgets/grammar/grammar_card_view.dart';
import 'package:german_tutor_mobile/widgets/grammar/task_views.dart';
import 'package:german_tutor_mobile/widgets/placement/answer_card.dart';
import 'package:german_tutor_mobile/widgets/topics/single_step.dart';
import 'package:german_tutor_mobile/widgets/topics/step_cues.dart';

import '../course/course_harness.dart';
import '../review/review_engine_test.dart' show now, order;
import '../topics/topic_harness.dart';
import 'fake_grammar.dart';
import 'own_practice.dart' hide show;

const rule = 'case.accusative';
final _practice = accusativePractice();

/// "Ich habe ___ Bruder."
RuleTask get gap => RuleTask.of(_practice.first.step, rule: rule)!;

final change = RuleTask.of(
  ChangeStep.fromJson({
    'prompt': 'Beginne mit „Morgen“: Was kommt dann?',
    'prompt_en': 'Begin with “Morgen”: what comes next?',
    'from': [
      for (final (i, w) in 'Ich spiele morgen Fußball.'.split(' ').indexed)
        {'id': 'w$i', 't': w},
    ],
    'to': [
      for (final (i, w) in 'Morgen spiele ich Fußball.'.split(' ').indexed)
        {'id': 'w$i', 't': w},
    ],
    'tap': 'w1',
    'en': 'I’m playing football tomorrow.',
    'show': {
      'sign': 'place',
      'words': [
        {'at': 1, 'word': 'spiele', 'tag': '2'},
      ],
      'de': 'Das Verb steht auf Position 2.',
      'en': 'The verb stands in second place.',
    },
  }),
  rule: 'word_order.verb_second',
)!;

const words = RuleTask(
  kind: TaskKind.words,
  shown: 'Heute ___.',
  answer: 'gehe ich ins Kino',
  full: 'Heute gehe ich ins Kino.',
  words: ['gehe', 'ich', 'ins', 'Kino'],
  en: 'Today I’m going to the cinema.',
);

void main() {
  Future<(List<Recall>, List<String>)> write(
    WidgetTester tester,
    RuleTask task, {
    String rule = rule,
    bool help = true,
    double textScale = 1,
    Size size = const Size(390, 844),
    double keyboard = 0,
    bool reduceMotion = false,
    ThemeData? theme,
  }) async {
    final answers = <Recall>[], log = <String>[];
    await show(
      tester,
      Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            viewInsets: EdgeInsets.only(bottom: keyboard),
            padding: EdgeInsets.only(top: 47, bottom: keyboard > 0 ? 0 : 34),
          ),
          child: CoursePageFrame(
            onClose: () {},
            child: WriteTaskView(
              task: task,
              rule: rule,
              help: help,
              seed: 3,
              cues: StepCues.alone(onNext: () => log.add('next')),
              onAnswer: answers.add,
            ),
          ),
        ),
      ),
      textScale: textScale,
      size: size,
      reduceMotion: reduceMotion,
      theme: theme,
    );
    await frames(tester, 1200);
    return (answers, log);
  }

  Future<void> type(WidgetTester tester, String text) async {
    await tester.enterText(find.byType(TextField), text);
    await tester.pump();
    await tester.tap(find.text(WriteTaskView.check));
    await frames(tester, 1500);
  }

  group('writing', () {
    testWidgets('the sentence with its gap and the plain form; right, it goes '
        'on by itself', (tester) async {
      final (answers, log) = await write(tester, gap);
      expect(find.text(TaskKind.word.de), findsOneWidget);
      expect(find.textContaining('(ein)', findRichText: true), findsOneWidget);
      expect(find.text('“I have a brother.”'), findsOneWidget);
      // The keyboard is there already; an empty line checks nothing.
      expect(tester.testTextInput.isVisible, isTrue);
      expect(find.text(WriteTaskView.check).hitTestable(), findsNothing);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await frames(tester, 300);
      expect(answers, isEmpty);
      await type(tester, 'einen');
      expect(answers, [Recall.knew]);
      expect(tester.testTextInput.isVisible, isFalse);
      expect(find.text('Akkusativ: ein Bruder, einen Bruder'), findsOneWidget);
      // (On its pill in the sentence, which says it is right; not there twice.)
      expect(tester.widget<TaskPaper>(find.byType(TaskPaper)).right, isNotNull);
      expect(find.text('einen'), findsOneWidget);
      expect(log, isEmpty);
      await frames(tester, 4500);
      expect(log, ['next']);
    });

    testWidgets('a slip gets a second try with how the word begins, and counts '
        'as nearly', (tester) async {
      final (answers, log) = await write(tester, gap);
      await type(tester, 'eien');
      expect(answers, isEmpty);
      final look = gap.look('eien');
      // (One letter more than is right by now.)
      expect(look.de, 'Das Wort beginnt mit „ein…“.');
      expect(find.text(look.de), findsOneWidget);
      expect(find.text(look.en), findsOneWidget);
      // What was written stays, to be mended.
      expect(find.widgetWithText(TextField, 'eien'), findsOneWidget);
      await type(tester, 'einen');
      expect(answers, [Recall.nearly]);
      await frames(tester, 4500);
      expect(log, ['next']);
    });

    testWidgets(
      'who doesn\'t know after the hint, either, has their way out: it '
      'comes back once that is read, and what they tried isn\'t called wrong',
      (tester) async {
        final unsure = find.text('Weiß nicht').hitTestable();
        final check = find.text(WriteTaskView.check).hitTestable();
        final (answers, _) = await write(tester, gap);
        await tester.enterText(find.byType(TextField), 'eien');
        await frames(tester, 400);
        final place = tester.getCenter(check);
        await tester.tapAt(place);
        // A second tap there, or one that waits for something to happen, is a slip.
        for (var ms = 0; ms < 2500; ms += 100) {
          await frames(tester, 100);
          await tester.tapAt(place);
        }
        expect(answers, isEmpty);
        await frames(tester, 2500);
        expect(unsure, findsOneWidget);
        expect(check, findsNothing);
        // Something new to check, and that is what the button does again.
        await tester.enterText(find.byType(TextField), 'eine');
        await frames(tester, 400);
        expect(unsure, findsNothing);
        expect(check, findsOneWidget);
        await tester.enterText(find.byType(TextField), 'eien');
        await frames(tester, 400);
        await tester.tap(unsure);
        await frames(tester, 1500);
        expect(answers, [Recall.notYet]);
        expect(find.text('einen'), findsWidgets);
        expect(find.text('eien'), findsNothing);
      },
    );

    testWidgets('two words nobody can be sure about: the one that was meant, '
        'and not a word on theirs', (tester) async {
      final (answers, log) = await write(tester, gap);
      await type(tester, 'keinen');
      // The same again (a tap twice) isn't a second try.
      await tester.tap(find.text(WriteTaskView.check), warnIfMissed: false);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await frames(tester, 600);
      expect(answers, isEmpty);
      await type(tester, 'meinen');
      expect(answers, [Recall.nearly]);
      expect(find.text(WriteTaskView.meant), findsOneWidget);
      // (In the sentence, and after "Gesucht war".)
      expect(find.text('einen'), findsNWidgets(2));
      expect(find.text('meinen'), findsNothing);
      expect(tester.widget<TaskPaper>(find.byType(TaskPaper)).right, isNull);
      // It waits to be read.
      await frames(tester, 6000);
      expect(log, isEmpty);
      await tester.tap(find.text('Weiter'));
      expect(log, ['next']);
    });

    testWidgets('a sentence that is right in another order isn\'t wrong', (
      tester,
    ) async {
      const rule = 'word_order.verb_second';
      const theirs = 'Morgen Fußball spiele ich'; // (nobody says why)
      final task = RuleTask(
        kind: TaskKind.fix,
        shown: 'Morgen ich spiele Fußball.',
        answer: 'Morgen spiele ich Fußball.',
        full: 'Morgen spiele ich Fußball.',
        wrong: const ['Morgen ich spiele Fußball.'],
        show: change.show,
      );
      var (answers, log) = await write(tester, task, rule: rule);
      await type(tester, 'Ich spiele morgen Fußball.');
      expect(answers, isEmpty);
      expect(find.text('Hier beginnt der Satz so: „Morgen …“'), findsOneWidget);
      // It wasn't a mistake: they knew it.
      await type(tester, 'Morgen spiele ich Fußball.');
      expect(answers, [Recall.knew]);
      await frames(tester, 4500);
      expect(log, ['next']);
      await tester.pumpWidget(const SizedBox());

      (answers, log) = await write(tester, task, rule: rule);
      await type(tester, 'Ich spiele morgen Fußball.');
      await type(tester, 'Fußball spiele ich morgen.');
      expect(answers, [Recall.nearly]);
      expect(find.text(WriteTaskView.orders), findsOneWidget);
      expect(find.text(WriteTaskView.ordersEn), findsOneWidget);
      expect(find.textContaining('Fußball spiele ich'), findsNothing);
      expect(find.text('Weiter').hitTestable(), findsOneWidget);
      await tester.pumpWidget(const SizedBox());

      (answers, _) = await write(tester, task, rule: rule);
      await type(tester, theirs);
      expect(answers, [Recall.notYet]);
      await tester.pumpWidget(const SizedBox());
      await frames(tester, 500);
    });

    testWidgets('on a small phone the help is above the keyboard', (
      tester,
    ) async {
      for (final (size, keyboard) in const [
        (Size(320, 568), 253.0),
        (Size(360, 640), 260.0),
        (Size(375, 667), 260.0),
        (Size(375, 812), 336.0),
        (Size(360, 800), 300.0),
      ]) {
        for (final (task, slip) in [
          (gap, 'eien'),
          (words, 'gehe ich ins Kno'),
          (change, 'Fußball spiele ich morgen'),
        ]) {
          await write(tester, task, size: size, keyboard: keyboard);
          await type(tester, slip);
          final help = tester.getRect(find.text(task.look(slip).de));
          final line = tester.getRect(find.byType(TextField));
          final check = tester.getRect(find.text(WriteTaskView.check));
          expect(
            help.bottom,
            lessThanOrEqualTo(check.top),
            reason: '$size ${task.shown}',
          );
          expect(line.top, greaterThanOrEqualTo(47), reason: '$size');
          await tester.pumpWidget(const SizedBox());
          await frames(tester, 300);
        }
      }
    });

    testWidgets('a form that is known is wrong at once, with why, and waits to '
        'be read', (tester) async {
      final (answers, log) = await write(tester, gap);
      await type(tester, 'ein');
      expect(answers, [Recall.notYet]);
      expect(find.text('„ein Bruder“ ist Nominativ.'), findsOneWidget);
      // (It stands in the sentence, and turns into the right one.)
      expect(cardOf('ein'), findsNothing);
      expect(cardOf('einen'), findsOneWidget);
      await frames(tester, 6000);
      expect(lookOf(tester, 'einen'), CardLook.reveal);
      expect(log, isEmpty);
      await tester.tap(find.text('Weiter'));
      expect(log, ['next']);
    });

    testWidgets('"Weiß nicht" shows it', (tester) async {
      final (answers, _) = await write(tester, gap);
      await tester.tap(find.text('Weiß nicht'));
      await frames(tester, 1500);
      expect(answers, [Recall.notYet]);
      expect(lookOf(tester, 'einen'), CardLook.reveal);
    });

    testWidgets('ä ö ü ß go in where the learner is writing', (tester) async {
      await write(tester, gap);
      final field = tester.widget<TextField>(find.byType(TextField));
      await tester.enterText(find.byType(TextField), 'fr');
      field.controller!.selection = const TextSelection.collapsed(offset: 1);
      await tester.tap(find.text('ü'));
      await tester.pump();
      expect(field.controller!.text, 'für');
      await tester.tap(find.text('ß'));
      expect(field.controller!.text, 'füßr');
      await tester.pumpWidget(const SizedBox());
      await frames(tester, 500);
    });

    testWidgets('one button at a time: the one is gone before the other can be '
        'read', (tester) async {
      await write(tester, gap);
      double seen(String button) => tester
          .widget<FadeTransition>(
            find
                .ancestor(
                  of: find.text(button),
                  matching: find.byType(FadeTransition),
                )
                .first,
          )
          .opacity
          .value;
      for (final (text, button) in [
        ('e', WriteTaskView.check),
        ('', 'Weiß nicht'),
      ]) {
        await tester.enterText(find.byType(TextField), text);
        await tester.pump();
        for (var ms = 0; ms <= 300; ms += 20) {
          final both = [seen('Weiß nicht'), seen(WriteTaskView.check)]..sort();
          expect(both.first, lessThan(0.2), reason: '$button after $ms ms');
          await tester.pump(const Duration(milliseconds: 20));
        }
        expect(seen(button), 1);
      }
      await tester.pumpWidget(const SizedBox());
      await frames(tester, 500);
    });

    testWidgets('the keyboard\'s own key checks too', (tester) async {
      final (answers, _) = await write(tester, gap);
      await tester.enterText(find.byType(TextField), 'einen');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await frames(tester, 300);
      expect(answers, [Recall.knew]);
      await tester.pumpWidget(const SizedBox());
      await frames(tester, 500);
    });

    testWidgets('a sentence to change, and one to finish with its words', (
      tester,
    ) async {
      var (answers, _) = await write(
        tester,
        change,
        rule: 'word_order.verb_second',
      );
      expect(find.text('Beginne mit „Morgen“.'), findsOneWidget);
      expect(find.text('Ich spiele morgen Fußball.'), findsOneWidget);
      await type(tester, 'Morgen ich spiele Fußball');
      expect(answers, [Recall.notYet]);
      expect(
        find.text(
          'Vor „spiele“ stehen bei dir zwei Teile: „Morgen“ und „ich“.',
        ),
        findsOneWidget,
      );
      await tester.pumpWidget(const SizedBox());
      (answers, _) = await write(tester, words);
      expect(find.text(words.mixed(3).join('  ·  ')), findsOneWidget);
      await type(tester, 'gehe ich ins Kino');
      expect(answers, [Recall.knew]);
      await tester.pumpWidget(const SizedBox());
      await frames(tester, 500);
    });

    testWidgets('A2: no English but what the sentence means', (tester) async {
      await write(tester, gap, help: false);
      expect(find.text('“I have a brother.”'), findsOneWidget);
      expect(find.text(TaskKind.word.en), findsNothing);
      await type(tester, 'eien');
      expect(find.text(gap.look('eien').de), findsOneWidget);
      expect(find.text(gap.look('eien').en), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await frames(tester, 500);
    });

    testWidgets('a small phone, large text, the keyboard up: the line to write '
        'on is in sight, and nothing breaks', (tester) async {
      for (final task in [gap, change, words]) {
        await write(
          tester,
          task,
          textScale: 1.6,
          size: const Size(320, 568),
          keyboard: 240,
        );
        expect(tester.takeException(), isNull, reason: task.shown);
        await tester.enterText(find.byType(TextField), 'Unsinn');
        await frames(tester, 500);
        final line = tester.getRect(find.byType(TextField));
        expect(line.bottom, lessThanOrEqualTo(568 - 240));
        final check = tester.getRect(find.text(WriteTaskView.check));
        expect(check.bottom, lessThanOrEqualTo(568 - 240));
        await tester.tap(find.text(WriteTaskView.check));
        await frames(tester, 600);
        expect(tester.takeException(), isNull, reason: task.shown);
        await tester.pumpWidget(const SizedBox());
        await frames(tester, 300);
      }
    });

    testWidgets('a screen reader hears the sentence with its gap, and what to '
        'write', (tester) async {
      final handle = tester.ensureSemantics();
      await write(tester, gap);
      expect(find.bySemanticsLabel('Ich habe … Bruder. (ein)'), findsOneWidget);
      expect(find.bySemanticsLabel('Das fehlende Wort'), findsOneWidget);
      expect(find.bySemanticsLabel('ä'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await frames(tester, 500);
      handle.dispose();
    });

    testWidgets('with reduce motion it is all there at once', (tester) async {
      final (answers, _) = await write(tester, gap, reduceMotion: true);
      await type(tester, 'ein');
      expect(answers, [Recall.notYet]);
      expect(find.text('Weiter').hitTestable(), findsOneWidget);
    });
  });

  group('saying it', () {
    Future<List<Recall>> say(
      WidgetTester tester,
      RuleTask task, {
      Size size = const Size(390, 844),
      double scale = 1,
    }) async {
      final said = <Recall>[];
      await show(
        tester,
        page(
          SayTaskView(
            task: task,
            help: true,
            seed: 3,
            cues: StepCues.alone(),
            onRecall: said.add,
          ),
        ),
        size: size,
        textScale: scale,
      );
      await frames(tester, 1000);
      return said;
    }

    testWidgets('the gap first; "Zeigen" brings the whole sentence with its '
        'rule; the learner says how it went', (tester) async {
      final said = await say(tester, gap);
      expect(find.text('Den ganzen Satz laut sagen'), findsOneWidget);
      expect(find.text('Richtig'), findsNothing);
      expect(find.byType(TextField), findsNothing);
      await tester.tap(find.text('Zeigen'));
      await frames(tester, 1200);
      expect(find.text('Akkusativ: ein Bruder, einen Bruder'), findsOneWidget);
      for (final (_, de, _) in SayTaskView.answers) {
        expect(find.text(de), findsOneWidget);
      }
      await tester.tap(find.text('Fast'));
      await tester.pump();
      expect(said, [Recall.nearly]);
      await frames(tester, 600);
    });

    testWidgets('a sentence that is too long at the least size is set a little '
        'smaller, and nothing said under it runs into it', (tester) async {
      // (2026-12-29: it was set at the largest then, with room for no more than its
      // question, and the rule stood on the words of the answer.)
      final long = RuleTask.of(
        const GapStep(
          sentence: 'Meine Eltern ___ uns am Sonntag besuchen.',
          options: ['wollen', 'will', 'wollt'],
          en: 'My parents want to visit us on Sunday.',
          show: RuleShow(
            sign: RuleSign.link,
            words: [
              ShownWord(at: 1, word: 'Eltern'),
              ShownWord(at: 2, word: 'woll[en]'),
            ],
            de: 'wollen: sie wollen',
            en: 'wollen: they want',
          ),
        ),
        rule: 'conjugation.modal',
      )!;
      final said = await say(
        tester,
        long,
        size: const Size(320, 568),
        scale: 1.6,
      );
      await tester.tap(find.text('Zeigen'));
      await frames(tester, 3000);
      final sheet = tester.widget<TaskPaper>(find.byType(TaskPaper)).sheet;
      expect(sheet.size, lessThan(ExerciseMetrics.sentence.last));
      expect(sheet.flow!.lines, lessThanOrEqualTo(ExerciseMetrics.mostLines));
      expectSentenceInSight(tester);
      await tester.tap(find.text('Richtig').hitTestable());
      await frames(tester, 1200);
      expect(said, [Recall.knew]);
      expectRuleInSight(tester);
      await tester.pumpWidget(const SizedBox());
      await frames(tester, 300);
    });

    testWidgets('a sentence to change: what to do, then the new one', (
      tester,
    ) async {
      await say(tester, change);
      expect(find.text('Laut sagen: Beginne mit „Morgen“.'), findsOneWidget);
      await tester.tap(find.text('Zeigen'));
      await frames(tester, 1200);
      expect(find.bySemanticsLabel(change.full), findsWidgets);
      await tester.pumpWidget(const SizedBox());
      await frames(tester, 300);
    });
  });

  group('building with a tile that doesn\'t belong', () {
    final build = buildFromGap(_practice.first.step! as GapStep, rule: rule)!;
    Future<List<bool>> open(WidgetTester tester, {ThemeData? theme}) async {
      final log = <bool>[];
      await show(
        tester,
        page(
          SingleStepView(
            step: build,
            help: true,
            seed: 2,
            rule: rule,
            cues: StepCues.alone(),
            onAnswer: log.add,
          ),
        ),
        theme: theme,
      );
      await frames(tester, 1200);
      return log;
    }

    Future<void> put(WidgetTester tester, List<String> tiles) async {
      for (final tile in tiles) {
        await tester.tap(cardOf(tile));
        await frames(tester, 300);
      }
      await tester.tap(pruefen());
      await frames(tester, 2200);
    }

    testWidgets(
      'left over, it leaves; put in, it turns into the right one, where it '
      'stands',
      (tester) async {
        expect(build.sentence, 'Ich ___ ___ ___.');
        var log = await open(tester);
        expect(cardOf('ein'), findsOneWidget);
        await put(tester, ['habe', 'einen', 'Bruder']);
        expect(log, [true]);
        expect(lookOf(tester, 'einen'), CardLook.right);
        await tester.pumpWidget(const SizedBox());
        await frames(tester, 5000);

        log = await open(tester);
        await put(tester, ['habe', 'ein', 'Bruder']);
        expect(log, [false]);
        expect(lookOf(tester, 'einen'), CardLook.reveal);
        expect(
          tester
              .widgetList<AnswerPill>(find.byType(AnswerPill))
              .where((pill) => pill.look == CardLook.struck),
          isEmpty,
        );
        // (In their order, over two lines if it takes them.)
        double at(String tile) {
          final Offset(:dx, :dy) = tester.getCenter(cardOf(tile));
          return dx + 1000 * dy;
        }

        expect(at('habe') < at('einen') && at('einen') < at('Bruder'), isTrue);
        expect(find.text('„ein Bruder“ ist Nominativ.'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('the right tiles in a wrong order: it leaves', (tester) async {
      await open(tester);
      await put(tester, ['einen', 'habe', 'Bruder']);
      expect(lookOf(tester, 'ein'), isNot(CardLook.struck));
      expect(tester.takeException(), isNull);
    });

    testWidgets('looks: build_other_dark', (tester) async {
      await open(tester, theme: AppTheme.dark);
      await put(tester, ['habe', 'ein', 'Bruder']);
      await expectLater(
        find.byType(AmbientWash),
        matchesGoldenFile('goldens/build_other_dark.png'),
      );
    });
  });

  group('a whole round', () {
    for (final (stage, comes) in [
      (RuleStage.build, 'Nächstes Mal: selbst schreiben.'),
      (RuleStage.write, 'Nächstes Mal: laut sagen.'),
      // (There is no stage after it: it is asked like that again.)
      (RuleStage.say, 'Nächstes Mal: laut sagen.'),
    ]) {
      testWidgets('at ${stage.name}', (tester) async {
        final who = FakeGrammarLearner(done: {rule})
          ..practice[rule] = RulePractice(stage: stage, moved: '2026-12-01');
        await show(
          tester,
          page(
            GrammarCardView(
              card: practising({rule: _practice})[rule]!,
              help: true,
              level: TopicLevel.a1,
              learner: who,
              cues: StepCues.alone(),
              onDone: () {},
            ),
          ),
        );
        await frames(tester, 1500);
        await tester.tap(find.text('Üben'));
        await tester.pump();
        final asked = await playAsks(tester);
        expect(asked, hasLength(6));
        expect(
          asked.whereType<RuleTask>(),
          hasLength(switch (stage) {
            RuleStage.build => 0,
            RuleStage.write => 3,
            _ => 4,
          }),
        );
        expect(who.outcomes, [Recall.knew]);
        await frames(tester, 1200);
        expect(find.text(GrammarCardView.practised), findsOneWidget);
        expect(find.textContaining('Nächstes Mal'), findsOneWidget);
        expect(find.text(comes), findsOneWidget);
        expect(who.practice[rule]!.stage, stage.next);
        expect(tester.takeException(), isNull);
      });
    }
  });

  testWidgets('in the review: written, or said aloud every other time; the '
      'rule stays one card', (tester) async {
    final card = practising({rule: _practice})[rule]!;
    for (final (reps, page) in [(2, SayTaskView), (3, WriteTaskView)]) {
      var memory = const RuleMemory(
        practice: RulePractice(stage: RuleStage.say),
      );
      for (var i = 0; i < reps; i++) {
        final day = now.subtract(Duration(days: 60 - 5 * i));
        memory = memory.recalled(
          Recall.nearly,
          at: day,
          today: PracticeDay.nameOf(day),
        );
      }
      expect(memory.practice.stage, RuleStage.say);
      final item = RuleCard(
        card: card,
        level: TopicLevel.a1,
        stage: memory.practice.stage,
      );
      final learner = FakeGrammarLearner();
      await show(
        tester,
        ReviewScreen(
          plan: ReviewPlan.of(
            items: [item],
            cards: {item.key: KeptCard(memory.into(null), now)},
            order: order(),
            now: now,
          ),
          cards: const {},
          help: true,
          learner: learner,
          level: CefrLevel.a1,
          clock: () => now,
          onAnswered: (_, _) => fail('kept twice'),
          onClose: () {},
        ),
      );
      await frames(tester, 1500);
      expect(find.byType(page), findsOneWidget, reason: '$reps');
      final RuleAsk(:task, item: exercise) = item.askedWith(
        reps.isEven ? ReviewKind.say : ReviewKind.write,
        1,
      );
      await answerTask(tester, task!);
      expect(learner.recalls, [(rule, exercise.mark, Recall.knew)]);
      await frames(tester, 5000);
      expect(find.text(ReviewScreen.finished), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await frames(tester, 300);
    }
  });

  for (final (name, task, typed, theme, scale) in [
    ('write_open_light', gap, null, AppTheme.light, 1.0),
    ('write_wrong_light', gap, 'ein', AppTheme.light, 1.0),
    (
      'write_right_dark',
      change,
      'morgen spiele ich fußball',
      AppTheme.dark,
      1.0,
    ),
    ('write_near_dark_large', gap, 'eien', AppTheme.dark, 1.5),
    ('write_words_light', words, null, AppTheme.light, 1.0),
    // (Two tries of which neither is known to be right or wrong.)
    ('write_meant_light', gap, 'keinen;meinen', AppTheme.light, 1.0),
    (
      'write_orders_dark',
      change,
      'ich spiele morgen fußball;fußball spiele ich morgen',
      AppTheme.dark,
      1.0,
    ),
  ]) {
    testWidgets('looks: $name', (tester) async {
      await write(
        tester,
        task,
        theme: theme,
        textScale: scale,
        rule: task == change ? 'word_order.verb_second' : rule,
      );
      for (final one in typed?.split(';') ?? const <String>[]) {
        await type(tester, one);
      }
      // (What was wrong becomes right first.)
      if (typed == 'ein') await frames(tester, 2000);
      await expectLater(
        find.byType(AmbientWash),
        matchesGoldenFile('goldens/$name.png'),
      );
      await tester.pumpWidget(const SizedBox());
      await frames(tester, 500);
    });
  }

  for (final (name, task, open, theme) in [
    ('say_open_light', gap, true, AppTheme.light),
    ('say_shown_dark', change, false, AppTheme.dark),
  ]) {
    testWidgets('looks: $name', (tester) async {
      await show(
        tester,
        page(
          SayTaskView(
            task: task,
            help: true,
            seed: 3,
            cues: StepCues.alone(),
            onRecall: (_) {},
          ),
        ),
        theme: theme,
      );
      await frames(tester, 1200);
      if (!open) {
        await tester.tap(find.text('Zeigen'));
        await frames(tester, 1500);
      }
      await expectLater(
        find.byType(AmbientWash),
        matchesGoldenFile('goldens/$name.png'),
      );
    });
  }
}
