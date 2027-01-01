import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart' show DateUtils;
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;

import '../appointments/appointments_words.dart';
import 'allowance.dart';
import 'minutes_marks.dart';
import 'notice_rule.dart';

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

/// A reminder on the evening before an appointment, or before the phone call
/// about a letter ([call]). [item]: which one; a tap opens its page.
@immutable
class EveningReminder {
  const EveningReminder({
    required this.item,
    required this.call,
    required this.at,
    required this.title,
    required this.body,
  });

  final String item, title, body;
  final bool call;
  final DateTime at;
}

/// The notifications about an appointment. As a reminder: the one that asks how
/// it was ([set]; [from]: a conversation from then on makes it needless, the
/// appointment is over). And those of the evening before ([remind]).
abstract interface class AppointmentAlerts implements Reminders {
  @override
  Future<void> set({
    required DateTime at,
    required String title,
    required String body,
    DateTime? from,
  });

  /// Exactly [all] of them wait from now on: at most one for an appointment and
  /// one for a call.
  Future<void> remind(List<EveningReminder> all);

  /// Whether the phone lets the app notify now. Asks nobody.
  Future<bool> mayNotify();

  /// A reminder of the evening before was tapped while the app runs: its item.
  Stream<String> get opens;

  /// The item of the one that opened the app; null: none did. Said once.
  Future<String?> openedBy();

  /// Takes all of them back.
  @override
  Future<void> cancel();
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
///
/// All of the app's keep one rule between them ([NoticeRule]): each knows when
/// it was wanted (its payload), so whenever one is set, all that wait are
/// looked at together, and one may move the other.
class PhoneReminders implements Reminders {
  PhoneReminders() : this._(Notice.minutesBack);

  PhoneReminders._(this._notice);

  /// The app has one plugin, set up once for all its notifications.
  static final _plugin = FlutterLocalNotificationsPlugin();
  static Future<bool>? _ready;

  /// Which notification was tapped.
  static final _tapped = StreamController<NotificationResponse>.broadcast();

  final Notice _notice;

  /// Each one's Android channel: what the learner can switch off in the
  /// phone's settings.
  static const _channels = {
    Notice.minutesBack: _minutes,
    Notice.agreedCall: PhoneCallAlerts._channel,
    Notice.appointment: PhoneAppointmentAlerts._channel,
    Notice.appointmentTomorrow: PhoneAppointmentAlerts._before,
    Notice.letterCallTomorrow: PhoneAppointmentAlerts._before,
    Notice.invitation: PhoneInvitation._channel,
  };
  static const _minutes = AndroidNotificationDetails(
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
        onDidReceiveNotificationResponse: _tapped.add,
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
    String? item,
  }) => _inTurn(() async {
    final waiting = await _waiting();
    final before = {for (final w in waiting.values) w.notice: w.comes};
    waiting[_notice] = _Waiting(
      _notice,
      title: title,
      body: body,
      wanted: at,
      from: from,
      item: item,
    );
    final now = DateTime.now();
    final plan = NoticeRule.plan(
      {for (final w in waiting.values) w.notice: w.wish(now)},
      now: now,
      shown: await _shownToday(now, before),
    );
    for (final w in waiting.values) {
      final comes = plan[w.notice];
      if (comes == null || !comes.isAfter(now)) {
        if (before.containsKey(w.notice)) await _plugin.cancel(id: w.notice.id);
      } else if (w.notice == _notice || comes != before[w.notice]) {
        await _schedule(w, comes);
      }
    }
    await _remember(plan, now);
  });

  @override
  Future<void> cancel() => _inTurn(() async {
    await _plugin.cancel(id: _notice.id);
    await _forget(_notice);
  });

  /// One after the other: two set at once would each see the day free.
  static Future<void> _last = Future.value();
  Future<void> _inTurn(Future<void> Function() work) =>
      _last = _last.then((_) async {
        if (!await _init()) return;
        try {
          await work();
        } catch (e) {
          debugPrint('PhoneReminders: ${_notice.name} not changed: $e');
        }
      });

