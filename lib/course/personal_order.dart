import 'package:flutter/foundation.dart';

import '../learner/learner_profile.dart';
import '../review/review_cards.dart';
import '../topics/topic_models.dart';

/// Who the learner is, as the course's rules need it: their level, goals
/// and interests, their exam date, their daily goal, and how the placement
/// check went. Read leniently from the phone's copy of `/v1/me`.
@immutable
class CourseLearner {
  const CourseLearner({
    this.level,
    this.goals = const {},
    this.interests = const {},
    this.examDate,
    this.dailyGoal,
    this.placement,
  });

  factory CourseLearner.fromMe(Map<String, dynamic>? me) {
    if (me == null) return const CourseLearner();
    final goals = <String>{
      for (final g in me['goals'] as List? ?? const []) '$g',
      if (me['exam'] != null) 'exam',
    };
    final prefs = me['preferences'];
    final placement = prefs is Map ? prefs['placement'] : null;
    return CourseLearner(
      level: CefrLevel.fromWire(me['level']),
      goals: goals,
      interests: {for (final t in me['topics'] as List? ?? const []) '$t'},
      examDate: DateTime.tryParse('${me['target_date']}'),
      dailyGoal: (me['daily_goal_minutes'] as num?)?.toInt(),
      placement: placement is Map && placement['status'] == 'done'
          ? CefrLevel.fromWire(placement['estimate'])
          : null,
    );
  }

  final CefrLevel? level;
  final Set<String> goals, interests;

  /// When their exam or target is (a goal with a date).
  final DateTime? examDate;

  /// Minutes a day; null: no fixed goal (the course takes 10).
  final int? dailyGoal;

  /// The placement check's estimate, when they took it to the end.
  final CefrLevel? placement;

  int get goalMinutes => dailyGoal ?? 10;
}

/// The order where a choice exists (3.9), by the learner's goals,
/// interests, exam date and placement outcome: which review cards first,
/// which grammar card to suggest, which unit once a level's are all done, how
/// many new cards, when the level check is offered. Units themselves stay in
/// course order.
class PersonalOrder {
  const PersonalOrder(this.learner, {required this.now});

  final CourseLearner learner;
  final DateTime now;

  /// Each unit's place in a learner's life: the goals and interests
  /// (settings' wires) it serves.
  static const affinities = <String, Set<String>>{
    'hallo': {'daily_life', 'curiosity'},
    'cafe': {'food_and_cooking', 'travel', 'daily_life'},
    'woher': {'travel', 'curiosity'},
    'zahlen': {'daily_life'},
    'deutschkurs': {'exam', 'curiosity'},
    'uhrzeit': {'daily_life', 'travel'},
    'wetter': {'nature', 'travel'},
    'adresse': {'food_and_cooking', 'daily_life'},
    'baecker': {'food_and_cooking', 'daily_life'},
    'supermarkt': {'food_and_cooking', 'daily_life'},
    'wochenende': {'sport', 'film_and_tv', 'music', 'nature'},
    'familie': {'family', 'daily_life'},
    'restaurant': {'food_and_cooking', 'travel'},
    'weg': {'travel', 'daily_life'},
    'hotel': {'travel', 'work'},
    'mein_tag': {'daily_life', 'work'},
    'arzt': {'health', 'relocation'},
    'bahnhof': {'travel', 'work'},
    'wohnung': {'relocation', 'daily_life'},
    'telefon': {'work', 'technology'},
    'kleidung': {'fashion', 'daily_life'},
    'reparatur': {'relocation', 'daily_life'},
    'urlaub': {'travel', 'nature'},
    'einladung': {'family', 'daily_life'},
    'wohnen': {'relocation', 'daily_life'},
  };

  /// Whether an exam (or a target with a date) is close: within 8 weeks.
  bool get examSoon {
    final date = learner.examDate;
    if (date == null) return false;
    final left = date.difference(now).inDays;
    return left >= 0 && left <= 56;
  }

  /// How many of [topic]'s affinities the learner named.
  int affinity(String? topic) {
    final mine = {...learner.goals, ...learner.interests};
    return (affinities[topic] ?? const {}).intersection(mine).length;
  }

  /// A review card's place among those due the same day (lower first): with
  /// an exam close, the learner's own patterns and the rules first
  /// (accuracy); otherwise the units they care about most first.
  int reviewRank(ReviewItem item) {
    var rank = 0;
    if (examSoon) {
      rank += switch (item.source) {
        ReviewSource.mistake || ReviewSource.rule => 0,
        ReviewSource.unit || ReviewSource.notebook => 20,
      };
    }
    rank -= affinity(item.topicId);
    return rank;
  }

  /// New cards in one session: fewer for a learner the placement check put
  /// below the level they chose (the course goes gently there).
  int get newPerSession {
    final placed = learner.placement, level = learner.level;
    if (placed != null && level != null && placed.index < level.index) return 4;
    return 6;
  }

  /// Cards in one session: 2–3 minutes, sized by the daily goal.
  int get sessionSize => switch (learner.goalMinutes) {
    <= 10 => 12,
    <= 15 => 15,
    _ => 18,
  };

  /// The grammar card to suggest: the pattern the brain marks as being
  /// practised that it saw last (with an exam close, the one seen most);
  /// null: none to suggest.
  String? grammarFor(
    List<({String key, DateTime lastSeen, int occurrences})> active, {
    Set<String> cards = const {},
  }) {
    final mine = [
      for (final p in active)
        if (cards.isEmpty || cards.contains(p.key)) p,
    ];
    if (mine.isEmpty) return null;
    mine.sort(
      (a, b) => examSoon
          ? b.occurrences.compareTo(a.occurrences)
          : b.lastSeen.compareTo(a.lastSeen),
    );
    return mine.first.key;
  }

  /// Which of a finished level's units to suggest next (for a Sprechzeit or
  /// another go): the one the learner cares about most, then one whose
  /// Sprechzeit isn't done, then the lowest best score; course order last.
  Topic? unitAfterLevel(List<Topic> units) {
    if (units.isEmpty) return null;
    final ranked = [...units];
    double share(Topic t) => switch (t.progress) {
      final p? when p.bestTotal > 0 => p.bestCorrect / p.bestTotal,
      _ => 0,
    };
    ranked.sort((a, b) {
      final byAffinity = affinity(b.id).compareTo(affinity(a.id));
      if (byAffinity != 0) return byAffinity;
      final bySpeaking = (a.sprechzeitDone ? 1 : 0).compareTo(
        b.sprechzeitDone ? 1 : 0,
      );
      if (bySpeaking != 0) return bySpeaking;
      final byScore = share(a).compareTo(share(b));
      if (byScore != 0) return byScore;
      return units.indexOf(a).compareTo(units.indexOf(b));
    });
    return ranked.first;
  }

  /// How many of the level's core [units] (`LevelCheck.coreUnits`) come before
  /// its check is offered: all four, or three for a learner the placement check
  /// put above the level they chose.
  int checkAfter(int units) {
    final placed = learner.placement, level = learner.level;
    if (placed != null && level != null && placed.index > level.index) {
      return units - 1;
    }
    return units;
  }
}
