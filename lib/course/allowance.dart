/// A learner's live minutes (the course, phase 3), as the backend says them
/// (`GET /v1/bootstrap` → `allowance`, `GET /v1/me/allowance`): whether their
/// calls are limited, how much of today is left, and how long a Sprechzeit
/// and a free conversation last at their level. Known before the learner
/// taps, so a Sprechzeit card can say calmly that the day is used up.
class LiveAllowance {
  const LiveAllowance({
    required this.limited,
    required this.dailySeconds,
    required this.usedSeconds,
    required this.leftSeconds,
    required this.minCallSeconds,
    required this.missionSeconds,
    required this.freeSeconds,
    required this.resetsAt,
  });

  /// From the backend's JSON; null for anything it can't read.
  static LiveAllowance? fromJson(Object? json) {
    if (json is! Map) return null;
    int? n(String key) => switch (json[key]) {
      final num v => v.toInt(),
      _ => null,
    };
    final limited = json['limited'];
    final resets = DateTime.tryParse('${json['resets_at']}');
    final daily = n('daily_seconds'), used = n('used_seconds');
    final left = n('left_seconds'), least = n('min_call_seconds');
    final mission = n('mission_seconds'), free = n('free_seconds');
    if (limited is! bool ||
        resets == null ||
        daily == null ||
        used == null ||
        left == null ||
        least == null ||
        mission == null ||
        free == null) {
      return null;
    }
    return LiveAllowance(
      limited: limited,
      dailySeconds: daily,
      usedSeconds: used,
      leftSeconds: left,
      minCallSeconds: least,
      missionSeconds: mission,
      freeSeconds: free,
      resetsAt: resets.toUtc(),
    );
  }

  final bool limited;
  final int dailySeconds, usedSeconds, leftSeconds, minCallSeconds;

  /// A unit's Sprechzeit at their level, and a free conversation's longest.
  final int missionSeconds, freeSeconds;

  /// When the day's minutes start again (midnight in their timezone).
  final DateTime resetsAt;

  /// What is left at [now]: the whole day again once it has turned (the
  /// phone may not have asked since).
  int leftAt(DateTime now) =>
      !now.toUtc().isBefore(resetsAt) ? dailySeconds : leftSeconds;

  /// Whether a call may start at [now]: always without limits.
  bool canStartAt(DateTime now) => !limited || leftAt(now) >= minCallSeconds;

  /// A Sprechzeit's length in whole minutes, as its card says it ("4 Min."):
  /// what is left today when that is less (and enough to start one).
  int missionMinutesAt(DateTime now) {
    final left = leftAt(now);
    final seconds = limited && canStartAt(now) && left < missionSeconds
        ? left
        : missionSeconds;
    return (seconds / 60).round().clamp(1, 60);
  }

  /// The day's minutes in whole minutes (10): the arcs around the orb.
  int get dailyMinutes => (dailySeconds / 60).round();

  /// What is left at [now] in whole minutes, as the headline counts them
  /// (6 while 6 min 40 s are left; 1 while less than a minute is, but
  /// enough to start a call; 0 once none can start).
  int minutesLeftAt(DateTime now) {
    if (!canStartAt(now)) return 0;
    return (leftAt(now) ~/ 60).clamp(1, dailyMinutes < 1 ? 1 : dailyMinutes);
  }

  /// Whether the day's minutes are used up at [now]: a call can't start.
  bool usedUpAt(DateTime now) => limited && !canStartAt(now);

  /// Whether none of today's minutes is used yet at [now].
  bool freshAt(DateTime now) => leftAt(now) >= dailySeconds;

  Map<String, Object?> toJson() => {
    'limited': limited,
    'daily_seconds': dailySeconds,
    'used_seconds': usedSeconds,
    'left_seconds': leftSeconds,
    'min_call_seconds': minCallSeconds,
    'mission_seconds': missionSeconds,
    'free_seconds': freeSeconds,
    'resets_at': resetsAt.toIso8601String(),
  };

  /// The line a Sprechzeit card says when the day is used up, and the
  /// orb's answer to a tap then: the minutes are a gift that comes back.
  static const usedUp =
      'Für heute sind deine Minuten verbraucht. Morgen sind sie wieder da.';
  static const usedUpEn = "Today's minutes are used. They're back tomorrow.";
}

/// The words of the day's minutes as the tutor page offers them
/// (2026-12-18, "deine 10 Minuten"): a gift of the tutor's, owned by the
/// learner and new every day; never a quota, never a price.
abstract final class MinutesWords {
  /// "deine Minuten mit Emma", under the number.
  static String title(int minutes, String tutor) =>
      minutes == 1 ? 'deine Minute mit $tutor' : 'deine Minuten mit $tutor';
  static String titleEn(int minutes, String tutor) =>
      minutes == 1 ? 'your minute with $tutor' : 'your minutes with $tutor';

  /// Under it while none is used today.
  static const fresh = 'jeden Tag neu';
  static const freshEn = 'new every day';

  /// Under it once some are used: they come back whole tomorrow.
  static String forToday(int daily) => 'für heute · morgen wieder $daily';
  static String forTodayEn(int daily) => 'for today · $daily again tomorrow';

  /// Under it once they're used up.
  static const back = 'morgen wieder da';
  static const backEn = 'back tomorrow';

  /// The used-up headline's chip, and what it says once it's on.
  static const remind = 'Erinnere mich';
  static const remindEn = 'Remind me';
  static String reminding(String tutor, String time) =>
      '$tutor erinnert dich morgen um $time';
  static String remindingEn(String tutor, String time) =>
      '$tutor will remind you tomorrow at $time';

  /// "Erinnere mich" tapped, but the phone may not notify.
  static const remindOff = 'Mitteilungen sind aus';
  static const remindOffHow =
      'Du kannst sie in den Einstellungen deines Telefons erlauben.';
  static const remindOffHowEn = 'You can allow them in your phone settings.';

  /// The reminder itself: from the tutor, when the minutes are back.
  static String backBody(int daily) =>
      'Deine $daily Minuten sind wieder da. Lass uns sprechen!';
  static String backBodyEn(int daily) =>
      "Your $daily minutes are back. Let's talk!";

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
    required this.turns,
    required this.seconds,
    required this.done,
  });

  static MissionResult? fromJson(Object? json) {
    if (json is! Map) return null;
    final used = json['used'];
    return MissionResult(
      used: [
        if (used is List)
          for (final u in used)
            if (u is String) u,
      ],
      turns: (json['turns'] as num?)?.toInt() ?? 0,
      seconds: (json['seconds'] as num?)?.toInt() ?? 0,
      done: json['done'] == true,
    );
  }

  final List<String> used;
  final int turns, seconds;
  final bool done;
}
