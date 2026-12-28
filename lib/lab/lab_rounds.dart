/// The rounds of the exercise lab (`lib/main_exercise_lab.dart`): a rule's card
/// with its scene, its round from the first exercise to "Geübt", and one with an
/// exercise of every other kind; and a learner who forgets it all afterwards.
///
/// Not part of the app: nothing that `lib/main.dart` reaches imports it.
library;

import '../grammar/grammar.dart';
import '../grammar/grammar_learner.dart';
import '../grammar/practice.dart';
import '../grammar/round_line.dart';
import '../grammar/rule_practice.dart';
import '../review/review_scheduler.dart' show Recall;
import 'exercise_kinds.dart';

/// Verb am Ende, asked as far as the lab's learner is: eight gaps, out of which
/// the phone makes Warum?, Satzbahn, sentences to build, to write and to say.
final GrammarCard verbFinal = _card([
  for (final (i, (sentence, options, en, word, place)) in _gaps.indexed)
    {
      'id': 'lab.final.$i',
      'type': 'gap',
      'sentence': sentence,
      'options': options,
      'en': en,
      'show': {
        'sign': 'place',
        'words': [
          {'at': place, 'word': word, 'tag': '0'},
          {
            'at': sentence.split(' ').length - 1,
            'word': options.first,
            'tag': 'Ende',
          },
        ],
        'de': 'Nach $word steht das Verb am Ende.',
        'en': 'After $word the verb goes to the end.',
      },
    },
]);

/// The same card with one exercise of these kinds each: pages as unlike each
/// other as a round can have them.
final GrammarCard mixed = _card([
  for (final name in mixedKinds)
    {...kinds.firstWhere((k) => k.name == name).step!, 'id': 'lab.mixed.$name'},
]);
const mixedKinds = ['gap', 'build', 'choice', 'change', 'sort', 'endings'];

/// What a round of [mixed] leaves, for its end alone.
final List<RoundLine> endLines = [
  for (final name in mixedKinds)
    switch (kinds.firstWhere((k) => k.name == name)) {
      final kind => RoundLine.of(step: kind.exercise, rule: kind.rule ?? ''),
    },
];

GrammarCard _card(List<Map<String, dynamic>> practice) => GrammarCard.maybe({
  ..._verbFinal,
  'practice': [
    for (final item in practice) {...item, 'v': 1, 'rev': 1, 'level': 'A1'},
  ],
})!;

/// A learner with nothing behind them, who is asked at [stage].
class LabLearner implements GrammarLearner {
  LabLearner({this.stage = RuleStage.choose});

  final RuleStage stage;
  var _marks = PracticeMarks.none;
  late var _practice = RulePractice(stage: stage);

  @override
  OwnExample? ownExample(String pattern) => null;

  @override
  bool practised(String pattern) => _marks.practised;

  @override
  PracticeMarks marksOf(String pattern) => _marks;

  @override
  void answered(String pattern, String mark, {required bool right}) =>
      _marks = _marks.answered(mark, right: right);

  @override
  RulePractice practiceOf(String pattern) => _practice;

  @override
  DateTime? lastPractised(String pattern) => null;

  @override
  void practisedRule(String pattern, {required bool right}) {}

  @override
  void practisedNow(String pattern, {Recall? how}) {
    _marks = _marks.finished();
    if (how != null) _practice = _practice.recalled(how, today: '2026-12-28');
  }

  @override
  void recalled(String pattern, String mark, Recall recall) {}
}

const _gaps = [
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
  (
    'Sie kommt nicht, weil sie keine Zeit ___.',
    ['hat', 'ist', 'haben'],
    'She isn’t coming because she has no time.',
    'weil',
    3,
  ),
];

