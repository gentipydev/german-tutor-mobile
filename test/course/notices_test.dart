import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/course/invitation.dart';
import 'package:german_tutor_mobile/course/minutes_reminder.dart';
import 'package:german_tutor_mobile/course/notice_rule.dart';
import 'package:german_tutor_mobile/course/tutor_calls.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

/// At most one notification a day from the whole app, between 8 and 20 o'clock,
/// and one invitation after a long break.
void main() {
  group('the rule', () {
    // Thursday, ten o'clock.
    final now = DateTime(2026, 12, 24, 10);
    DateTime day(int day, [int hour = 18]) => DateTime(2026, 12, day, hour);
    Map<Notice, DateTime> plan(
      Map<Notice, DateTime> wishes, {
      bool shown = false,
    }) => NoticeRule.plan(wishes, now: now, shown: shown);

    test('each has an id of its own', () {
      final ids = {for (final notice in Notice.values) notice.id};
      expect(ids, hasLength(Notice.values.length));
      expect(Notice.of(1020), Notice.appointment);
      expect(Notice.of(7), isNull);
    });

    test('the more important one has the day, the other the next free one', () {
      expect(
        plan({
          Notice.invitation: day(28),
          Notice.appointment: day(28, 11),
          Notice.agreedCall: day(28, 9),
          Notice.trialEnds: day(29),
        }),
        {
          Notice.agreedCall: day(28, 9),
          Notice.appointment: day(29, 11),
          // (Not on the 29th any more: a day earlier is taken, so later.)
          Notice.trialEnds: day(30),
          Notice.invitation: day(31),
        },
      );
    });

    test('what has to be known in time comes earlier', () {
      final both = plan({
        Notice.agreedCall: day(29),
        Notice.trialEnds: day(29),
      });
      expect(both[Notice.trialEnds], day(28));
      // Not into the past.
      final soon = plan({
        Notice.agreedCall: day(24),
        Notice.trialEnds: day(24),
      });
      expect(soon[Notice.trialEnds], day(25));
    });

    test('the Sunday page is old on Monday', () {
      final sunday = day(27);
      expect(plan({Notice.sunday: sunday, Notice.appointment: sunday}), {
        Notice.appointment: sunday,
      });
      expect(plan({Notice.sunday: sunday}), {Notice.sunday: sunday});
    });

    test('by itself only between 8 and 20 o\'clock', () {
      DateTime comes(DateTime wish) =>
          plan({Notice.appointment: wish}).values.single;
      expect(comes(day(28, 22)), day(29, 8));
      expect(comes(day(28, 5)), day(28, 8));
    });

    test('what the learner asked for comes when a page said it would', () {
      final both = {
        Notice.agreedCall: day(28, 21),
        Notice.minutesBack: day(28, 20),
      };
      expect(plan(both, shown: true), both);
      expect(
        plan({...both, Notice.appointment: day(28)})[Notice.appointment],
        day(29),
      );
    });

    test('one has come today: the day is taken', () {
      expect(
        plan({Notice.appointment: day(24)}, shown: true).values.single,
        day(25),
      );
      // The time the learner chose counts all the same.
      expect(
        plan({Notice.agreedCall: day(24)}, shown: true).values.single,
        day(24),
      );
    });

    test('the evening before an appointment comes at its time, and the app\'s '
        'own make room', () {
      final evening = {
        Notice.appointmentTomorrow: day(27),
        Notice.letterCallTomorrow: day(27),
        Notice.minutesBack: day(27, 14),
        Notice.agreedCall: day(27, 19),
      };
      // All of these were asked for: each comes when a page said it would.
      expect(plan(evening, shown: true), evening);
      final all = plan({
        ...evening,
        Notice.appointment: day(27, 11),
        Notice.trialEnds: day(27),
        Notice.sunday: day(27),
        Notice.invitation: day(27),
      });
      expect(all, {
        ...evening,
        Notice.appointment: day(28, 11),
        Notice.trialEnds: day(26),
        Notice.invitation: day(29),
      });
    });

    test('may it come today? asked by the others', () {
      final planned = {Notice.appointment: day(27)};
      bool may(Notice n, int d) =>
          NoticeRule.mayCome(n, day(d), planned, now: now);
      expect(may(Notice.sunday, 27), isFalse);
      expect(may(Notice.sunday, 26), isTrue);
      expect(may(Notice.agreedCall, 27), isTrue);
    });
  });

  group('on the phone', () {
    const channel = MethodChannel('dexterous.com/flutter/local_notifications');
    final waiting = <int, Map<Object?, Object?>>{};
    late DateTime noon;
    Map<Object?, Object?>? launchedBy;
    var mayNotify = true;

    setUpAll(() {
      TestWidgetsFlutterBinding.ensureInitialized();
      AndroidFlutterLocalNotificationsPlugin.registerWith();
    });
    setUp(() {
      waiting.clear();
      launchedBy = null;
      mayNotify = true;
      final today = DateTime.now();
      noon = DateTime(today.year, today.month, today.day + 3, 12);
      SharedPreferencesAsyncPlatform.instance =
          InMemorySharedPreferencesAsync.empty();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            switch (call.method) {
              case 'zonedSchedule':
                final args = call.arguments as Map<Object?, Object?>;
                waiting[args['id']! as int] = args;
                return null;
              case 'cancel':
                waiting.remove((call.arguments as Map)['id']);
                return null;
              case 'getNotificationAppLaunchDetails':
                return launchedBy;
              case 'areNotificationsEnabled':
                return mayNotify;
              case 'pendingNotificationRequests':
                return [
                  for (final w in waiting.values)
                    {
                      for (final key in ['id', 'title', 'body', 'payload'])
                        key: w[key],
                    },
                ];
            }
            return true;
          });
    });

    DateTime comes(Notice notice) => DateTime.parse(
      (jsonDecode(waiting[notice.id]!['payload']! as String) as Map)['comes']
          as String,
    ).toLocal();

    Future<void> set(Reminders reminders, DateTime at) =>
        reminders.set(at: at, title: 'Nico', body: 'Wie war der Termin?');

    test('a more important one moves the other, and nothing is lost', () async {
      DateTime on(int days) =>
          DateTime(noon.year, noon.month, noon.day + days, 12);
      await set(PhoneInvitation(), noon);
      expect(comes(Notice.invitation), noon);
      await set(PhoneAppointmentAlerts(), noon);
      expect(comes(Notice.appointment), noon);
      expect(comes(Notice.invitation), on(1));
      // The minutes' reminder was asked for: the others make room.
      await set(PhoneReminders(), noon);
      expect(comes(Notice.minutesBack), noon);
      expect(comes(Notice.appointment), on(1));
      expect(comes(Notice.invitation), on(2));
      // The appointment is off: the next time one is set, they move back.
      await PhoneAppointmentAlerts().cancel();
      await set(PhoneReminders(), on(9));
      expect(comes(Notice.invitation), noon);
      expect(waiting, hasLength(2));
      expect(
        (waiting[1018]!['platformSpecifics']! as Map)['channelId'],
        'minutes_back',
      );
    });

    /// Somebody taps the notification [id] on the phone.
    Future<void> tap(Notice notice) => TestDefaultBinaryMessengerBinding
        .instance
        .defaultBinaryMessenger
        .handlePlatformMessage(
          channel.name,
          channel.codec.encodeMethodCall(
            MethodCall('didReceiveNotificationResponse', {
              'notificationId': notice.id,
              'notificationResponseType': 0,
              'payload': waiting[notice.id]?['payload'] ?? '',
            }),
          ),
          (_) {},
        );

    EveningReminder evening({
      bool call = false,
      int days = 0,
      String item = 'a1',
    }) => EveningReminder(
      item: item,
      call: call,
      at: DateTime(noon.year, noon.month, noon.day + days, 18),
      title: 'Nico',
      body: 'Morgen hast du einen Termin. Noch einmal üben?',
    );

    test('the evening before has ids and a channel of its own', () async {
      final alerts = PhoneAppointmentAlerts();
      await alerts.remind([evening(), evening(call: true, item: 'c1')]);
      expect(waiting.keys, {1024, 1025});
      for (final w in waiting.values) {
        expect(
          (w['platformSpecifics']! as Map)['channelId'],
          'before_appointment',
        );
      }
      expect(comes(Notice.appointmentTomorrow).hour, 18);
      // Only what is asked for now stays.
      await alerts.remind([evening(call: true, item: 'c1')]);
      expect(waiting.keys, {1025});
      await alerts.cancel();
      expect(waiting, isEmpty);
    });

    test('the evening before moves what the app sends by itself, and is never '
        'moved', () async {
      await set(PhoneInvitation(), noon);
      await PhoneAppointmentAlerts().remind([evening()]);
      expect(
        comes(Notice.appointmentTomorrow),
        noon.add(const Duration(hours: 6)),
      );
      expect(
        comes(Notice.invitation),
        DateTime(noon.year, noon.month, noon.day + 1, 12),
      );
      await set(PhoneReminders(), noon);
      expect(
        comes(Notice.appointmentTomorrow),
        noon.add(const Duration(hours: 6)),
      );
      expect(comes(Notice.minutesBack), noon);
    });

    test('a tap on the evening before opens its page and begins no talk; a tap '
        'on the question after it does', () async {
      final alerts = PhoneAppointmentAlerts(), calls = PhoneCallAlerts();
      final opened = <String>[];
      var talks = 0;
      final subscriptions = [
        alerts.opens.listen(opened.add),
        calls.taps.listen((_) => talks++),
      ];
      await alerts.remind([evening(), evening(call: true, item: 'c1')]);
      await set(alerts, noon);
      await tap(Notice.appointmentTomorrow);
      await tap(Notice.letterCallTomorrow);
      await pumpEventQueue();
      expect(opened, ['a1', 'c1']);
      expect(talks, 0);
      await tap(Notice.appointment);
      await tap(Notice.agreedCall);
      await pumpEventQueue();
      expect(opened, hasLength(2));
      expect(talks, 2);
      for (final s in subscriptions) {
        await s.cancel();
      }
    });

    test('it opened the app: said once, and not as a call', () async {
      await PhoneAppointmentAlerts().remind([evening(item: 'a7')]);
      launchedBy = {
        'notificationLaunchedApp': true,
        'notificationResponse': {
          'notificationId': Notice.appointmentTomorrow.id,
          'notificationResponseType': 0,
          'payload': waiting[1024]!['payload'],
        },
      };
      expect(await PhoneCallAlerts().openedBy(), isFalse);
      expect(await PhoneAppointmentAlerts().openedBy(), 'a7');
      expect(await PhoneAppointmentAlerts().openedBy(), isNull);
    });

    test('whether the phone lets the app notify', () async {
      expect(await PhoneAppointmentAlerts().mayNotify(), isTrue);
      mayNotify = false;
      expect(await PhoneAppointmentAlerts().mayNotify(), isFalse);
    });

    test('two set at once see each other', () async {
      await Future.wait([
        set(PhoneInvitation(), noon),
        set(PhoneAppointmentAlerts(), noon),
      ]);
      expect(comes(Notice.appointment), noon);
      expect(comes(Notice.invitation), isNot(noon));
    });

    test('a conversation after the appointment takes its question back, one '
        'before it does not', () async {
      final over = noon.subtract(const Duration(hours: 1));
      await PhoneAppointmentAlerts().set(
        at: noon,
        from: over,
        title: 'Nico',
        body: 'Wie war der Termin?',
      );
      final calls = PhoneCallAlerts();
      await calls.talkBegins(over.subtract(const Duration(minutes: 1)));
      expect(waiting, hasLength(1));
      await calls.talkBegins(over);
      expect(waiting, isEmpty);
    });

    test('one from an older app stays as it is', () async {
      waiting[1018] = {'id': 1018, 'title': 'Nico', 'body': 'x', 'payload': ''};
      await set(PhoneAppointmentAlerts(), noon);
      expect(waiting.keys, {1018, 1020});
    });

    test('one in the past is never set', () async {
      await set(PhoneAppointmentAlerts(), DateTime(2020));
      expect(waiting, isEmpty);
    });
  }, skip: defaultTargetPlatform != TargetPlatform.android);

  group('the invitation', () {
    late MemoryReminders phone;
    var on = true;
    Invitation invitation({bool help = false}) => Invitation(
      reminders: phone,
      on: () => on,
      tutor: () => 'Emma',
      help: () => help,
    );
    setUp(() {
      phone = MemoryReminders();
      on = true;
    });

    test('comes four weeks after the learner was last here', () async {
      await invitation().here(DateTime(2026, 3, 10, 17, 30));
      expect(phone.pending!.at, DateTime(2026, 4, 7, 17, 30));
      expect(phone.pending!.title, 'Emma');
      expect(phone.pending!.body, Invitation.text);
      await invitation(help: true).here(DateTime(2026, 3, 20, 9));
      expect(phone.pending!.at, DateTime(2026, 4, 17, 9));
      expect(phone.pending!.body, contains('Five minutes'));
      expect(phone.asked, 0);
    });

    test('is set anew with each conversation', () async {
      final calls = TutorCalls(
        alerts: MemoryCallAlerts(),
        marks: MemoryCallMarks(),
        invitation: invitation(),
      );
      await calls.callStarts(DateTime(2026, 3, 10, 17));
      await Future<void>.value();
      expect(phone.pending!.at, DateTime(2026, 4, 7, 17));
    });

    test('switched off, there is none, and one from before goes', () async {
      final one = invitation();
      await one.here(DateTime(2026, 3, 10, 17));
      expect(phone.pending, isNotNull);
      on = false;
      await one.here(DateTime(2026, 3, 11, 17));
      expect(phone.pending, isNull);
      on = true;
      await one.here(DateTime(2026, 3, 11, 18));
      expect(phone.pending!.at, DateTime(2026, 4, 8, 18));
    });

    test('is set once a day, and goes with the learner', () async {
      final one = invitation();
      await one.here(DateTime(2026, 3, 10, 9));
      await one.here(DateTime(2026, 3, 10, 17));
      expect(phone.pending!.at, DateTime(2026, 4, 7, 9));
      await one.gone();
      expect(phone.pending, isNull);
      // The next learner's own, on the same day.
      await one.here(DateTime(2026, 3, 10, 18));
      expect(phone.pending!.at, DateTime(2026, 4, 7, 18));
    });
  });
}
