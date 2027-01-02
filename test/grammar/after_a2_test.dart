// The first rules after A2 (2027-01-01): the relative clause, the passive, the
// passive with a modal verb, and the genitive after "wegen" and "trotz". Why a
// wrong answer is wrong, what stands beside a gap to write, and the new ways to
// ask them: only where it is certain. (Their cards wait in the backend's
// content/drafts: drafts_test.dart plays those.)
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/grammar/deciding_word.dart';
import 'package:german_tutor_mobile/grammar/forms.dart';
import 'package:german_tutor_mobile/grammar/loose_word.dart';
import 'package:german_tutor_mobile/grammar/rule_task.dart';
import 'package:german_tutor_mobile/grammar/scene.dart';
import 'package:german_tutor_mobile/grammar/why_wrong.dart';
import 'package:german_tutor_mobile/grammar/word_parts.dart';
import 'package:german_tutor_mobile/pieces/pieces.dart';
import 'package:german_tutor_mobile/review/review_scheduler.dart' show Recall;
import 'package:german_tutor_mobile/topics/topic_models.dart';

import 'rule_line.dart';

const _relative = 'relative.pronoun';
const _passive = 'passive.werden';
const _modal = 'passive.modal';
const _genitive = 'case.genitive_preposition';

/// A gap with the sign [sign] over [words] of its finished sentence; without
/// words, with none.
GapStep gap(
  String sentence,
  List<String> options, {
  String sign = 'link',
  List<String> words = const [],
  String de = 'Die Regel',
}) {
  final full = [
    for (final word in sentenceWords(
      sentence.replaceFirst('___', options.first),
    ))
      bareWord(word),
  ];
  int placeOf(String word) =>
      full.indexOf(word.replaceAll('[', '').replaceAll(']', ''));
  return Pieces.parse({
    'type': 'gap',
    'sentence': sentence,
    'options': options,
    'en': 'What it means.',
    if (words.isNotEmpty)
      'show': {
        'sign': sign,
        'words': [
          for (final word in words) {'at': placeOf(word), 'word': word},
        ],
        'de': de,
        'en': de,
      },
  }) as GapStep;
}

/// Why [chosen] can't stand in [step]'s gap; [typed]: the learner wrote it.
String? why(String rule, GapStep step, String chosen, {bool typed = false}) =>
    WhyWrong.word(
      rule: rule,
      answer: step.options.first,
      chosen: chosen,
      sentence: step.sentence,
      options: step.options,
      show: step.show,
      typed: typed,
    )?.de;

RuleShow sign(
  RuleSign sign,
  List<(int, String, String?)> words, [
  String de = 'Die Regel',
]) => RuleShow(
  sign: sign,
  words: [
    for (final (at, word, tag) in words)
      ShownWord(at: at, word: word, tag: tag),
  ],
  de: de,
  en: de,
);

/// Why the sentence [chosen] is wrong where [right] is meant.
String? whole(
  String rule,
  String right,
  String chosen,
  RuleShow show, {
  bool typed = false,
}) => WhyWrong.sentence(
  rule: rule,
  right: right,
  chosen: chosen,
  show: show,
  typed: typed,
)?.de;

