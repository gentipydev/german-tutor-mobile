import 'dart:async';

import 'package:flutter/foundation.dart';

import '../data/course_state_repository.dart';
import '../grammar/grammar.dart';
import '../grammar/next_rule.dart';
import '../grammar/rule_practice.dart';
import '../learner/learner_profile.dart';
import '../notebook/notebook_models.dart';
import '../places/place.dart';
import '../review/review_session.dart';
import '../topics/topic_models.dart';
import 'allowance.dart';
import 'level_check.dart';
import 'local_marks.dart';
import 'personal_order.dart';
import 'sprechzeit.dart';
import 'station.dart';

/// Something Heute offers a learner now. What it says avoids du and Sie, as
/// the tutor page does; its English is for A0–A1.
@immutable
sealed class TodayItem {
  const TodayItem();

  ({String de, String en}) get line;
}

/// The next station of the unit to do next.
class TodayStation extends TodayItem {
  const TodayStation({required this.topic, required this.station});

  final Topic topic;
  final Station station;

  @override
  ({String de, String en}) get line => (
    de: '${topic.titleDe} · ${station.label}',
    en: '${_english(topic)} · ${station.labelEn}',
  );
}

/// The review: cards due today, or a few new ones.
class TodayReview extends TodayItem {
  const TodayReview(this.plan);

  final ReviewPlan plan;

  @override
  ({String de, String en}) get line => (
    de: 'Wiederholen · ${plan.minutes} Min.',
    en: 'Review · ${plan.minutes} min',
  );
}

/// A finished unit's Sprechzeit, with minutes left.
class TodaySprechzeit extends TodayItem {
  const TodaySprechzeit(this.offer);

  final SprechzeitOffer offer;

  @override
  ({String de, String en}) get line => (de: offer.line, en: offer.lineEn);
}

/// A grammar card: of a pattern that came up in the last conversations, or
/// (at grammar's turn) one that doesn't go well in practice, else the next
/// rule to learn.
class TodayGrammar extends TodayItem {
  const TodayGrammar(this.card);

  final GrammarCard card;

  @override
  ({String de, String en}) get line =>
      (de: 'Grammatik · ${card.titleDe}', en: 'Grammar · ${card.titleDe}');
}

/// The level's check: to take, or passed with the next level waiting.
class TodayLevelCheck extends TodayItem {
  const TodayLevelCheck(this.level, {required this.passed});

  final CefrLevel level;
  final bool passed;

  @override
  ({String de, String en}) get line {
    final next = LevelCheck.after(level);
    return passed && next != null
        ? (de: 'Weiter mit ${next.code}', en: 'On to ${next.code}')
        : (de: 'Stufen-Check ${level.code}', en: 'Level check ${level.code}');
  }
}

/// What a feature's own page suggests for today: the page [place] opens at the
/// offer's item.
class TodayPlace extends TodayItem {
  const TodayPlace(this.place, this.offer);

  /// The place's name (`Place.id`).
  final String place;
  final TodayOffer offer;

  @override
  ({String de, String en}) get line => offer.line;
}

/// Every unit is finished: one of them once more, the learner's own sort of
/// topic first.
class TodayAgain extends TodayItem {
  const TodayAgain(this.topic);

  final Topic topic;

  @override
  ({String de, String en}) get line => (
    de: 'Noch einmal: ${topic.titleDe}',
    en: 'Once more: ${_english(topic)}',
  );
}

String _english(Topic topic) =>
    topic.titleEn.isEmpty ? topic.titleDe : topic.titleEn;

/// Today's plan: what comes first, then what else there is ([items], at most
/// [TodayPlan.most]); empty while nothing is known yet. The Heute card shows
/// one of them, its [suggestion] (2026-12-18); the rest have homes of their
/// own (Themen, the notebook's Üben, the tutor's page for a Sprechzeit).
@immutable
class TodayPlan {
  const TodayPlan(this.items);

  final List<TodayItem> items;

  static const unknown = TodayPlan([]);
  static const most = 3;

  TodayItem? get next => items.firstOrNull;

  /// The plan's first, in words; with nothing planned, [onward].
  ({String de, String en}) get line => next?.line ?? onward;

  /// With nothing to suggest: on with the course (Themen).
  static const onward = (de: 'Weiter im Kurs.', en: 'On with the course.');