  static Future<void> _schedule(_Waiting w, DateTime comes) =>
      _plugin.zonedSchedule(
        id: w.notice.id,
        scheduledDate: tz.TZDateTime.from(comes.toUtc(), tz.UTC),
        notificationDetails: NotificationDetails(
          android: _channels[w.notice],
          iOS: const DarwinNotificationDetails(),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        title: w.title,
        body: w.body,
        payload: w.payload(comes),
      );

  /// What waits on this phone now. (One an older app set says nothing of its
  /// time: it stays as it is.)
  static Future<Map<Notice, _Waiting>> _waiting() async {
    final requests = await _plugin.pendingNotificationRequests();
    return {
      for (final waiting in requests.map(_Waiting.read).nonNulls)
        waiting.notice: waiting,
    };
  }

  /// The phone doesn't say what has come today, so the times are kept: not
  /// what they were about, and nothing of the learner's.
  static const _timesKey = 'notices.times';

  static Future<Map<String, dynamic>> _times() async {
    final kept = await SharedPreferencesAsync().getString(_timesKey);
    return kept == null ? {} : jsonDecode(kept) as Map<String, dynamic>;
  }

  static Future<bool> _shownToday(
    DateTime now,
    Map<Notice, DateTime> waiting,
  ) async => (await _times()).entries.any((e) {
    final at = DateTime.tryParse('${e.value}')?.toLocal();
    return at != null &&
        !at.isAfter(now) &&
        DateUtils.isSameDay(at, now) &&
        !waiting.keys.any((notice) => notice.name == e.key);
  });

  static Future<void> _remember(
    Map<Notice, DateTime> plan,
    DateTime now,
  ) async {
    final times = (await _times())
      ..removeWhere((_, at) {
        final day = DateTime.tryParse('$at')?.toLocal();
        return day == null ||
            !DateUtils.isSameDay(day, now) ||
            day.isAfter(now);
      });
    await SharedPreferencesAsync().setString(
      _timesKey,
      jsonEncode({
        ...times,
        for (final MapEntry(:key, :value) in plan.entries)
          key.name: value.toUtc().toIso8601String(),
      }),
    );
  }

  static Future<void> _forget(Notice notice) async {
    final times = await _times();
    final at = DateTime.tryParse('${times[notice.name]}');
    // (One that has come stays: the day is taken.)
    if (at == null || !at.isAfter(DateTime.now())) return;
    times.remove(notice.name);
    await SharedPreferencesAsync().setString(_timesKey, jsonEncode(times));
  }
}

/// A notification that waits on the phone, with what its payload keeps: when it
/// was wanted, when it comes, from when on a conversation makes it needless, and
/// what its tap opens ([item]).
class _Waiting {
  const _Waiting(
    this.notice, {
    required this.title,
    required this.body,
    required this.wanted,
    DateTime? comes,
    this.from,
    this.item,
  }) : comes = comes ?? wanted;

  /// What a tap on it opens, of its [payload]; empty where it can't be read.
  static String itemOf(String? payload) {
    try {
      return (jsonDecode(payload!) as Map)['item'] as String;
    } catch (_) {
      return '';
    }
  }

  static _Waiting? read(PendingNotificationRequest request) {
    final notice = Notice.of(request.id);
    final payload = request.payload;
    if (notice == null || payload == null || payload.isEmpty) return null;
    try {
      final json = jsonDecode(payload) as Map<String, dynamic>;
      DateTime? at(String key) => switch (json[key]) {
        final String time => DateTime.parse(time).toLocal(),
        _ => null,
      };
      return _Waiting(
        notice,
        title: request.title ?? '',
        body: request.body ?? '',
        wanted: at('wanted')!,
        comes: at('comes'),
        from: at('from'),
        item: json['item'] as String?,
      );
    } catch (_) {
      return null;
    }
  }

  final Notice notice;
  final String title, body;
  final DateTime wanted, comes;
  final DateTime? from;
  final String? item;

  /// When it would come if it were alone; moved to a later day and past the
  /// one it was wanted on, the day it has.
  DateTime wish(DateTime now) => wanted.isAfter(now) ? wanted : comes;

  String payload(DateTime comes) => jsonEncode({
    'wanted': wanted.toUtc().toIso8601String(),
    'comes': comes.toUtc().toIso8601String(),
    'from': ?from?.toUtc().toIso8601String(),
    'item': ?item,
  });
}

/// [CallAlerts] as the phone's local notifications: a normal notification
/// from the tutor, never made to look like a phone call.
class PhoneCallAlerts extends PhoneReminders implements CallAlerts {
  PhoneCallAlerts() : super._(Notice.agreedCall);

  static const _channel = AndroidNotificationDetails(
    'tutor_call',
    'Verabredete Gespräche',
    channelDescription:
        'Wenn ein Gespräch beginnt, das du mit deinem Tutor verabredet hast.',
    importance: Importance.high,
    priority: Priority.high,
  );

  /// What the tutor begins a conversation from: the call the two agreed on,
  /// the question how an appointment was, the invitation.
  static final _fromTheTutor = {
    Notice.agreedCall.id,
    Notice.appointment.id,
    Notice.invitation.id,
  };
  static bool _openingTold = false;

