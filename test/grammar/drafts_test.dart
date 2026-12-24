// The grammar cards that wait for approval (the backend repo's
// content/drafts/): the app can show and ask them in every way it asks a rule,
// and says why a wrong answer is wrong, before anyone approves one. Read from
// the backend's checkout beside this one (or DRAFTS, a folder), and skipped
// where there is none, or none waits: approved, they leave the folder. Nothing
// of them is in the app.
//
// Exercises that wait without a card (since 2026-12-23: more of them for a card
// that is live) are opened and answered as a learner would meet them, on a
// small phone at large text.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/grammar/grammar.dart';
import 'package:german_tutor_mobile/grammar/place.dart';
import 'package:german_tutor_mobile/grammar/practice.dart';
import 'package:german_tutor_mobile/grammar/round_line.dart';
import 'package:german_tutor_mobile/grammar/rule_ask.dart';
import 'package:german_tutor_mobile/grammar/rule_practice.dart';
import 'package:german_tutor_mobile/grammar/rule_task.dart';
import 'package:german_tutor_mobile/grammar/scene.dart';
import 'package:german_tutor_mobile/grammar/why_wrong.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';
import 'package:german_tutor_mobile/widgets/continue_button.dart';
import 'package:german_tutor_mobile/widgets/grammar/grammar_card_view.dart';
import 'package:german_tutor_mobile/widgets/grammar/place/place_scene.dart';
import 'package:german_tutor_mobile/widgets/grammar/place_play_view.dart';
import 'package:german_tutor_mobile/widgets/topics/single_step.dart';
import 'package:german_tutor_mobile/widgets/topics/step_cues.dart';

import '../course/course_harness.dart';
import '../course/fake_sound.dart';
import '../topics/topic_harness.dart';
import 'delivery.dart' show answerAtOnce;
import 'fake_grammar.dart';

final _folder = Directory(
  Platform.environment['DRAFTS'] ?? '../german-tutor-backend/content/drafts',
);
final _cards = Directory('${_folder.path}/grammar');

/// A draft's card as the set `grammar.v2` would hold it.
GrammarCard card(File file, List<PracticeItem> practice) {
  final raw = jsonDecode(file.readAsStringSync()) as Json;
  List<Json> of(String role) => [
    for (final p in (raw['pieces'] as List).cast<Json>())
      if (p['role'] == role)
        {
          ...p['data'] as Json,
          'id': p['id'],
          'type': p['type'],
          'v': p['v'],
          'rev': 1,
        },
  ];
  return GrammarCard.maybe({
    'key': raw['pattern_key'],
    'level': 'A1',
    'title_de': 'x',
    'rule_de': raw['rule_de'],
    'rule_en': raw['rule_en'],
    'scene': of('scene').single,
    'examples': of('example'),
    'exercises': of('exercise'),
  })!.practising(practice);
}

