// One exercise of every kind the exercises' page holds, how each is answered,
// and the page around it: what exercise_page_test.dart measures and draws.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/grammar/deciding_word.dart';
import 'package:german_tutor_mobile/grammar/loose_word.dart';
import 'package:german_tutor_mobile/grammar/rule_task.dart';
import 'package:german_tutor_mobile/grammar/word_parts.dart';
import 'package:german_tutor_mobile/pieces/pieces.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/theme/app_tokens.dart';
import 'package:german_tutor_mobile/theme/theme_context.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';
import 'package:german_tutor_mobile/widgets/course/course_page.dart';
import 'package:german_tutor_mobile/widgets/grammar/deciding_word_view.dart';
import 'package:german_tutor_mobile/widgets/grammar/loose_word_view.dart';
import 'package:german_tutor_mobile/widgets/grammar/task_views.dart';
import 'package:german_tutor_mobile/widgets/grammar/word_parts_view.dart';
import 'package:german_tutor_mobile/widgets/progress_dot.dart';
import 'package:german_tutor_mobile/widgets/topics/single_step.dart';
import 'package:german_tutor_mobile/widgets/topics/step_cues.dart';

import '../course/course_harness.dart';
import '../course/fake_sound.dart';
import '../grammar/word_parts_fits.dart' show placeOf, tileOf;
import '../topics/topic_harness.dart';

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

  /// What one touches is on the paper.
  bool get onPaper => why || rail;

  /// Its word is built out of its parts.
  final bool parts;
  WordParts get word => WordParts.of(exercise, rule: rule!)!;

  bool get write => task != null && !say;

  /// (Something heard has its line in its unit.)
  TopicStep get exercise => step == null
      ? detailOf('baecker', help: true).steps.whereType<HearBuildStep>().single
      : Pieces.parse(step!);

  /// How far the keyboard is up on a phone of [size]: without suggestions, as
  /// the field asks for; [tall], with them.
  static double keyboardOn(Size size, {bool tall = false}) =>
      size.height < 600 ? (tall ? 253 : 216) : (tall ? 336 : 291);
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

/// The phones, text sizes and themes every kind has to stand on.
const looks = [
  (size: Size(390, 844), scale: 1.0, dark: false),
  (size: Size(390, 844), scale: 1.0, dark: true),
  (size: Size(390, 844), scale: 1.6, dark: false),
  (size: Size(390, 844), scale: 1.6, dark: true),
  (size: Size(320, 568), scale: 1.0, dark: false),
  (size: Size(320, 568), scale: 1.0, dark: true),
  (size: Size(320, 568), scale: 1.6, dark: false),
  (size: Size(320, 568), scale: 1.6, dark: true),
];

/// [kind] as it is asked, everything in its place; something to write with
/// the keyboard up. [sound]: the phone has a German voice.
Future<void> openKind(
  WidgetTester tester,
  Kind kind, {
  Size size = const Size(390, 844),
  double scale = 1,
  bool dark = false,
  bool reduceMotion = false,
  bool help = true,
  StepCues? cues,
  FakeUnitSound? sound,
}) async {
  useSound(sound: sound);
  final on = cues ?? StepCues.alone();
  final task = kind.task;
  final view = switch (task) {
    _ when kind.why => DecidingWordView(
      ask: DecidingWord.of(kind.exercise, rule: kind.rule!)!,
      help: help,
      cues: on,
      onAnswer: (_) {},
    ),
    _ when kind.rail => LooseWordView(
      ask: LooseWord.of(kind.exercise, rule: kind.rule!)!,
      help: help,
      explains: true,
      cues: on,
      onAnswer: (_) {},
    ),
    _ when kind.parts => WordPartsView(
      ask: kind.word,
      seed: _seed,
      help: help,
      explains: true,
      cues: on,
      onAnswer: (_) {},
    ),
    null => SingleStepView(
      step: kind.exercise,
      help: help,
      seed: _seed,
      rule: kind.rule,
      cues: on,
      onAnswer: (_) {},
    ),
    _ when kind.say => SayTaskView(
      task: task,
      help: help,
      seed: _seed,
      cues: on,
      onRecall: (_) {},
    ),
    _ => WriteTaskView(
      task: task,
      rule: kind.rule!,
      help: help,
      seed: _seed,
      cues: on,
      onAnswer: (_) {},
    ),
  };
  await show(
    tester,
    _round(view),
    size: size,
    textScale: scale,
    reduceMotion: reduceMotion,
    theme: dark ? AppTheme.dark : AppTheme.light,
  );
  keyboard(tester, kind.write ? Kind.keyboardOn(size) : 0);
  await frames(tester, 1300);
}

