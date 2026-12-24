import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/course/allowance.dart';
import 'package:german_tutor_mobile/course/personal_order.dart';
import 'package:german_tutor_mobile/course/today.dart';
import 'package:german_tutor_mobile/data/course_state_repository.dart';
import 'package:german_tutor_mobile/grammar/grammar.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/notebook/notebook_models.dart';
import 'package:german_tutor_mobile/review/review_session.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';
import 'package:german_tutor_mobile/widgets/hub/hub_card.dart';
import 'package:german_tutor_mobile/widgets/hub/hub_entries.dart';
import 'package:german_tutor_mobile/widgets/hub/today_card.dart';

/// The day the course's tests are on.
final testNow = DateTime(2026, 12, 17, 14);

/// Today's plan by the app's rules over [units] (course order), with
/// whatever else a test says is there (the course's phase 4; until then the
/// plan was the next station alone).
TodayPlan planOver(
  List<Topic> units, {
  CourseLearner learner = const CourseLearner(),
  CefrLevel? level,
  ReviewPlan review = ReviewPlan.empty,
  LiveAllowance? allowance,
  bool offline = false,
  List<PracticePattern> patterns = const [],
  GrammarSet? grammar,
  Map<String, KeptCard> cards = const {},
  Map<String, PracticeDay> days = const {},
  DateTime? now,
  List<TodayPlace> offers = const [],
}) => const RulesToday().planFor(
  TodayFacts(
    units: units,
    order: PersonalOrder(learner, now: now ?? testNow),
    level: level,
    review: review,
    allowance: allowance,
    offline: offline,
    patterns: patterns,
    grammar: grammar,
    cards: cards,
    days: days,
    offers: offers,
  ),
);

/// The unit a plan's first thing is about; null: none.
String? unitOf(TodayPlan plan) => switch (plan.next) {
  TodayStation(:final topic) || TodayAgain(:final topic) => topic.id,
  TodaySprechzeit(:final offer) => offer.topic.id,
  _ => null,
};

/// The menu's card of the place [id] (Heute has a card of its own kind
/// since the course's phase 4).
Finder menuCard(String id) => id == HubEntry.todayId
    ? find.byType(TodayCard)
    : find.byWidgetPredicate((w) => w is HubCard && w.entry.id == id);
