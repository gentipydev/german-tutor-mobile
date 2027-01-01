import '../data/course_state_repository.dart' show PracticeDay;

/// How often a learner's live minutes come back: every Monday, or, from a
/// backend from before the week (2026-12-22), every day.
enum MinutesPeriod { day, week }

/// A learner's live minutes (the course, phase 3), as the backend says them
/// (`GET /v1/bootstrap` → `allowance`, `GET /v1/me/allowance`): whether their
/// calls are limited, how much of the week is left, and how long a Sprechzeit
/// and a free conversation last at their level. Known before the learner
/// taps, so a Sprechzeit card can say calmly that the minutes are used up.
class LiveAllowance {
  const LiveAllowance({
    required this.limited,
    required this.period,
    required this.totalSeconds,
    required this.leftSeconds,
    required this.minCallSeconds,
    required this.missionSeconds,
    required this.freeSeconds,
    required this.startsAt,
    required this.renewsAt,
    required this.todaySeconds,
    this.today,
  });

  /// From the backend's JSON; null for anything it can't read.
  static LiveAllowance? fromJson(Object? json) {
    if (json is! Map) return null;
    int? n(String key) => switch (json[key]) {
      final num v => v.toInt(),
      _ => null,
    };
    DateTime? at(String key) => DateTime.tryParse('${json[key]}')?.toUtc();
    final limited = json['limited'];
    final left = n('left_seconds'), least = n('min_call_seconds');
    final mission = n('mission_seconds'), free = n('free_seconds');
    if (limited is! bool ||
        left == null ||
        least == null ||
        mission == null ||
        free == null) {
      return null;
    }
    LiveAllowance minutes(
      MinutesPeriod period, {
      required int total,
      required DateTime starts,
      required DateTime renews,
      required int spoken,
      String? today,
    }) => LiveAllowance(
      limited: limited,
      period: period,
      totalSeconds: total,
      leftSeconds: left,
      minCallSeconds: least,
      missionSeconds: mission,
      freeSeconds: free,
      startsAt: starts,
      renewsAt: renews,
      todaySeconds: spoken,
      today: today,
    );
    if (json['period'] == 'week') {
      final total = n('period_seconds'), spoken = n('today_seconds');
      final starts = at('period_starts_at'), renews = at('renews_at');
      final today = json['today'];
      if (total != null &&
          spoken != null &&
          starts != null &&
          renews != null &&
          today is String) {
        return minutes(
          MinutesPeriod.week,
          total: total,
          starts: starts,
          renews: renews,
          spoken: spoken,
          today: today,
        );
      }
    }
    // A backend from before the week counts the day.
    final total = n('daily_seconds'), spoken = n('used_seconds');
    final renews = at('resets_at');
    if (total == null || spoken == null || renews == null) return null;
    return minutes(
      MinutesPeriod.day,
      total: total,
      starts: renews.subtract(const Duration(days: 1)),
      renews: renews,
      spoken: spoken,
    );
  }

  final bool limited;
  final MinutesPeriod period;

  /// All of the period's seconds, and what is left of them.
  final int totalSeconds, leftSeconds;

  /// No call starts with less than this left.
  final int minCallSeconds;

  /// A unit's Sprechzeit at their level, and a free conversation's longest.
  final int missionSeconds, freeSeconds;

  /// When the minutes last came back and when they come back next (Monday,
  /// midnight in their timezone).
  final DateTime startsAt, renewsAt;

  /// The live seconds of [today] ("2026-12-22", the learner's date as the
  /// backend counts; null: the day that ends at [renewsAt]).
  final int todaySeconds;
  final String? today;

  bool _renewedBy(DateTime now) => !now.toUtc().isBefore(renewsAt);

  /// What is left at [now]: everything again once the minutes are back (the
  /// phone may not have asked since).
  int leftAt(DateTime now) => _renewedBy(now) ? totalSeconds : leftSeconds;

  /// Whether a call may start at [now]: always without limits.
  bool canStartAt(DateTime now) => !limited || leftAt(now) >= minCallSeconds;

  /// A Sprechzeit's length in whole minutes, as its card says it ("4 Min."):
  /// what is left when that is less (and enough to start one).
  int missionMinutesAt(DateTime now) {
    final left = leftAt(now);
    final seconds = limited && canStartAt(now) && left < missionSeconds
        ? left
        : missionSeconds;
    return (seconds / 60).round().clamp(1, 60);
  }

  /// All of the period's minutes, whole ones (10).
  int get totalMinutes => (totalSeconds / 60).round();

