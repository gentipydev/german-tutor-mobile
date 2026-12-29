// What a learner writes themselves (2026-12-21) isn't one of a few answers that
// are known to be wrong: it may be right in another way ("Ich fahre im Sommer
// nach Paris."), or mean the same ("Wieso"). It is called wrong only where that
// is certain; what helps with a second try never says that the first was wrong.
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/grammar/rule_ask.dart';
import 'package:german_tutor_mobile/grammar/rule_practice.dart';
import 'package:german_tutor_mobile/grammar/rule_task.dart';
import 'package:german_tutor_mobile/grammar/scene.dart';
import 'package:german_tutor_mobile/review/own_sentence.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';

import 'delivery.dart';

/// A sentence to mend, with the verb's place shown (words from 0).
RuleTask mend(
  String rule,
  String right,
  String wrong, {
  int? second,
  int? end,
}) {
  final words = right.replaceAll(RegExp(r'[.,!?]'), '').split(' ');
  return RuleTask.of(
    ChoiceStep(
      prompt: 'Was ist richtig?',
      options: [right, wrong],
      show: RuleShow(
        sign: RuleSign.place,
        words: [
          if (second != null)
            ShownWord(at: second, word: words[second], tag: '2'),
          if (end != null) ShownWord(at: end, word: words[end], tag: 'Ende'),
        ],
        de: 'Das Verb steht auf Position 2.',
        en: '',
      ),
    ),
    rule: rule,
  )!;
}

RuleTask gap(
  String rule,
  String sentence,
  List<String> options, {
  String show = '',
}) => RuleTask.of(
  GapStep(
    sentence: sentence,
    options: options,
    show: RuleShow(
      sign: RuleSign.light,
      words: const [ShownWord(at: 0, word: 'x')],
      de: show,
      en: '',
    ),
  ),
  rule: rule,
)!;

