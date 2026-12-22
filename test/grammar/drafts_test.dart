// The grammar cards that wait for approval (the backend repo's
// content/drafts/): the app can show and ask them in every way it asks a rule,
// and says why a wrong answer is wrong, before anyone approves one. Read from
// the backend's checkout beside this one (or DRAFTS, a folder), and skipped
// where there is none, or none waits: approved, they leave the folder. Nothing
// of them is in the app.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/grammar/grammar.dart';
import 'package:german_tutor_mobile/grammar/practice.dart';
import 'package:german_tutor_mobile/grammar/rule_ask.dart';
import 'package:german_tutor_mobile/grammar/rule_practice.dart';
import 'package:german_tutor_mobile/grammar/rule_task.dart';
import 'package:german_tutor_mobile/grammar/why_wrong.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';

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

  // (None may be waiting: then the folder still says how to add one.)
  test('the drafts are read from their folder', () {
    expect(File('${_folder.path}/README.md').existsSync(), isTrue);
  }, skip: skipped);
}
