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
  exam('exam', 'Prüfung (Goethe / telc)', 'Exam (Goethe / telc)'),
  travel('travel', 'Reisen', 'Travel'),
  curiosity('curiosity', 'Einfach aus Neugier', 'Just out of curiosity');

  const LearningGoal(this.wire, this.label, this.english);

  final String wire;
  final String label;

  /// [label] in English.
  final String english;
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
  }) : goals = List.unmodifiable(goals),
       learningStyles = List.unmodifiable(learningStyles);

  final CefrLevel cefrLevel;

  /// In the order they were picked: the first is the main one.
  final List<LearningGoal> goals;

  /// In the order they were picked.
  final List<LearningStyle> learningStyles;

  /// The profile on its own, e.g. for a log: `cefrLevel`, `goals`,
  /// `learningStyles`, in the backend's values.
  Map<String, Object> toJson() => {
    'cefrLevel': cefrLevel.wire,
    'goals': [for (final goal in goals) goal.wire],
    'learningStyles': [for (final style in learningStyles) style.wire],
  };

  /// The body of `PATCH /v1/me` that saves it and marks onboarding done.
  ///
  /// Only what was asked: a learner who gave just their level ("Nur kurz
  /// mein Niveau") has no goals or styles, and the patch leaves out both,
  /// so it never clears what an earlier onboarding saved. (Asked, each
  /// takes at least one answer.)
  Map<String, Object> toPatch() => {
    'level': cefrLevel.wire,
    if (goals.isNotEmpty) 'goals': [for (final goal in goals) goal.wire],
    if (learningStyles.isNotEmpty)
      'preferences': {
        'learning_styles': [for (final style in learningStyles) style.wire],
      },
    'onboarded': true,
  };

  @override
  bool operator ==(Object other) =>
      other is LearnerProfile &&
      other.cefrLevel == cefrLevel &&
      listEquals(other.goals, goals) &&
      listEquals(other.learningStyles, learningStyles);

  @override
  int get hashCode => Object.hash(
    cefrLevel,
    Object.hashAll(goals),
    Object.hashAll(learningStyles),
  );

  @override
  String toString() => 'LearnerProfile(${toJson()})';
}
