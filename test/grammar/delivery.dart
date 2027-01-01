// The real delivery (the content repo's `delivery/grammar/`) and our own
// practice (the backend's `content/practice/`), as a learner meets them: every
// exercise opens and is answered on a small phone at large text, with its rule in
// sight in the end, and every rule is played for a whole round at every level it
// has.
//
// The phone has a German voice there, as most have, and nothing uses it.
//
// It reads the content repo's checkout beside this one (or DELIVERY, a
// folder), and is skipped where there is none. A test file per level, so they
// can run side by side: delivery_a0_test.dart, delivery_a1_test.dart,
// delivery_a2_test.dart; delivery_b1_test.dart, whose rules are all our own, and
// wait with their cards in the backend's drafts until they are approved.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/grammar/deciding_word.dart';
import 'package:german_tutor_mobile/grammar/loose_word.dart';
import 'package:german_tutor_mobile/grammar/practice.dart';
import 'package:german_tutor_mobile/grammar/rule_ask.dart';
import 'package:german_tutor_mobile/grammar/rule_practice.dart';
import 'package:german_tutor_mobile/grammar/word_parts.dart';
import 'package:german_tutor_mobile/pieces/pieces.dart';
import 'package:german_tutor_mobile/review/review_scheduler.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';
import 'package:german_tutor_mobile/widgets/exercise/answer_pill.dart';
import 'package:german_tutor_mobile/widgets/exercise/exercise_metrics.dart';
import 'package:german_tutor_mobile/widgets/exercise/exercise_parts.dart';
import 'package:german_tutor_mobile/widgets/grammar/grammar_card_view.dart';
import 'package:german_tutor_mobile/widgets/grammar/place_view.dart';
import 'package:german_tutor_mobile/widgets/grammar/task_views.dart';
import 'package:german_tutor_mobile/widgets/topics/choice_view.dart';
import 'package:german_tutor_mobile/widgets/topics/single_step.dart';
import 'package:german_tutor_mobile/widgets/topics/step_cues.dart';

import '../course/course_harness.dart';
import '../course/fake_sound.dart';
import '../topics/topic_harness.dart';
import 'deciding_word_fits.dart';
import 'deck_fits.dart';
import 'drafts.dart';
import 'fake_grammar.dart';
import 'loose_word_fits.dart';
import 'word_parts_fits.dart';

final Directory _folder = Directory(
  Platform.environment['DELIVERY'] ??
      '../german-tutor-content/delivery/grammar',
);
final Object _skipped = _folder.existsSync()
    ? false
    : 'the content repo\'s checkout isn\'t beside this one';

/// Why the tests over the delivery are skipped; false: they aren't.
Object get skipped => _skipped;

/// Our own practice, a file to a rule; there only where the backend's checkout
/// is beside this one.
final Directory _own = Directory('../german-tutor-backend/content/practice');

/// Whether the delivery has exercises for [level]. (For B1 all are our own.)
bool _delivered(TopicLevel level) => level.index <= TopicLevel.a2.index;

/// The exercises for [level], the delivery's and our own, by their rule: as the
/// backend serves them in the set `grammar.v2`. After A2 with those whose card
/// waits for approval.
Map<String, List<PracticeItem>> practiceAt(TopicLevel level) {
  final out = <String, List<PracticeItem>>{};
  if (!_delivered(level)) {
    for (final rule in draftRules()) {
      for (final item in draftPractice(rule)) {
        if (item.level == level) (out[rule] ??= []).add(item);
      }
    }
  }
  final own = [
    if (_own.existsSync())
      for (final file in _own.listSync().whereType<File>())
        if (file.path.endsWith('.jsonl')) file,
  ]..sort((a, b) => a.path.compareTo(b.path));
  for (final line in [
    if (_delivered(level))
      ...File('${_folder.path}/grammar-${level.code}.jsonl').readAsLinesSync(),
    for (final file in own) ...file.readAsLinesSync(),
  ]) {
    final json = jsonDecode(line) as Json;
    if (json['level'] != level.code) continue;
    final item = PracticeItem.maybe({
      ...json['data'] as Json,
      'id': json['external_id'],
      'type': json['type'],
      'v': json['v'],
      'rev': 1,
      'level': json['level'],
      'source': {
        'attribution': json['attribution'] ?? 'Sprechi',
        'licence': json['licence'],
      },
    });
    expect(item, isNotNull, reason: line);
    final rule = (json['tags'] as List)
        .cast<String>()
        .firstWhere((t) => t.startsWith('grammar:'))
        .substring('grammar:'.length);
    (out[rule] ??= []).add(item!);
  }
  return out;
}