  /// What the Heute card suggests (2026-12-18): the plan's first item that
  /// isn't a Sprechzeit. A call never starts from that card: the Sprechzeit
  /// is offered on the tutor's own page, under the orb. Null: nothing.
  TodayItem? get suggestion =>
      items.where((item) => item is! TodaySprechzeit).firstOrNull;

  /// The suggestion in words; with none, [onward].
  ({String de, String en}) get suggestionLine => suggestion?.line ?? onward;
}

/// What today's rules look at: all of it on the phone.
@immutable
class TodayFacts {
  const TodayFacts({
    required this.units,
    required this.order,
    this.level,
    this.review = ReviewPlan.empty,
    this.allowance,
    this.offline = false,
    this.patterns = const [],
    this.grammar,
    this.cards = const {},
    this.days = const {},
    this.offers = const [],
  });

  /// The level's units, in course order.
  final List<Topic> units;
  final PersonalOrder order;
  final CefrLevel? level;
  final ReviewPlan review;

  /// The live minutes left; null while they aren't known.
  final LiveAllowance? allowance;

  /// The backend couldn't be reached last time: nothing live is offered.
  final bool offline;

  /// The patterns the brain is practising with them (Üben).
  final List<PracticePattern> patterns;

  /// The grammar cards on the phone.
  final GrammarSet? grammar;

  /// The learner's cards (the marks of the grammar cards and the check).
  final Map<String, KeptCard> cards;

  /// Their days of practice, by day ("2026-12-17").
  final Map<String, PracticeDay> days;

  /// What the features' own pages suggest, in the menu's order.
  final List<TodayPlace> offers;

  DateTime get now => order.now;
}

/// What a learner sees today, by rules on the phone (no model, no network):
/// one seam, with the rules of the day behind it.
abstract interface class TodaySource {
  TodayPlan planFor(TodayFacts facts);
}

/// The rules (3.9), in this order, each only when it is there:
/// 1. the review, when cards are due;
/// 2. a grammar card, when it is grammar's turn ([grammarsTurn], since
///    2026-12-21, A0 to A2);
/// 3. the next station of the next unit of the level's core; with the core
///    finished, the Stufen-Check, or the next level once it is passed, and
///    then the next station of a unit beyond it ("Mehr Themen", 2026-12-28);
/// 4. a finished unit's Sprechzeit, with minutes left and a connection;
/// 5. the grammar card of a pattern the last conversations brought up
///    ([recent]), until it has been practised since;
/// 6. new cards to review, when none are due;
/// 7. with nothing else left, a unit once more.
///
/// A feature's own page says where its suggestion stands ([TodayTurn]): before
/// all of these, after 2, or before 7.
class RulesToday implements TodaySource {
  const RulesToday();

  /// How long ago a pattern may have come up.
  static const recent = Duration(days: 14);

  /// So much practice of something else today, in seconds, and grammar's turn
  /// has come.
  static const warm = 120;

  @override
  TodayPlan planFor(TodayFacts facts) {
    final units = facts.units;
    List<TodayItem> offers(TodayTurn turn) => [
      for (final item in facts.offers)
        if (item.offer.turn == turn) item,
    ];
    if (units.isEmpty) return TodayPlan(offers(TodayTurn.first));
    final turn = grammarsTurn(facts)
        ? _grammar(facts) ?? _troubled(facts) ?? _nextRule(facts)
        : null;
    final station = _station(units.where(LevelCheck.isCore));
    final items = <TodayItem>[
      ...offers(TodayTurn.first),
      if (facts.review.due > 0) TodayReview(facts.review),
      ?turn,
      ...offers(TodayTurn.turn),
      ?station,
      ?_check(facts),
      if (station == null) ?_station(units),
      ?_sprechzeit(facts),
      if (turn == null) ?_grammar(facts),
      if (facts.review.due == 0 && facts.review.fresh > 0)
        TodayReview(facts.review),
      ...offers(TodayTurn.last),
    ];
    if (items.isEmpty) {
      if (facts.order.unitAfterLevel(units) case final again?) {
        items.add(TodayAgain(again));
      }
    }
    return TodayPlan(List.unmodifiable(items.take(TodayPlan.most)));
  }

