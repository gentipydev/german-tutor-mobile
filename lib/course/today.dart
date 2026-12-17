import '../topics/topic_models.dart';
import 'station.dart';

/// What Heute offers a learner now: one thing to do next.
///
/// Phase 1 of the course knows one kind, the next station of the next unit
/// ([TodayStation]); the review, a Sprechzeit and a grammar card join it in
/// later phases, each as one more kind.
sealed class TodayItem {
  const TodayItem();
}

/// The next station of the unit to do next.
class TodayStation extends TodayItem {
  const TodayStation({required this.topic, required this.station});

  final Topic topic;
  final Station station;
}

/// Every unit of the learner's level is finished.
class TodayAllDone extends TodayItem {
  const TodayAllDone();
}

/// Today's plan: what comes first ([next]); null while nothing is known yet
/// (the topics aren't on the phone).
class TodayPlan {
  const TodayPlan(this.next);

  final TodayItem? next;

  static const unknown = TodayPlan(null);

  /// What the Heute card says, in German (never addressing the learner
  /// with du or Sie, as the tutor page doesn't), and in English for A0–A1.
  ({String de, String en}) get line => switch (next) {
    TodayStation(:final topic, :final station) => (
      de: '${topic.titleDe} · ${station.label}',
      en:
          '${topic.titleEn.isEmpty ? topic.titleDe : topic.titleEn} · '
          '${station.labelEn}',
    ),
    TodayAllDone() => (
      de: 'Alle Themen dieser Stufe sind fertig.',
      en: 'Every topic of this level is done.',
    ),
    null => (de: 'Weiter im Kurs.', en: 'On with the course.'),
  };

  /// The topic Heute leads to; null: the Themen page itself.
  String? get topicId => switch (next) {
    TodayStation(:final topic) => topic.id,
    _ => null,
  };
}

/// What a learner sees today, by rules on the phone (no model, no network):
/// one seam, with the rules of the day behind it.
abstract interface class TodaySource {
  /// The plan for a learner whose level has these [units], in course order.
  TodayPlan planFor(List<Topic> units);
}

/// Phase 1's rules: the next station of the first unit not finished.
class NextStationToday implements TodaySource {
  const NextStationToday();

  @override
  TodayPlan planFor(List<Topic> units) {
    if (units.isEmpty) return TodayPlan.unknown;
    for (final unit in units) {
      if (unit.next case final station?) {
        return TodayPlan(TodayStation(topic: unit, station: station));
      }
    }
    return const TodayPlan(TodayAllDone());
  }
}
