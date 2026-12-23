import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';

void main() {
  final profile = LearnerProfile(
    cefrLevel: CefrLevel.c1,
    goals: [LearningGoal.exam, LearningGoal.dailyLife],
    learningStyles: [LearningStyle.gentleCorrections],
  );

  test('the chips say what onboarding asks for, in its order', () {
    expect(
      [for (final l in CefrLevel.values) l.label],
      [
        'A0 · Ganz neu',
        'A1 · Grundlagen',
        'A2 · Einfache Sätze',
        'B1 · Alltag & Gespräche',
        'B2 · Fließend & sicher',
        'C1+ · Fortgeschritten',
      ],
    );
    expect(
      [for (final g in LearningGoal.values) g.label],
      [
        'Leben & Alltag',
        'Beruf & Karriere',
        'Prüfung (DTZ / Goethe / telc)',
        'Reisen',
        'Einfach aus Neugier',
      ],
    );
    expect(
      [for (final s in LearningStyle.values) s.label],
      [
        'Frei sprechen',
        'Alltagssituationen',
        'Sanfte Korrekturen',
        'Klare Erklärungen',
        'Wortschatz im Kontext',
      ],
    );
  });

  test('as the backend keeps it: A0 as A0, C1+ as C1', () {
    expect(CefrLevel.a0.wire, 'A0');
    expect(CefrLevel.c1.wire, 'C1');
    expect(profile.toJson(), {
      'cefrLevel': 'C1',
      'goals': ['exam', 'daily_life'],
      'learningStyles': ['gentle_corrections'],
    });
  });

  test('the PATCH /v1/me body saves it and marks onboarding done', () {
    expect(profile.toPatch(), {
      'level': 'C1',
      'goals': ['exam', 'daily_life'],
      'preferences': {
        'learning_styles': ['gentle_corrections'],
      },
      'onboarded': true,
    });
  });

  test('only the level ("Nur kurz mein Niveau"): the patch leaves goals and '
      'styles alone', () {
    final profile = LearnerProfile(
      cefrLevel: CefrLevel.a0,
      goals: const [],
      learningStyles: const [],
    );
    expect(profile.toPatch(), {'level': 'A0', 'onboarded': true});
    expect(profile.toJson(), {
      'cefrLevel': 'A0',
      'goals': <String>[],
      'learningStyles': <String>[],
    });
  });

  test('the native language, the exam and its day: saved if they gave them, '
      'the level with the exam that names one', () {
    LearnerProfile with_(TargetExam? exam, DateTime? day) => LearnerProfile(
      cefrLevel: CefrLevel.a2,
      goals: const [LearningGoal.exam],
      learningStyles: const [],
      nativeLanguage: 'uk',
      exam: exam,
      examDate: day,
    );
    final telc = with_(TargetExam.telcB1, DateTime(2027, 2, 5));
    expect(telc.toPatch(), {
      'level': 'A2',
      'goals': ['exam'],
      'native_language': 'uk',
      'exam': 'telc',
      'target_level': 'B1',
      'target_date': '2027-02-05',
      'onboarded': true,
    });
    // The DTZ names no level, and takes back one an earlier exam left.
    final dtz = with_(TargetExam.dtz, null).toPatch();
    expect(dtz, containsPair('exam', 'dtz'));
    expect(dtz, containsPair('target_level', null));
    expect(dtz, isNot(contains('target_date')));
    final unsure = with_(null, null).toPatch();
    expect(unsure, isNot(contains('exam')));
    expect(unsure, isNot(contains('target_level')));
    expect(telc, isNot(with_(TargetExam.telcB1, DateTime(2027, 2, 6))));
  });

  test('the order picked is kept, and the profile can\'t change after', () {
    final goals = [LearningGoal.travel, LearningGoal.work];
    final p = LearnerProfile(
      cefrLevel: CefrLevel.a2,
      goals: goals,
      learningStyles: const [],
    );
    goals.add(LearningGoal.exam);
    expect(p.goals, [LearningGoal.travel, LearningGoal.work]);
    expect(() => p.goals.add(LearningGoal.exam), throwsUnsupportedError);
    expect(
      p,
      LearnerProfile(
        cefrLevel: CefrLevel.a2,
        goals: [LearningGoal.travel, LearningGoal.work],
        learningStyles: const [],
      ),
    );
    expect(
      p,
      isNot(
        LearnerProfile(
          cefrLevel: CefrLevel.a2,
          goals: [LearningGoal.work, LearningGoal.travel],
          learningStyles: const [],
        ),
      ),
    );
  });

  test('levels come back from the backend\'s wire values', () {
    for (final level in CefrLevel.values) {
      expect(CefrLevel.fromWire(level.wire), level);
    }
    expect(CefrLevel.fromWire('C1+'), isNull);
    expect(CefrLevel.fromWire(null), isNull);
  });
}
