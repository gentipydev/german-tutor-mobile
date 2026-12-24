// Practice written for the tests of the new ways to ask (2026-12-23): a rule
// whose exercises can be asked as Warum? and as Wortbau, and one whose
// exercises can be asked as Satzbahn. (Sentences of our own; none of a
// delivery.)
import 'package:german_tutor_mobile/grammar/practice.dart';

import 'own_practice.dart';

/// The rule of [endingPractice]: who it is decides the verb's ending.
const endingRule = 'conjugation.ending';

/// "Woher ___ du?": ten gaps for a verb's ending, each with the line from who
/// it is to the ending. Any of them can be asked as a Warum? and as a Wortbau.
List<PracticeItem> endingPractice({String level = 'A1'}) => [
  for (final (i, (sentence, options, en, who, verb, why)) in const [
    (
      'Woher ___ du?',
      ['kommst', 'komme', 'kommt'],
      'Where are you from?',
      (2, 'du'),
      (1, 'komm[st]'),
      'du: -st',
    ),
    (
      'Wir ___ heute Abend.',
      ['kochen', 'kocht', 'kochst'],
      'We’re cooking tonight.',
      (0, 'Wir'),
      (1, 'koch[en]'),
      'wir: -en',
    ),
    (
      'Ich ___ gern Tee.',
      ['trinke', 'trinkst', 'trinkt'],
      'I like drinking tea.',
      (0, 'Ich'),
      (1, 'trink[e]'),
      'ich: -e',
    ),
    (
      'Ihr ___ in Berlin.',
      ['wohnt', 'wohne', 'wohnen'],
      'You all live in Berlin.',
      (0, 'Ihr'),
      (1, 'wohn[t]'),
      'ihr: -t',
    ),
    (
      'Du ___ sehr gut.',
      ['singst', 'singe', 'singt'],
      'You sing very well.',
      (0, 'Du'),
      (1, 'sing[st]'),
      'du: -st',
    ),
    (
      'Ich ___ jeden Tag.',
      ['lerne', 'lernst', 'lernt'],
      'I study every day.',
      (0, 'Ich'),
      (1, 'lern[e]'),
      'ich: -e',
    ),
    (
      'Wir ___ oft Fußball.',
      ['spielen', 'spielt', 'spielst'],
      'We often play football.',
      (0, 'Wir'),
      (1, 'spiel[en]'),
      'wir: -en',
    ),
    (
      'Was ___ ihr heute?',
      ['macht', 'mache', 'machen'],
      'What are you all doing today?',
      (2, 'ihr'),
      (1, 'mach[t]'),
      'ihr: -t',
    ),
    (
      'Ich ___ in Köln.',
      ['wohne', 'wohnst', 'wohnt'],
      'I live in Cologne.',
      (0, 'Ich'),
      (1, 'wohn[e]'),
      'ich: -e',
    ),
    (
      'Du ___ viel Musik.',
      ['hörst', 'höre', 'hört'],
      'You listen to a lot of music.',
      (0, 'Du'),
      (1, 'hör[st]'),
      'du: -st',
    ),
  ].indexed)
    item(
      'test.ending.$i',
      'gap',
      gap(
        sentence,
        options,
        en,
        show(
          why,
          why,
          sign: 'link',
          words: [at(who.$1, who.$2), at(verb.$1, verb.$2)],
        ),
      ),
      level: level,
    ),
];

/// The rule of [finalPractice]: after weil and dass the verb stands at the end.
const finalRule = 'word_order.verb_final';

/// "Er schläft, weil er krank ___.": eight gaps for the verb at the end. In
/// any of them the verb can be the loose word of a Satzbahn.
List<PracticeItem> finalPractice({String level = 'A2'}) => [
  for (final (i, (sentence, options, en, word, place)) in const [
    (
      'Er schläft, weil er krank ___.',
      ['ist', 'hat', 'sind'],
      'He’s sleeping because he’s ill.',
      'weil',
      2,
    ),
    (
      'Ich bleibe hier, weil ich müde ___.',
      ['bin', 'ist', 'sein'],
      'I’m staying here because I’m tired.',
      'weil',
      3,
    ),
    (
      'Wir essen jetzt, weil wir Hunger ___.',
      ['haben', 'hat', 'sind'],
      'We’re eating now because we’re hungry.',
      'weil',
      3,
    ),
    (
      'Sie kommt nicht, weil sie keine Zeit ___.',
      ['hat', 'ist', 'haben'],
      'She isn’t coming because she has no time.',
      'weil',
      3,
    ),
    (
      'Ich glaube, dass er heute ___.',
      ['kommt', 'kommen', 'kommst'],
      'I think he’s coming today.',
      'dass',
      2,
    ),
    (
      'Sie sagt, dass sie Deutsch ___.',
      ['lernt', 'lernen', 'lerne'],
      'She says she’s learning German.',
      'dass',
      2,
    ),
    (
      'Ich weiß, dass du gern ___.',
      ['kochst', 'kochen', 'kocht'],
      'I know you like cooking.',
      'dass',
      2,
    ),
    (
      'Er fragt, ob du morgen ___.',
      ['arbeitest', 'arbeiten', 'arbeitet'],
      'He’s asking whether you’re working tomorrow.',
      'ob',
      2,
    ),
  ].indexed)
    item(
      'test.final.$i',
      'gap',
      gap(
        sentence,
        options,
        en,
        show(
          'Nach $word steht das Verb am Ende.',
          'After $word the verb goes to the end.',
          sign: 'place',
          words: [
            at(place, word, tag: '0'),
            at(sentence.split(' ').length - 1, options.first, tag: 'Ende'),
          ],
        ),
      ),
      level: level,
    ),
];

/// "Wir sind mit dem Zug ___.": six sentences of the Perfekt whose last word
/// people also put before the phrase with its preposition ("Wir sind gefahren
/// mit dem Zug."). That place is nearly right.
const perfektRule = 'tense.perfekt_auxiliary';
List<PracticeItem> perfektPractice() => [
  for (final (i, (sentence, options, en, helper)) in const [
    (
      'Wir sind mit dem Zug ___.',
      ['gefahren', 'fahren', 'gefahrt'],
      'We went by train.',
      'sind',
    ),
    (
      'Ich bin mit dem Bus ___.',
      ['gekommen', 'kommen', 'gekommt'],
      'I came by bus.',
      'bin',
    ),
    (
      'Er ist mit dem Rad ___.',
      ['gefahren', 'fahren', 'gefahrt'],
      'He went by bike.',
      'ist',
    ),
    (
      'Sie hat mit Anna ___.',
      ['gesprochen', 'sprechen', 'gesprecht'],
      'She spoke with Anna.',
      'hat',
    ),
    (
      'Ich habe mit Tom ___.',
      ['gelernt', 'lernen', 'gelernen'],
      'I studied with Tom.',
      'habe',
    ),
    (
      'Wir haben im Park ___.',
      ['gespielt', 'spielen', 'gespielen'],
      'We played in the park.',
      'haben',
    ),
  ].indexed)
    item(
      'test.perfekt.$i',
      'gap',
      gap(
        sentence,
        options,
        en,
        show(
          'Das Partizip steht am Ende.',
          'The participle goes to the end.',
          sign: 'bracket',
          words: [
            at(1, helper),
            at(sentence.split(' ').length - 1, options.first),
          ],
        ),
      ),
    ),
];