  /// Whether it is grammar's turn. The units and the level's check always
  /// have something next, so grammar behind them was never the one thing Heute
  /// suggests. It has one turn on every day of practice: once something else
  /// was done today ([warm]), or first of all when a day of practice has gone
  /// by without it. A round done today was its turn.
  static bool grammarsTurn(TodayFacts facts) {
    final level = facts.level;
    if (level == null || level.index > CefrLevel.a2.index) return false;
    final today = TodayProgress.dayOf(facts.now);
    final last = _lastRound(facts.cards);
    if (last == today) return false;
    if ((facts.days[today]?.total ?? 0) >= warm) return true;
    return facts.days.entries.any(
      (day) =>
          day.value.total >= TodayProgress.least &&
          day.key.compareTo(today) < 0 &&
          (last == null || day.key.compareTo(last) > 0),
    );
  }

  /// The day of the learner's last round on a grammar card; null: none yet.
  static String? _lastRound(Map<String, KeptCard> cards) {
    final of = CourseStateRepository.grammarKey('');
    DateTime? last;
    for (final key in cards.keys) {
      if (!key.startsWith(of)) continue;
      final at = CourseStateRepository.marksIn(
        cards,
        key.substring(of.length),
      ).finishedAt;
      if (at != null && (last == null || at.isAfter(last))) last = at;
    }
    return last == null ? null : TodayProgress.dayOf(last);
  }

  /// The learner's rules, by the path and what they have practised.
  static NextRule? _rules(TodayFacts facts) {
    final grammar = facts.grammar;
    if (grammar == null || grammar.isEmpty) return null;
    Map<String, dynamic>? state(String key) => facts.cards[key]?.state;
    return NextRule(
      cards: grammar,
      level: TopicLevel.ofLearner(facts.level),
      practised: (rule) =>
          CourseStateRepository.marksIn(facts.cards, rule).practised,
      practice: (rule) =>
          RulePractice.fromState(state(CourseStateRepository.ruleKey(rule))),
    );
  }

  /// A rule that doesn't go well in practice: in a unit, on its card, in the
  /// review. The tutor hears nothing of a beginner's rules, nor of those it
  /// doesn't listen for ("sein und haben", the question words): practice is
  /// all that says they need another round.
  static TodayItem? _troubled(TodayFacts facts) =>
      switch (_rules(facts)?.troubled) {
        final card? => TodayGrammar(card),
        null => null,
      };

  /// The next rule to learn, by the path.
  static TodayItem? _nextRule(TodayFacts facts) =>
      switch (_rules(facts)?.next) {
        final card? => TodayGrammar(card),
        null => null,
      };

  static TodayItem? _station(Iterable<Topic> units) {
    for (final unit in units) {
      if (unit.next case final station?) {
        return TodayStation(topic: unit, station: station);
      }
    }
    return null;
  }

  static TodayItem? _check(TodayFacts facts) {
    final level = facts.level;
    if (level == null) return null;
    final standing = LevelCheck.standing(
      level: level,
      units: facts.units,
      cards: facts.cards,
      order: facts.order,
    );
    switch (standing) {
      case CheckStanding.closed:
        return null;
      case CheckStanding.open:
        return TodayLevelCheck(level, passed: false);
      case CheckStanding.passed:
        return TodayLevelCheck(level, passed: true);
      case CheckStanding.tried:
        // Another day: the units come first until then.
        final at = facts.cards[LevelCheck.keyOf(level)]!.at.toLocal();
        final now = facts.now.toLocal();
        final today =
            at.year == now.year && at.month == now.month && at.day == now.day;
        return today ? null : TodayLevelCheck(level, passed: false);
    }
  }

  static TodayItem? _sprechzeit(TodayFacts facts) {
    if (facts.offline) return null;
    final offer = SprechzeitOffer.next(facts.units, facts.allowance, facts.now);
    return offer == null ? null : TodaySprechzeit(offer);
  }

  static TodayItem? _grammar(TodayFacts facts) {
    final grammar = facts.grammar;
    if (grammar == null || grammar.isEmpty) return null;
    final slipping = [
      for (final p in facts.patterns)
        if (p.status == PatternStatus.active &&
            grammar.has(p.key) &&
            facts.now.difference(p.lastSeenAt) <= recent &&
            !_practisedSince(facts, p))
          (key: p.key, lastSeen: p.lastSeenAt, occurrences: p.occurrences),
    ];
    final key = facts.order.grammarFor(slipping);
    if (key == null) return null;
    // (Where to begin: a rule it needs that slips too, in conversations or in
    // practice.)
    final keys = {for (final p in slipping) p.key};
    final rules = _rules(facts)!;
    return TodayGrammar(
      rules.groundOf(
        grammar[key]!,
        weak: (rule) => keys.contains(rule) || rules.practice(rule).trouble,
      ),
    );
  }