void main() {
  const v2 = 'word_order.verb_second';
  final paris = mend(
    v2,
    'Im Sommer fahre ich nach Paris.',
    'Im Sommer ich fahre nach Paris.',
    second: 2,
  );

  group('another order', () {
    test('that may be right, too, is never wrong', () {
      for (final (right, wrong, second, typed) in const [
        (
          'Im Sommer fahre ich nach Paris.',
          'Im Sommer ich fahre nach Paris.',
          2,
          'Ich fahre im Sommer nach Paris.',
        ),
        (
          'Leider kann ich nicht kommen.',
          'Leider ich kann nicht kommen.',
          1,
          'Ich kann leider nicht kommen.',
        ),
        (
          'Mir gefällt diese Antwort.',
          'Mir diese Antwort gefällt.',
          1,
          'Diese Antwort gefällt mir.',
        ),
        (
          'Dir bleiben nur noch drei Minuten.',
          'Dir nur noch drei Minuten bleiben.',
          1,
          'Nur noch drei Minuten bleiben dir.',
        ),
      ]) {
        final task = mend(v2, right, wrong, second: second);
        final (:how, :why) = task.judge(typed, rule: v2);
        expect((how, why), (Written.other, null), reason: typed);
        // The one that is there to be mended still is.
        expect(task.judge(wrong, rule: v2).how, Written.wrong);
      }
    });

    test('that can\'t be is wrong, and says why', () {
      for (final (typed, why) in const [
        ('Im Sommer ich nach Paris fahre.', '„fahre“ steht bei dir am Ende.'),
        (
          'Ich im Sommer fahre nach Paris.',
          'Vor „fahre“ stehen bei dir zwei Teile: „Ich“ und „im Sommer“.',
        ),
      ]) {
        final written = paris.judge(typed, rule: v2);
        expect((written.how, written.why?.de), (Written.wrong, why));
      }
    });

    test('a clause that comes first has its verb at the end all the same', () {
      final task = mend(
        'word_order.verb_final',
        'Ich mag ihn, weil er ehrlich ist.',
        'Ich mag ihn, weil er ist ehrlich.',
        end: 6,
      );
      expect(
        task.judge(
          'Weil er ehrlich ist, mag ich ihn.',
          rule: 'word_order.verb_final',
        ),
        (how: Written.other, why: null),
      );
      expect(
        task
            .judge(
              'Ich mag ihn, weil ist er ehrlich.',
              rule: 'word_order.verb_final',
            )
            .how,
        Written.wrong,
      );
    });

    test('of one\'s own sentence', () {
      final own = OwnSentence(
        rule: v2,
        said: 'Gestern ich bin ins Kino gegangen.',
        correct: 'Gestern bin ich ins Kino gegangen.',
      ).task!;
      expect(
        own.judge('Ich bin gestern ins Kino gegangen.', rule: v2).how,
        Written.other,
      );
      expect(own.judge(own.shown, rule: v2).how, Written.wrong);
    });

    test('"deshalb" may stand later, too', () {
      List<Map<String, String>> words(String sentence) => [
        for (final word in sentence.split(' '))
          {'id': bareWord(word).toLowerCase(), 't': word},
      ];
      final task = RuleTask.of(
        ChangeStep.fromJson({
          'prompt': 'Sag es mit „deshalb“: Was kommt gleich nach „deshalb“?',
          'prompt_en': 'Say it with deshalb: what comes right after deshalb?',
          'from': words('Ich bleibe hier, denn es regnet.'),
          'to': words('Es regnet, deshalb bleibe ich hier.'),
          'tap': 'bleibe',
          'en': 'It’s raining, so I’m staying here.',
          'show': {
            'sign': 'place',
            'words': [
              {'at': 2, 'word': 'deshalb', 'tag': '1'},
              {'at': 3, 'word': 'bleibe', 'tag': '2'},
            ],
            'de': 'deshalb: Das Verb kommt gleich danach.',
            'en': '',
          },
        }),
        rule: 'connector.adverb',
      )!;
      Written how(String typed) =>
          task.judge(typed, rule: 'connector.adverb').how;
      expect(how('Es regnet, ich bleibe deshalb hier.'), Written.other);
      expect(how('Es regnet, deshalb ich bleibe hier.'), Written.wrong);
      expect(how('Es regnet, deshalb ich hier bleibe.'), Written.wrong);
    });

    test('over the real delivery: with its subject first it is right as well, '
        'and nowhere called wrong', () {
      const subjects = {'ich', 'du', 'er', 'sie', 'es', 'wir', 'ihr', 'man'};
      var tried = 0;
      for (final level in [TopicLevel.a0, TopicLevel.a1, TopicLevel.a2]) {
        for (final item in practiceAt(level)[v2] ?? const []) {
          final task = RuleAsk.of(item, RuleStage.write, rule: v2)?.task;
          final verb = task?.show?.words.where((w) => w.tag == '2').firstOrNull;
          if (task == null || verb == null) continue;
          final words = task.full.replaceAll(RegExp(r'[.,!?]'), '').split(' ');
          final at = words.indexOf(verb.bare);
          if (at < 1 || at + 1 >= words.length) continue;
          final subject = words[at + 1];
          if (!subjects.contains(subject)) continue;
          final typed = [
            subject,
            words[at],
            ...words.sublist(0, at),
            ...words.sublist(at + 2),
          ].join(' ');
          tried++;
          expect(
            task.judge(typed, rule: v2).how,
            Written.other,
            reason: '${task.full} -> $typed',
          );
        }
      }
      expect(tried, greaterThan(12));
    }, skip: skipped);
  });

  group('another word', () {
    test('that means the same gets a second try, and is never wrong', () {
      final why = gap('question.word', '___ studierst du Französisch?', const [
        'Warum',
        'Wann',
        'Wohin',
      ]);
      expect(why.judge('Wieso', rule: 'question.word').how, Written.unsure);
      expect(why.judge('Weshalb', rule: 'question.word').how, Written.unsure);
      expect(why.judge('Wer', rule: 'question.word').how, Written.wrong);
    });

    test(
      'in the plural: only what is there to choose is known not to exist',
      () {
        final task = gap('plural.noun', 'Ihr habt drei ___.', const [
          'Kinder',
          'Kind',
          'Kinden',
        ], show: 'das Kind, die Kinder');
        ({Written how, String? why}) judge(String typed) {
          final (:how, :why) = task.judge(typed, rule: 'plural.noun');
          return (how: how, why: why?.de);
        }

        expect(judge('Kinden'), (
          how: Written.wrong,
          why: '„Kinden“ gibt es nicht.',
        ));
        expect(judge('Kind'), (
          how: Written.wrong,
          why: '„Kind“ ist nur eins: das Kind.',
        ));
        for (final typed in ['die Kinder', 'Kiner', 'Jungen']) {
          expect(judge(typed), (how: Written.unsure, why: null), reason: typed);
        }
      },
    );

    test('"Kann ich …?" is a request as well', () {
      const rule = 'phrase.polite_request';
      final task = gap(rule, '___ ich bitte das Salz haben?', const [
        'Könnte',
        'Konnte',
        'Könnten',
      ], show: 'Höflich: Könnte ich …?');
      expect(task.judge('Kann', rule: rule).how, Written.unsure);
      expect(task.judge('Könnten', rule: rule).how, Written.wrong);
    });

    test('a date that isn\'t one says nothing of the twenties', () {
      const rule = 'time.clock_date';
      final task = gap(rule, 'Heute ist der ___ Juni.', const [
        'erste',
        'ersten',
        'eins',
      ], show: 'Heute ist …: der erste Juni');
      expect(task.judge('einte', rule: rule), (how: Written.unsure, why: null));
      expect(task.judge('ersten', rule: rule).how, Written.wrong);
      final later = gap(rule, 'Das Konzert ist am ___ Juli.', const [
        'zwanzigsten',
        'zwanzigste',
        'zwanzig',
      ], show: 'Ab 20 mit -sten: am zwanzigsten Juli');
      expect(
        later.judge('zwanzigten', rule: rule).why?.de,
        'Ab 20 hat das Datum -ste oder -sten.',
      );
    });
  });

  test('a slip in an article is no other article', () {
    final task = RuleTask.of(
      const ArticleStep(noun: 'Haus', article: 'das', en: 'house'),
      rule: 'gender.noun',
    )!;
    expect(task.judge('dsa', rule: 'gender.noun').how, Written.unsure);
    expect(task.judge('der', rule: 'gender.noun').how, Written.wrong);
  });

  test('a space left out after a comma is no mistake', () {
    final task = mend(
      'word_order.verb_final',
      'Ich tue es, weil es mir gefällt.',
      'Ich tue es, weil es gefällt mir.',
      end: 6,
    );
    expect(
      task
          .judge(
            'Ich tue es,weil es mir gefällt',
            rule: 'word_order.verb_final',
          )
          .how,
      Written.right,
    );
  });

  test('what helps with a second try says where to look, not that it was '
      'wrong', () {
    expect(
      paris.look('Ich fahre im Sommer nach Paris.').de,
      'Hier beginnt der Satz so: „Im …“',
    );
    expect(
      paris.look('Im Sommer fahr ich nach Paris').de,
      'Schau noch einmal hin.',
    );
    final why = gap('question.word', '___ studierst du Französisch?', const [
      'Warum',
      'Wann',
      'Wohin',
    ]);
    // One letter more than they have right already; until 2026-12-29 never more than
    // two, and who had written „eien“ was told of „ei“.
    expect(why.look('Aus welchem Grund').de, 'Das Wort beginnt mit „W…“.');
    expect(why.look('Wieso').de, 'Das Wort beginnt mit „Wa…“.');
    expect(why.look('warm').en, 'The word begins with “Waru…”.');
    // But never all of them.
    expect(why.look('Warumm').de, contains('„Waru…“'));
    final an = gap('preposition.verb', 'Ich denke ___ dich.', const [
      'an',
      'auf',
    ]);
    expect(an.look('am').de, contains('„a…“'));
  });
}