  /// What is left at [now] in whole minutes, as the headline counts them
  /// (6 while 6 min 40 s are left; 1 while less than a minute is, but
  /// enough to start a call; 0 once none can start).
  int minutesLeftAt(DateTime now) {
    if (!canStartAt(now)) return 0;
    return (leftAt(now) ~/ 60).clamp(1, totalMinutes < 1 ? 1 : totalMinutes);
  }

  /// Whether the minutes are used up at [now]: a call can't start.
  bool usedUpAt(DateTime now) => limited && !canStartAt(now);

  /// Whether none of the minutes is used yet at [now].
  bool freshAt(DateTime now) => leftAt(now) >= totalSeconds;

  /// The day the minutes a learner has at [now] came, as the days are kept.
  String cameOn(DateTime now) =>
      PracticeDay.nameOf(_renewedBy(now) ? renewsAt : startsAt);

  /// The live seconds of [now]'s day, for the daily goal; 0 when what the
  /// phone has is from another day.
  int liveOn(DateTime now) => switch (today) {
    final day? => day == PracticeDay.nameOf(now) ? todaySeconds : 0,
    null => _renewedBy(now) ? 0 : todaySeconds,
  };

  /// The line a Sprechzeit card says when the minutes are used up, and the
  /// orb's answer to a tap then: they are a gift that comes back.
  String get usedUpLine => MinutesWords.usedUp(period);
  String get usedUpLineEn => MinutesWords.usedUpEn(period);
}

/// The words of the learner's minutes as the tutor page offers them
/// (2026-12-18, "deine 10 Minuten"): a gift of the tutor's, owned by the
/// learner and new every week; never a quota, never a price.
abstract final class MinutesWords {
  /// "deine Minuten mit Emma", under the number.
  static String title(int minutes, String tutor) =>
      minutes == 1 ? 'deine Minute mit $tutor' : 'deine Minuten mit $tutor';
  static String titleEn(int minutes, String tutor) =>
      minutes == 1 ? 'your minute with $tutor' : 'your minutes with $tutor';

  /// Under it while none is used.
  static String fresh(MinutesPeriod period) => switch (period) {
    MinutesPeriod.day => 'jeden Tag neu',
    MinutesPeriod.week => 'jede Woche neu',
  };
  static String freshEn(MinutesPeriod period) => switch (period) {
    MinutesPeriod.day => 'new every day',
    MinutesPeriod.week => 'new every week',
  };

  /// Under it once some are used: when they are [total] again.
  static String partly(MinutesPeriod period, int total) => switch (period) {
    MinutesPeriod.day => 'für heute · morgen wieder $total',
    MinutesPeriod.week => 'diese Woche · ab Montag wieder $total',
  };
  static String partlyEn(MinutesPeriod period, int total) => switch (period) {
    MinutesPeriod.day => 'for today · $total again tomorrow',
    // (Short: it shares a narrow phone's line with [titleEn].)
    MinutesPeriod.week => '$total again on Monday',
  };

  /// Under it once they're used up.
  static String back(MinutesPeriod period) => switch (period) {
    MinutesPeriod.day => 'morgen wieder da',
    MinutesPeriod.week => 'am Montag wieder da',
  };
  static String backEn(MinutesPeriod period) => switch (period) {
    MinutesPeriod.day => 'back tomorrow',
    MinutesPeriod.week => 'back on Monday',
  };

  /// The same as a sentence of its own ([LiveAllowance.usedUpLine]).
  static String usedUp(MinutesPeriod period) => switch (period) {
    MinutesPeriod.day =>
      'Für heute sind deine Minuten verbraucht. Morgen sind sie wieder da.',
    MinutesPeriod.week =>
      'Für diese Woche sind deine Minuten verbraucht. '
          'Am Montag sind sie wieder da.',
  };
  static String usedUpEn(MinutesPeriod period) => switch (period) {
    MinutesPeriod.day => "Today's minutes are used. They're back tomorrow.",
    MinutesPeriod.week =>
      "This week's minutes are used. They're back on Monday.",
  };

  /// The used-up headline's chip, and what it says once it's on.
  static const remind = 'Erinnere mich';
  static const remindEn = 'Remind me';
  static String reminding(MinutesPeriod period, String tutor, DateTime at) =>
      switch (period) {
        MinutesPeriod.day => '$tutor erinnert dich morgen um ${clock(at)}',
        MinutesPeriod.week =>
          '$tutor erinnert dich am ${_weekday(at).$1} um ${clock(at)}',
      };
  static String remindingEn(MinutesPeriod period, String tutor, DateTime at) =>
      switch (period) {
        MinutesPeriod.day => '$tutor will remind you tomorrow at ${clock(at)}',
        MinutesPeriod.week =>
          '$tutor will remind you on ${_weekday(at).$2} at ${clock(at)}',
      };

