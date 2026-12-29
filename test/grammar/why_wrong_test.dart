// Why a wrong answer is wrong (2026-12-21): the case, the gender, the person,
// the tense or the place of a word, only where it is certain; under a wrong
// answer, for a learner of A0 to A2.
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/widgets.dart' show SizedBox;
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/grammar/forms.dart';
import 'package:german_tutor_mobile/grammar/scene.dart';
import 'package:german_tutor_mobile/grammar/why_wrong.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';
import 'package:german_tutor_mobile/widgets/topics/single_step.dart';

import '../course/course_harness.dart';
import '../topics/topic_harness.dart';
import 'delivery.dart';

RuleShow shows(String de, List<(int, String, String?)> words) => RuleShow(
  sign: words.any((w) => w.$3 != null) ? RuleSign.place : RuleSign.link,
  words: [
    for (final (at, word, tag) in words)
      ShownWord(at: at, word: word, tag: tag),
  ],
  de: de,
  en: de,
);

/// Whether [a] and [b] are the same words, in one order or another.
bool _sameWords(String a, String b) => listEquals(
  sentenceWords(a.toLowerCase()).map(bareWord).toList()..sort(),
  sentenceWords(b.toLowerCase()).map(bareWord).toList()..sort(),
);

void main() {
  /// Why the second option can't stand in [sentence]'s gap.
  String? word(
    String rule,
    String sentence,
    String answer,
    String chosen, {
    String show = '',
    List<String> others = const [],
  }) => WhyWrong.word(
    rule: rule,
    answer: answer,
    chosen: chosen,
    sentence: sentence,
    options: others,
    show: shows(show, const [(0, 'x', null)]),
  )?.de;

  String? order(String rule, String right, String chosen, RuleShow show) =>
      WhyWrong.sentence(
        rule: rule,
        right: right,
        chosen: chosen,
        show: show,
      )?.de;

  group('a wrong form', () {
    test('of an article: its case, or the noun\'s gender', () {
      const acc = 'case.accusative';
      expect(
        word(acc, 'Ich habe ___ Bruder.', 'einen', 'ein'),
        '„ein Bruder“ ist Nominativ.',
      );
      expect(
        word(acc, 'Ich habe ___ Bruder.', 'einen', 'einem'),
        '„einem Bruder“ ist Dativ.',
      );
      expect(
        word(acc, 'Ich sehe ___ Haus.', 'das', 'der'),
        '„Haus“ ist ein das-Wort.',
      );
      expect(
        word(acc, 'Ich trinke ___ Tasse Tee.', 'eine', 'ein'),
        '„Tasse“ ist ein die-Wort. „ein“ gehört zu der- und das-Wörtern.',
      );
      expect(
        word('case.dative_preposition', 'Ich fahre mit ___ Bus.', 'dem', 'den'),
        '„den Bus“ ist Akkusativ.',
      );
      expect(
        word('case.two_way_preposition', 'Er ist in ___ Stadt.', 'der', 'die'),
        '„die Stadt“ ist Nominativ und Akkusativ.',
      );
      expect(
        word('gender.noun', '___ Tür', 'die', 'der'),
        '„Tür“ ist ein die-Wort.',
      );
    });

    test('of a possessive: whose it is', () {
      expect(
        word(
          'article.possessive',
          'Wir haben ___ Arbeit. (wir)',
          'unsere',
          'eure',
        ),
        '„eure“ gehört zu „ihr“, nicht zu „wir“.',
      );
    });

    test('of a preposition: the case it takes', () {
      expect(
        word(
          'case.dative_preposition',
          'Ich wohne ___ meinen Eltern.',
          'bei',
          'für',
        ),
        'Nach „für“ steht der Akkusativ: für dich.',
      );
      // Both take the dative: nothing to say about the case.
      expect(
        word(
          'case.dative_preposition',
          'Ich komme ___ dem Haus.',
          'aus',
          'bei',
        ),
        isNull,
      );
    });

    test('of a pronoun: its case; polite "Ihr" stands before a noun', () {
      expect(
        word('case.pronoun', 'Hilf ___!', 'mir', 'mich'),
        '„mich“ ist Akkusativ.',
      );
      expect(
        word('case.pronoun', 'Ich danke ___.', 'Ihnen', 'Sie'),
        '„Sie“ ist Nominativ und Akkusativ.',
      );
      expect(
        word('case.pronoun', 'Ich danke ___.', 'Ihnen', 'Ihr'),
        '„Ihr“ steht vor einem Nomen: Ihr Haus.',
      );
      expect(
        word('reflexive.pronoun', 'Ich freue ___.', 'mich', 'sich'),
        '„sich“ gehört zu er, sie, es und Sie.',
      );
    });

    test('of a verb: whose it is, or when', () {
      expect(
        word('conjugation.ending', 'Ich ___ gern.', 'komme', 'kommst'),
        '„kommst“ gehört zu du.',
      );
      expect(
        word(
          'conjugation.ending',
          'Wir ___ hier.',
          'wohnen',
          'wohnt',
          others: ['wohne'],
        ),
        '„wohnt“ gehört zu er, sie, es und ihr.',
      );
      // The vowel says which: "liest" is never "ihr".
      expect(
        word(
          'conjugation.stem_change',
          'Ihr ___ viel.',
          'lest',
          'liest',
          show: 'lesen: ihr lest',
        ),
        '„liest“ gehört zu du, er, sie und es.',
      );
      expect(
        word('conjugation.sein_haben', '___ Sie Zeit?', 'Haben', 'Sind'),
        '„sind“ kommt von „sein“. Hier passt „haben“.',
      );
      expect(
        word('tense.war_hatte', 'Gestern ___ es kalt.', 'war', 'ist'),
        '„ist“ ist Präsens: jetzt, heute.',
      );
    });

    test('of a participle, a plural, a comparison, an adjective', () {
      expect(
        word(
          'tense.participle',
          'Er hat ___.',
          'studiert',
          'gestudiert',
          show: 'Verben auf -ieren: kein ge-',
        ),
        'Das ge- ist hier zu viel.',
      );
      expect(
        word(
          'plural.noun',
          'Ihr habt drei ___.',
          'Kinder',
          'Kind',
          show: 'das Kind, die Kinder: -er',
        ),
        '„Kind“ ist nur eins: das Kind.',
      );
      expect(
        word('comparison.form', 'Er ist größer ___ ich.', 'als', 'wie'),
        '„wie“ steht nach „so“: so groß wie.',
      );
      expect(
        word(
          'adjective.ending',
          'Ich suche den ___ Plan.',
          'neuen',
          'neue',
          show: 'der Plan, Akkusativ: neuen Plan',
        ),
        '„neue“ steht nach „der“: der neue Plan.',
      );
    });

    test('that a plural doesn\'t exist is said only of what is no case of the '
        'noun, either', () {
      String? plural(String right, String chosen, String show) => word(
        'plural.noun',
        'Hier sind viele ___.',
        right,
        chosen,
        show: show,
      );
      const child = 'das Kind, die Kinder: -er';
      expect(plural('Kinder', 'Kinden', child), '„Kinden“ gibt es nicht.');
      // Des Kinds, den Kindern.
      expect(plural('Kinder', 'Kinds', child), isNull);
      expect(plural('Kinder', 'Kindern', child), isNull);
      expect(
        plural('Uhren', 'Uhrs', 'die Uhr, die Uhren'),
        '„Uhrs“ gibt es nicht.',
      );
      // Des Löwen.
      expect(
        plural('Löwen', 'Löwes', 'der Löwe, die Löwen'),
        '„Löwes“ gibt es nicht.',
      );
    });

    test('nothing is said where it isn\'t certain', () {
      // A gender nobody has told it, a word that isn't a form it knows, a rule
      // about words.
      expect(
        word('case.dative_preposition', 'mit ___ Dings', 'dem', 'der'),
        isNull,
      );
      expect(
        word('case.accusative', 'Ich sehe ___ Haus.', 'das', 'quer'),
        isNull,
      );
      expect(
        word('word_choice.other', 'Ich habe ___.', 'frei', 'free'),
        isNull,
      );
      expect(
        word('case.accusative', 'Ich sehe ___ Haus.', 'das', 'Das'),
        isNull,
      );
    });
  });

  group('a wrong order', () {
    final second = shows('Das Verb steht auf Position 2.', const [
      (1, 'gehe', '2'),
    ]);
    final end = shows('Nach weil steht das Verb am Ende.', const [
      (6, 'bin', 'Ende'),
    ]);

    test('says where the word stands instead', () {
      const rule = 'word_order.verb_second';
      const right = 'Heute gehe ich ins Kino.';
      expect(
        order(rule, right, 'Heute ich gehe ins Kino.', second),
        'Vor „gehe“ stehen bei dir zwei Teile: „Heute“ und „ich“.',
      );
      expect(
        order(rule, right, 'Heute ich ins Kino gehe.', second),
        '„gehe“ steht bei dir am Ende.',
      );
      expect(
        order(
          'word_order.verb_final',
          'Ich bleibe hier, weil ich müde bin.',
          'Ich bleibe hier, weil ich bin müde.',
          end,
        ),
        'Nach „bin“ steht bei dir noch „müde“.',
      );
    });

    test('a word too many, one missing, one in another form', () {
      const rule = 'article.missing_or_extra';
      final show = shows('Berufe: ohne Artikel', const [(2, 'Ärztin', null)]);
      expect(
        order(rule, 'Sie ist Ärztin.', 'Sie ist eine Ärztin.', show),
        'Der Artikel „eine“ ist hier zu viel.',
      );
      expect(
        order(rule, 'Ich habe ein Auto.', 'Ich habe Auto.', show),
        'Bei dir fehlt der Artikel „ein“.',
      );
      expect(
        order(
          'case.accusative',
          'Ich habe einen Bruder',
          'Ich habe ein Bruder',
          show,
        ),
        '„ein Bruder“ ist Nominativ.',
      );
      // Two things at once: not said.
      expect(
        order(
          'case.accusative',
          'Ich habe einen Bruder',
          'Ich bin ein Bruder',
          show,
        ),
        isNull,
      );
    });
  });

  group('a reason is true of any sentence with these words', () {
    test('nothing stands between them: it is something else', () {
      final asks = shows('Fragewort, dann das Verb', const [
        (0, 'Warum', '1'),
        (1, 'schläft', '2'),
      ]);
      const right = 'Warum schläft sie nicht?';
      String? why(String chosen) =>
          order('word_order.question', right, chosen, asks);
      expect(why('Warum schläft nicht sie?'), isNull);
      expect(
        why('Warum sie schläft nicht?'),
        'Zwischen „Warum“ und „schläft“ steht bei dir „sie“.',
      );
      // What belongs there isn't wrong.
      expect(
        order(
          'word_order.question',
          'Wie viel Zeit haben wir heute?',
          'Wie viel Zeit haben heute wir?',
          shows('Fragewort, dann das Verb', const [
            (0, 'Wie', '1'),
            (3, 'haben', '2'),
          ]),
        ),
        isNull,
      );
    });

    test('one part before the verb isn\'t two', () {
      final second = shows('Das Verb steht auf Position 2.', const [
        (1, 'gefällt', '2'),
      ]);
      expect(
        order(
          'word_order.verb_second',
          'Mir gefällt diese Antwort.',
          'Diese Antwort gefällt mir.',
          second,
        ),
        isNull,
      );
    });

    test('a clause that comes first ends with its verb', () {
      final end = shows('Nach wenn steht das Verb am Ende.', const [
        (2, 'regnet', 'Ende'),
      ]);
      const right = 'Wenn es regnet, bleibe ich zu Hause.';
      String? why(String chosen) =>
          order('word_order.verb_final', right, chosen, end);
      expect(why('Wenn es regnet, ich bleibe zu Hause.'), isNull);
      expect(
        why('Wenn regnet es, bleibe ich zu Hause.'),
        'Nach „regnet“ steht bei dir noch „es“.',
      );
    });

    test('"im" is a place as well as a time; "zum" is "zu" and an article', () {
      String? place(String sentence, String answer, String chosen) =>
          word('preposition.choice', sentence, answer, chosen);
      expect(
        place('Ich gehe am Sonntag ___ Kino.', 'ins', 'im'),
        '„im“ sagt, wo. Hier fragt man: Wohin?',
      );
      expect(
        place('Ich habe ___ Mai Geburtstag.', 'im', 'am'),
        '„am“ steht bei Tagen und Tageszeiten: am Montag, am Abend.',
      );
      expect(
        place('Ich gehe ___ Arzt.', 'zum', 'zu'),
        'Bei dir fehlt der Artikel: zu + dem = zum.',
      );
      // (Switzerland is a country, too.)
      expect(place('Ich fahre ___ die Schweiz.', 'in', 'nach'), isNull);
      expect(place('Ich warte ___ den Bus.', 'auf', 'um'), isNull);
    });

    test('"hätte gern" is a wish: "hat" is another person, "habe" asks for '
        'nothing', () {
      String? wish(String chosen) => word(
        'conjugation.sein_haben',
        'Ich ___ gern ein Brot.',
        'hätte',
        chosen,
        others: const ['hätte', 'hat', 'habe'],
      );
      expect(wish('hat'), '„hat“ gehört zu er, sie und es.');
      expect(wish('habe'), '„habe“ ist keine Bitte: So sagt man, was ist.');
      expect(wish('hatte'), '„hatte“ ist Vergangenheit: früher, gestern.');
    });

    test(
      'a cake is der, whatever it is made of; an infinitive is a real one',
      () {
        for (final (noun, gender) in const [
          ('Apfelkuchen', Gender.der),
          ('Schokoladenkuchen', Gender.der),
          ('Mädchen', Gender.das),
          ('Brötchen', Gender.das),
          ('Häuschen', Gender.das),
          ('Fräulein', Gender.das),
          ('Menschen', null),
          ('Kirchen', null),
          ('Wochen', null),
          ('Interessen', null),
          ('Adressen', null),
          ('Spende', null),
          ('Legende', null),
          ('Aufwand', null),
          ('Durchmesser', null),
          ('Aroma', null),
          ('Knochen', Gender.der),
          ('Vorsprung', Gender.der),
          ('Schwein', Gender.das),
          ('Rotwein', Gender.der),
          ('Wochenende', Gender.das),
          ('Mittagessen', Gender.das),
          ('Hausaufgabe', null),
          ('Wohnungstür', Gender.die),
        ]) {
          expect(Nouns.genderOf(noun), gender, reason: noun);
        }
        for (final (right, wrong, verb) in const [
          ('gibt', 'gibe', 'geben'),
          ('nimmst', 'nimme', 'nehmen'),
          ('sieht', 'siehe', 'sehen'),
          ('fährt', 'fahre', 'fahren'),
          ('kommt', 'komme', 'kommen'),
          ('arbeitet', 'arbeite', 'arbeiten'),
          ('weiß', 'weiße', 'wissen'),
          ('empfiehlt', 'empfehle', 'empfehlen'),
          ('erhält', 'erhalte', 'erhalten'),
          ('gefällt', 'gefalle', 'gefallen'),
          ('isst', 'esse', 'essen'),
          ('tut', 'tute', 'tun'),
          ('kommt', 'kommte', null),
        ]) {
          expect(
            Verbs.infinitiveOf([right, wrong], of: right),
            verb,
            reason: '$right, $wrong',
          );
        }
        expect(
          word('conjugation.stem_change', 'Er ___ mir das.', 'gibt', 'gibe'),
          isNull,
        );
        // (er empfiehlt: "empfehlt" is only for ihr.)
        expect(
          word(
            'conjugation.ending',
            'Ich ___ den Salat.',
            'empfehle',
            'empfehlt',
          ),
          '„empfehlt“ gehört zu ihr.',
        );
        expect(
          word('conjugation.ending', 'Ich ___ dich.', 'verstehe', 'versteht'),
          '„versteht“ gehört zu er, sie, es und ihr.',
        );
        expect(
          word('tense.participle', 'Ich habe es ___.', 'vergessen', 'vergisst'),
          'Das Partizip endet hier auf -en.',
        );
        expect(
          word(
            'tense.participle',
            'Ich habe es ___.',
            'eingekauft',
            'einkauft',
          ),
          'Bei dir fehlt das ge-.',
        );
        expect(
          word('gender.noun', 'Das ist ___ Tisch.', 'ein', 'eine'),
          '„Tisch“ ist ein der-Wort. „eine“ gehört zu die-Wörtern.',
        );
      },
    );
  });

  test('the tables agree with themselves', () {
    for (final verb in const ['kommen', 'sprechen', 'arbeiten', 'heißen']) {
      expect(Verbs.formOf(verb, verb)!.persons, {Person.wir, Person.sie});
    }
    expect(Verbs.formOf('sprichst', 'sprechen')!.persons, {Person.du});
    expect(Verbs.formOf('spricht', 'sprechen')!.persons, {Person.er});
    expect(Verbs.formOf('sprecht', 'sprechen')!.persons, {Person.ihr});
    expect(Verbs.formOf('heißt', 'heißen')!.persons, {
      Person.du,
      Person.er,
      Person.ihr,
    });
    expect(Verbs.formOf('lädt', 'einladen')!.persons, {Person.er});
    expect(Verbs.formOf('Tisch', 'kommen'), isNull);
    expect(Nouns.genderOf('Doppelzimmer'), Gender.das);
    expect(Nouns.genderOf('Wohnung'), Gender.die);
    expect(Nouns.genderOf('Polizei'), Gender.die);
    expect(Nouns.genderOf('Bäckerei'), isNull);
    expect(Determiner.parse('eure')!.base, 'euer');
    expect(Determiner.parse('heute'), isNull);
  });

  /// Wrong answers of our own about which nothing is certain: another word, or
  /// an order that is wrong in more than one way.
  const unsaid = {
    'lang', 'weit', 'Zeit', 'Stunde', 'gut', 'viel', //
    'Es ist zehn halb.',
    'Gibt hier ein Café es?',
    'Ich habe Angst, ich trotzdem fliege morgen.',
    'Ich bitte könnte die Speisekarte haben?',
  };

  test('over the real delivery: every wrong answer is explained, but for words '
      'and prefixes', () {
    var said = 0, moved = 0;
    for (final level in [TopicLevel.a0, TopicLevel.a1, TopicLevel.a2]) {
      for (final MapEntry(key: rule, value: items) in practiceAt(
        level,
      ).entries) {
        for (final item in items) {
          final (wrong, why) = switch (item.step) {
            GapStep(:final options, :final sentence, :final show) => (
              options.skip(1),
              (String chosen) => WhyWrong.word(
                rule: rule,
                answer: options.first,
                chosen: chosen,
                sentence: sentence,
                options: options,
                show: show,
              ),
            ),
            ChoiceStep(:final options, :final show) => (
              options.skip(1),
              (String chosen) => WhyWrong.sentence(
                rule: rule,
                right: options.first,
                chosen: chosen,
                show: show,
              ),
            ),
            _ => (const <String>[], (String _) => null),
          };
          for (final chosen in wrong) {
            final reason = why(chosen);
            if (reason == null) {
              expect(
                rule.startsWith('word_choice') ||
                    rule == 'separable.prefix' ||
                    chosen == 'auf' ||
                    chosen == 'eigener' ||
                    unsaid.contains(chosen),
                isTrue,
                reason: '${item.info.id}: $chosen',
              );
              continue;
            }
            said++;
            // (By the time that is read, the sentence stands as it is right.)
            if (item.step case ChoiceStep(:final options)
                when _sameWords(options.first, chosen)) {
              moved++;
              expect(reason.de, contains(' bei dir '));
              expect(reason.de, isNot(contains(' hier ')));
              expect(reason.en, startsWith('You '));
            }
            expect(reason.de.length, lessThan(96), reason: reason.de);
            expect(reason.de, isNot(contains('null')));
            expect(
              reason.de,
              endsWith(
                reason.de.endsWith('!')
                    ? '!'
                    : reason.de.endsWith('…')
                    ? '…'
                    : '.',
              ),
            );
            expect(reason.en, isNotEmpty);
          }
        }
      }
    }
    expect(said, greaterThan(1200));
    expect(moved, greaterThan(100));
  }, skip: skipped);

  group('under the answer', () {
    final gap = GapStep(
      sentence: 'Ich habe ___ Bruder.',
      options: const ['einen', 'ein', 'einem'],
      en: 'I have a brother.',
      show: shows('Akkusativ: ein Bruder, einen Bruder', const [
        (2, 'einen', null),
        (3, 'Bruder', null),
      ]),
    );
    Future<void> open(
      WidgetTester tester,
      TopicStep step, {
      String? rule,
      bool help = true,
    }) async {
      await show(
        tester,
        page(
          SingleStepView(
            step: step,
            help: help,
            seed: 1,
            rule: rule,
            cues: StepRecorder().cues,
            onAnswer: (_) {},
          ),
        ),
      );
      await frames(tester, 1200);
    }

    testWidgets('a wrong word is told why, then the rule; English for A0 and '
        'A1', (tester) async {
      await open(tester, gap, rule: 'case.accusative');
      await answer(tester, gap, wrong: true);
      await frames(tester, 2000);
      expect(find.text('„ein Bruder“ ist Nominativ.'), findsOneWidget);
      expect(find.text('“ein Bruder” is nominative.'), findsOneWidget);
      expect(find.text('Akkusativ: ein Bruder, einen Bruder'), findsWidgets);
    });

    testWidgets('a right one, or one of a learner above A2, only the rule', (
      tester,
    ) async {
      await open(tester, gap, rule: 'case.accusative');
      await answer(tester, gap);
      await frames(tester, 1500);
      expect(find.textContaining('Nominativ'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await frames(tester, 4000);
      await open(tester, gap);
      await answer(tester, gap, wrong: true);
      await frames(tester, 2000);
      expect(find.textContaining('Nominativ'), findsNothing);
      expect(find.text('Akkusativ: ein Bruder, einen Bruder'), findsWidgets);
    });

    testWidgets('a unit\'s own gap, which names no reason', (tester) async {
      const step = GapStep(
        sentence: 'Ich ___ aus Berlin.',
        options: ['komme', 'kommst', 'kommt'],
        en: 'I come from Berlin.',
      );
      await open(tester, step, rule: 'conjugation.ending');
      await answer(tester, step, wrong: true);
      await frames(tester, 2000);
      expect(find.text('„kommst“ gehört zu du.'), findsOneWidget);
      expect(find.text('Weiter').hitTestable(), findsOneWidget);
    });

    testWidgets('a sentence built in the wrong order, and one picked', (
      tester,
    ) async {
      final show = shows('Das Verb steht auf Position 2.', const [
        (1, 'gehe', '2'),
      ]);
      final build = BuildStep(
        sentence: 'Heute ___ ___ ___.',
        tiles: const ['gehe', 'ich', 'nicht'],
        show: show,
      );
      await open(tester, build, rule: 'word_order.verb_second');
      await answer(tester, build, wrong: true); // nicht ich gehe
      await frames(tester, 2000);
      expect(find.text('„gehe“ steht bei dir am Ende.'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await frames(tester, 500);
      final choice = ChoiceStep(
        prompt: 'Was ist richtig?',
        options: const [
          'Heute gehe ich nicht.',
          'Heute ich gehe nicht.',
          'Ich heute gehe nicht.',
        ],
        show: show,
      );
      await open(tester, choice, rule: 'word_order.verb_second');
      await answer(tester, choice, wrong: true);
      await frames(tester, 2000);
      expect(
        find.text('Vor „gehe“ stehen bei dir zwei Teile: „Heute“ und „ich“.'),
        findsOneWidget,
      );
    });
  });
}