  /// Whether the learner has been through a round of [pattern]'s card since
  /// it last came up.
  static bool _practisedSince(TodayFacts facts, PracticePattern pattern) =>
      CourseStateRepository.marksIn(
        facts.cards,
        pattern.key,
      ).finishedAt?.isAfter(pattern.lastSeenAt) ??
      false;
}

/// How today is going: the daily goal's ring, and the days in a row.
@immutable
class TodayProgress {
  const TodayProgress({required this.share, required this.streak});

  static const none = TodayProgress(share: 0, streak: 0);

  /// How much of the daily goal is done (0–1).
  final double share;

  /// Days in a row with some practice, today included once it has any. A day
  /// missed just starts it again; nothing is said about it.
  final int streak;

  bool get reached => share >= 1;

  /// A day counts from this much practice.
  static const least = 60;

  /// The calendar day of [at], as the days are kept ("2026-12-17").
  static String dayOf(DateTime at) => PracticeDay.nameOf(at);

  /// From the [days] kept, and what was spoken live today ([liveToday], the
  /// allowance's seconds of today).
  factory TodayProgress.of(
    Map<String, PracticeDay> days, {
    required int goalMinutes,
    required DateTime now,
    int liveToday = 0,
  }) {
    final today = (days[dayOf(now)] ?? const PracticeDay()).merge(
      PracticeDay(live: liveToday),
    );
    final local = now.toLocal();
    bool counts(int back) => back == 0
        ? today.total >= least
        : (days[dayOf(DateTime(local.year, local.month, local.day - back, 12))]
                      ?.total ??
                  0) >=
              least;
    var streak = 0;
    for (var back = counts(0) ? 0 : 1; counts(back); back++) {
      streak++;
    }
    return TodayProgress(
      share: goalMinutes <= 0
          ? 0
          : (today.total / (goalMinutes * 60)).clamp(0, 1).toDouble(),
      streak: streak,
    );
  }

  /// The days in a row, in words; null while there is nothing to say.
  ({String de, String en})? get streakLine => streak < 2
      ? null
      : (de: '$streak Tage in Folge', en: '$streak days in a row');

  @override
  bool operator ==(Object other) =>
      other is TodayProgress && other.share == share && other.streak == streak;

  @override
  int get hashCode => Object.hash(share, streak);
}

/// What the Heute card shows: the plan, and how today is going.
@immutable
class TodayView {
  const TodayView(
    this.plan, {
    this.progress = TodayProgress.none,
    this.day,
    this.seen,
  });

  final TodayPlan plan;
  final TodayProgress progress;

  /// Today, as the days are kept ("2026-12-18"); null: not known.
  final String? day;

  /// What the card has shown before; null: nothing remembered.
  final TodaySeen? seen;

  /// The daily goal is reached, and the card hasn't shown it so today.
  bool get goalMomentDue =>
      progress.reached && !(seen?.goalShownOn(day) ?? false);

  /// The same, remembering in [seen].
  TodayView seenBy(TodaySeen seen) =>
      TodayView(plan, progress: progress, day: day, seen: seen);
}

/// What the Heute card has shown (2026-12-18): in this run of the app, its
/// ring's share and its suggestion as it last showed them, so that back in
/// the menu the ring fills on from there and a new suggestion rises in where
/// the old one was; and, kept on the phone by day ([marks]), the day it last
/// showed the daily goal reached, so that moment plays once a day.
class TodaySeen {
  TodaySeen({this.marks});

  /// Where the phone keeps the goal's day; null: this run alone.
  final LocalMarks? marks;

  /// The ring's share, as last shown; null: not shown yet in this run.
  double? share;

  /// The suggestion, as last shown.
  ({String de, String en})? line;

  /// The goal's day, as this run knows it (the phone may not have it yet).
  String? _goalDay;

  /// Whether the goal was shown reached on [day] (null: a day not known,
  /// remembered for this run alone).
  bool goalShownOn(String? day) {
    final key = day ?? '';
    return _goalDay == key || (day != null && marks?.goalDay == day);
  }

  /// The goal was shown reached on [day]: kept on the phone.
  void goalShown(String? day) {
    _goalDay = day ?? '';
    if (day != null) unawaited(marks?.markGoalDay(day));
  }
}
