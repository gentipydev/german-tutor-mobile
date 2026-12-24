import 'minutes_reminder.dart';

/// One friendly invitation after a long break, because people who pause do
/// come back. It is set anew each time the learner is in the app or talks, so
/// it only ever comes four weeks after that, once; if they don't come, nothing
/// more does. The phone isn't asked for its permission for it: without one it
/// doesn't come.
class Invitation {
  Invitation({
    required this.reminders,
    required this.on,
    required this.tutor,
    required this.help,
  });

  final Reminders reminders;

  /// Whether the backend has it switched on for this learner.
  final bool Function() on;
  final String Function() tutor;

  /// English under the German (A0–A1).
  final bool Function() help;

  static const after = Duration(days: 28);
  static const text = 'Lust auf ein kurzes Gespräch? Fünf Minuten reichen.';
  static const textEn = 'Fancy a short conversation? Five minutes are enough.';

  /// What was set last in this run, and for whom it reads.
  (DateTime, String)? _set;
  bool _off = false;

  /// The learner is here at [now]. (Set once a day: a page may say so often.)
  Future<void> here(DateTime now) async {
    if (!on()) {
      // Switched off: one that waits from before goes.
      if (_off) return;
      _off = true;
      _set = null;
      return reminders.cancel();
    }
    _off = false;
    final body = help() ? '$text\n$textEn' : text;
    final set = (DateTime(now.year, now.month, now.day), '${tutor()} $body');
    if (set == _set) return;
    _set = set;
    await reminders.set(
      // (Four weeks on at the same time of day, also across summer time.)
      at: DateTime(
        now.year,
        now.month,
        now.day + after.inDays,
        now.hour,
        now.minute,
      ),
      title: tutor(),
      body: body,
    );
  }

  /// The learner signs out: it was theirs.
  Future<void> gone() {
    _set = null;
    return reminders.cancel();
  }
}