/// The page as a rule's round has it: its title and the round's dots over it,
/// and it ends where the keyboard begins.
Widget _round(Widget view) => CoursePageFrame(
  onClose: () {},
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.sm),
        child: Row(
          children: [
            Expanded(
              child: Builder(
                builder: (context) => Text(
                  'Die Regel',
                  style: context.text.labelMedium?.copyWith(
                    color: context.colors.onSurfaceVariant,
                  ),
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
      Expanded(child: view),
    ],
  ),
);

/// The keyboard [up] pt high, or away.
void keyboard(WidgetTester tester, double up) {
  // (A phone that small has no notch and no line at its lower edge.)
  final small = tester.view.physicalSize.height < 700 * 3;
  tester.view.viewInsets = FakeViewPadding(bottom: up * 3);
  tester.view.padding = FakeViewPadding(
    top: (small ? 20 : 47) * 3,
    bottom: small || up > 0 ? 0 : 34 * 3,
  );
}

/// Answers it: wrong at first, so that all that can be said is said; what is
/// said aloud is shown. Then until everything stands.
Future<void> answerKind(WidgetTester tester, Kind kind) async {
  if (kind.say) {
    await tester.tap(find.text(SayTaskView.show).hitTestable());
  } else if (kind.write) {
    await tester.enterText(find.byType(TextField), 'ein');
    await tester.pump();
    await tester.tap(find.text(WriteTaskView.check).hitTestable());
    await tester.pump();
    keyboard(tester, 0);
  } else if (kind.why) {
    await tester.tapAt(centreOf(tester, 0));
  } else if (kind.rail) {
    await showDocks(tester);
    await tester.tap(find.byKey(const ValueKey('dock-3')));
  } else if (kind.parts) {
    final right = [
      for (final tile in kind.word.tiles)
        if (tile.home != null) tile,
    ];
    final wrong = kind.word.tiles.lastWhere((tile) => tile.home == null);
    for (final tile in [...right.take(right.length - 1), wrong, right.last]) {
      await tester.tap(tileOf(kind.word, tile.text, seed: _seed));
      await frames(tester, 300);
      final place = placeOf(tile.places.first);
      if (place.evaluate().isNotEmpty) await tester.tap(place);
      await frames(tester, 900);
    }
  } else {
    await answer(tester, kind.exercise, wrong: true);
  }
  // (Until what was wrong has become right, and its sign stands.)
  await frames(tester, 3600);
}

/// The loose word shows its places.
Future<void> showDocks(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('loose')));
  await frames(tester, 900);
}

/// The part that could go to two places shows them.
Future<void> showPlaces(WidgetTester tester, Kind kind) async {
  final two = kind.word.tiles.firstWhere((tile) => tile.places.length > 1);
  await tester.tap(tileOf(kind.word, two.text, seed: _seed));
  await frames(tester, 900);
}

/// The middle of the word at [place] in a sentence whose words are touched.
Offset centreOf(WidgetTester tester, int place) =>
    tester.getCenter(find.byKey(ValueKey('word-$place')));

/// The order everything to choose from is in.
const _seed = 3;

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
      {'at': 2, 'word': 'weil', 'tag': '0'},
      {'at': 5, 'word': 'ist', 'tag': 'Ende'},
    ],
    'de': 'weil: Das Verb steht am Ende.',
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
);
