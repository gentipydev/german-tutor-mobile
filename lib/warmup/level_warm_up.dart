import 'package:flutter/foundation.dart';

import '../learner/learner_profile.dart';
import '../settings/learner_settings.dart';
import 'warm_up_source.dart';

export 'warm_up_source.dart';

/// Today's warm-up (2026-12-16): the same items for everyone at a level,
/// the most help at the lowest levels, who are the shyest and need the most
/// support to start speaking. Only the level chooses; the names, the
/// language the learner may ask in, the Anrede and the calls so far fill
/// them in.
///
/// | Level | Default | Shape | Tiles |
/// |---|---|---|---|
/// | A0 | on | full, roomy | Mut, So geht's, Erster Satz, Probe (1), Rettungssätze (3), two words; English shown |
/// | A1 | on | full | Mut, So geht's, Erster Satz (3 to pick), Probe (2), Rettungssätze (4), Wort, Satz; English small |
/// | A2 | on | full | Erster Satz (3 to pick), Probe (pick one of three), Rettungssätze (3), Satz, Muster; English on tap |
/// | B1 | on | compact | Probe (starters), Rettungssätze and words to gain time, Satzanfänge, Muster; English on tap |
/// | B2, C1+ | off | compact | three expressions for a discussion; German only |
///
/// "So geht's" only in the first [howToCalls] calls. Every line is short,
/// everyday German; at A0–A1 short enough to read aloud in one breath. The
/// learner's own lines say "du" or "Sie" as the tutor does with them; what
/// the app says itself never does.
class LevelWarmUp implements WarmUpSource {
  const LevelWarmUp();

  /// "So geht's" shows in this many first calls.
  static const howToCalls = 3;

  /// On by default up to B1.
  static bool onFor(CefrLevel level) => level.index <= CefrLevel.b1.index;

  @override
  bool onByDefault(WarmUpLearner learner) => onFor(learner.level);

  @override
  Future<WarmUpPlan> itemsFor(WarmUpLearner learner) =>
      SynchronousFuture(planFor(learner));