/// No pill or card reaches over the edge of the page.
void _inside(WidgetTester tester, String why) {
  final wide = tester.view.physicalSize.width / tester.view.devicePixelRatio;
  for (final type in [AnswerPill, OptionCard, PlaceCard]) {
    for (final e in find.byType(type).evaluate()) {
      final box = e.renderObject! as RenderBox;
      final left = box.localToGlobal(Offset.zero).dx;
      expect(left, greaterThanOrEqualTo(0), reason: why);
      expect(left + box.size.width, lessThanOrEqualTo(wide), reason: why);
    }
  }
}

void deliveryTests(TopicLevel level) {
  final live = fixtureStages();
  final cards = {
    for (final card in live.cards) card.key: card,
    if (!_delivered(level))
      for (final rule in draftRules()) rule: draftCard(rule),
  };
  final help = level.index < TopicLevel.a2.index;
  // (Of four rules there aren't as many of everything as of thirty.)
  final few = !_delivered(level);
  final skipped = few
      ? practiceAt(level).isEmpty
            ? 'the backend repo\'s checkout isn\'t beside this one'
            : false
      : _skipped;

  test('every exercise parses, with its sign, for a rule that has a card', () {
    final all = practiceAt(level);
    for (final MapEntry(key: rule, value: items) in all.entries) {
      expect(cards, contains(rule));
      expect(items.length, greaterThanOrEqualTo(12), reason: rule);
      expect({for (final i in items) i.mark}, hasLength(items.length));
      for (final item in items) {
        final step = item.step;
        expect(step, isNotNull, reason: item.info.id);
        expect(Pieces.ofStep(step!).type, item.kind);
        // (A sign that didn't fit its sentence would have been left out.)
        final show = switch (step) {
          GapStep(:final show) ||
          BuildStep(:final show) ||
          ChoiceStep(:final show) => show,
          ChangeStep(:final to) => to.show,
          PlaceStep(:final asked) => asked.show,
          _ => null,
        };
        expect(
          show != null,
          const {
            'gap',
            'build',
            'choice',
            'grammar.change',
            'grammar.place',
          }.contains(item.kind),
          reason: item.info.id,
        );
      }
    }
  }, skip: skipped);

  testWidgets('every exercise fits a small phone at large text, open and '
      'answered', (tester) async {
    useSound(sound: FakeUnitSound(canSay: true));
    var n = 0;
    for (final MapEntry(key: rule, value: items) in practiceAt(level).entries) {
      for (final item in items) {
        final step = item.step!;
        final log = StepRecorder();
        await show(
          tester,
          page(
            SingleStepView(
              key: ValueKey(item.info.id),
              step: step,
              help: help,
              seed: n,
              rule: rule, // (a wrong one is told why)
              cues: log.cues,
              onAnswer: (right) => log.answer(0, right),
            ),
          ),
          textScale: 1.6,
          size: const Size(320, 568),
          reduceMotion: true,
        );
        await tester.pump();
        expect(tester.takeException(), isNull, reason: item.info.id);
        _inside(tester, item.info.id);
        await answerAtOnce(tester, step, wrong: n % 3 == 0);
        expect(tester.takeException(), isNull, reason: item.info.id);
        expect(log.answers, {0: n % 3 != 0}, reason: item.info.id);
        _inside(tester, item.info.id);
        await ruleComesInSight(tester, reason: item.info.id);
        n++;
      }
    }
    await tester.pumpWidget(const SizedBox());
    await frames(tester, 200);
  }, skip: skipped != false);

  testWidgets('what is made of them to build, to write and to say fits there, '
      'too', (tester) async {
    useSound(sound: FakeUnitSound(canSay: true));
    var n = 0, said = 0, waited = 0;
    for (final MapEntry(key: rule, value: items) in practiceAt(level).entries) {
      for (final (i, item) in items.indexed) {
        for (final stage in RuleStage.values.skip(1)) {
          final ask = RuleAsk.of(item, stage, rule: rule);
          // (Written and said are the same words: every other one of each.)
          if (ask == null || ask.task != null && (i + stage.index).isOdd) {
            continue;
          }
          final wrong = n++ % 3 == 0, why = '${item.info.id} ${stage.name}';
          final answers = <bool>[];
          final steps = StepRecorder(), cues = steps.cues;
          await show(
            tester,
            page(switch (ask) {
              RuleAsk(:final step?) => SingleStepView(
                key: ValueKey(why),
                step: step,
                help: help,
                seed: n,
                rule: rule,
                cues: cues,
                onAnswer: answers.add,
              ),
              RuleAsk(:final task?) when stage == RuleStage.write =>
                WriteTaskView(
                  key: ValueKey(why),
                  task: task,
                  rule: rule,
                  help: help,
                  seed: n,
                  cues: cues,
                  onAnswer: (r) => answers.add(r == Recall.knew),
                ),
              _ => SayTaskView(
                key: ValueKey(why),
                task: ask.task!,
                help: help,
                seed: n,
                cues: cues,
                onRecall: (r) => answers.add(r == Recall.knew),
              ),
            }),
            textScale: 1.6,
            size: const Size(320, 568),
            reduceMotion: true,
          );
          await tester.pump();
          expect(tester.takeException(), isNull, reason: why);
          _inside(tester, why);
          // Said aloud, the finished sentence is there to compare with.
          double? stood;
          double paper() => tester.getRect(find.byType(PagePaper)).top;
          await (ask.step != null
              ? answerAtOnce(tester, ask.step!, wrong: wrong)
              : answerTask(
                  tester,
                  ask.task!,
                  wrong: wrong,
                  compares: () async {
                    await tester.pump(ExerciseTiming.seesSign * 2);
                    expectSentenceInSight(tester, reason: why);
                    stood = paper();
                    said++;
                  },
                ));
          expect(tester.takeException(), isNull, reason: why);
          expect(answers, [!wrong], reason: why);
          _inside(tester, why);
          if (ask.step == null && !PageReason.says(ask.task!.show, null)) {
            continue;
          }
          await ruleComesInSight(tester, reason: why);
          // (Where the page has to leave that for the rule, it doesn't turn yet.)
          if (stood case final stood?) {
            final waits = paper() < stood - 0.5;
            expect(steps.nexts, hasLength(waits ? 0 : 1), reason: why);
            if (waits) waited++;
          }
        }
      }
    }
    expect(n, greaterThan(few ? 60 : 150));
    expect(said, greaterThan(20));
    expect(waited, greaterThan(few ? 0 : 10));
    await tester.pumpWidget(const SizedBox());
    await frames(tester, 200);
  }, skip: skipped != false);

  testWidgets('and the question which word decides, of every one it can be '
      'made of', (tester) async {
    final asks = [
      for (final MapEntry(key: rule, value: items) in practiceAt(level).entries)
        for (final item in items) ?DecidingWord.of(item.step!, rule: rule),
    ];
    expect(asks.length, greaterThan(20));
    await everyOneFits(tester, asks, help: help);
  }, skip: skipped != false);

  testWidgets('and one word of every sentence it can be loose in', (
    tester,
  ) async {
    final asks = [
      for (final MapEntry(key: rule, value: items) in practiceAt(level).entries)
        for (final item in items) ?LooseWord.of(item.step!, rule: rule),
    ];
    // (A0 has few sentences that are long enough.)
    expect(
      asks.length,
      greaterThan(
        level == TopicLevel.a0
            ? 2
            : few
            ? 20
            : 50,
      ),
    );
    await everyLooseWordFits(tester, asks, help: help);
  }, skip: skipped != false);

  testWidgets('and every word that can be built out of its parts', (
    tester,
  ) async {
    final asks = [
      for (final MapEntry(key: rule, value: items) in practiceAt(level).entries)
        for (final item in items) ?WordParts.of(item.step!, rule: rule),
    ];
    expect(asks.length, greaterThan(few ? 2 : 20));
    await everyWordFits(tester, asks, help: help);
  }, skip: skipped != false);

  testWidgets('and every deck of cards, from the first to the last one', (
    tester,
  ) async {
    final decks = [
      for (final items in practiceAt(level).values)
        for (final item in items)
          if (item.step case final SortStep sort when sort.columns.length == 2)
            sort,
    ];
    expect(decks.length, greaterThan(few ? 2 : 5));
    await everyDeckFits(tester, decks, help: help);
  }, skip: skipped != false);

  testWidgets('and no word of a sort runs into another one on its way', (
    tester,
  ) async {
    final sorts = [
      for (final items in practiceAt(level).values)
        for (final item in items)
          if (item.step case final SortStep sort) sort,
    ];
    expect(sorts.length, greaterThan(few ? 2 : 5));
    await everyWordKeepsApart(tester, sorts);
  }, skip: skipped != false);

  // (2026-12-23: with the new ways in it, at every stage a rule can have come
  // to. A test for each stage, so that they can run side by side.)
  for (final stage in RuleStage.values) {
    testWidgets(
      'a whole round of every rule, ${stage.name}',
      (tester) async {
        final sound = useSound(sound: FakeUnitSound(canSay: true));
        final ways = <AskWay>{};
        for (final MapEntry(key: rule, value: items) in practiceAt(
          level,
        ).entries) {
          final card = cards[rule]!;
          final who = FakeGrammarLearner()
            ..practice[rule] = RulePractice(stage: stage);
          final log = <String>[];
          await show(
            tester,
            page(
              GrammarCardView(
                key: ValueKey('$rule ${stage.name}'),
                card: card.practising(items),
                help: help,
                level: level,
                course: true,
                seed: rule.length,
                learner: who,
                cues: StepCues.alone(onNext: () => log.add('next')),
                onDone: () => log.add('done'),
              ),
            ),
          );
          await until(tester, find.text('Üben'));
          await tester.tap(find.text('Üben'));
          await tester.pump();
          final asked = await playAsks(tester, wrong: {1});
          final why = '$rule ${stage.name}';
          expect(asked, hasLength(6), reason: why);
          expect(log, ['done'], reason: why);
          expect(who.marksOf(rule).right, hasLength(5), reason: why);
          expect(who.marksOf(rule).missed, hasLength(1), reason: why);
          expect(tester.takeException(), isNull, reason: why);
          expect(sound.played.whereType<String>(), isEmpty, reason: why);
          ways.addAll(asked.whereType<RuleAsk>().map((a) => a.way));
          await tester.pumpWidget(const SizedBox());
          await frames(tester, 300);
        }
        // Each new way is met in some rule's round: a line to the word that
        // decides at every stage; a word to place or to build from the second
        // stage on, at the levels that have such sentences. (Of a few rules a
        // round may have no place left for the one.)
        expect(ways, contains(AskWay.why));
        if (stage != RuleStage.choose) {
          if (!few || stage == RuleStage.build) {
            expect(ways, contains(AskWay.parts));
          }
          if (level != TopicLevel.a0) expect(ways, contains(AskWay.rail));
        }
      },
      skip: skipped != false,
      timeout: const Timeout(Duration(minutes: 5)),
    );
  }
}

