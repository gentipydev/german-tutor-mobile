import 'package:flutter/foundation.dart';

import '../learner/learner_profile.dart';
import 'cheat_sheet_source.dart';

export 'cheat_sheet_source.dart';

/// Today's Spickzettel: the same items for everyone at a level, the most
/// help at the lowest levels, who are the shyest and need the most support
/// to keep speaking. Only the level chooses; the names and the Anrede fill
/// them in.
///
/// | Level | Default | Items |
/// |---|---|---|
/// | A0 | on | Erster Satz, Rettungssätze (3), two words; English shown |
/// | A1 | on | Erster Satz, Rettungssätze (4), Wort, Satz; English small |
/// | A2 | on | Erster Satz, Rettungssätze (3), Satz, Muster; English on tap |
/// | B1 | on | Rettungssätze and words to gain time, Satzanfänge, Muster; English on tap |
/// | B2, C1+ | off | three expressions for a discussion; German only |
///
/// These were the warm-up's items by level until 2026-12-17 (the page of
/// tiles before a call, which went): its Mut, So geht's and Probe went with
/// it. At A1 and A2 that page offered three first sentences to pick from;
/// the one a learner picked there is still theirs
/// ([CheatSheetLearner.pickedFirstLine]), otherwise the first.
///
/// Every line is short, everyday German; at A0–A1 short enough to read
/// aloud in one breath. The learner's own lines say "du" or "Sie" as the
/// tutor does with them; what the app says itself never does.
class LevelCheatSheet implements CheatSheetSource {
  const LevelCheatSheet();

  /// On by default up to B1.
  static bool onFor(CefrLevel level) => level.index <= CefrLevel.b1.index;

  @override
  bool onByDefault(CheatSheetLearner learner) => onFor(learner.level);

  @override
  Future<CheatSheetPlan> sheetFor(CheatSheetLearner learner, {String? topic}) =>
      SynchronousFuture(planFor(learner));

