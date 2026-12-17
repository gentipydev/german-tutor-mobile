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

  /// "Heute noch 6 Min. Sprechzeit" (what is left today, a quiet line on
  /// the tutor page while no call runs); never during a call.
  String leftLineAt(DateTime now) {
    final minutes = (leftAt(now) / 60).floor();
    return minutes < 1 ? usedUp : 'Heute noch $minutes Min. Sprechzeit';
  }

  /// The same in English, for A0–A1.
  String leftLineEnAt(DateTime now) {
    final minutes = (leftAt(now) / 60).floor();
    return minutes < 1 ? usedUpEn : '$minutes min of speaking time left today';
  }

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

  /// The line a Sprechzeit card says when the day is used up.
  static const usedUp =
      'Für heute ist die Sprechzeit aufgebraucht. '
      "Morgen geht's weiter.";
  static const usedUpEn = "Today's speaking time is used up. More tomorrow.";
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