  /// [itemsFor], at once.
  WarmUpPlan planFor(WarmUpLearner learner) {
    final t = learner.tutorName;
    final firstCalls = learner.callsBefore < howToCalls;
    return switch (learner.level) {
      CefrLevel.a0 => WarmUpPlan(
        shape: WarmUpShape.full,
        english: WarmUpEnglish.shown,
        defaultOn: true,
        roomy: true,
        items: [
          _courage(learner),
          if (firstCalls) _howTo(t),
          _firstLine(learner, [_hello(learner)]),
          RehearsalItem.shown(
            [_howAreYou(learner.formal)],
            back: const Said(
              'Auch möglich: „Sehr gut, danke!“',
              'Also possible: “Very good, thanks!”',
            ),
          ),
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
      CefrLevel.a1 => WarmUpPlan(
        shape: WarmUpShape.full,
        english: WarmUpEnglish.small,
        defaultOn: true,
        items: [
          _courage(learner),
          if (firstCalls) _howTo(t),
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
          RehearsalItem.shown(
            [
              _howAreYou(learner.formal),
              learner.formal
                  ? const Exchange(
                      Said('Was machen Sie gern?', 'What do you like doing?'),
                      Said(
                        'Ich koche gern. Und Sie?',
                        'I like cooking. And you?',
                      ),
                    )
                  : const Exchange(
                      Said('Was machst du gern?', 'What do you like doing?'),
                      Said(
                        'Ich koche gern. Und du?',
                        'I like cooking. And you?',
                      ),
                    ),
            ],
            back: const Said(
              'Auch möglich: „Ich lese gern.“',
              'Also possible: “I like reading.”',
            ),
          ),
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
      CefrLevel.a2 => WarmUpPlan(
        shape: WarmUpShape.full,
        english: WarmUpEnglish.onTap,
        defaultOn: true,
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
          RehearsalItem.pick(
            question: learner.formal
                ? const Said('Wie war Ihr Wochenende?', 'How was your weekend?')
                : const Said(
                    'Wie war dein Wochenende?',
                    'How was your weekend?',
                  ),
            answers: const [
              Said(
                'Ich treffe morgen Freunde.',
                "I'm meeting friends tomorrow.",
              ),
              Said(
                'Schön! Ich habe Freunde getroffen.',
                'Nice! I met friends.',
              ),
              Said('Ja, ich habe ein Wochenende.', 'Yes, I have a weekend.'),
            ],
            right: 1,
          ),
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
      CefrLevel.b1 => WarmUpPlan(
        shape: WarmUpShape.compact,
        english: WarmUpEnglish.onTap,
        defaultOn: true,
        items: [
          RehearsalItem.starters(
            question: learner.formal
                ? const Said(
                    'Was haben Sie am Wochenende gemacht?',
                    'What did you do at the weekend?',
                  )
                : const Said(
                    'Was hast du am Wochenende gemacht?',
                    'What did you do at the weekend?',
                  ),
            answers: const [
              Said('Am Samstag war ich …', 'On Saturday I was …'),
              Said('Zuerst …, danach …', 'First …, then …'),
              Said(
                'Eigentlich wollte ich …, aber …',
                'Actually I wanted to …, but …',
              ),
            ],
          ),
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
      CefrLevel.b2 || CefrLevel.c1 => const WarmUpPlan(
        shape: WarmUpShape.compact,
        english: WarmUpEnglish.never,
        defaultOn: false,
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

  /// Mut: one warm line; and, when the tutor may explain in the learner's
  /// language, that questions in it are fine.
  static CourageItem _courage(WarmUpLearner learner) {
    final t = learner.tutorName;
    final language = learner.explainsIn ?? ExplanationLanguage.of('en');
    // A language only known by its code isn't one to name in a sentence.
    final named = ExplanationLanguage.offered.contains(language);
    return CourageItem(
      line: Said(
        'Keine Sorge: Fehler gehören dazu. $t hilft.',
        "Don't worry: mistakes are part of it. $t helps.",
      ),
      more: learner.amount != ExplanationAmount.germanOnly && named
          ? Said(
              'Fragen auf ${language.german} sind okay.',
              'Questions in ${language.english} are okay.',
            )
          : null,
      back: const Said('Jeder fängt mal klein an.', 'Everyone starts small.'),
    );
  }

  static HowToItem _howTo(String t) => HowToItem(
    steps: [
      const HowToStep(
        HowToGlyph.speak,
        Said('Einfach anfangen zu sprechen.', 'Just start speaking.'),
      ),
      const HowToStep(
        HowToGlyph.pause,
        Said('Pausen sind okay.', 'Pauses are fine.'),
      ),
      HowToStep(
        HowToGlyph.tap,
        Said(
          'Kreis antippen: $t stoppt und hört zu.',
          'Tap the circle: $t stops and listens.',
        ),
      ),
    ],
    back: Said('$t wartet geduldig.', '$t waits patiently.'),
  );

  static FirstLineItem _firstLine(WarmUpLearner learner, List<Said> variants) =>
      FirstLineItem(
        variants: variants,
        picked: variants.length > 1 ? learner.pickedFirstLine : null,
        back: const Said('Einfach laut vorlesen.', 'Just read it aloud.'),
      );

  /// "Hallo Emma! Ich heiße Ana und ich lerne Deutsch.", both names in it.
  static Said _hello(WarmUpLearner learner) {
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
  static Said _named(WarmUpLearner learner, String de, String en) {
    final t = learner.tutorName;
    final name = learner.name;
    return name == null
        ? Said('Hallo $t! $de', 'Hello $t! $en')
        : Said('Hallo $t! Ich bin $name. $de', "Hello $t! I'm $name. $en");
  }

  static Exchange _howAreYou(bool formal) => formal
      ? const Exchange(
          Said('Wie geht es Ihnen?', 'How are you?'),
          Said('Gut, danke! Und Ihnen?', 'Good, thanks! And you?'),
        )
      : const Exchange(
          Said("Wie geht's?", 'How are you?'),
          Said('Gut, danke! Und dir?', 'Good, thanks! And you?'),
        );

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
