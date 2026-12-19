import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import 'allowance.dart';
import 'minutes_marks.dart';

/// When the reminder that the day's minutes are back comes (2026-12-18):
/// the next day, at the time they were used up today, so it meets the
/// learner where their habit is; held between [earliest] and [latest]
/// o'clock, and never before the minutes are back ([backAt]).
abstract final class ReminderTime {
  static const earliest = 8;
  static const latest = 20;

  static DateTime at({required DateTime usedUpAt, required DateTime backAt}) {
    final used = usedUpAt.toLocal();
    // The next calendar day, at the same time of day (DateTime's local
    // constructor keeps the clock time across a change of summer time).
    var at = DateTime(
      used.year,
      used.month,
      used.day + 1,
      used.hour,
      used.minute,
    );
    final from = DateTime(at.year, at.month, at.day, earliest);
    final to = DateTime(at.year, at.month, at.day, latest);
    if (at.isBefore(from)) at = from;
    if (at.isAfter(to)) at = to;
    final back = backAt.toLocal();
    return at.isBefore(back) ? back : at;
  }
}

/// What the reminder needs of the phone: to ask whether it may notify, to
/// set the one reminder, and to take it back.
abstract interface class Reminders {
  /// Asks the system whether the app may notify (its own question, once);
  /// true if it may.
  Future<bool> ask();

  /// Sets the one reminder for [at] (the last one set goes).
  Future<void> set({
    required DateTime at,
    required String title,
    required String body,
  });

  /// Takes the reminder back, if one is set.
  Future<void> cancel();
}

/// [Reminders] as the phone's local notifications: one notification, set
/// at an absolute time (in UTC, so no time zone data is needed), delivered
/// roughly on time (Android's inexact alarms: no exact-alarm permission).
class PhoneReminders implements Reminders {
  PhoneReminders({FlutterLocalNotificationsPlugin? plugin})
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;
  Future<bool>? _ready;

  /// The reminder's id: there is only ever one.
  static const id = 1018;
  static const _channel = AndroidNotificationDetails(
    'minutes_back',
    'Deine Minuten',
    channelDescription: 'Wenn deine Minuten mit deinem Tutor wieder da sind.',
    importance: Importance.defaultImportance,
    priority: Priority.defaultPriority,
  );

  Future<bool> _init() => _ready ??= () async {
    try {
      // (Its answer is no use here: on iOS it is "no" whenever it isn't
      // asked for permission at once, which it isn't: [ask] does that.)
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings(
            '@mipmap/ic_launcher_monochrome',
          ),
          iOS: DarwinInitializationSettings(
            requestAlertPermission: false,
            requestBadgePermission: false,
            requestSoundPermission: false,
          ),
        ),
      );
      return true;
    } catch (e) {
      debugPrint('PhoneReminders: no notifications: $e');
      return false;
    }
  }();

  @override
  Future<bool> ask() async {
    if (!await _init()) return false;
    try {
      final ios = _plugin
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >();
      if (ios != null) {
        return await ios.requestPermissions(alert: true, sound: true) ?? false;
      }
      final android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      if (android != null) {
        return await android.requestNotificationsPermission() ?? false;
      }
    } catch (e) {
      debugPrint('PhoneReminders: asking failed: $e');
    }
    return false;
  }

  @override
  Future<void> set({
    required DateTime at,
    required String title,
    required String body,
  }) async {
    if (!await _init()) return;
    try {
      await _plugin.zonedSchedule(
        id: id,
        scheduledDate: tz.TZDateTime.from(at.toUtc(), tz.UTC),
        notificationDetails: const NotificationDetails(
          android: _channel,
          iOS: DarwinNotificationDetails(),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        title: title,
        body: body,
      );
    } catch (e) {
      debugPrint('PhoneReminders: not set: $e');
    }
  }

  @override
  Future<void> cancel() async {
    if (!await _init()) return;
    try {
      await _plugin.cancel(id: id);
    } catch (e) {
      debugPrint('PhoneReminders: not taken back: $e');
    }
  }
}

/// The same for tests: what was asked, set and taken back.
class MemoryReminders implements Reminders {
  MemoryReminders({this.allowed = true});

  bool allowed;
  int asked = 0;
  ({DateTime at, String title, String body})? pending;

  @override
  Future<bool> ask() async {
    asked++;
    return allowed;
  }

  @override
  Future<void> set({
    required DateTime at,
    required String title,
    required String body,
  }) async => pending = (at: at, title: title, body: body);

  @override
  Future<void> cancel() async => pending = null;
}

/// The reminder as the learner has it (2026-12-18): on or off (asked from
/// the used-up headline's "Erinnere mich", switched in Einstellungen), set
/// for the next day once the minutes are used up, and taken back when a call
/// with minutes to spend starts first. One per learner, on this phone.
class ReminderDesk {
  ReminderDesk({required this.reminders, required this.marks});

  final Reminders reminders;
  final MinutesMarks marks;

  bool get on => marks.reminderOn;

  /// Asks the phone, and turns it on if it may notify; whether it's on.
  Future<bool> turnOn() async {
    if (!await reminders.ask()) return false;
    await marks.setReminderOn(true);
    return true;
  }

  /// Turns it off, and takes back one that is set.
  Future<void> turnOff() async {
    await marks.setReminderOn(false);
    await reminders.cancel();
    await marks.setReminderAt(null);
  }

  /// The day's minutes ([day]) are used up at [now]: with the reminder on,
  /// it is set for the next day (once: a reminder already set for then
  /// stays as it is); when it comes, or null.
  Future<DateTime?> usedUp({
    required LiveAllowance day,
    required DateTime now,
    required String tutor,
    bool help = false,
  }) async {
    if (!marks.reminderOn) return null;
    final kept = marks.reminderAt;
    if (kept != null && kept.isAfter(now) && !kept.isBefore(day.resetsAt)) {
      return kept;
    }
    final at = ReminderTime.at(usedUpAt: now, backAt: day.resetsAt);
    final daily = day.dailyMinutes;
    await reminders.set(
      at: at,
      title: tutor,
      body: help
          ? '${MinutesWords.backBody(daily)}\n${MinutesWords.backBodyEn(daily)}'
          : MinutesWords.backBody(daily),
    );
    await marks.setReminderAt(at);
    return at;
  }

  /// A call with minutes to spend is starting: no reminder is needed.
  Future<void> callStarts() async {
    if (marks.reminderAt == null) return;
    await reminders.cancel();
    await marks.setReminderAt(null);
  }

  /// When the reminder that is set comes, if it is on and still to come.
  DateTime? pendingAt(DateTime now) {
    final at = marks.reminderAt;
    return on && at != null && at.isAfter(now) ? at : null;
  }
}
