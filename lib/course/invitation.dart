import 'minutes_reminder.dart';

/// One friendly invitation after a long break, because people who pause do
/// come back. It is set anew each time the learner is in the app or talks, so
/// it only ever comes four weeks after that, once; if they don't come, nothing
/// more does. The phone isn't asked for its permission for it: without one it
/// doesn't come.
class Invitation {
  const Invitation({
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

  /// The learner is here at [now].
  Future<void> here(DateTime now) async {
    if (!on()) return;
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
      body: help() ? '$text\n$textEn' : text,
    );
  }
}
