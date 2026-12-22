import 'allowance.dart';
import 'today.dart';

/// What this phone remembers of a learner's minutes (2026-12-18,
/// "deine 10 Minuten"), so each moment of the offer plays once: the tutor
/// gives them in words the first time ([giftHeard]); a new week's minutes
/// light up once ([filledDay]); and whether the learner asked to
/// be told when they're back ([reminderOn]). The learner's own, kept on the
/// phone (wiped with them), never sent.
abstract interface class MinutesMarks {
  /// The tutor has said the gift line to this learner.
  bool get giftHeard;

  /// The day ("2026-12-18") new minutes last lit up; null: never.
  String? get filledDay;

  /// The learner asked for the reminder when the minutes are back.
  bool get reminderOn;

  /// When the reminder that is set comes; null: none is set.
  DateTime? get reminderAt;

  Future<void> markGiftHeard();
  Future<void> markFilled(String day);
  Future<void> setReminderOn(bool on);
  Future<void> setReminderAt(DateTime? at);
}

/// The same for one run of the app (tests, and a phone without its store).
class MemoryMinutesMarks implements MinutesMarks {
  MemoryMinutesMarks({
    this.giftHeard = false,
    this.filledDay,
    this.reminderOn = false,
    this.reminderAt,
  });

  @override
  bool giftHeard;

  @override
  String? filledDay;

  @override
  bool reminderOn;

  @override
  DateTime? reminderAt;

  @override
  Future<void> markGiftHeard() async => giftHeard = true;

  @override
  Future<void> markFilled(String day) async => filledDay = day;

  @override
  Future<void> setReminderOn(bool on) async => reminderOn = on;

  @override
  Future<void> setReminderAt(DateTime? at) async => reminderAt = at;
}

/// The tutor page's memory of the minutes for a learner: the [marks] on the
/// phone, and, in this run, the number as it was last shown ([shown]), so
/// the next page rolls on from there.
class MinutesMemory {
  MinutesMemory(this.marks);

  final MinutesMarks marks;

  /// The minutes left as last shown in this run; null: not shown yet.
  int? shown;

  /// Whether the [minutes] a learner has at [now] have yet to light up:
  /// they came after the last ones that did.
  bool fillDue(LiveAllowance minutes, DateTime now) {
    final filled = marks.filledDay;
    return filled == null || filled.compareTo(minutes.cameOn(now)) < 0;
  }

  /// The minutes there are at [now] have lit up.
  void filledOn(DateTime now) =>
      marks.markFilled(TodayProgress.dayOf(now)).ignore();
}
