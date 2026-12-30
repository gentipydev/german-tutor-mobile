/// One exercise of every kind the exercises' page holds, and how each is put to
/// the learner: what the exercise lab (`lib/main_exercise_lab.dart`) shows, and
/// what `test/exercise/` measures and draws.
///
/// Not part of the app: nothing that `lib/main.dart` reaches imports it.
library;

import 'package:flutter/material.dart';

import '../grammar/deciding_word.dart';
import '../grammar/loose_word.dart';
import '../grammar/rule_task.dart';
import '../grammar/scene.dart';
import '../grammar/word_parts.dart';
import '../pieces/pieces.dart';
import '../review/review_scheduler.dart' show Recall;
import '../theme/app_tokens.dart';
import '../theme/theme_context.dart';
import '../topics/topic_models.dart';
import '../widgets/course/course_page.dart';
import '../widgets/grammar/deciding_word_view.dart';
import '../widgets/grammar/loose_word_view.dart';
import '../widgets/grammar/task_views.dart';
import '../widgets/grammar/word_parts_view.dart';
import '../widgets/notebook/notebook_parts.dart' show GermanText;
import '../widgets/progress_dot.dart';
import '../widgets/topics/single_step.dart';
import '../widgets/topics/step_cues.dart';

/// A kind of exercise: a step, or something to write or to say.
class Kind {
  const Kind(
    this.name, {
    this.step,
    this.task,
    this.rule,
    this.say = false,
    this.why = false,
    this.rail = false,
    this.parts = false,
  });

  final String name;
  final Map<String, Object?>? step;
  final RuleTask? task;
  final String? rule;
  final bool say;

  /// It is asked which word decides: one touches the words on the paper; or
  /// where one word of it belongs.
  final bool why, rail;

  /// Its word is built out of its parts.
  final bool parts;
  WordParts get word => WordParts.of(exercise, rule: rule!)!;

  bool get write => task != null && !say;

  /// (Something heard has its line in its unit.)
  TopicStep get exercise => step == null ? _heard : Pieces.parse(step!);

  /// How far the keyboard is up on a phone of [size]: without suggestions, as
  /// the field asks for; [tall], with them.
  static double keyboardOn(Size size, {bool tall = false}) =>
      size.height < 600 ? (tall ? 253 : 216) : (tall ? 336 : 291);

  /// The order everything to choose from is in.
  static const seed = 3;

  /// It, as it is asked.
  Widget view({
    required bool help,
    required StepCues cues,
    ValueChanged<Recall>? onAnswer,
  }) {
    void how(Recall recall) => onAnswer?.call(recall);
    void picked(bool right) => how(right ? Recall.knew : Recall.notYet);
    return switch (task) {
      _ when why => DecidingWordView(
        ask: DecidingWord.of(exercise, rule: rule!)!,
        help: help,
        cues: cues,
        onAnswer: picked,
      ),
      _ when rail => LooseWordView(
        ask: LooseWord.of(exercise, rule: rule!)!,
        help: help,
        explains: true,
        cues: cues,
        onAnswer: how,
      ),
      _ when parts => WordPartsView(
        ask: word,
        seed: seed,
        help: help,
        explains: true,
        cues: cues,
        onAnswer: how,
      ),
      null => SingleStepView(
        step: exercise,
        help: help,
        seed: seed,
        rule: rule,
        cues: cues,
        onAnswer: picked,
      ),
      final task when say => SayTaskView(
        task: task,
        help: help,
        seed: seed,
        cues: cues,
        onRecall: how,
      ),
      final task => WriteTaskView(
        task: task,
        rule: rule!,
        help: help,
        seed: seed,
        cues: cues,
        onAnswer: how,
      ),
    };
  }
}

