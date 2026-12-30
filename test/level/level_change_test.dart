import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/cheatsheet/level_cheat_sheet.dart';
import 'package:german_tutor_mobile/course/course_switches.dart';
import 'package:german_tutor_mobile/learner/learner_patch.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/level/level_change.dart';
import 'package:german_tutor_mobile/level/level_words.dart';
import 'package:german_tutor_mobile/settings/learner_settings.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';

const _upToA2 = CourseSwitches(levels: {'A0', 'A1', 'A2'});
const _upToB1 = CourseSwitches(levels: {'A0', 'A1', 'A2', 'B1'});

/// A learner's profile (`/v1/me`) as the phone keeps it.
Map<String, dynamic> _me(
  CefrLevel level, [
  Map<String, Object?> preferences = const {},
]) => LearnerPatch.withChanges({
  'level': level.wire,
  'preferences': preferences,
}, const [])!;

LevelChange _change(
  CefrLevel from,
  CefrLevel to, {
  Map<String, Object?> preferences = const {},
  CourseSwitches course = _upToA2,
  bool? sheet,
}) => LevelChange.of(
  LearnerSettings.fromJson(_me(from, preferences)),
  to,
  course: course,
  sheetAt: (level) => sheet ?? LevelCheatSheet.onFor(level),
);

List<String> _german(CefrLevel from, CefrLevel to) => [
  for (final line in LevelWords.lines(_change(from, to), 'Nico')) line.de,
];

/// What a learner finds in the app with this profile, each from the function
/// the app goes by, as one number that goes up with their level.
Map<String, int> _found(
  Map<String, dynamic> me,
  CourseSwitches course,
  bool? sheet,
) {
  final settings = LearnerSettings.fromJson(me);
  int place(Setting setting, List<SettingChoice> choices) {
    final wire = settings[setting] ?? settings.automatic[setting];
    return choices.indexWhere((choice) => choice.wire == wire);
  }

  final level = settings.level!;
  return {
    'course': course.courseFor(level) ? 0 : 1,
    'english': settings.help ? 0 : 1,
    'topics': TopicLevel.ofLearner(level).index,
    'pace': place(Setting.pace, SpeakingPace.values),
    'german': place(Setting.explanationAmount, ExplanationAmount.values),
    'corrections': place(Setting.corrections, Corrections.values),
    'sheet': sheet ?? LevelCheatSheet.onFor(level) ? 0 : 1,
  };
}

/// Which of those each line speaks of, and in which direction (0: either).
const _speaksOf = {
  LevelEffect.courseEnds: ('course', 1),
  LevelEffect.courseComes: ('course', -1),
  LevelEffect.englishGoes: ('english', 1),
  LevelEffect.englishComes: ('english', -1),
  LevelEffect.topics: ('topics', 0),
  LevelEffect.faster: ('pace', 1),
  LevelEffect.slower: ('pace', -1),
  LevelEffect.moreGerman: ('german', 1),
  LevelEffect.lessGerman: ('german', -1),
  LevelEffect.correctsMore: ('corrections', 1),
  LevelEffect.correctsLess: ('corrections', -1),
  LevelEffect.sheetOff: ('sheet', 1),
  LevelEffect.sheetOn: ('sheet', -1),
};

Iterable<(CefrLevel, CefrLevel)> get _pairs sync* {
  for (final from in CefrLevel.values) {
    for (final to in CefrLevel.values) {
      if (from != to) yield (from, to);
    }
  }
}