  /// The reminder's weekday: Monday, unless the week ends at another hour
  /// here than the backend thinks (it hasn't been told the timezone yet).
  static (String, String) _weekday(DateTime at) => const [
    ('Montag', 'Monday'),
    ('Dienstag', 'Tuesday'),
    ('Mittwoch', 'Wednesday'),
    ('Donnerstag', 'Thursday'),
    ('Freitag', 'Friday'),
    ('Samstag', 'Saturday'),
    ('Sonntag', 'Sunday'),
  ][at.toLocal().weekday - 1];

  /// When the reminder comes, as the settings say it.
  static String remindWhen(MinutesPeriod period) => switch (period) {
    MinutesPeriod.day => 'Am nächsten Tag, wenn sie wieder da sind',
    MinutesPeriod.week => 'Am Montag, wenn sie wieder da sind',
  };
  static String remindWhenEn(MinutesPeriod period) => switch (period) {
    MinutesPeriod.day => 'The next day, when they are back',
    MinutesPeriod.week => 'On Monday, when they are back',
  };

  /// "Erinnere mich" tapped, but the phone may not notify.
  static const remindOff = 'Mitteilungen sind aus';
  static const remindOffHow =
      'Du kannst sie in den Einstellungen deines Telefons erlauben.';
  static const remindOffHowEn = 'You can allow them in your phone settings.';

  /// The reminder itself: from the tutor, when the minutes are back.
  static String backBody(int total) =>
      'Deine $total Minuten sind wieder da. Lass uns sprechen!';
  static String backBodyEn(int total) =>
      "Your $total minutes are back. Let's talk!";

  /// "19:00", as the reminder's time is said.
  static String clock(DateTime at) {
    final local = at.toLocal();
    return '${local.hour.toString().padLeft(2, '0')}:'
        '${local.minute.toString().padLeft(2, '0')}';
  }
}

/// What one of the learner's calls was and how it went
/// (`GET /v1/me/calls/{id}`), for the recap card after a Sprechzeit.
class CallRecord {
  const CallRecord({
    required this.id,
    required this.mode,
    this.topicId,
    this.endReason,
    this.mission,
    this.recapDe,
    this.recapEn,
  });

  static CallRecord? fromJson(Object? json) {
    if (json is! Map || json['id'] is! String) return null;
    String? s(String key) => switch (json[key]) {
      final String v when v.trim().isNotEmpty => v,
      _ => null,
    };
    return CallRecord(
      id: json['id'] as String,
      mode: s('mode') ?? 'free',
      topicId: s('topic_id'),
      endReason: s('end_reason'),
      mission: MissionResult.fromJson(json['mission']),
      recapDe: s('recap_de'),
      recapEn: s('recap_en'),
    );
  }

  final String id, mode;
  final String? topicId;

  /// Null while it runs (or until the backend has written its end).
  final String? endReason;
  final MissionResult? mission;

  /// The conversation's recap, once the review has written it.
  final String? recapDe, recapEn;

  bool get ended => endReason != null;
}

/// How a unit's Sprechzeit went: which of its three phrases the learner
/// used, their turns, and whether it counts as done.
class MissionResult {
  const MissionResult({
    required this.used,
    this.usedAt = const [],
    required this.turns,
    required this.seconds,
    required this.done,
    this.round,
  });

  /// Null too for a call that has only begun: the backend writes at once what it
  /// is, and how it went when it is over.
  static MissionResult? fromJson(Object? json) {
    if (json is! Map) return null;
    final used = json['used'];
    if (used is! List) return null;
    return MissionResult(
      used: [
        for (final u in used)
          if (u is String) u,
      ],
      usedAt: [
        for (final u in used)
          if (u is int) u,
      ],
      turns: (json['turns'] as num?)?.toInt() ?? 0,
      seconds: (json['seconds'] as num?)?.toInt() ?? 0,
      done: json['done'] == true,
      round: (json['round'] as num?)?.toInt(),
    );
  }

  final List<String> used;

  /// The same after a feature's own conversation, whose words the backend
  /// doesn't keep: their places among [CallRequest.phrases], from 0.
  final List<int> usedAt;
  final int turns, seconds;
  final bool done;

  /// Which of its rounds a rehearsal was; null: it has none.
  final int? round;

  /// What worked, in words; [phrases] are those of the call.
  List<String> worked(List<({String de, String en})> phrases) => [
    ...used,
    for (final at in usedAt)
      if (at >= 0 && at < phrases.length) phrases[at].de,
  ];
}
