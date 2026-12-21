import 'package:flutter/foundation.dart';

/// What the app knows of the grammar rules beyond their cards (the content
/// set `grammar.path`, 2026-12-21): which rule each exercise of a unit tests,
/// so that what the learner gets right or wrong there counts for the rule.
///
/// Kept on the phone like the cards; without it (an older backend, offline the
/// first time) a unit's exercises count for the unit alone, as before.
@immutable
class GrammarPath {
  const GrammarPath({this.version = '', this.exercises = const {}});

  /// The set as the backend serves it (`GET /v1/content/path`); anything in it
  /// this app can't read is passed over.
  factory GrammarPath.fromJson(Map<String, dynamic> json) => GrammarPath(
    version: '${json['version'] ?? ''}',
    exercises: {
      if (json['exercises'] case final Map<dynamic, dynamic> rules)
        for (final MapEntry(:key, :value) in rules.entries)
          if (key is String && value is String) key: value,
    },
  );

  static const none = GrammarPath();

  /// The one the app has now (tests set their own).
  static GrammarPath current = none;

  final String version;

  /// The rule each unit exercise tests, by its piece's id
  /// ("baecker.gap.2": "conjugation.ending").
  final Map<String, String> exercises;

  /// The rule the exercise [piece] tests; null: none, or not known.
  String? ruleOf(String? piece) => piece == null ? null : exercises[piece];
}