void main() {
  final skipped = !_folder.existsSync()
      ? 'the backend repo\'s checkout isn\'t beside this one'
      : !_cards.existsSync()
      ? 'no card waits for approval'
      : false;
  final files = skipped == false
      ? (_cards.listSync().whereType<File>().toList()
          ..sort((a, b) => a.path.compareTo(b.path)))
      : const <File>[];

  for (final file in files) {
    final key = file.uri.pathSegments.last.replaceFirst('.json', '');
    final practice = [
      for (final line in File(
        '${_folder.path}/practice/$key.jsonl',
      ).readAsLinesSync())
        if (jsonDecode(line) case final Json json)
          PracticeItem.maybe({
            ...json['data'] as Json,
            'id': json['external_id'],
            'type': json['type'],
            'v': json['v'],
            'rev': 1,
            'level': json['level'],
          })!,
    ];

    test('$key: read whole, with every sign', () {
      final its = card(file, practice);
      expect(its.scene!.frames.length, inInclusiveRange(4, 6));
      expect(
        its.scene!.frames.every(
          (f) => f.show != null || f == its.scene!.frames.first,
        ),
        isTrue,
      );
      expect(its.examples, hasLength(2));
      expect(its.exercises.length, inInclusiveRange(3, 4));
      for (final step in [
        ...its.exercises,
        for (final item in practice) item.step,
      ]) {
        expect(step, isNotNull);
        final signed = switch (step) {
          GapStep(:final show) ||
          BuildStep(:final show) ||
          ChoiceStep(:final show) => show,
          ChangeStep(:final to) => to.show,
          _ => null,
        };
        expect(signed == null, step is SortStep, reason: '$key $step');
      }
    });

    test('$key: asked in every way, right and wrong told apart', () {
      for (final item in practice) {
        for (final stage in RuleStage.values.skip(1)) {
          final ask = RuleAsk.of(item, stage, rule: key);
          if (ask?.task case final RuleTask task?) {
            expect(task.judge(task.answer, rule: key).how, Written.right);
            for (final wrong in task.wrong) {
              expect(
                task.judge(wrong, rule: key).how,
                Written.wrong,
                reason: '$wrong for ${task.answer}',
              );
            }
          }
          if (ask?.step case BuildStep(:final tiles, :final others)) {
            expect(tiles.length + others.length, lessThanOrEqualTo(5));
            expect(tiles, isNot(contains(others.firstOrNull)));
          }
        }
        final (wrong, why) = switch (item.step) {
          GapStep(:final options, :final sentence, :final show) => (
            options.skip(1),
            (String w) => WhyWrong.word(
              rule: key,
              answer: options.first,
              chosen: w,
              sentence: sentence,
              options: options,
              show: show,
            ),
          ),
          ChoiceStep(:final options, :final show) => (
            options.skip(1),
            (String w) => WhyWrong.sentence(
              rule: key,
              right: options.first,
              chosen: w,
              show: show,
            ),
          ),
          _ => (const <String>[], (String _) => null),
        };
        for (final w in wrong) {
          final reason = why(w);
          // (Words that only don't mean it: "lang", "Zeit"; and a sentence
          // that is a jumble.)
          if (reason == null) {
            expect(
              const {
                    'lang',
                    'weit',
                    'Zeit',
                    'Stunde',
                    'gut',
                    'viel',
                  }.contains(w) ||
                  w.split(' ').length > 3,
              isTrue,
              reason: '$key: $w',
            );
          } else {
            expect(reason.de.length, lessThan(96));
            expect(reason.en, isNotEmpty);
          }
        }
      }
      // A round at every stage.
      final levels = {for (final item in practice) item.level};
      for (final level in levels) {
        for (final stage in RuleStage.values) {
          expect(
            RuleAsk.round(
              practice,
              rule: key,
              level: level,
              stage: stage,
              seed: 1,
            ),
            hasLength(6),
          );
        }
      }
    });
  }

  // ---- Exercises alone: more of them for a card that is live --------------------

  final practice = Directory('${_folder.path}/practice');
  final alone = <File>[
    if (_folder.existsSync() && practice.existsSync())
      for (final file in practice.listSync().whereType<File>())
        if (file.path.endsWith('.jsonl') &&
            !File(
              '${_cards.path}/'
              '${file.uri.pathSegments.last.replaceFirst('.jsonl', '.json')}',
            ).existsSync())
          file,
  ]..sort((a, b) => a.path.compareTo(b.path));

  for (final file in alone) {
    final key = file.uri.pathSegments.last.replaceFirst('.jsonl', '');
    List<PracticeItem> items() => [
      for (final line in file.readAsLinesSync())
        if (jsonDecode(line) case final Json json)
          PracticeItem.maybe({
            ...json['data'] as Json,
            'id': json['external_id'],
            'type': json['type'],
            'v': json['v'],
            'rev': 1,
            'level': json['level'],
          })!,
    ];

    test('$key: its exercises alone are for a card that is live, and read '
        'whole', () {
      expect(fixtureStages().has(key), isTrue);
      final all = items();
      expect(all, isNotEmpty);
      expect({for (final i in all) i.mark}, hasLength(all.length));
      for (final item in all) {
        final step = item.step;
        expect(step, isNotNull, reason: item.info.id);
        if (step is! PlaceStep) continue;
        // Wohin oder wo?: a picture the app has, and both sentences with their
        // signs, whose lines end as the case says.
        expect(PlaceScene.of(step.place, step.relation), isNotNull);
        for (final way in PlaceWay.values) {
          final show = step.sentenceOf(way).show?.under(key);
          expect(show, isNotNull, reason: '${item.info.id} ${way.name}');
          if (show!.sign == RuleSign.link) {
            expect(
              show.end,
              way == PlaceWay.into ? LineEnd.arrow : LineEnd.point,
              reason: item.info.id,
            );
          }
        }
        expect(RoundLine.of(step: step, rule: key).text, step.asked.de);
        // Asked at the first stage, and found there from every other.
        for (final stage in RuleStage.values) {
          expect(RuleAsk.near(item, stage, rule: key)!.stage, RuleStage.choose);
        }
      }
    });

    testWidgets('$key: each opens and is answered on a small phone at large '
        'text, right and wrong, and its picture can be played with', (
      tester,
    ) async {
      useSound(sound: FakeUnitSound(canSay: true));
      for (final (n, item) in items().indexed) {
        final step = item.step!;
        for (final wrong in [false, true]) {
          final answers = <bool>[];
          await show(
            tester,
            page(
              SingleStepView(
                key: ValueKey('${item.info.id} $wrong'),
                step: step,
                help: false,
                seed: n,
                rule: key,
                cues: StepCues.alone(),
                onAnswer: answers.add,
              ),
            ),
            textScale: 1.6,
            size: const Size(320, 568),
            reduceMotion: true,
          );
          await tester.pump();
          expect(tester.takeException(), isNull, reason: item.info.id);
          await answerAtOnce(tester, step, wrong: wrong);
          expect(tester.takeException(), isNull, reason: item.info.id);
          expect(answers, [!wrong], reason: item.info.id);
          expect(find.byType(ContinueButton).hitTestable(), findsOneWidget);
        }
        if (step is! PlaceStep) continue;
        for (final (size, scale) in const [
          (Size(320, 568), 1.6),
          (Size(390, 844), 1.0),
        ]) {
          await show(
            tester,
            page(
              PlacePlayView(
                key: ValueKey('${item.info.id} $size'),
                step: step,
                help: false,
                rule: key,
                cues: StepCues.alone(),
              ),
            ),
            textScale: scale,
            size: size,
          );
          await frames(tester, 900);
          final picture = find.byKey(const ValueKey('place-play'));
          for (var tap = 0; tap < 3; tap++) {
            await tester.tap(picture);
            await frames(tester, 1800);
            expect(tester.takeException(), isNull, reason: item.info.id);
          }
          // In, to and fro, out again: it is back where it began.
          expect(
            tester.widget<PlacePlayView>(find.byType(PlacePlayView)).step,
            same(step),
          );
        }
        await tester.pumpWidget(const SizedBox());
        await frames(tester, 200);
      }
    });

    testWidgets('$key: under their card, the first of them is there to play '
        'with before the round', (tester) async {
      useSound(sound: FakeUnitSound(canSay: true));
      final all = items();
      final level = all.first.level;
      await show(
        tester,
        page(
          GrammarCardView(
            card: fixtureStages()[key]!.practising(all),
            help: false,
            level: level,
            seed: 1,
            learner: FakeGrammarLearner(),
            cues: StepCues.alone(),
            onDone: () {},
          ),
        ),
      );
      await until(tester, find.text(GrammarCardView.practise));
      await tester.tap(find.text(GrammarCardView.practise).hitTestable());
      await tester.pump();
      await frames(tester, 1200);
      final first = all.map((i) => i.step).whereType<PlaceStep>().firstOrNull;
      expect(
        find.byType(PlacePlayView),
        first == null ? findsNothing : findsOne,
      );
      final asked = await playRound(tester, wrong: {1});
      expect(asked, hasLength(all.length < 6 ? all.length : 6));
      expect(tester.takeException(), isNull);
    });
  }

  // (None may be waiting: then the folder still says how to add one.)
  test('the drafts are read from their folder', () {
    expect(File('${_folder.path}/README.md').existsSync(), isTrue);
  }, skip: skipped == 'no card waits for approval' ? false : skipped);
}