void main() {
  group('what is said, one level up', () {
    const kept = 'Alles Gelernte bleibt gespeichert. Zurück geht es jederzeit.';

    test('A0 to A1: only the topics are others', () {
      expect(_german(CefrLevel.a0, CefrLevel.a1), [
        'Unter „Themen“ stehen dann die Themen für A1.',
        kept,
      ]);
    });

    test('A1 to A2', () {
      expect(_german(CefrLevel.a1, CefrLevel.a2), [
        'Die englischen Zeilen unter dem Deutschen verschwinden.',
        'Unter „Themen“ stehen dann die Themen für A2.',
        'Nico spricht etwas schneller.',
        'Nico korrigiert öfter.',
        kept,
      ]);
    });

    test('A2 to B1: the course ends, and that comes first', () {
      expect(_german(CefrLevel.a2, CefrLevel.b1), [
        'Den Kurs gibt es bisher nur bis A2. „Heute“, „Grammatik“ und der '
            'Stufen-Check fallen weg.',
        'Unter „Themen“ stehen dann die Themen für B1.',
        'Nico erklärt mehr auf Deutsch.',
        kept,
      ]);
    });

    test('B1 to B2', () {
      expect(_german(CefrLevel.b1, CefrLevel.b2), [
        'Unter „Themen“ stehen dann die Themen für B2.',
        'Nico spricht etwas schneller.',
        'Nico korrigiert öfter.',
        'Der Spickzettel im Gespräch ist dann aus.',
        kept,
      ]);
    });

    test('B2 to C1+', () {
      expect(_german(CefrLevel.b2, CefrLevel.c1), [
        'Unter „Themen“ stehen dann die Themen für C1+.',
        'Nico erklärt mehr auf Deutsch.',
        kept,
      ]);
    });
  });

  test('and one level down, as kindly', () {
    const kept = 'Alles Gelernte bleibt gespeichert. Zurück geht es jederzeit.';
    expect(_german(CefrLevel.a2, CefrLevel.a1), [
      'Unter dem Deutschen steht dann auch Englisch.',
      'Unter „Themen“ stehen dann die Themen für A1.',
      'Nico spricht langsamer.',
      'Nico korrigiert seltener.',
      kept,
    ]);
    expect(_german(CefrLevel.b1, CefrLevel.a2), [
      'Dazu kommt der Kurs mit „Heute“ und „Grammatik“.',
      'Unter „Themen“ stehen dann die Themen für A2.',
      'Nico erklärt weniger auf Deutsch.',
      kept,
    ]);
    expect(_german(CefrLevel.b2, CefrLevel.b1), [
      'Unter „Themen“ stehen dann die Themen für B1.',
      'Nico spricht langsamer.',
      'Nico korrigiert seltener.',
      'Der Spickzettel im Gespräch ist dann an.',
      kept,
    ]);
  });

  test('for every pair of levels it is exactly what changes, whatever the '
      'learner chose and however far the course goes', () {
    const choices = <Map<String, Object?>>[
      {},
      {'speaking_pace': 'normal'},
      {'explanation_amount': 'german_only'},
      {'corrections': 'light'},
      {
        'speaking_pace': 'slow',
        'explanation_amount': 'often',
        'corrections': 'thorough',
      },
      // (At B2 and C1 these two have fewer corrections.)
      {
        'learning_styles': ['free_speaking'],
      },
      {
        'learning_styles': ['clear_explanations', 'gentle_corrections'],
      },
    ];
    var compared = 0;
    for (final (from, to) in _pairs) {
      for (final preferences in choices) {
        for (final course in [_upToA2, _upToB1, CourseSwitches.none]) {
          for (final sheet in [null, true, false]) {
            final me = _me(from, preferences);
            final before = _found(me, course, sheet);
            final after = _found(
              LearnerPatch.withChanges(me, [
                {'level': to.wire},
              ])!,
              course,
              sheet,
            );
            final change = _change(
              from,
              to,
              preferences: preferences,
              course: course,
              sheet: sheet,
            );
            final why = '$from to $to, $preferences, ${course.levels}, $sheet';
            // Each thing that moved has its line, and nothing else has one.
            expect(
              {for (final effect in change.effects) _speaksOf[effect]!.$1},
              {
                for (final MapEntry(:key, :value) in before.entries)
                  if (after[key] != value) key,
              },
              reason: why,
            );
            for (final effect in change.effects) {
              final (what, way) = _speaksOf[effect]!;
              final moved = (after[what]! - before[what]!).sign;
              expect(way == 0 ? moved.abs() : moved, way == 0 ? 1 : way);
            }
            expect(change.effects.toSet().length, change.effects.length);
            compared++;
          }
        }
      }
    }
    expect(compared, 30 * 7 * 3 * 3);
  });

  test('at most four, and always that nothing is lost', () {
    for (final (from, to) in _pairs) {
      final lines = LevelWords.lines(_change(from, to), 'Nico');
      expect(lines.length, inInclusiveRange(2, 5), reason: '$from to $to');
      expect(lines.last, LevelWords.kept);
    }
    // From one end to the other six things change: these four weigh most.
    expect(_change(CefrLevel.a1, CefrLevel.b2).said, [
      LevelEffect.courseEnds,
      LevelEffect.englishGoes,
      LevelEffect.topics,
      LevelEffect.faster,
    ]);
  });

  test('where the course ends is not written anywhere: with B1 in it, its '
      'line is gone from A2 to B1 and says B1 from there', () {
    expect(
      _change(CefrLevel.a2, CefrLevel.b1, course: _upToB1).effects,
      isNot(contains(LevelEffect.courseEnds)),
    );
    final [course, ...] = LevelWords.lines(
      _change(CefrLevel.b1, CefrLevel.b2, course: _upToB1),
      'Nico',
    );
    expect(course.de, startsWith('Den Kurs gibt es bisher nur bis B1. '));
    expect(course.en, startsWith('So far the course ends at B1. '));
    // Below its first level nobody is told that it only goes up to A2.
    final [below, ...] = LevelWords.lines(
      _change(
        CefrLevel.a1,
        CefrLevel.a0,
        course: const CourseSwitches(levels: {'A1', 'A2'}),
      ),
      'Nico',
    );
    expect(below.de, startsWith('„Heute“, „Grammatik“'));
  });

  test('the tutor in it is theirs, and the buttons say which level', () {
    final change = _change(CefrLevel.b2, CefrLevel.c1);
    expect(LevelWords.title(change).de, 'Von B2 zu C1+');
    expect(LevelWords.title(change).en, 'From B2 to C1+');
    expect(LevelWords.switchTo(change.to).de, 'Zu C1+ wechseln');
    expect(LevelWords.stayAt(change.from).de, 'Bei B2 bleiben');
    expect(
      LevelWords.lines(change, 'Emma').map((line) => line.de),
      contains('Emma erklärt mehr auf Deutsch.'),
    );
  });

  test('neither du nor Sie, no test, no mistake, no number', () {
    final unwanted = RegExp(
      r'\b(du|dich|dir|dein\w*|Sie|Ihnen|Ihr\w*|Test|Fehler|test|mistakes?)\b'
      r'|%|!',
      caseSensitive: true,
    );
    for (final (from, to) in _pairs) {
      final change = _change(from, to);
      for (final both in [
        LevelWords.title(change),
        LevelWords.switchTo(to),
        LevelWords.stayAt(from),
        ...LevelWords.lines(change, 'Nico'),
      ]) {
        expect(both.de, isNot(contains(unwanted)), reason: both.de);
        expect(both.en, isNot(contains(unwanted)), reason: both.en);
      }
    }
  });
}