void main() {
  group('a relative clause', () {
    final subject = gap(
      'Wir haben einen Hund, ___ nie bellt.',
      ['der', 'den', 'das'],
      words: ['Hund', 'der'],
    );
    final object = gap(
      'Der Tisch, ___ wir gesehen haben, ist weg.',
      ['den', 'der', 'das'],
      words: ['Tisch', 'den'],
    );

    test('its first word in another case, or for a noun of another kind', () {
      expect(
        why(_relative, subject, 'den'),
        '„den“ steht für „ihn“. Im Relativsatz braucht man hier „er“.',
      );
      expect(why(_relative, subject, 'das'), '„Hund“ ist ein der-Wort.');
      expect(
        why(_relative, object, 'der'),
        '„der“ steht für „er“. Das Subjekt ist hier aber „wir“.',
      );
      // (Somebody else than a pronoun does it.)
      final noun = gap('Der Tisch, ___ Tim gesehen hat, ist weg.', [
        'den',
        'der',
      ]);
      expect(
        why(_relative, noun, 'der'),
        '„der“ steht für „er“. Im Relativsatz braucht man hier „ihn“.',
      );
      expect(
        why(
          _relative,
          gap('Das Kleid, ___ hier hängt.', ['das', 'der']),
          'der',
        ),
        '„Kleid“ ist ein das-Wort.',
      );
    });

    test('of "die": one woman or thing, or several; nothing where that isn\'t '
        'known', () {
      for (final (noun, reason) in const [
        ('Tasche', '„Tasche“ ist ein die-Wort.'),
        ('Nachbarin', '„Nachbarin“ ist ein die-Wort.'),
        ('Leute', '„Leute“ ist Plural: die Leute.'),
        ('Bücher', '„Bücher“ ist Plural: die Bücher.'),
        ('Gärten', '„Gärten“ ist Plural: die Gärten.'),
        ('Gurken', null),
      ]) {
        final step = gap('Kennst du die $noun, ___ er meint?', ['die', 'den']);
        expect(why(_relative, step, 'den'), reason, reason: noun);
      }
    });

    test('nothing of a noun that the clause isn\'t about, or of none', () {
      final far = gap('Der Stuhl in der Küche, ___ du suchst.', ['den', 'das']);
      expect(why(_relative, far, 'das'), isNull);
      final person = gap('Ich suche jemanden, ___ kocht.', ['der', 'das']);
      expect(why(_relative, person, 'das'), isNull);
    });

    test('written: what begins no such clause is wrong; what may be right, '
        'too, isn\'t', () {
      expect(why(_relative, subject, 'dem', typed: true), '„dem“ ist Dativ.');
      expect(
        why(_relative, subject, 'er', typed: true),
        'Mit „er“ beginnt kein Relativsatz.',
      );
      final thing = gap('Ich suche ein Buch, ___ kurz ist.', ['das', 'der']);
      expect(
        why(_relative, thing, 'dass', typed: true),
        '„dass“ steht nach Verben wie „wissen“: Ich weiß, dass …',
      );
      for (final other in ['welcher', 'wer', 'dre', 'dessen']) {
        expect(why(_relative, subject, other, typed: true), isNull);
      }
      final task = RuleTask.of(subject, rule: _relative)!;
      expect(task.cue, 'der, die, das …');
      expect(task.judge('der', rule: _relative).how, Written.right);
      expect(task.judge('den', rule: _relative).how, Written.wrong);
      expect(task.judge('welcher', rule: _relative).how, Written.unsure);
    });

    test('"was" and "wo" for everything', () {
      final street = gap('Die Straße, ___ er sucht, ist hier.', [
        'die',
        'was',
        'wo',
      ]);
      for (final typed in [false, true]) {
        expect(
          why(_relative, street, 'was', typed: typed),
          'Nach einem Nomen steht „der“, „die“ oder „das“, nicht „was“.',
        );
        expect(
          why(_relative, street, 'wo', typed: typed),
          '„wo“ sagt den Ort: die Stadt, wo ich wohne.',
        );
      }
      // ("das Lied, was gerade läuft": many say it. Written, it isn't called
      // wrong; and "jemanden" is no noun.)
      final thing = gap('Ich suche ein Buch, ___ kurz ist.', ['das', 'was']);
      expect(why(_relative, thing, 'was'), isNotNull);
      expect(why(_relative, thing, 'was', typed: true), isNull);
      final person = gap('Ich suche jemanden, ___ kocht.', ['der', 'was']);
      expect(why(_relative, person, 'was'), isNull);
    });

    test('its verb: what still comes after it', () {
      final end = sign(RuleSign.place, [(5, 'haben', 'Ende')]);
      expect(
        whole(
          _relative,
          'Der Tisch, den wir gesehen haben, ist weg.',
          'Der Tisch, den wir haben gesehen, ist weg.',
          end,
        ),
        'Nach „haben“ steht bei dir noch „gesehen“.',
      );
      // (A word of the sentence, not its order: the noun is found all the same.)
      expect(
        whole(
          _relative,
          'Der Tisch, den wir gesehen haben, ist weg.',
          'Der Tisch, das wir gesehen haben, ist weg.',
          end,
        ),
        '„Tisch“ ist ein der-Wort.',
      );
    });

    test('a sentence with "ihn" as well, or without "den"', () {
      const right = 'Da steht der Koffer, den ich suche.';
      final link = sign(RuleSign.link, [(3, 'Koffer', null), (4, 'den', null)]);
      expect(
        whole(
          _relative,
          right,
          'Da steht der Koffer, den ich ihn suche.',
          link,
        ),
        '„ihn“ ist hier zu viel.',
      );
      // (It is no article there.)
      expect(
        whole(_relative, right, 'Da steht der Koffer, ich suche.', link),
        'Bei dir fehlt „den“.',
      );
    });

    test(
      'written: another word of the sentence is no beginning of a clause',
      () {
        final end = sign(RuleSign.place, [(7, 'sucht', 'Ende')]);
        String? written(String right, String chosen) =>
            whole(_relative, right, chosen, end, typed: true);
        const right = 'Da hinten steht der Koffer, den er sucht.';
        expect(
          written(right, 'Da hinten steht der Koffer, den sie sucht.'),
          isNull,
        );
        expect(
          written(right, 'Da hinten steht der Koffer, der er sucht.'),
          '„der“ steht für „er“. Das Subjekt ist hier aber „er“.',
        );
        expect(
          written(
            'Der Hund, der vor der Tür sitzt, ist lieb.',
            'Der Hund, der vor die Tür sitzt, ist lieb.',
          ),
          isNull,
        );
      },
    );

    test('"Wofür steht hier „den“?": the noun and what belongs to it', () {
      final ask = DecidingWord.of(subject, rule: _relative)!;
      expect(ask.asks, 'Wofür steht hier „der“?');
      expect(ask.asksEn, 'What does “der” stand for here?');
      final words = sentenceWords(ask.sentence);
      expect(
        [for (final i in ask.right.toList()..sort()) bareWord(words[i])],
        ['einen', 'Hund'],
      );
    });

    test('a loose verb only where the sentence is no question: "Siehst du den '
        'Mann, sitzt der dort?" are two, and right', () {
      LooseWord? loose(String sentence, String verb) =>
          LooseWord.of(order(sentence, ['$verb=Ende']), rule: _relative);
      final ask = loose('Der Mann, der dort sitzt, liest.', 'sitzt')!;
      expect(
        [for (final p in ask.places) (p.sentence, p.counts)],
        [
          ('Der Mann, sitzt der dort, liest.', Recall.notYet),
          ('Der Mann, der sitzt dort, liest.', Recall.notYet),
          ('Der Mann, der dort sitzt, liest.', Recall.knew),
        ],
      );
      expect(loose('Siehst du den Mann, der dort sitzt?', 'sitzt'), isNull);
    });
  });

  group('the passive', () {
    final verb = gap(
      'Der Zaun ___ morgen gebaut.',
      ['wird', 'werden', 'hat'],
      sign: 'bracket',
      words: ['wird', 'gebaut'],
      de: 'werden: der Zaun wird',
    );
    GapStep participle(String infinitive, List<String> options, String de) =>
        gap(
          'Hier wird etwas ___.',
          options,
          sign: 'bracket',
          words: ['wird', options.first],
          de: '$infinitive: $de',
        );

    // (Of "die Brücke" it was "„werden“ gehört zu wir, sie und Sie" until 2
    // January 2027, and "Er hat es gebaut": she is "sie", too, and no "es".)
    test('"werden" for one or for several; "hat" is active', () {
      GapStep form(String sentence, List<String> options, String de) => gap(
        sentence,
        options,
        sign: 'bracket',
        words: [options.first, 'gebaut'],
        de: de,
      );
      expect(
        why(_passive, verb, 'werden'),
        '„werden“ ist Plural. „der Zaun“ ist Singular.',
      );
      // (It would be "den Zaun" there.)
      expect(
        why(_passive, verb, 'hat'),
        'Mit „hat“ ist es Aktiv: Jemand hat etwas gebaut.',
      );
      final one = form('Die Brücke ___ gebaut.', [
        'wird',
        'werden',
        'hat',
      ], 'werden: die Brücke wird');
      expect(
        why(_passive, one, 'werden'),
        '„werden“ ist Plural. „die Brücke“ ist Singular.',
      );
      expect(why(_passive, one, 'werdet'), '„werdet“ gehört zu ihr.');
      expect(
        why(_passive, one, 'hat'),
        'Mit „hat“ ist es Aktiv: Jemand hat die Brücke gebaut.',
      );
      final many = form('Die Zäune ___ morgen gebaut.', [
        'werden',
        'wird',
        'haben',
      ], 'werden: die Zäune werden');
      expect(
        why(_passive, many, 'wird'),
        '„wird“ ist Singular. „die Zäune“ ist Plural.',
      );
      expect(
        why(_passive, many, 'haben'),
        'Mit „haben“ ist es Aktiv: Wir haben die Zäune gebaut.',
      );
      // (Of a pronoun it is its person that counts.)
      final me = form('Ich ___ oft gefragt.', [
        'werde',
        'wird',
        'werden',
      ], 'werden: ich werde');
      expect(why(_passive, me, 'wird'), '„wird“ gehört zu er, sie und es.');
      expect(
        why(_passive, me, 'werden'),
        '„werden“ gehört zu wir, sie und Sie.',
      );
      final bracket = sign(RuleSign.bracket, [
        (1, 'werden', null),
        (4, 'gebaut', null),
      ], 'viele Häuser: „werden“. Am Ende: „gebaut“.');
      expect(
        whole(
          _passive,
          'Hier werden viele Häuser gebaut.',
          'Hier wird viele Häuser gebaut.',
          bracket,
        ),
        '„wird“ ist Singular. „viele Häuser“ ist Plural.',
      );
    });

    test('beside the gap stands the verb, unless it is the answer itself', () {
      expect(RuleTask.of(verb, rule: _passive)!.cue, 'werden');
      final many = gap(
        'Die Zäune ___ morgen gebaut.',
        ['werden', 'wird', 'haben'],
        sign: 'bracket',
        words: ['werden', 'gebaut'],
        de: 'werden: die Zäune werden',
      );
      expect(RuleTask.of(many, rule: _passive)!.cue, isNull);
    });

    test('the past of it, or "ist", may be meant: nobody is told that it is '
        'wrong', () {
      for (final other in ['wurde', 'ist', 'war', 'kann']) {
        expect(why(_passive, verb, other, typed: true), isNull, reason: other);
        expect(
          RuleTask.of(verb, rule: _passive)!.judge(other, rule: _passive).how,
          Written.unsure,
        );
      }
    });

    test('"ist" says how something is; "wird", that something happens', () {
      const right = 'Der Zaun wird morgen gebaut.';
      final bracket = sign(RuleSign.bracket, [
        (2, 'wird', null),
        (4, 'gebaut', null),
      ]);
      expect(
        whole(_passive, right, 'Der Zaun ist morgen gebaut.', bracket),
        '„ist“ sagt, wie etwas ist. Hier passiert etwas.',
      );
      expect(
        whole(
          _passive,
          right,
          'Der Zaun ist morgen gebaut.',
          bracket,
          typed: true,
        ),
        isNull,
      );
    });

    test('what was the object is the subject', () {
      const right = 'Der Zaun wird morgen gebaut.';
      final bracket = sign(RuleSign.bracket, [
        (2, 'wird', null),
        (4, 'gebaut', null),
      ]);
      for (final typed in [false, true]) {
        expect(
          whole(
            _passive,
            right,
            'Den Zaun wird morgen gebaut.',
            bracket,
            typed: typed,
          ),
          '„den Zaun“ ist Akkusativ. Das Subjekt ist hier „der Zaun“.',
        );
        // ("Dem Mann wird geholfen." is right.)
        expect(
          whole(
            _passive,
            right,
            'Dem Zaun wird morgen gebaut.',
            bracket,
            typed: typed,
          ),
          isNull,
        );
      }
    });

    test('written, another word than the participle isn\'t taken for one', () {
      const right = 'Der Zaun wird morgen gebaut.';
      final bracket = sign(RuleSign.bracket, [
        (2, 'wird', null),
        (4, 'gebaut', null),
      ]);
      String? written(String chosen) =>
          whole(_passive, right, chosen, bracket, typed: true);
      for (final other in const [
        'Der Zaun wird heute gebaut.',
        'Der Zaun wird bald gebaut.',
        'Ein Zaun wird morgen gebaut.',
        'Der Zaun wird morgen repariert.',
        'Der Schrank wird morgen gebaut.',
      ]) {
        expect(written(other), isNull, reason: other);
      }
      expect(
        written('Der Zaun wird morgen bauen.'),
        '„bauen“ ist der Infinitiv.',
      );
    });

    test('its participle', () {
      final baked = participle('backen', [
        'gebacken',
        'backen',
        'gebackt',
      ], 'gebacken');
      expect(why(_passive, baked, 'backen'), '„backen“ ist der Infinitiv.');
      expect(
        why(_passive, baked, 'gebackt'),
        'Das Partizip endet hier auf -en.',
      );
      final tried = participle('probieren', [
        'probiert',
        'geprobiert',
      ], 'kein ge-');
      expect(why(_passive, tried, 'geprobiert'), 'Das ge- ist hier zu viel.');
      final paid = participle('bezahlen', [
        'bezahlt',
        'bezahlen',
        'gezahlt',
      ], 'kein ge-');
      expect(
        why(_passive, paid, 'gezahlt'),
        '„gezahlt“ kommt von „zahlen“. Hier passt „bezahlen“.',
      );
      final cleaned = participle('putzen', ['geputzt', 'putzt'], 'geputzt');
      expect(why(_passive, cleaned, 'putzt'), 'Bei dir fehlt das ge-.');
      // (A hint about "ge-" or the ending alone would lead to "gegießt",
      // "verschieben" and "gestreichen".)
      final watered = participle('gießen', [
        'gegossen',
        'gießen',
        'gießt',
      ], 'gegossen werden');
      expect(
        why(_passive, watered, 'gießt'),
        '„gießt“ ist Präsens. Das Partizip ist unregelmäßig: gegossen.',
      );
      expect(
        why(_passive, watered, 'gegießt', typed: true),
        '„gießen“ ist unregelmäßig: gegossen.',
      );
      // (A slip is none of these: nobody is told that it is wrong.)
      expect(why(_passive, watered, 'gegosen', typed: true), isNull);
      final moved = participle('verschieben', [
        'verschoben',
        'verschieben',
        'verschiebt',
      ], 'verschoben werden');
      expect(
        why(_passive, moved, 'verschiebt'),
        '„verschiebt“ ist Präsens. Das Partizip ist unregelmäßig: verschoben.',
      );
      final painted = participle('streichen', [
        'gestrichen',
        'streichen',
        'gestreicht',
      ], 'gestrichen');
      expect(
        why(_passive, painted, 'gestreicht'),
        '„streichen“ ist unregelmäßig: gestrichen.',
      );
      final brought = participle('bringen', ['gebracht', 'bringt'], 'gebracht');
      expect(
        why(_passive, brought, 'bringt'),
        '„bringt“ ist Präsens. Das Partizip ist unregelmäßig: gebracht.',
      );
      // (Without a word that says which verb it is: a strong participle isn't
      // one.)
      final plain = gap(
        'Hier wird laut ___.',
        ['gesungen', 'singen'],
        sign: 'bracket',
        words: ['wird', 'gesungen'],
      );
      expect(why(_passive, plain, 'singen'), '„singen“ ist der Infinitiv.');
    });

    test('written, the participle of another verb may be right', () {
      final cleaned = participle('putzen', ['geputzt', 'putzt'], 'geputzt');
      expect(why(_passive, cleaned, 'repariert', typed: true), isNull);
      expect(
        why(_passive, cleaned, 'geputzen', typed: true),
        'Das Partizip endet hier auf -t.',
      );
      expect(RuleTask.of(cleaned, rule: _passive)!.cue, 'putzen');
    });

    test('two parts before its verb; written in another right order it is '
        'never wrong', () {
      const right = 'Hier wird ein Zaun gebaut.';
      final bracket = sign(RuleSign.bracket, [
        (1, 'wird', null),
        (4, 'gebaut', null),
      ]);
      expect(
        whole(_passive, right, 'Hier ein Zaun wird gebaut.', bracket),
        'Vor „wird“ stehen bei dir zwei Teile: „Hier“ und „ein Zaun“.',
      );
      expect(
        whole(
          _passive,
          right,
          'Ein Zaun wird hier gebaut.',
          bracket,
          typed: true,
        ),
        isNull,
      );
      expect(
        whole(_passive, right, 'Hier wird gebaut ein Zaun.', bracket),
        'Nach „gebaut“ steht bei dir noch „ein Zaun“.',
      );
    });

    test('a word out of its parts: "ge" and "t"', () {
      final parts = WordParts.of(
        gap(
          'Hier wird ein Zaun ___.',
          ['gebaut', 'gebauen', 'baut'],
          sign: 'bracket',
          words: ['wird', '[ge]bau[t]'],
          de: 'bauen: ge- vorne, am Ende -t',
        ),
        rule: _passive,
      )!;
      expect(parts.stem, 'bau');
      expect(
        [for (final t in parts.tiles) (t.text, t.home != null)],
        [('ge', true), ('t', true), ('en', false)],
      );
      expect(
        parts.whyNot(parts.tiles.last, const {})?.de,
        'Das Partizip endet hier auf -t.',
      );
    });
  });

  group('the passive with a modal verb', () {
    final end = gap(
      'Der Brief soll heute geschrieben ___.',
      ['werden', 'wird', 'worden'],
      sign: 'bracket',
      words: ['soll', 'werden'],
    );

    test('"werden" stays as it is', () {
      expect(
        why(_modal, end, 'wird'),
        'Nach „soll“ steht am Ende der Infinitiv: werden.',
      );
      expect(
        why(_modal, end, 'wurde'),
        'Nach „soll“ steht am Ende der Infinitiv: werden.',
      );
      expect(
        why(_modal, end, 'worden'),
        '„worden“ steht im Perfekt: Es ist geschrieben worden.',
      );
      // ("Er soll heute geschrieben sein." is right as well.)
      expect(why(_modal, end, 'sein', typed: true), isNull);
      expect(RuleTask.of(end, rule: _modal)!.cue, isNull);
    });

    test('the modal verb goes with its noun; another one may be right', () {
      final modal = gap(
        'Das Glas ___ gespült werden.',
        ['muss', 'müssen', 'musst'],
        sign: 'bracket',
        words: ['muss', 'werden'],
        de: 'müssen: das Glas muss',
      );
      expect(
        why(_modal, modal, 'müssen'),
        '„müssen“ ist Plural. „das Glas“ ist Singular.',
      );
      expect(why(_modal, modal, 'musst'), '„musst“ gehört zu du.');
      expect(why(_modal, modal, 'kann', typed: true), isNull);
      expect(RuleTask.of(modal, rule: _modal)!.cue, 'müssen');
    });

    test('"muss nicht" is no "darf nicht"', () {
      final wall = gap(
        'Achtung, nass! Die Wand ___ nicht berührt werden.',
        ['darf', 'muss', 'dürfen'],
        sign: 'bracket',
        words: ['darf', 'werden'],
        de: 'dürfen: die Wand darf',
      );
      for (final typed in [false, true]) {
        expect(
          why(_modal, wall, 'muss', typed: typed),
          '„muss nicht“ heißt: Es ist nicht nötig.',
        );
      }
      expect(
        why(_modal, wall, 'dürfen'),
        '„dürfen“ ist Plural. „die Wand“ ist Singular.',
      );
      // (Where nobody was told which verb, it may be meant.)
      final here = gap(
        'Hier ___ nicht geklingelt werden.',
        ['darf', 'dürfen'],
        sign: 'bracket',
        words: ['darf', 'werden'],
        de: 'Ohne Subjekt wie bei „es“: Hier darf …',
      );
      expect(why(_modal, here, 'muss', typed: true), isNull);
      // (Without "nicht" it is only another verb.)
      final may = gap(
        'Das Glas ___ gespült werden.',
        ['darf', 'muss'],
        sign: 'bracket',
        words: ['darf', 'werden'],
        de: 'dürfen: das Glas darf',
      );
      expect(why(_modal, may, 'muss'), isNull);
    });

    test('a sentence without "werden", or as somebody does it', () {
      const right = 'Das Glas muss noch gespült werden.';
      final bracket = sign(RuleSign.bracket, [
        (2, 'muss', null),
        (5, 'werden', null),
      ]);
      expect(
        whole(_modal, right, 'Das Glas muss noch gespült.', bracket),
        'Bei dir fehlt „werden“.',
      );
      expect(
        whole(_modal, right, 'Das Glas muss noch spülen.', bracket),
        '„spülen“ ist Aktiv. Im Passiv: gespült werden.',
      );
      // ("Das Glas muss noch trocknen." is right.)
      expect(
        whole(_modal, right, 'Das Glas muss noch trocknen.', bracket),
        isNull,
      );
    });

    test('"werden" has one place, and never one before the modal verb', () {
      final ask = LooseWord.of(
        order('Hier darf nicht gespielt werden.', ['darf', 'werden']),
        rule: _modal,
      )!;
      expect(
        {for (final p in ask.places) p.sentence: p.counts},
        {
          'Werden hier darf nicht gespielt.': Recall.notYet,
          'Hier werden darf nicht gespielt.': Recall.notYet,
          'Hier darf werden nicht gespielt.': Recall.notYet,
          'Hier darf nicht werden gespielt.': Recall.notYet,
          'Hier darf nicht gespielt werden.': Recall.knew,
        },
      );
    });
  });

  group('the genitive after "wegen" and "trotz"', () {
    GapStep article(String sentence, List<String> options, String noun) => gap(
      sentence,
      options,
      words: [sentenceWords(sentence).first, options.first],
      de: '$noun: im Genitiv',
    );
    final snow = article('Wegen ___ Schnees bleiben wir hier.', [
      'des',
      'dem',
      'der',
    ], 'der Schnee');
    final ice = article('Trotz ___ Eises fahren sie schnell.', [
      'des',
      'das',
      'den',
    ], 'das Eis');
    final heat = article('Trotz ___ Hitze laufen alle.', [
      'der',
      'die',
      'des',
    ], 'die Hitze');

    test('an article: its case, or the kind of noun it goes with', () {
      // ("wegen dem Schnee" is said by many, and the card shows it.)
      expect(
        why(_genitive, snow, 'dem'),
        '„dem“ ist Dativ. Das -s an „Schnees“ zeigt aber den Genitiv.',
      );
      expect(
        why(_genitive, ice, 'dem'),
        '„dem“ ist Dativ. Das -s an „Eises“ zeigt aber den Genitiv.',
      );
      expect(why(_genitive, snow, 'der'), '„der Schnee“ ist Nominativ.');
      expect(why(_genitive, snow, 'den'), '„den“ ist Akkusativ.');
      expect(why(_genitive, snow, 'die'), '„Schnee“ ist ein der-Wort.');
      expect(
        why(_genitive, ice, 'das'),
        '„das Eis“ ist Nominativ und Akkusativ.',
      );
      expect(why(_genitive, ice, 'der'), '„Eis“ ist ein das-Wort.');
      // ("den Eis" is nothing at all: there is no case to name.)
      expect(why(_genitive, ice, 'den'), isNull);
      expect(
        why(_genitive, heat, 'die'),
        '„die Hitze“ ist Nominativ und Akkusativ.',
      );
      expect(
        why(_genitive, heat, 'des'),
        '„des“ gehört zu der- und das-Wörtern.',
      );
      expect(why(_genitive, heat, 'das'), '„Hitze“ ist ein die-Wort.');
    });

    test('of several, as of one die-word', () {
      final many = article('Wegen ___ Kinder bleibt er.', [
        'der',
        'die',
      ], 'die Kinder');
      expect(
        why(_genitive, many, 'die'),
        '„die Kinder“ ist Nominativ und Akkusativ.',
      );
      expect(why(_genitive, many, 'das'), '„Kinder“ ist Plural: die Kinder.');
    });

    test('another article that may stand there is never wrong', () {
      for (final other in ['eines', 'dieses', 'unseres', 'meines']) {
        expect(why(_genitive, snow, other, typed: true), isNull);
      }
      expect(RuleTask.of(snow, rule: _genitive)!.cue, 'der Schnee');
    });

    test('"eines": its case, or the kind of noun another form goes with', () {
      final storm = gap(
        'Wegen ___ Sturms bleiben wir hier.',
        ['eines', 'einen', 'einem'],
        words: ['Wegen', 'eines', 'Sturms'],
        de: 'ein Sturm: wegen eines Sturms',
      );
      expect(why(_genitive, storm, 'einen'), '„einen“ ist Akkusativ.');
      expect(
        why(_genitive, storm, 'einem'),
        '„einem“ ist Dativ. Das -s an „Sturms“ zeigt aber den Genitiv.',
      );
      expect(
        why(_genitive, storm, 'einer', typed: true),
        '„einer“ gehört zu die-Wörtern.',
      );
      expect(
        why(_genitive, storm, 'ein', typed: true),
        '„ein Sturm“ ist Nominativ.',
      );
      for (final other in ['des', 'meines', 'dieses', 'jedes']) {
        expect(why(_genitive, storm, other, typed: true), isNull);
      }
      expect(RuleTask.of(storm, rule: _genitive)!.cue, 'ein Sturm');
    });

    test('"meiner": of one die-word, or of several', () {
      final cold = gap(
        'Wegen ___ Allergie esse ich keine Nüsse.',
        ['meiner', 'meine', 'meines'],
        words: ['Wegen', 'meiner'],
        de: 'meine Allergie: wegen meiner Allergie',
      );
      expect(
        why(_genitive, cold, 'meine'),
        '„meine Allergie“ ist Nominativ und Akkusativ.',
      );
      expect(
        why(_genitive, cold, 'meines'),
        '„meines“ gehört zu der- und das-Wörtern.',
      );
      expect(
        why(_genitive, cold, 'meinem', typed: true),
        '„meinem“ ist Dativ.',
      );
      for (final other in ['der', 'einer', 'deiner', 'mein', 'meinen']) {
        expect(why(_genitive, cold, other, typed: true), isNull, reason: other);
      }
      expect(RuleTask.of(cold, rule: _genitive)!.cue, 'meine Allergie');
      final shoes = gap(
        'Trotz ___ Schuhe läuft er schnell.',
        ['seiner', 'seine', 'seinen'],
        words: ['Trotz', 'seiner'],
        de: 'seine Schuhe: trotz seiner Schuhe',
      );
      expect(
        why(_genitive, shoes, 'seinen'),
        '„seinen“ ist im Plural Dativ: mit seinen Schuhen.',
      );
      expect(why(_genitive, shoes, 'seines', typed: true), isNull);
    });

    test('a noun comes after "trotz", no whole clause', () {
      final show = sign(RuleSign.link, [
        (0, 'Trotz', null),
        (1, 'de[s]', null),
      ], 'der Schnee: trotz des Schnees');
      for (final typed in [false, true]) {
        expect(
          whole(
            _genitive,
            'Trotz des Schnees fahren wir.',
            'Trotz es schneit, fahren wir.',
            show,
            typed: typed,
          ),
          'Nach „trotz“ kommt ein Nomen, kein ganzer Satz.',
        );
        expect(
          whole(
            _genitive,
            'Wegen des Schnees bleiben wir hier.',
            'Wegen es schneit, bleiben wir hier.',
            show,
            typed: typed,
          ),
          'Nach „wegen“ kommt ein Nomen. Mit einem ganzen Satz: „weil“.',
        );
        // ("Despite her.")
        expect(
          whole(
            _genitive,
            'Trotz des Schnees fahren wir.',
            'Trotz ihr fahren wir.',
            show,
            typed: typed,
          ),
          isNull,
        );
      }
    });

    test('the noun\'s own -s', () {
      final noun = gap(
        'Wegen des ___ bleibt der Laden zu.',
        ['Umbaus', 'Umbau', 'Umbauten'],
        words: ['Wegen', 'des', 'Umbaus'],
        de: 'der Umbau: wegen des Umbaus',
      );
      expect(
        why(_genitive, noun, 'Umbau'),
        'Bei dir fehlt das -s: des Umbaus.',
      );
      // (Two plurals, one of them written otherwise: nothing certain.)
      expect(why(_genitive, noun, 'Umbauten'), isNull);
      final shop = gap(
        'Trotz des ___ ist es hier ruhig.',
        ['Ladens', 'Läden'],
        words: ['Trotz', 'des', 'Ladens'],
        de: 'der Laden: trotz des Ladens',
      );
      expect(why(_genitive, shop, 'Läden'), '„Läden“ ist Plural: die Läden.');
      final year = gap(
        'Trotz des langen ___ war es schön.',
        ['Jahres', 'Jahr', 'Jahre'],
        words: ['Trotz', 'des', 'Jahres'],
        de: 'das Jahr: trotz des langen Jahres',
      );
      expect(
        why(_genitive, year, 'Jahr'),
        'Bei dir fehlt das -es: des Jahres.',
      );
      expect(why(_genitive, year, 'Jahre'), '„Jahre“ ist Plural: die Jahre.');
      expect(RuleTask.of(noun, rule: _genitive)!.cue, 'der Umbau');
    });

    test('"wegen" or "trotz", and the words that need a whole clause', () {
      final word = gap(
        '___ des Regens spielen sie draußen.',
        ['Trotz', 'Wegen', 'Obwohl'],
        words: ['Trotz', 'de[s]'],
      );
      expect(why(_genitive, word, 'Wegen'), '„wegen“ nennt den Grund.');
      final other = gap(
        '___ des Regens bleiben sie drinnen.',
        ['Wegen', 'Trotz'],
        words: ['Wegen', 'de[s]'],
      );
      expect(
        why(_genitive, other, 'Trotz'),
        'Mit „trotz“ hält uns etwas nicht auf.',
      );
      expect(
        why(_genitive, word, 'Obwohl'),
        'Nach „obwohl“ kommt ein ganzer Satz.',
      );
      expect(
        why(_genitive, word, 'trotzdem', typed: true),
        'Nach „trotzdem“ kommt gleich das Verb.',
      );
      expect(why(_genitive, word, 'Während', typed: true), isNull);
      expect(RuleTask.of(word, rule: _genitive)!.cue, 'wegen, trotz');
    });

    test('a whole sentence: the phrase in another case; in the dative, as '
        'many say it, nobody is told that it is wrong', () {
      const right = 'Trotz des Schnees fahren wir.';
      final show = sign(RuleSign.link, [
        (0, 'Trotz', null),
        (1, 'de[s]', null),
      ], 'der Schnee: trotz des Schnees');
      expect(
        whole(_genitive, right, 'Trotz den Schnee fahren wir.', show),
        '„den Schnee“ ist Akkusativ.',
      );
      expect(
        whole(_genitive, right, 'Trotz der Schnee fahren wir.', show),
        '„der Schnee“ ist Nominativ.',
      );
      expect(
        whole(
          _genitive,
          right,
          'Trotz dem Schnee fahren wir.',
          show,
          typed: true,
        ),
        isNull,
      );
      expect(
        whole(_genitive, right, 'Trotz des Schnee fahren wir.', show),
        'Bei dir fehlt das -s: des Schnees.',
      );
    });

    test('"trotz der Fehler": of several it is right', () {
      expect(
        whole(
          _genitive,
          'Trotz des Fehlers ist der Test gut.',
          'Trotz der Fehler ist der Test gut.',
          sign(RuleSign.link, [
            (0, 'Trotz', null),
            (1, 'de[s]', null),
          ], 'der Fehler: trotz des Fehlers'),
          typed: true,
        ),
        isNull,
      );
    });

    test('which word asks for it', () {
      final ask = DecidingWord.of(snow, rule: _genitive)!;
      expect(ask.asks, 'Welches Wort verlangt hier den Genitiv?');
      expect(ask.asksEn, 'Which word asks for the genitive here?');
      expect(ask.right, {0});
    });

    test('a loose verb: inside a sentence "trotz" is small', () {
      final ask = LooseWord.of(
        order('Trotz der Hitze laufen alle mit.', ['laufen=2']),
        rule: _genitive,
      )!;
      expect(ask.places.first.sentence, 'Laufen trotz der Hitze alle mit.');
      expect(
        ask.places.where((p) => p.counts == Recall.knew).single.sentence,
        'Trotz der Hitze laufen alle mit.',
      );
    });
  });

  test('a loose verb: "ab" is small, too; none where another sentence stands '
      'before it', () {
    final ask = LooseWord.of(
      order('Ab Montag kann der Film gesehen werden.', ['kann', 'werden']),
      rule: _modal,
    )!;
    expect(
      ask.places.first.sentence,
      'Werden ab Montag kann der Film gesehen.',
    );
    final two = order('Achtung, nass! Die Wand darf nicht berührt werden.', [
      'darf',
      'werden',
    ]);
    expect(LooseWord.of(two, rule: _modal), isNull);
  });

  test('a noun that is certain to be several', () {
    for (final many in const [
      'Leute', 'Möbel', 'Schuhe', 'Kinder', 'Häuser', 'Wände', 'Mütter', //
      'Gärten', 'Taschen', 'Autos',
    ]) {
      expect(Nouns.isSeveral(many), isTrue, reason: many);
    }
    for (final one in const [
      'Schule', 'Seite', 'Wäsche', 'Kälte', 'Schranke', 'Türe', 'Buche', //
      'Rechnung', 'Plane', 'Hose',
    ]) {
      expect(Nouns.isSeveral(one), isFalse, reason: one);
    }
  });
}