const kinds = [
  Kind('gap', rule: 'case.dative_preposition', step: _gap),
  Kind('article', rule: 'gender.noun', step: _article),
  Kind('build', rule: 'word_order.verb_final', step: _build),
  Kind('hear_build'),
  Kind('choice', rule: 'word_order.verb_second', step: _choice),
  Kind('sort', step: _sort),
  Kind('deck', step: _deck),
  Kind('endings', step: _endings),
  Kind('change', rule: 'word_order.verb_second', step: _change),
  Kind('write', rule: 'case.accusative', task: _task),
  Kind('say', rule: 'case.accusative', task: _task, say: true),
  Kind('why', rule: 'case.dative_verb', step: _why, why: true),
  Kind('rail', rule: 'word_order.verb_final', step: _rail, rail: true),
  Kind('parts', rule: 'plural.noun', step: _parts, parts: true),
  Kind('parts_two', rule: 'tense.participle', step: _partsTwo, parts: true),
  Kind('place', rule: 'case.two_way_preposition', step: _place),
  Kind('place_word', rule: 'case.two_way_preposition', step: _placeWord),
];

/// The page as a rule's round has it: its title and the round's dots over it.
class RoundFrame extends StatelessWidget {
  const RoundFrame({super.key, required this.child, this.onClose});

  final Widget child;

  /// "×".
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) => CoursePageFrame(
    onClose: onClose ?? () {},
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.sm),
          child: Row(
            children: [
              Expanded(
                child: GermanText(
                  'Die Regel',
                  style: context.text.labelMedium?.copyWith(
                    color: context.colors.onSurfaceVariant,
                  ),
                ),
              ),
              const ProgressDots(
                marks: [
                  StepMark.done,
                  StepMark.current,
                  StepMark.waiting,
                  StepMark.waiting,
                  StepMark.waiting,
                  StepMark.waiting,
                ],
              ),
            ],
          ),
        ),
        Expanded(child: child),
      ],
    ),
  );
}

/// A line of a unit that has its recording.
const _heard = HearBuildStep(
  topic: 'baecker',
  line: DialogueLine(
    id: 'l6',
    partner: false,
    choices: [
      (de: 'Kann ich mit Karte bezahlen?', en: 'Can I pay by card?'),
      (de: 'Ich habe Hunger.', en: "I'm hungry."),
      (de: 'Wo ist der Bahnhof?', en: 'Where is the station?'),
    ],
  ),
  sentence: '___ ___ ___ ___?',
  tiles: ['Kann', 'ich', 'mit Karte', 'bezahlen'],
  en: 'Can I pay by card?',
);

