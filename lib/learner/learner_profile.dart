import 'package:flutter/foundation.dart';

/// The learner's German, as onboarding's first question offers it ("Auf
/// welchem Niveau bist du gerade in Deutsch?"): [code] and [description] are
/// the chip ("A0 · Ganz neu"), [wire] the level the backend keeps.
///
/// A0 isn't a CEFR level: it's a complete beginner, whom the tutor teaches
/// differently from A1. C1+ is kept as C1.
enum CefrLevel {
  a0('A0', 'Ganz neu'),
  a1('A1', 'Grundlagen'),
  a2('A2', 'Einfache Sätze'),
  b1('B1', 'Alltag & Gespräche'),
  b2('B2', 'Fließend & sicher'),
  c1('C1+', 'Fortgeschritten', wire: 'C1');

  const CefrLevel(this.code, this.description, {String? wire})
    : wire = wire ?? code;

  final String code;
  final String description;
  final String wire;

  String get label => '$code · $description';

  /// The level the backend keeps as [wire] ("A0" … "C1"); null for anything
  /// else.
  static CefrLevel? fromWire(Object? wire) {
    for (final level in values) {
      if (level.wire == wire) return level;
    }
    return null;
  }
}

/// What the learner wants German for (onboarding's second question,
/// "Wofür möchtest du Deutsch vor allem nutzen?"): [label] on the chip,
/// [english] under it for a beginner, [wire] the backend's goal.
enum LearningGoal {
  dailyLife('daily_life', 'Leben & Alltag', 'Life & everyday'),
  work('work', 'Beruf & Karriere', 'Work & career'),
  exam('exam', 'Prüfung (DTZ / Goethe / telc)', 'Exam (DTZ / Goethe / telc)'),
  travel('travel', 'Reisen', 'Travel'),
  curiosity('curiosity', 'Einfach aus Neugier', 'Just out of curiosity');

  const LearningGoal(this.wire, this.label, this.english);

  final String wire;
  final String label;

  /// [label] in English.
  final String english;
}

/// Which exam the learner prepares for (onboarding asks those with the goal
/// [LearningGoal.exam], and the settings): [label] on the chip, [english]
/// for a beginner, [wire] the backend's exam, [level] the one it's taken at,
/// where the choice says so.
enum TargetExam {
  /// The Deutsch-Test für Zuwanderer, at the end of the integration course.
  /// It covers A2 and B1 in one, so it has no [level].
  dtz('dtz', 'DTZ', 'DTZ (integration course)'),
  telcB1('telc', 'telc B1', 'telc B1', level: 'B1'),
  goetheB1('goethe', 'Goethe B1', 'Goethe B1', level: 'B1'),
  other('other', 'Eine andere', 'Another one');

  const TargetExam(this.wire, this.label, this.english, {this.level});

  final String wire, label, english;
  final String? level;

  /// The fields of `PATCH /v1/me` that save [wire] (null: no exam). The
  /// level goes with the exam, so another exam doesn't keep the last one's.
  static Map<String, Object?> patch(Object? wire) => {
    'exam': wire,
    'target_level': byWire(wire)?.level,
  };

  /// The exam's day as the backend keeps it: "2027-02-15".
  static String wireDay(DateTime day) =>
      '${'${day.year}'.padLeft(4, '0')}-'
      '${'${day.month}'.padLeft(2, '0')}-'
      '${'${day.day}'.padLeft(2, '0')}';

  static TargetExam? byWire(Object? wire) {
    for (final exam in values) {
      if (exam.wire == wire) return exam;
    }
    return null;
  }
}

/// How the learner likes to learn (onboarding's third question, "Wie lernst
/// du am liebsten?"): [label] on the chip, [english] under it for a
/// beginner, [wire] the backend's style.
enum LearningStyle {
  freeSpeaking('free_speaking', 'Frei sprechen', 'Speaking freely'),
  everydaySituations(
    'everyday_situations',
    'Alltagssituationen',
    'Everyday situations',
  ),
  gentleCorrections(
    'gentle_corrections',
    'Sanfte Korrekturen',
    'Gentle corrections',
  ),
  clearExplanations(
    'clear_explanations',
    'Klare Erklärungen',
    'Clear explanations',
  ),
  vocabInContext(
    'vocab_in_context',
    'Wortschatz im Kontext',
    'Words in context',
  );

  const LearningStyle(this.wire, this.label, this.english);

  final String wire;
  final String label;

  /// [label] in English.
  final String english;
}

/// What onboarding learnt about the learner, which sets up their live
/// sessions: the backend keeps it ([toPatch], `PATCH /v1/me`) and builds
/// the tutor's prompt from it when a session starts.
@immutable
class LearnerProfile {
  LearnerProfile({
    required this.cefrLevel,
    required List<LearningGoal> goals,
    required List<LearningStyle> learningStyles,
    this.nativeLanguage,
    this.exam,
    this.examDate,
  }) : goals = List.unmodifiable(goals),
       learningStyles = List.unmodifiable(learningStyles);

  final CefrLevel cefrLevel;

  /// In the order they were picked: the first is the main one.
  final List<LearningGoal> goals;

  /// In the order they were picked.
  final List<LearningStyle> learningStyles;

  /// Their native language (ISO 639); null if they weren't asked, or it
  /// isn't one of those offered.
  final String? nativeLanguage;

  /// The exam they prepare for, and its day; null if they weren't asked or
  /// don't know yet.
  final TargetExam? exam;
  final DateTime? examDate;

  /// The profile on its own, e.g. for a log: `cefrLevel`, `goals`,
  /// `learningStyles` and, if they gave them, `nativeLanguage`, `exam` and
  /// `examDate`, in the backend's values.
  Map<String, Object> toJson() => {
    'cefrLevel': cefrLevel.wire,
    'goals': [for (final goal in goals) goal.wire],
    'learningStyles': [for (final style in learningStyles) style.wire],
    'nativeLanguage': ?nativeLanguage,
    'exam': ?exam?.wire,
    if (examDate case final day?) 'examDate': TargetExam.wireDay(day),
  };

  /// The body of `PATCH /v1/me` that saves it and marks onboarding done.
  ///
  /// Only what was asked: a learner who gave just their level ("Nur kurz
  /// mein Niveau") has no goals or styles, and the patch leaves out both,
  /// so it never clears what an earlier onboarding saved. (Asked, each
  /// takes at least one answer.) The same goes for the native language, the
  /// exam and its day: one they don't know is left out.
  Map<String, Object?> toPatch() => {
    'level': cefrLevel.wire,
    if (goals.isNotEmpty) 'goals': [for (final goal in goals) goal.wire],
    if (learningStyles.isNotEmpty)
      'preferences': {
        'learning_styles': [for (final style in learningStyles) style.wire],
      },
    'native_language': ?nativeLanguage,
    if (exam case final exam?) ...TargetExam.patch(exam.wire),
    if (examDate case final day?) 'target_date': TargetExam.wireDay(day),
    'onboarded': true,
  };

  @override
  bool operator ==(Object other) =>
      other is LearnerProfile &&
      other.cefrLevel == cefrLevel &&
      listEquals(other.goals, goals) &&
      listEquals(other.learningStyles, learningStyles) &&
      other.nativeLanguage == nativeLanguage &&
      other.exam == exam &&
      other.examDate == examDate;

  @override
  int get hashCode => Object.hash(
    cefrLevel,
    Object.hashAll(goals),
    Object.hashAll(learningStyles),
    nativeLanguage,
    exam,
    examDate,
  );

  @override
  String toString() => 'LearnerProfile(${toJson()})';
}