/// Answers [step] with reduce motion on: everything stands at once.
Future<void> answerAtOnce(
  WidgetTester tester,
  TopicStep step, {
  required bool wrong,
}) async {
  Future<void> tap(Finder finder) async {
    await tester.ensureVisible(finder.first);
    await tester.tap(finder.hitTestable().first);
    await tester.pump();
  }

  switch (step) {
    case GapStep(:final options):
      await tap(cardOf(options[wrong ? 1 : 0]));
    case ArticleStep(:final article):
      await tap(
        cardOf(
          wrong
              ? const ['der', 'die', 'das'].firstWhere((a) => a != article)
              : article,
        ),
      );
    case BuildStep(:final tiles):
      for (final tile in wrong ? tiles.reversed : tiles) {
        await tap(cardOf(tile));
        await tester.pump(const Duration(milliseconds: 300));
      }
      await tap(pruefen());
    case ChoiceStep(:final options):
      await tap(replyOf(options[wrong ? 1 : 0]));
    case SortStep(:final items, :final columns):
      for (var n = 0; n < items.length; n++) {
        final now = items.firstWhere((i) => i.de == sortedNow(tester));
        final c = wrong && n == 0
            ? (now.column + 1) % columns.length
            : now.column;
        await tap(find.byKey(ValueKey('column-$c')));
        // (Sooner, it would be a slip.)
        await tester.pump(const Duration(milliseconds: 300));
      }
    case EndingsStep(:final rows, :final offer):
      for (final (n, row) in rows.indexed) {
        final i = offer.indexOf(row.ending);
        final pick = wrong && n == 0 ? (i + 1) % offer.length : i;
        await tap(find.byKey(ValueKey('ending-$pick')));
        await tester.pump(const Duration(milliseconds: 300));
      }
    case ChangeStep(:final offered, :final tap):
      final id = wrong ? offered.firstWhere((w) => w.id != tap).id : tap;
      final word = find.byKey(ValueKey('change-$id'));
      await tester.ensureVisible(word);
      await tester.tap(word);
      await tester.pump();
    case PlaceStep(:final answer, :final gap, :final picture):
      final pick = wrong ? answer.other : answer;
      await tap(
        picture
            ? find.byKey(ValueKey('place-${pick.name}'))
            : cardOf(gap.pillOf(pick)),
      );
    default:
      fail('not an exercise of a card: $step');
  }
  await frames(tester, 900);
}
