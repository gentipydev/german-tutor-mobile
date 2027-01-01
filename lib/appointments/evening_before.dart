/// When the reminder of an appointment comes, or of the day somebody wants to
/// phone about a letter: at 18:00 on the evening before, by the phone's own clock.
/// (Nothing but Dart here, so that a test can run it under any time zone.)
abstract final class EveningBefore {
  static const hour = 18;

  /// Null: that evening has begun already, and no reminder comes.
  static DateTime? of(DateTime at, {required DateTime now}) {
    final day = at.toLocal();
    // (The local constructor keeps the time of day in the nights the clocks
    // change; a day is not always 24 hours.)
    final evening = DateTime(day.year, day.month, day.day - 1, hour);
    return evening.isAfter(now) ? evening : null;
  }
}