const _verbFinal = <String, dynamic>{
  'key': 'word_order.verb_final',
  'level': 'A2',
  'title_de': 'Verb am Ende (weil, dass …)',
  'rule_de': 'Nach weil, dass, wenn und ob steht das Verb am Ende des Satzteils: Ich bleibe zu Hause, weil ich müde bin.',
  'rule_en': 'After weil, dass, wenn and ob the verb goes to the end of the clause: Ich bleibe zu Hause, weil ich müde bin.',
  'examples': [
    {
      'de': 'Ich bleibe zu Hause, weil ich müde bin.',
      'en': 'I\'m staying at home because I\'m tired.',
      'motion': 'move',
      'focus': ['bin'],
      'from': 6,
    },
    {
      'de': 'Ich weiß, dass er morgen kommt.',
      'en': 'I know he\'s coming tomorrow.',
      'motion': 'move',
      'focus': ['kommt'],
      'from': 4,
    },
  ],
  'exercises': [
    {
      'sentence': 'Ich lerne Deutsch, weil ___ ___ ___ ___.',
      'tiles': ['ich', 'in Berlin', 'arbeiten', 'möchte'],
      'en': 'I\'m learning German because I\'d like to work in Berlin.',
      'show': {
        'sign': 'place',
        'words': [
          {'at': 8, 'word': 'möchte', 'tag': 'Ende'},
        ],
        'de': 'Nach weil steht das Verb am Ende.',
        'en': 'After weil the verb goes to the end.',
      },
      'type': 'build',
    },
    {
      'prompt': 'Was ist richtig?',
      'options': [
        'Ich glaube, dass sie krank ist.',
        'Ich glaube, dass sie ist krank.',
        'Ich glaube, dass ist sie krank.',
      ],
      'en': 'I think she\'s ill.',
      'show': {
        'sign': 'place',
        'words': [
          {'at': 5, 'word': 'ist', 'tag': 'Ende'},
        ],
        'de': 'Nach dass steht das Verb am Ende.',
        'en': 'After dass the verb goes to the end.',
      },
      'type': 'choice',
    },
    {
      'prompt': 'Was ist richtig?',
      'options': [
        'Ruf mich an, wenn du Zeit hast.',
        'Ruf mich an, wenn du hast Zeit.',
        'Ruf mich an, wenn hast du Zeit.',
      ],
      'en': 'Call me when you have time.',
      'show': {
        'sign': 'place',
        'words': [
          {'at': 6, 'word': 'hast', 'tag': 'Ende'},
        ],
        'de': 'Nach wenn steht das Verb am Ende.',
        'en': 'After wenn the verb goes to the end.',
      },
      'type': 'choice',
    },
    {
      'sentence': 'Weißt du, ___ ___ ___ ___?',
      'tiles': ['ob', 'der Laden', 'geöffnet', 'ist'],
      'en': 'Do you know whether the shop is open?',
      'show': {
        'sign': 'place',
        'words': [
          {'at': 6, 'word': 'ist', 'tag': 'Ende'},
        ],
        'de': 'Nach ob steht das Verb am Ende.',
        'en': 'After ob the verb goes to the end.',
      },
      'type': 'build',
    },
  ],
  'scene': {
    'type': 'grammar.scene',
    'v': 1,
    'frames': [
      {
        'en': 'I\'m tired.',
        'chip': 'Hauptsatz',
        'show': {
          'de': 'Hauptsatz: Das Verb steht auf Position 2.',
          'en': 'Main clause: the verb stands second.',
          'sign': 'place',
          'words': [
            {'at': 1, 'tag': '2', 'word': 'bin'},
          ],
        },
        'words': [
          {'t': 'Ich', 'id': 'ich'},
          {'t': 'bin', 'id': 'v'},
          {'t': 'müde.', 'id': 'm'},
        ],
      },
      {
        'en': 'I\'m sleeping because I\'m tired.',
        'chip': 'weil',
        'show': {
          'de': 'Nach weil geht das Verb ans Ende.',
          'en': 'After weil the verb goes to the end.',
          'sign': 'place',
          'words': [
            {'at': 5, 'tag': 'Ende', 'word': 'bin'},
          ],
        },
        'words': [
          {'t': 'Ich', 'id': 'a'},
          {'t': 'schlafe,', 'id': 'b'},
          {'t': 'weil', 'id': 'k'},
          {'t': 'ich', 'id': 'ich'},
          {'t': 'müde', 'id': 'm'},
          {'t': 'bin.', 'id': 'v'},
        ],
      },
      {
        'en': 'I sleep when I\'m tired.',
        'chip': 'wenn',
        'show': {
          'de': 'Nach wenn auch.',
          'en': 'After wenn, too.',
          'sign': 'place',
          'words': [
            {'at': 5, 'tag': 'Ende', 'word': 'bin'},
          ],
        },
        'words': [
          {'t': 'Ich', 'id': 'a'},
          {'t': 'schlafe,', 'id': 'b'},
          {'t': 'wenn', 'id': 'k'},
          {'t': 'ich', 'id': 'ich'},
          {'t': 'müde', 'id': 'm'},
          {'t': 'bin.', 'id': 'v'},
        ],
      },
      {
        'en': 'He knows that I\'m tired.',
        'chip': 'dass',
        'show': {
          'de': 'Und nach dass.',
          'en': 'And after dass.',
          'sign': 'place',
          'words': [
            {'at': 5, 'tag': 'Ende', 'word': 'bin'},
          ],
        },
        'words': [
          {'t': 'Er', 'id': 'a'},
          {'t': 'weiß,', 'id': 'b'},
          {'t': 'dass', 'id': 'k'},
          {'t': 'ich', 'id': 'ich'},
          {'t': 'müde', 'id': 'm'},
          {'t': 'bin.', 'id': 'v'},
        ],
      },
    ],
  },
};
