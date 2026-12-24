import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import '../appointments/appointments_words.dart';
import 'allowance.dart';
import 'minutes_marks.dart';

/// When the reminder that the minutes are back comes (2026-12-18): the day
/// they are ([backAt]: Monday), at the time of day they were used up, so it
/// meets the learner where their habit is; held between [earliest] and
/// [latest] o'clock. Never before they are back: then as they come back, or
/// the day after when that is late in the evening.
abstract final class ReminderTime {
  static const earliest = 8;
  static const latest = 20;

  static DateTime at({required DateTime usedUpAt, required DateTime backAt}) {
    final used = usedUpAt.toLocal(), back = backAt.toLocal();
    final (hour, minute) = switch (used.hour) {
      < earliest => (earliest, 0),
      >= latest => (latest, 0),
      _ => (used.hour, used.minute),
    };
    // (DateTime's local constructor keeps the clock time across a change of
    // summer time.)
    DateTime on(int day) => DateTime(back.year, back.month, day, hour, minute);
    final at = on(back.day);
    if (!at.isBefore(back)) return at;
    return back.hour < latest ? back : on(back.day + 1);
  }
}

/// When the tutor may ask how an appointment was: as soon as it is over, held
/// between [earliest] and [latest] o'clock; after that, the next morning.
abstract final class QuestionTime {
  static const earliest = 8;
  static const latest = 20;

  static DateTime after(DateTime overAt) {
    final over = overAt.toLocal();
    DateTime morning(int day) => DateTime(over.year, over.month, day, earliest);
    if (over.hour >= latest) return morning(over.day + 1);
    return over.hour < earliest ? morning(over.day) : over;
  }
}

/// What a reminder needs of the phone: to ask whether it may notify, to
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

/// The notification that asks how an appointment was, as a reminder. [from]: a
/// conversation from then on makes it needless (the appointment is over).
abstract interface class AppointmentAlerts implements Reminders {
  @override
  Future<void> set({
    required DateTime at,
    required String title,
    required String body,
    DateTime? from,
  });
}

/// The notification of the call agreed with the tutor (`TutorCalls`): as a
/// reminder, and a tap on it is heard.
abstract interface class CallAlerts implements Reminders {
  /// It was tapped while the app runs (also in the background).
  Stream<void> get taps;

  /// Whether a tap on it opened the app. True at most once.
  Future<bool> openedBy();

  /// A conversation begins: a question about an appointment that is over is
  /// asked in it, so its notification isn't needed any more.
  Future<void> talkBegins(DateTime now);
}

/// [Reminders] as the phone's local notifications: one notification, set
/// at an absolute time (in UTC, so no time zone data is needed), delivered
/// roughly on time (Android's inexact alarms: no exact-alarm permission).
class PhoneReminders implements Reminders {
  PhoneReminders() : this._(id, _channel);

  PhoneReminders._(this._id, this._details);

  /// The app has one plugin, set up once for all its notifications.
  static final _plugin = FlutterLocalNotificationsPlugin();
  static Future<bool>? _ready;

  /// Which notification was tapped, by its id.
  static final _tapped = StreamController<int>.broadcast();

  final int _id;
  final AndroidNotificationDetails _details;

  /// The minutes' reminder: there is only ever one.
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
        onDidReceiveNotificationResponse: (tap) {
          if (tap.id case final id?) _tapped.add(id);
        },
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
    DateTime? from,
  }) async {
    if (!await _init()) return;
    try {
      await _plugin.zonedSchedule(
        id: _id,
        scheduledDate: tz.TZDateTime.from(at.toUtc(), tz.UTC),
        notificationDetails: NotificationDetails(
          android: _details,
          iOS: const DarwinNotificationDetails(),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        title: title,
        body: body,
        payload: from?.toUtc().toIso8601String(),
      );
    } catch (e) {
      debugPrint('PhoneReminders: not set: $e');
    }
  }

  @override
  Future<void> cancel() async {
    if (!await _init()) return;
    try {
      await _plugin.cancel(id: _id);
    } catch (e) {
      debugPrint('PhoneReminders: not taken back: $e');
    }
  }
}

/// [CallAlerts] as the phone's local notifications: a normal notification
/// from the tutor, never made to look like a phone call.
class PhoneCallAlerts extends PhoneReminders implements CallAlerts {
  PhoneCallAlerts() : super._(id, _channel);

  static const id = 1019;
  static const _channel = AndroidNotificationDetails(
    'tutor_call',
    'Verabredete Gespräche',
    channelDescription:
        'Wenn ein Gespräch beginnt, das du mit deinem Tutor verabredet hast.',
    importance: Importance.high,
    priority: Priority.high,
  );