  @override
  Stream<void> get taps =>
      PhoneReminders._tapped.stream.where((t) => _fromTheTutor.contains(t.id));

  @override
  Future<void> talkBegins(DateTime now) => _inTurn(() async {
    final asks = (await PhoneReminders._waiting())[Notice.appointment];
    final over = asks?.from;
    if (over == null || now.isBefore(over)) return;
    await PhoneReminders._plugin.cancel(id: Notice.appointment.id);
    await PhoneReminders._forget(Notice.appointment);
  });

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
///
/// And the reminders on the evening before. A tap on one opens the page of its
/// appointment ([opens]), and never begins a conversation.
class PhoneAppointmentAlerts extends PhoneReminders
    implements AppointmentAlerts {
  PhoneAppointmentAlerts() : super._(Notice.appointment);

  static const _channel = AndroidNotificationDetails(
    'after_appointment',
    AppointmentWords.channel,
    channelDescription: AppointmentWords.channelLine,
    importance: Importance.defaultImportance,
    priority: Priority.defaultPriority,
  );
  static const _before = AndroidNotificationDetails(
    'before_appointment',
    AppointmentWords.channelBefore,
    channelDescription: AppointmentWords.channelBeforeLine,
    importance: Importance.defaultImportance,
    priority: Priority.defaultPriority,
  );

  final _evenings = {
    false: PhoneReminders._(Notice.appointmentTomorrow),
    true: PhoneReminders._(Notice.letterCallTomorrow),
  };

  @override
  Future<void> remind(List<EveningReminder> all) async {
    for (final MapEntry(key: call, value: evening) in _evenings.entries) {
      final one = all.where((reminder) => reminder.call == call).firstOrNull;
      await (one == null
          ? evening.cancel()
          : evening.set(
              at: one.at,
              title: one.title,
              body: one.body,
              item: one.item,
            ));
    }
  }

  @override
  Future<void> cancel() async {
    await super.cancel();
    await remind(const []);
  }

  @override
  Future<bool> mayNotify() async {
    if (!await _init()) return false;
    try {
      final ios = PhoneReminders._plugin
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >();
      if (ios != null) {
        return (await ios.checkPermissions())?.isEnabled ?? false;
      }
      final android = PhoneReminders._plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      return await android?.areNotificationsEnabled() ?? false;
    } catch (e) {
      debugPrint('PhoneAppointmentAlerts: not known whether allowed: $e');
      return false;
    }
  }

  /// The item of [tap]; null: it was on another notification.
  static String? _itemOf(NotificationResponse? tap) =>
      switch (Notice.of(tap?.id)) {
        Notice.appointmentTomorrow ||
        Notice.letterCallTomorrow => _Waiting.itemOf(tap?.payload),
        _ => null,
      };

  @override
  Stream<String> get opens => PhoneReminders._tapped.stream
      .map(_itemOf)
      .where((item) => item != null)
      .cast<String>();

  static bool _openingTold = false;

  @override
  Future<String?> openedBy() async {
    if (_openingTold || !await _init()) return null;
    _openingTold = true;
    try {
      final how = await PhoneReminders._plugin
          .getNotificationAppLaunchDetails();
      return how?.didNotificationLaunchApp ?? false
          ? _itemOf(how?.notificationResponse)
          : null;
    } catch (e) {
      debugPrint('PhoneAppointmentAlerts: not known what opened the app: $e');
      return null;
    }
  }
}

/// The one invitation after a long break (`Invitation`).
class PhoneInvitation extends PhoneReminders {
  PhoneInvitation() : super._(Notice.invitation);

  static const _channel = AndroidNotificationDetails(
    'long_break',
    'Nach einer langen Pause',
    channelDescription: 'Eine Einladung, wenn du vier Wochen nicht da warst.',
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

/// [AppointmentAlerts] for tests: a tap is an event on [tapped].
class MemoryAppointmentAlerts extends MemoryReminders
    implements AppointmentAlerts {
  MemoryAppointmentAlerts({super.allowed, this.opened});

  /// The reminders of the evening before that wait.
  List<EveningReminder> evenings = const [];
  final tapped = StreamController<String>.broadcast();
  String? opened;

  @override
  Future<void> remind(List<EveningReminder> all) async => evenings = all;

  @override
  Future<bool> mayNotify() async => allowed;

  @override
  Stream<String> get opens => tapped.stream;

  @override
  Future<String?> openedBy() async {
    final was = opened;
    opened = null;
    return was;
  }

  @override
  Future<void> cancel() async {
    pending = null;
    evenings = const [];
  }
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
