// The four ways a rule is asked (2026-12-21): picked, built, written, said
// aloud. How a rule moves from one to the next, what is made of the exercises
// there are, and what is right or wrong when it is written.
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/grammar/gap_build.dart';
import 'package:german_tutor_mobile/grammar/practice.dart';
import 'package:german_tutor_mobile/grammar/rule_ask.dart';
import 'package:german_tutor_mobile/grammar/rule_practice.dart';
import 'package:german_tutor_mobile/grammar/rule_task.dart';
import 'package:german_tutor_mobile/grammar/scene.dart';
import 'package:german_tutor_mobile/review/review_scheduler.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';

import 'delivery.dart';
import 'own_practice.dart';

void main() {
  group('a rule moves on', () {
    RulePractice days(List<Recall> recalls) {
      var p = RulePractice.none;
      for (final (day, recall) in recalls.indexed) {
        p = p.recalled(recall, today: '2026-12-${10 + day}');
      }
      return p;
    }

    test('a step for each time it was known, back one when it wasn\'t', () {
      const knew = Recall.knew, not = Recall.notYet, nearly = Recall.nearly;
      expect(days([]).stage, RuleStage.choose);
      expect(days([knew]).stage, RuleStage.build);
      expect(days([knew, knew]).stage, RuleStage.write);
      expect(days([knew, knew, knew]).stage, RuleStage.say);
      expect(days([knew, knew, knew, knew]).stage, RuleStage.say);
      expect(days([knew, knew, nearly]).stage, RuleStage.write);
      expect(days([knew, knew, not]).stage, RuleStage.build);
      expect(days([not, not]).stage, RuleStage.choose);
    });

    test('at most one step a day; and back a step stays back that day', () {
      const today = '2026-12-21';
      final once = RulePractice.none.recalled(Recall.knew, today: today);
      expect(once.recalled(Recall.knew, today: today).stage, RuleStage.build);
      final back = once
          .recalled(Recall.knew, today: '2026-12-22')
          .recalled(Recall.notYet, today: '2026-12-25');
      expect(back.stage, RuleStage.build);
      expect(
        back.recalled(Recall.knew, today: '2026-12-25').stage,
        RuleStage.build,
      );
      expect(
        back.recalled(Recall.knew, today: '2026-12-26').stage,
        RuleStage.write,
      );
    });

    test('it is kept, and answers don\'t change it', () {
      final p = RulePractice.none
          .recalled(Recall.knew, today: '2026-12-20')
          .answered(right: false, today: '2026-12-21');
      expect(p.stage, RuleStage.build);
      expect(RulePractice.fromState(p.into(null)), p);
      expect(
        RulePractice.fromState(const {
          'p': {'s': 9},
        }).stage,
        RuleStage.say,
      );
      expect(RulePractice.none.into(null)['p'], isNot(contains('s')));
    });
  });

  group('a sentence to build out of a gap', () {
    String? built(String rule, String sentence, List<String> options) =>
        switch (buildFromGap(
          GapStep(sentence: sentence, options: options),
          rule: rule,
        )) {
          final b? => '${b.sentence} ${b.tiles.join('/')} + ${b.others.single}',
          null => null,
        };

    test('the word with those it belongs to, the wrong form beside them', () {
      expect(
        built('case.accusative', 'Ich habe ___ Bruder.', ['einen', 'ein']),
        'Ich ___ ___ ___. habe/einen/Bruder + ein',
      );
      expect(
        built(
          'case.dative_preposition',
          'Wir fahren immer mit ___ alten Bus.',
          ['dem', 'den'],
        ),
        'Wir fahren immer ___ ___ ___ ___. mit/dem/alten/Bus + den',
      );
      expect(
        built('conjugation.ending', '___ ihr meinen Freund?', [
          'Kennt',
          'Kennen',
        ]),
        '___ ___ ___ ___? Kennt/ihr/meinen/Freund + Kennen',
      );
      expect(
        built('question.word', '___ ist dein Geburtstag? Im Mai.', [
          'Wann',
          'Wo',
        ]),
        '___ ___ ___ ___? Im Mai. Wann/ist/dein/Geburtstag + Wo',
      );
    });

    test('with an article or without one', () {
      String built(List<String> options) {
        final b = buildFromArticles(
          ChoiceStep(prompt: 'Was ist richtig?', options: options),
        )!;
        return '${b.sentence} ${b.tiles.join('/')} + ${b.others.single}';
      }

      expect(
        built([
          'Meine Schwester ist Ärztin.',
          'Meine Schwester ist eine Ärztin.',
          'Meine Schwester ist der Ärztin.',
        ]),
        'Meine Schwester ___ ___. ist/Ärztin + eine',
      );
      expect(
        built([
          'Hast du schon ein Auto gekauft?',
          'Hast du schon Auto gekauft?',
          'Hast du schon einem Auto gekauft?',
        ]),
        'Hast du schon ___ ___ gekauft? ein/Auto + einem',
      );
    });

    test('never "nicht" among the tiles: "Ich mag Bier nicht." is right as '
        'well', () {
      expect(
        built('negation.nicht_kein', 'Ich mag ___ Bier.', [
          'kein',
          'nicht',
          'keine',
        ]),
        built('negation.nicht_kein', 'Ich mag ___ Bier.', ['kein', 'keine']),
      );
      expect(
        built('negation.nicht_kein', 'Ich mag ___ Bier.', ['kein', 'nicht']),
        isNull,
      );
    });

    test('"und" and "oder" only after a part that begins with its subject', () {
      // "Am Abend lese ich oder höre ich Musik." is right, too.
      expect(
        built('connector.main', 'Am Abend lese ich ___ ich höre Musik.', [
          'oder',
          'weil',
        ]),
        isNull,
      );
      expect(
        built('connector.main', 'Sie liebt mich, ___ ich liebe sie.', [
          'und',
          'weil',
        ]),
        isNotNull,
      );
    });

    test('none where the words could stand in another order', () {
      // "Gib mir das Buch", "Gib das Buch mir".
      expect(
        built('case.pronoun', 'Geben Sie ___ das Buch.', ['mir', 'mich']),
        isNull,
      );
      expect(
        built('negation.nicht_kein', 'Er ist heute ___ hier.', [
          'nicht',
          'kein',
        ]),
        isNull,
      );
      expect(
        built('conjugation.ending', 'Er ___ morgen.', ['kommt', 'kommst']),
        isNull,
      );
      expect(
        built('word_choice.other', 'Ich habe ___.', ['frei', 'free']),
        isNull,
      );
    });
  });

  group('something to write', () {
    RuleTask task(TopicStep step, String rule) =>
        RuleTask.of(step, rule: rule)!;
    final gap = task(
      const GapStep(
        sentence: 'Ich habe ___ Bruder.',
        options: ['einen', 'ein', 'einem'],
        en: 'I have a brother.',
      ),
      'case.accusative',
    );
    (Written, String?) judge(RuleTask task, String typed, String rule) {
      final (:how, :why) = task.judge(typed, rule: rule);
      return (how, why?.de);
    }

    test('a gap, with its plain form beside it', () {
      expect(
        (gap.kind, gap.shown, gap.cue),
        (TaskKind.word, 'Ich habe ___ Bruder.', 'ein'),
      );
      expect(gap.full, 'Ich habe einen Bruder.');
    });

    test('the plain form says which word, never which form', () {
      String? cue(String rule, List<String> options, [String reason = '']) =>
          RuleTask.cueOf(
            rule: rule,
            answer: options.first,
            options: options,
            reason: reason,
          );
      expect(cue('case.accusative', ['den', 'der', 'dem']), 'der, die, das');
      expect(cue('article.possessive', ['eure', 'eurer', 'euer']), 'euer');
      expect(cue('case.pronoun', ['Ihnen', 'Sie', 'Ihr']), 'Sie');
      expect(
        cue('conjugation.ending', ['spreche', 'sprichst', 'spricht']),
        'sprechen',
      );
      expect(
        cue('conjugation.imperative', [
          'Steht',
          'Stehst',
          'Stehen',
        ], 'ihr: die ihr-Form, ohne ihr'),
        'stehen, ihr',
      );
      expect(cue('adjective.ending', ['neuen', 'neue', 'neuer']), 'neu-');
      expect(
        cue('plural.noun', ['Kinder', 'Kind'], 'das Kind, die Kinder: -er'),
        'das Kind',
      );
      expect(cue('tense.war_hatte', ['warst', 'bist', 'war']), 'sein');
      expect(
        cue('tense.participle', [
          'besucht',
          'gebesucht',
          'besuchen',
        ], 'Verben mit be-: kein ge-'),
        'besuchen',
      );
      // Not certain: nothing ("verlieren" can't be told from "verloren").
      expect(
        cue('tense.participle', [
          'verloren',
          'geverloren',
          'geverliert',
        ], 'Verben mit ver-: kein ge-'),
        isNull,
      );
      expect(cue('case.dative_preposition', ['zu', 'für', 'durch']), isNull);
    });

    test(
      'right in small letters, with "ue" for "ü", as the whole sentence',
      () {
        const rule = 'case.accusative';
        for (final typed in [
          'einen',
          ' Einen ',
          'EINEN.',
          'ich habe einen bruder',
        ]) {
          expect(judge(gap, typed, rule), (Written.right, null), reason: typed);
        }
        final four = task(
          const GapStep(sentence: 'Das ist ___ dich.', options: ['für', 'zu']),
          'case.accusative_preposition',
        );
        expect(judge(four, 'fuer', 'x').$1, Written.right);
        expect(judge(four, 'fur', 'x').$1, Written.unsure);
      },
    );

    test('a form that is known is wrong, with why; a slip gets another try', () {
      const rule = 'case.accusative';
      expect(judge(gap, 'ein', rule), (
        Written.wrong,
        '„ein Bruder“ ist Nominativ.',
      ));
      // (Not one of the exercise's own wrong answers, but known all the same.)
      expect(judge(gap, 'eine', rule), (
        Written.wrong,
        '„Bruder“ ist ein der-Wort. „eine“ gehört zu die-Wörtern.',
      ));
      expect(judge(gap, 'eien', rule), (Written.unsure, null));
      expect(judge(gap, 'keinen', rule), (Written.unsure, null));
    });

    test('a sentence changed, mended or written to its end', () {
      final show = {
        'sign': 'place',
        'words': [
          {'at': 1, 'word': 'spiele', 'tag': '2'},
        ],
        'de': 'Das Verb steht auf Position 2.',
        'en': '',
      };
      List<Map<String, String>> words(String s) => [
        for (final (i, w) in s.split(' ').indexed) {'id': 'w$i', 't': w},
      ];
      const rule = 'word_order.verb_second';
      final change = task(
        ChangeStep.fromJson({
          'prompt': 'Beginne mit „Morgen“: Was kommt dann?',
          'prompt_en': 'Begin with “Morgen”: what comes next?',
          'from': words('Ich spiele morgen Fußball.'),
          'to': words('Morgen spiele ich Fußball.'),
          'tap': 'w1',
          'en': 'I’m playing football tomorrow.',
          'show': show,
        }),
        rule,
      );
      expect(
        (change.asksDe, change.shown, change.answer),
        (
          'Beginne mit „Morgen“.',
          'Ich spiele morgen Fußball.',
          'Morgen spiele ich Fußball.',
        ),
      );
      expect(
        judge(change, 'morgen spiele ich fussball', rule).$1,
        Written.right,
      );
      expect(judge(change, 'Morgen ich spiele Fußball.', rule), (
        Written.wrong,
        'Vor „spiele“ stehen bei dir zwei Teile: „Morgen“ und „ich“.',
      ));
      expect(
        judge(change, 'Morgen spiele ich Fusbal', rule).$1,
        Written.unsure,
      );
      final mend = task(
        const ChoiceStep(
          prompt: 'Was ist richtig?',
          options: [
            'Sie ist Ärztin.',
            'Sie ist eine Ärztin.',
            'Sie ist der Ärztin.',
          ],
        ),
        'article.missing_or_extra',
      );
      expect((mend.kind, mend.shown), (TaskKind.fix, 'Sie ist eine Ärztin.'));
      expect(judge(mend, 'Sie ist eine Ärztin', 'article.missing_or_extra'), (
        Written.wrong,
        'Der Artikel „eine“ ist hier zu viel.',
      ));
      RuleTask finish({RuleShow? show}) => task(
        BuildStep(
          sentence: 'Heute ___ ___ ___.',
          tiles: const ['gehe', 'ich', 'schwimmen'],
          show: show,
        ),
        rule,
      );
      final end = finish();
      expect(end.shown, 'Heute ___.');
      expect(end.mixed(4), isNot(end.words));
      expect(end.mixed(4), end.mixed(4));
      expect(judge(end, 'gehe ich schwimmen', rule).$1, Written.right);
      expect(judge(end, 'Heute gehe ich schwimmen', rule).$1, Written.right);
      // Wrong where the rule's sign says why; else it may be right, too.
      expect(judge(end, 'ich gehe schwimmen', rule).$1, Written.other);
      const second = RuleShow(
        sign: RuleSign.place,
        words: [ShownWord(at: 1, word: 'gehe', tag: '2')],
        de: 'Das Verb steht auf Position 2.',
        en: '',
      );
      expect(judge(finish(show: second), 'ich gehe schwimmen', rule), (
        Written.wrong,
        'Vor „gehe“ stehen bei dir zwei Teile: „Heute“ und „ich“.',
      ));
    });

    test('nothing to write for a table or a question about a word', () {
      for (final item in accusativePractice()) {
        expect(
          RuleTask.of(item.step, rule: 'case.accusative') == null,
          item.table,
        );
      }
      expect(
        RuleTask.of(
          const ChoiceStep(
            prompt: 'Was heißt „bald“?',
            options: ['soon', 'late', 'never'],
          ),
          rule: 'word_choice.false_friend',
        ),
        isNull,
      );
    });
  });

  group('a round', () {
    List<RuleStage> ways(RuleStage stage, {int seed = 1}) => [
      for (final ask in RuleAsk.round(
        accusativePractice(),
        rule: 'case.accusative',
        level: TopicLevel.a1,
        stage: stage,
        seed: seed,
      ))
        ask.stage,
    ];

    test('goes from the easier ways to the one the rule has come to', () {
      const choose = RuleStage.choose, build = RuleStage.build;
      const write = RuleStage.write, say = RuleStage.say;
      for (var seed = 0; seed < 20; seed++) {
        expect(ways(build, seed: seed), [
          choose, choose, build, build, build, build, //
        ]);
        expect(ways(write, seed: seed), [
          choose, build, build, write, write, write, //
        ]);
        expect(ways(say, seed: seed), [
          choose, build, write, write, say, say, //
        ]);
      }
    });

    test('at the first it is the round it always was', () {
      final all = accusativePractice();
      final asks = RuleAsk.round(
        all,
        rule: 'case.accusative',
        level: TopicLevel.a1,
        stage: RuleStage.choose,
        seed: 7,
      );
      final drawn = PracticeRound.draw(all, level: TopicLevel.a1, seed: 7);
      expect([for (final a in asks) a.item], drawn);
      expect([for (final a in asks) a.step], [for (final i in drawn) i.step]);
    });

    test('asks each exercise once; what was missed is among them', () {
      final all = accusativePractice();
      final missed = all[3].mark;
      var marks = PracticeMarks.none;
      for (final item in all) {
        marks = marks.answered(item.mark, right: item.mark != missed);
      }
      for (final stage in RuleStage.values) {
        for (var seed = 0; seed < 20; seed++) {
          final asks = RuleAsk.round(
            all,
            rule: 'case.accusative',
            level: TopicLevel.a1,
            stage: stage,
            marks: marks,
            seed: seed,
          );
          final asked = [for (final a in asks) a.item.mark];
          expect(asked.toSet(), hasLength(6), reason: '$stage $seed');
          expect(asked, contains(missed), reason: '$stage $seed');
        }
      }
    });
  });

  test('over the real delivery: every rule can be asked in writing and aloud '
      'at every level, and nothing made is broken', () {
    final thin = <String>[];
    for (final level in [TopicLevel.a0, TopicLevel.a1, TopicLevel.a2]) {
      for (final MapEntry(key: rule, value: items) in practiceAt(
        level,
      ).entries) {
        final by = {for (final stage in RuleStage.values) stage: 0};
        for (final item in items) {
          for (final stage in RuleStage.values) {
            final ask = RuleAsk.of(item, stage, rule: rule);
            if (ask == null) continue;
            by[stage] = by[stage]! + 1;
            final why = '${item.info.id} $stage';
            if (ask.step case BuildStep(
              :final sentence,
              :final tiles,
              :final others,
            )) {
              expect('___'.allMatches(sentence), hasLength(tiles.length));
              expect(tiles, isNot(contains(others.firstOrNull)), reason: why);
              // Built right, it is the sentence the exercise is about.
              final step = item.step!;
              final whole = switch (step) {
                GapStep(:final sentence, :final options) => StepsV1.filled(
                  sentence,
                  options.take(1),
                ),
                ChangeStep(:final to) => to.text,
                ChoiceStep(:final options) => options.first,
                _ => StepsV1.filled(sentence, tiles),
              };
              // (Every kind of space is one by then.)
              expect(
                StepsV1.filled(sentence, tiles),
                whole.replaceAll(RegExp(r'\s'), ' '),
                reason: why,
              );
            }
            if (ask.task case final task?) {
              expect(
                task.judge(task.answer, rule: rule).how,
                Written.right,
                reason: why,
              );
              expect(task.judge(task.full, rule: rule).how, Written.right);
              for (final wrong in task.wrong) {
                expect(
                  task.judge(wrong, rule: rule).how,
                  Written.wrong,
                  reason: '$why: $wrong',
                );
              }
              expect(task.full, isNot(contains('___')), reason: why);
              // The plain form is never the whole of a choice.
              if (task.cue case final cue?) expect(cue, isNotEmpty);
            }
          }
        }
        expect(by[RuleStage.write], greaterThanOrEqualTo(6), reason: rule);
        expect(by[RuleStage.say], greaterThanOrEqualTo(6), reason: rule);
        if (by[RuleStage.build]! < 4) thin.add('$rule ${level.code}');
        // A full round at every stage (2026-12-23: with the new ways in it):
        // six exercises, never the same sentence twice.
        for (final stage in RuleStage.values) {
          for (final seed in [3, 4, 5, 6]) {
            final asks = RuleAsk.round(
              items,
              rule: rule,
              level: level,
              stage: stage,
              seed: seed,
            );
            final why = '$rule ${level.code} ${stage.name} $seed';
            expect(asks, hasLength(6), reason: why);
            expect({for (final a in asks) a.item.mark}, hasLength(6));
            expect(
              {for (final a in asks) a.item.sentence},
              hasLength(6),
              reason: why,
            );
            // One Warum? at most, two of Satzbahn and Wortbau, one whole
            // table and one picture; and no new way twice in a row.
            int count(bool Function(RuleAsk) of) => asks.where(of).length;
            expect(count((a) => a.way == AskWay.why), lessThanOrEqualTo(1));
            expect(
              count((a) => a.way == AskWay.rail || a.way == AskWay.parts),
              lessThanOrEqualTo(2),
              reason: why,
            );
            expect(count((a) => a.item.table), lessThanOrEqualTo(1));
            expect(count((a) => a.item.picture), lessThanOrEqualTo(1));
            for (var i = 1; i < asks.length; i++) {
              if (asks[i].way == AskWay.usual) continue;
              expect(asks[i].way, isNot(asks[i - 1].way), reason: why);
            }
            // The first is asked as usual wherever the rule is still picked.
            if (stage == RuleStage.choose) {
              expect(asks.first.way, AskWay.usual, reason: why);
            }
            // From the easier ways to the harder; only a pick may stand
            // between two of the same new way.
            for (var i = 1; i < asks.length; i++) {
              expect(
                asks[i].stage.index >= asks[i - 1].stage.index ||
                    asks[i].way == AskWay.usual && i + 1 < asks.length,
                isTrue,
                reason: why,
              );
            }
            // A new way wherever the rule has an exercise for it.
            bool can(AskWay way) =>
                items.any((i) => RuleAsk.so(i, way, rule: rule) != null);
            if (stage != RuleStage.choose) {
              expect(
                count((a) => a.way == AskWay.why),
                can(AskWay.why) ? 1 : 0,
                reason: why,
              );
              expect(
                count((a) => a.way == AskWay.rail || a.way == AskWay.parts),
                can(AskWay.rail) || can(AskWay.parts)
                    ? greaterThanOrEqualTo(1)
                    : 0,
                reason: why,
              );
            }
          }
        }
      }
    }
    // Words are picked and then written, and "gestern" can stand in more than one
    // place: for these there is little to build. (A new one here needs a look.)
    expect(
      thin,
      unorderedEquals(const [
        'word_choice.false_friend A1',
        'word_choice.other A1',
        'tense.choice A2',
      ]),
    );
  }, skip: skipped);
}
