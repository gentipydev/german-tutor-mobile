/// What the app may tell the learner while it is closed, the most important
/// first, each with its notification's id. (The ids are never used twice.)
/// [asked]: the learner asked for it, and a page has told them the time.
enum Notice {
  /// The call agreed with the tutor.
  agreedCall(1019, asked: true),

  /// Tomorrow is the appointment; tomorrow is the phone call about a letter (both
  /// can be). The page of it says when this comes, and can switch it off.
  appointmentTomorrow(1024, asked: true),
  letterCallTomorrow(1025, asked: true),

  /// How was the appointment?
  appointment(1020),

  /// A trial ends, a year renews.
  trialEnds(1022),

  /// The live minutes are back ("Nico erinnert dich am Montag um 14:20").
  minutesBack(1018, asked: true),

  /// The Sunday page.
  sunday(1021),

  /// One invitation after a long break.
  invitation(1023);

  const Notice(this.id, {this.asked = false});

  final int id;
  final bool asked;

  static Notice? of(int? id) =>
      values.where((notice) => notice.id == id).firstOrNull;
}

/// The one rule for all of them: what the learner asked for ([Notice.asked])
/// comes when they were told it would. The app by itself sends at most one a
/// day, none on a day that has one of those, and only between [earliest] and
/// [latest] o'clock.
///
/// When two want the same day, the more important one ([Notice]'s order) has
/// it, and the other comes the next day that is free. Two exceptions: what the
/// Sunday page says is old on Monday, so it doesn't come at all; and what has
/// to be known in time ([Notice.trialEnds]) comes a day earlier if it can.
abstract final class NoticeRule {
  static const earliest = 8;
  static const latest = 20;

  /// How far a notification may be moved.
  static const _daysOn = 7;

  /// [at], held between [earliest] and [latest]; after that the next morning.
  static DateTime held(DateTime at) {
    final here = at.toLocal();
    if (here.hour >= latest) {
      return DateTime(here.year, here.month, here.day + 1, earliest);
    }
    return here.hour < earliest
        ? DateTime(here.year, here.month, here.day, earliest)
        : here;
  }

  /// When each of [wishes] comes; one that isn't in it doesn't. [shown]: what
  /// has come today already, so that today is taken.
  static Map<Notice, DateTime> plan(
    Map<Notice, DateTime> wishes, {
    required DateTime now,
    bool shown = false,
  }) {
    final plan = {
      for (final MapEntry(key: notice, value: at) in wishes.entries)
        if (notice.asked) notice: at.toLocal(),
    };
    final taken = {
      if (shown) _day(now.toLocal()),
      for (final at in plan.values) _day(at),
    };
    for (final notice in Notice.values) {
      final wish = wishes[notice];
      if (wish == null || notice.asked) continue;
      final at = _free(notice, held(wish), taken, now);
      if (at == null) continue;
      plan[notice] = at;
      taken.add(_day(at));
    }
    return plan;
  }

  /// May [notice] come on the day of [at], beside what is [planned]?
  static bool mayCome(
    Notice notice,
    DateTime at,
    Map<Notice, DateTime> planned, {
    required DateTime now,
    bool shown = false,
  }) {
    final comes = plan(
      {...planned, notice: at},
      now: now,
      shown: shown,
    )[notice];
    return comes != null && _day(comes) == _day(at.toLocal());
  }

  static DateTime? _free(
    Notice notice,
    DateTime at,
    Set<DateTime> taken,
    DateTime now,
  ) {
    DateTime on(int days) =>
        DateTime(at.year, at.month, at.day + days, at.hour, at.minute);
    bool free(DateTime day) => !taken.contains(_day(day));
    if (free(at)) return at;
    if (notice == Notice.sunday) return null;
    if (notice == Notice.trialEnds && free(on(-1)) && on(-1).isAfter(now)) {
      return on(-1);
    }
    for (var days = 1; days <= _daysOn; days++) {
      if (free(on(days))) return on(days);
    }
    return null;
  }

  static DateTime _day(DateTime at) => DateTime(at.year, at.month, at.day);
}