const _gap = {
  'type': 'gap',
  'sentence': 'Ich fahre mit ___ Bus zur Arbeit.',
  'options': ['dem', 'den', 'der'],
  'en': 'I take the bus to work.',
  'show': {
    'sign': 'link',
    'words': [
      {'at': 2, 'word': 'mit'},
      {'at': 3, 'word': 'd[em]'},
    ],
    'de': 'mit + Dativ',
    'en': 'mit takes the dative',
  },
};
const _article = {
  'type': 'article',
  'noun': 'Schwester',
  'article': 'die',
  'en': 'the sister',
};
const _build = {
  'type': 'build',
  'sentence': 'Meine Schwester ___ ___ ___ ___.',
  'tiles': ['kann', 'schon', 'gut', 'schwimmen'],
  'en': 'My sister can already swim well.',
  'show': {
    'sign': 'bracket',
    'words': [
      {'at': 2, 'word': 'kann'},
      {'at': 5, 'word': 'schwimmen'},
    ],
    'de': 'Der Infinitiv steht am Ende.',
    'en': 'The infinitive goes to the end.',
  },
};
const _choice = {
  'type': 'choice',
  'prompt': 'Was ist richtig?',
  'options': [
    'Heute gehe ich ins Kino.',
    'Heute ich gehe ins Kino.',
    'Ich heute gehe ins Kino.',
  ],
  'en': 'Today I’m going to the cinema.',
  'show': {
    'sign': 'place',
    'words': [
      {'at': 1, 'word': 'gehe', 'tag': '2'},
    ],
    'de': 'Das Verb steht auf Position 2.',
    'en': 'The verb stands in second place.',
  },
};
const _sort = {
  'type': 'grammar.sort',
  'prompt': 'der, die oder das?',
  'en': 'Which article?',
  'columns': [
    {'de': 'der', 'article': 'der'},
    {'de': 'die', 'article': 'die'},
    {'de': 'das', 'article': 'das'},
  ],
  'items': [
    {'de': 'Tisch', 'en': 'table', 'column': 0},
    {'de': 'Lampe', 'en': 'lamp', 'column': 1},
    {'de': 'Krankenhaus', 'en': 'hospital', 'column': 2},
    {'de': 'Bett', 'en': 'bed', 'column': 2},
  ],
};
const _deck = {
  'type': 'grammar.sort',
  'prompt': 'Welches Wort hilft im Perfekt?',
  'en': 'Which word helps to make the perfect?',
  'columns': [
    {'de': 'haben'},
    {'de': 'sein'},
  ],
  'items': [
    {'de': 'tanzen', 'en': 'to dance', 'then': 'hat getanzt', 'column': 0},
    {'de': 'lachen', 'en': 'to laugh', 'then': 'hat gelacht', 'column': 0},
    {'de': 'malen', 'en': 'to paint', 'then': 'hat gemalt', 'column': 0},
    {'de': 'wandern', 'en': 'to hike', 'then': 'ist gewandert', 'column': 1},
    {'de': 'reisen', 'en': 'to travel', 'then': 'ist gereist', 'column': 1},
    {'de': 'klettern', 'en': 'to climb', 'then': 'ist geklettert', 'column': 1},
  ],
  'why': {
    'de': 'Von hier nach dort: mit sein',
    'en': 'From here to there: with sein',
  },
};
const _endings = {
  'type': 'grammar.endings',
  'word': 'lernen',
  'en': 'to learn',
  'rows': [
    {'who': 'ich', 'form': 'lern[e]'},
    {'who': 'du', 'form': 'lern[st]'},
    {'who': 'er, sie, es', 'form': 'lern[t]'},
    {'who': 'wir', 'form': 'lern[en]'},
    {'who': 'ihr', 'form': 'lern[t]'},
    {'who': 'sie, Sie', 'form': 'lern[en]'},
  ],
  'offer': ['e', 'st', 't', 'en'],
};
const _change = {
  'type': 'grammar.change',
  'prompt': 'Beginne mit „Heute“: Was kommt dann?',
  'prompt_en': 'Start with Heute: what comes next?',
  'from': [
    {'id': 's', 't': 'Ich'},
    {'id': 'v', 't': 'trinke'},
    {'id': 'h', 't': 'heute'},
    {'id': 'o', 't': 'Tee.'},
  ],
  'to': [
    {'id': 'h', 't': 'Heute'},
    {'id': 'v', 't': 'trinke'},
    {'id': 's', 't': 'ich'},
    {'id': 'o', 't': 'Tee.'},
  ],
  'tap': 'v',
  'en': 'Today I’m having tea.',
  'show': {
    'sign': 'place',
    'words': [
      {'at': 1, 'word': 'trinke', 'tag': '2'},
    ],
    'de': 'Das Verb steht auf Position 2.',
    'en': 'The verb stands in second place.',
  },
};
const _why = {
  'type': 'gap',
  'sentence': 'Ich helfe ___ Bruder.',
  'options': ['meinem', 'meinen', 'mein'],
  'en': 'I’m helping my brother.',
  'show': {
    'sign': 'link',
    'words': [
      {'at': 1, 'word': 'helfe'},
      {'at': 2, 'word': 'mein[em]'},
    ],
    'de': 'helfen + Dativ',
    'en': 'helfen takes the dative',
  },
};
const _rail = {
  'type': 'gap',
  'sentence': 'Er schläft, weil er krank ___.',
  'options': ['ist', 'hat', 'sind'],
  'en': 'He’s sleeping because he’s ill.',
  'show': {
    'sign': 'place',
    'words': [
      {'at': 5, 'word': 'ist', 'tag': 'Ende'},
    ],
    'de': 'Nach weil steht das Verb am Ende.',
    'en': 'After weil the verb goes to the end.',
  },
};
const _parts = {
  'type': 'gap',
  'sentence': 'Ich lese zwei ___.',
  'options': ['Bücher', 'Büche', 'Buchs'],
  'en': 'I’m reading two books.',
  'show': {
    'sign': 'light',
    'words': [
      {'at': 3, 'word': 'B[ü]ch[er]'},
    ],
    'de': 'das Buch, die Bücher: Umlaut und -er',
    'en': 'das Buch, die Bücher: umlaut and -er',
  },
};
const _partsTwo = {
  'type': 'gap',
  'sentence': 'Wir haben schon Brot ___.',
  'options': ['eingekauft', 'geeinkauft', 'einkauft'],
  'en': 'We’ve already bought bread.',
  'show': {
    'sign': 'light',
    'words': [
      {'at': 4, 'word': 'ein[ge]kauf[t]'},
    ],
    'de': 'einkaufen: ge- steht in der Mitte.',
    'en': 'einkaufen: ge- goes in the middle.',
  },
};
const _place = {
  'type': 'grammar.place',
  'thing': 'mouse',
  'place': 'table',
  'relation': 'unter',
  'into': {
    'de': 'Die Maus läuft unter den Tisch.',
    'en': 'The mouse runs under the table.',
    'show': {
      'sign': 'link',
      'words': [
        {'at': 3, 'word': 'unter'},
        {'at': 4, 'word': 'de[n]'},
      ],
      'de': 'Wohin? Akkusativ: den Tisch',
      'en': 'Where to? Accusative: den Tisch',
    },
  },
  'inside': {
    'de': 'Die Maus läuft unter dem Tisch.',
    'en': 'The mouse is running around under the table.',
    'show': {
      'sign': 'link',
      'words': [
        {'at': 3, 'word': 'unter'},
        {'at': 4, 'word': 'de[m]'},
      ],
      'de': 'Wo? Dativ: dem Tisch',
      'en': 'Where? Dative: dem Tisch',
    },
  },
  'ask': 'picture',
  'answer': 'inside',
};
const _placeWord = {
  'type': 'grammar.place',
  'thing': 'cat',
  'place': 'garden',
  'relation': 'in',
  'into': {
    'de': 'Die Katze läuft in den Garten.',
    'en': 'The cat runs into the garden.',
    'show': {
      'sign': 'link',
      'words': [
        {'at': 3, 'word': 'in'},
        {'at': 4, 'word': 'de[n]'},
      ],
      'de': 'Wohin? Akkusativ: den Garten',
      'en': 'Where to? Accusative: den Garten',
    },
  },
  'inside': {
    'de': 'Die Katze läuft im Garten.',
    'en': 'The cat is running around in the garden.',
    'show': {
      'sign': 'light',
      'words': [
        {'at': 3, 'word': 'i[m]'},
      ],
      'de': 'Wo? Dativ: in dem Garten, im Garten',
      'en': 'Where? Dative: in dem Garten, im Garten',
    },
  },
  'ask': 'article',
  'answer': 'into',
};
const _task = RuleTask(
  kind: TaskKind.word,
  shown: 'Ich habe ___ Bruder.',
  answer: 'einen',
  full: 'Ich habe einen Bruder.',
  cue: 'ein',
  wrong: ['ein', 'eine'],
  en: 'I have a brother.',
  show: RuleShow(
    sign: RuleSign.link,
    words: [
      ShownWord(at: 1, word: 'habe'),
      ShownWord(at: 2, word: 'ein[en]'),
    ],
    de: 'Akkusativ: ein Bruder, einen Bruder',
    en: 'Accusative: ein becomes einen.',
    end: LineEnd.arrow,
  ),
);