  /// What the tutor begins a conversation from: the call the two agreed on,
  /// and the question how an appointment was.
  static const _fromTheTutor = {id, PhoneAppointmentAlerts.id};
  static bool _openingTold = false;

  @override
  Stream<void> get taps =>
      PhoneReminders._tapped.stream.where(_fromTheTutor.contains);

  @override
  Future<void> talkBegins(DateTime now) async {
    if (!await _init()) return;
    try {
      const asks = PhoneAppointmentAlerts.id;
      final plugin = PhoneReminders._plugin;
      for (final waiting in await plugin.pendingNotificationRequests()) {
        final over = DateTime.tryParse(waiting.payload ?? '');
        if (waiting.id == asks && over != null && !now.isBefore(over)) {
          await plugin.cancel(id: asks);
        }
      }
    } catch (e) {
      debugPrint('PhoneCallAlerts: not known what waits: $e');
    }
  }

  @override
  Future<bool> openedBy() async {
    if (_openingTold || !await _init()) return false;
    _openingTold = true;
    try {
      final how = await PhoneReminders._plugin
          .getNotificationAppLaunchDetails();
      return (how?.didNotificationLaunchApp ?? false) &&
          _fromTheTutor.contains(how?.notificationResponse?.id);
    } catch (e) {
      debugPrint('PhoneCallAlerts: not known what opened the app: $e');
      return false;
    }
  }
}

/// The question how an appointment was: one notification, after it is over.
/// A tap on it begins a conversation, as with the agreed call
/// ([PhoneCallAlerts.taps]).
class PhoneAppointmentAlerts extends PhoneReminders
    implements AppointmentAlerts {
  PhoneAppointmentAlerts() : super._(id, _channel);

  static const id = 1020;
  static const _channel = AndroidNotificationDetails(
    'after_appointment',
    AppointmentWords.channel,
    channelDescription: AppointmentWords.channelLine,
    importance: Importance.defaultImportance,
    priority: Priority.defaultPriority,
  );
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
    DateTime? from,
  }) async => pending = (at: at, title: title, body: body);

  @override
  Future<void> cancel() async => pending = null;
}

/// [AppointmentAlerts] for tests.
class MemoryAppointmentAlerts extends MemoryReminders
    implements AppointmentAlerts {
  MemoryAppointmentAlerts({super.allowed});
}

/// [CallAlerts] for tests: a tap is an event on [tapped].
class MemoryCallAlerts extends MemoryReminders implements CallAlerts {
  MemoryCallAlerts({super.allowed, this.opened = false});

  final tapped = StreamController<void>.broadcast();
  bool opened;

  /// The conversations that began, by when.
  final talks = <DateTime>[];

  @override
  Future<void> talkBegins(DateTime now) async => talks.add(now);

  @override
  Stream<void> get taps => tapped.stream;

  @override
  Future<bool> openedBy() async {
    final was = opened;
    opened = false;
    return was;
  }
}

/// The reminder as the learner has it (2026-12-18): on or off (asked from
/// the used-up headline's "Erinnere mich", switched in Einstellungen), set
/// for the day they are back once the minutes are used up, and taken back
/// when a call with minutes to spend starts first. One per learner, on this
/// phone.
class ReminderDesk {
  ReminderDesk({
    required this.reminders,
    required this.marks,
    this.period = MinutesPeriod.week,
  });

  final Reminders reminders;
  final MinutesMarks marks;

  /// How often the learner's minutes come back, for the settings' words.
  final MinutesPeriod period;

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

  /// The [minutes] are used up at [now]: with the reminder on, it is set for
  /// the day they are back (once: a reminder already set for then stays as
  /// it is); when it comes, or null.
  Future<DateTime?> usedUp({
    required LiveAllowance minutes,
    required DateTime now,
    required String tutor,
    bool help = false,
  }) async {
    if (!marks.reminderOn) return null;
    final kept = marks.reminderAt;
    if (kept != null && kept.isAfter(now) && !kept.isBefore(minutes.renewsAt)) {
      return kept;
    }
    final at = ReminderTime.at(usedUpAt: now, backAt: minutes.renewsAt);
    final total = minutes.totalMinutes;
    await reminders.set(
      at: at,
      title: tutor,
      body: help
          ? '${MinutesWords.backBody(total)}\n${MinutesWords.backBodyEn(total)}'
          : MinutesWords.backBody(total),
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
