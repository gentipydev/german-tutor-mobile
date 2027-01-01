import 'package:flutter/foundation.dart';

import '../topics/topic_models.dart' show TopicLevel;

/// One rule's place on the path: where it is learnt first, the unit it goes
/// with, and the rules it needs.
@immutable
class PathStep {
  const PathStep({
    required this.pattern,
    required this.level,
    required this.unit,
    this.station = false,
    this.needs = const [],
    this.core = false,
  });

  /// Null for a step this app can't read (it is passed over).
  static PathStep? maybe(Object? json) {
    if (json is! Map) return null;
    final pattern = json['pattern'], own = json['unit'], after = json['after'];
    final level = TopicLevel.fromWire(json['level']);
    final unit = own ?? after;
    if (pattern is! String || level == null || unit is! String) return null;
    return PathStep(
      pattern: pattern,
      level: level,
      unit: unit,
      station: own != null,
      needs: [
        if (json['needs'] case final List<dynamic> needs)
          ...needs.whereType<String>(),
      ],
      core: json['core'] == true,
    );
  }

  /// The brain's pattern key ("case.accusative").
  final String pattern;
  final TopicLevel level;

  /// The topic it goes with: it is that unit's Grammatik ([station]), or a
  /// step of its own after the unit.
  final String unit;
  final bool station;

  /// The rules that come before it because it builds on them.
  final List<String> needs;

  /// Nobody leaves the level without it: the level's check asks it.
  final bool core;
}

/// What the app knows of the grammar rules beyond their cards (the content
/// set `grammar.path`, 2026-12-21): the path through the course's rules
/// ([steps], in the order they are learnt), and which rule each exercise of a
/// unit tests ([exercises]), so that what the learner gets right or wrong
/// there counts for the rule.
///
/// Kept on the phone like the cards; without it (an older backend, offline the
/// first time) the cards keep their own order, a unit's Grammatik is the one
/// its topic names, and its exercises count for the unit alone, as before.
@immutable
class GrammarPath {
  GrammarPath({
    this.version = '',
    this.steps = const [],
    this.exercises = const {},
  }) : _place = {for (final (i, s) in steps.indexed) s.pattern: i},
       _station = {
         for (final s in steps)
           if (s.station) s.unit: s.pattern,
       };

  /// The set as the backend serves it (`GET /v1/content/path`); anything in it
  /// this app can't read is passed over.
  factory GrammarPath.fromJson(Map<String, dynamic> json) => GrammarPath(
    version: '${json['version'] ?? ''}',
    steps: [
      if (json['steps'] case final List<dynamic> steps)
        for (final s in steps) ?PathStep.maybe(s),
    ],
    exercises: {
      if (json['exercises'] case final Map<dynamic, dynamic> rules)
        for (final MapEntry(:key, :value) in rules.entries)
          if (key is String && value is String) key: value,
    },
  );

  static final none = GrammarPath();

  /// The one the app has now (tests set their own).
  static GrammarPath current = none;

  final String version;
  final List<PathStep> steps;

  /// The rule each unit exercise tests, by its piece's id
  /// ("baecker.gap.2": "conjugation.ending").
  final Map<String, String> exercises;

  final Map<String, int> _place;
  final Map<String, String> _station;

  bool get isEmpty => steps.isEmpty;

  /// Whether a learner at [level] finds the rules in its order: up to A2 on any
  /// path, after that on one that goes so far.
  bool reaches(TopicLevel level) =>
      !isEmpty &&
      (level.index <= TopicLevel.a2.index ||
          steps.any((step) => step.level.index >= level.index));

  /// [pattern]'s step; null: it has no place on the path.
  PathStep? operator [](String? pattern) => switch (_place[pattern]) {
    final at? => steps[at],
    null => null,
  };

  /// Its place, to sort by: a rule that isn't on the path comes after all that
  /// are.
  int placeOf(String pattern) => _place[pattern] ?? steps.length;

  /// The rules of [level] its check asks, in the path's order.
  List<PathStep> coreOf(TopicLevel level) => [
    for (final step in steps)
      if (step.core && step.level == level) step,
  ];

  /// The rule that is the Grammatik of the unit [topic]; null: not said.
  String? grammarOf(String? topic) => _station[topic];

  /// The rule the exercise [piece] tests; null: none, or not known.
  String? ruleOf(String? piece) => piece == null ? null : exercises[piece];
}