  /// [sheetFor], at once: the level's items (the same whatever the call is
  /// about).
  CheatSheetPlan planFor(CheatSheetLearner learner) {
    final t = learner.tutorName;
    return switch (learner.level) {
      CefrLevel.a0 => CheatSheetPlan(
        english: SheetEnglish.shown,
        items: [
          _firstLine(learner, [_hello(learner)]),
          _lifelines(t, _basicLifelines),
          WordItem(
            article: 'der',
            word: const Said('Name', 'name'),
            example: learner.name == null
                ? const Said('Mein Name ist …', 'My name is …')
                : Said(
                    'Mein Name ist ${learner.name}.',
                    'My name is ${learner.name}.',
                  ),
            drawing: 'name_tag',
          ),
          const WordItem(
            article: 'die',
            word: Said('Familie', 'family'),
            example: Said('Meine Familie ist groß.', 'My family is big.'),
            drawing: 'family',
          ),
        ],
      ),
      CefrLevel.a1 => CheatSheetPlan(
        english: SheetEnglish.small,
        items: [
          _firstLine(learner, [
            _hello(learner),
            _named(
              learner,
              'Ich spreche noch langsam.',
              'I still speak slowly.',
            ),
            _named(
              learner,
              'Heute möchte ich viel sprechen.',
              "Today I'd like to speak a lot.",
            ),
          ]),
          _lifelines(t, [
            ..._basicLifelines,
            const Said('Was bedeutet …?', 'What does … mean?'),
          ]),
          const WordItem(
            article: 'das',
            word: Said('Wochenende', 'weekend'),
            example: Said('Am Wochenende koche ich.', 'At the weekend I cook.'),
            drawing: 'weekend',
          ),
          const PhraseItem(
            phrase: Said('Ich komme aus …', "I'm from …"),
            example: Said('Ich komme aus Spanien.', "I'm from Spain."),
            drawing: 'come_from',
          ),
        ],
      ),
      CefrLevel.a2 => CheatSheetPlan(
        english: SheetEnglish.onTap,
        items: [
          _firstLine(learner, [
            learner.name == null
                ? Said(
                    'Hallo $t! Ich freue mich auf unser Gespräch.',
                    "Hello $t! I'm looking forward to our conversation.",
                  )
                : Said(
                    'Hallo $t! Ich bin ${learner.name} und ich freue mich auf '
                        'unser Gespräch.',
                    "Hello $t! I'm ${learner.name} and I'm looking forward to "
                        'our conversation.',
                  ),
            _named(
              learner,
              'Heute möchte ich über meinen Tag sprechen.',
              "Today I'd like to talk about my day.",
            ),
            _named(
              learner,
              learner.formal
                  ? 'Bitte korrigieren Sie meine Fehler.'
                  : 'Bitte korrigiere meine Fehler.',
              'Please correct my mistakes.',
            ),
          ]),
          _lifelines(t, const [
            Said('Noch einmal, bitte.', 'Once more, please.'),
            Said('Was bedeutet …?', 'What does … mean?'),
            Said('Wie sagt man … auf Deutsch?', 'How do you say … in German?'),
          ]),
          const PhraseItem(
            phrase: Said('Ich bin mir nicht sicher.', "I'm not sure."),
            example: Said(
              'Ich bin mir nicht sicher, aber ich glaube, ja.',
              "I'm not sure, but I think so.",
            ),
          ),
          const PatternItem(
            rule: Said(
              'weil: das Verb ans Ende',
              'weil: the verb goes to the end',
            ),
            example: Said(
              'Ich lerne Deutsch, weil ich in Wien arbeite.',
              "I'm learning German because I work in Vienna.",
            ),
            moved: 'arbeite',
          ),
        ],
      ),
      CefrLevel.b1 => CheatSheetPlan(
        english: SheetEnglish.onTap,
        items: [
          const LifelinesItem(
            lines: [Said('Wie sagt man …?', 'How do you say …?')],
            gainTime: [
              Said('Also …', 'Well …'),
              Said('Moment, ich überlege.', "One moment, I'm thinking."),
              Said('Wie soll ich sagen …', 'How shall I put it …'),
            ],
            back: Said('Zeit gewinnen ist erlaubt.', 'Buying time is allowed.'),
          ),
          const StartersItem(
            starters: [
              Said('Ich finde, dass …', 'I think that …'),
              Said('Zum Beispiel …', 'For example …'),
              Said('Außerdem …', 'Besides …'),
              Said('Aber …', 'But …'),
            ],
          ),
          const PatternItem(
            rule: Said(
              'obwohl: das Verb ans Ende',
              'obwohl: the verb goes to the end',
            ),
            example: Said(
              'Ich gehe joggen, obwohl es regnet.',
              "I go jogging although it's raining.",
            ),
            moved: 'regnet',
          ),
        ],
      ),
      CefrLevel.b2 || CefrLevel.c1 => const CheatSheetPlan(
        english: SheetEnglish.never,
        items: [
          ExpressionItem(
            index: 0,
            expression: Said('Es kommt darauf an.'),
            example: Said(
              'Ob ich lieber in der Stadt wohne? Es kommt darauf an.',
            ),
          ),
          ExpressionItem(
            index: 1,
            expression: Said('Einerseits …, andererseits …'),
            example: Said(
              'Einerseits ist Homeoffice bequem, andererseits fehlen mir die '
              'Kollegen.',
            ),
          ),
          ExpressionItem(
            index: 2,
            expression: Said('Das sehe ich anders.'),
            example: Said(
              'Das sehe ich anders: Mit dem Zug ist man oft schneller.',
            ),
          ),
        ],
      ),
    };
  }

  /// The learner's first sentence: the one of [variants] they picked while
  /// the warm-up let them, else the first.
  static FirstLineItem _firstLine(
    CheatSheetLearner learner,
    List<Said> variants,
  ) => FirstLineItem(
    line:
        variants[(learner.pickedFirstLine ?? 0).clamp(0, variants.length - 1)],
    back: const Said('Einfach laut vorlesen.', 'Just read it aloud.'),
  );

  /// "Hallo Emma! Ich heiße Ana und ich lerne Deutsch.", both names in it.
  static Said _hello(CheatSheetLearner learner) {
    final t = learner.tutorName;
    final name = learner.name;
    return name == null
        ? Said('Hallo $t! Ich lerne Deutsch.', "Hello $t! I'm learning German.")
        : Said(
            'Hallo $t! Ich heiße $name und ich lerne Deutsch.',
            "Hello $t! My name is $name and I'm learning German.",
          );
  }

  /// "Hallo Emma! Ich bin Ana. [de]", or without the name if it isn't known.
  static Said _named(CheatSheetLearner learner, String de, String en) {
    final t = learner.tutorName;
    final name = learner.name;
    return name == null
        ? Said('Hallo $t! $de', 'Hello $t! $en')
        : Said('Hallo $t! Ich bin $name. $de', "Hello $t! I'm $name. $en");
  }

  static const _basicLifelines = [
    Said('Langsamer, bitte.', 'Slower, please.'),
    Said('Noch einmal, bitte.', 'Once more, please.'),
    Said('Ich verstehe nicht.', "I don't understand."),
  ];

  static LifelinesItem _lifelines(String t, List<Said> lines) => LifelinesItem(
    lines: lines,
    back: Said(
      'Jederzeit erlaubt. $t hilft gern.',
      'Allowed any time. $t is glad to help.',
    ),
  );
}
