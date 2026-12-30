import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/appointments/appointment.dart';
import 'package:german_tutor_mobile/appointments/appointment_desk.dart';
import 'package:german_tutor_mobile/appointments/appointments_place.dart';
import 'package:german_tutor_mobile/course/minutes_reminder.dart';
import 'package:german_tutor_mobile/course/notice_rule.dart';
import 'package:german_tutor_mobile/data/db/app_database.dart';
import 'package:german_tutor_mobile/data/doc_store.dart';
import 'package:german_tutor_mobile/data/outbox.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/places/place.dart';

import '../places/fake_host.dart';
import 'appointments_harness.dart';

/// The learner's appointments on the phone: there without a connection, sent
/// once there is one, and what is private stays here.
void main() {
  late AppointmentsBackend backend;
  late AppDatabase db;
  late DocStore docs;
  late Outbox outbox;
  late FakeHost host;
  late MemoryAppointmentAlerts alerts;

  setUp(() async {
    backend = AppointmentsBackend();
    (db, docs) = await phone();
    final api = backend.api();
    outbox = Outbox(db, api, currentUser: () => 'mia')..start('mia');
    host = FakeHost(
      features: {'appointments'},
      api: api,
      docs: docs,
      outbox: outbox,
      now: now,
    );
    alerts = MemoryAppointmentAlerts();
  });
  tearDown(() async {
    await outbox.close();
    await db.close();
  });

  AppointmentDesk desk() => AppointmentDesk(host: () => host, alerts: alerts);
  Future<AppointmentDesk> loaded() async {
    final d = desk();
    await d.load();
    return d;
  }

  final monday = DateTime(2026, 12, 28, 9, 30);
  Future<Saved> save(
    AppointmentDesk d, {
    String place = 'bank',
    String matter = 'Konto',
    DateTime? at,
    String? id,
    bool dayOnly = false,
  }) => d.save(
    id: id,
    place: d.placeOf(place)!,
    at: at ?? monday,
    dayOnly: dayOnly,
    matter: matter,
  );

  test(
    'its three sentences are there in the next run, without a connection',
    () async {
      final d = await loaded();
      expect(await save(d), Saved.yes);
      expect(d.coming.first.phrases.first.de, 'Zu mir: Konto.');
      backend.reachable = false;
      final later = desk();
      expect(later.coming.first.phrases.first.de, 'Zu mir: Konto.');
      expect(later.places, hasLength(4));
      await later.load();
      expect(later.coming.first.id, d.coming.first.id);
      expect(later.failed, isFalse);
    },
  );

  test('made without a connection it goes to the backend by itself', () async {
    final d = await loaded();
    backend.reachable = false;
    expect(await save(d), Saved.later);
    expect(d.coming.first.waiting, isTrue);
    expect(d.coming.first.phrases.first.de, account['de']);
    // Read again meanwhile, it isn't lost.
    backend.reachable = true;
    outbox.bringForward();
    while ((await outbox.waiting('mia')).isNotEmpty) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    await d.load();
    expect(d.all, hasLength(1));
    expect(d.coming.first.waiting, isFalse);
    expect(d.coming.first.phrases.first.de, 'Zu mir: Konto.');
  });

  test('a date the backend refuses changes nothing', () async {
    final d = await loaded();
    backend.refuses = true;
    expect(await save(d), Saved.badDate);
    expect(d.all, isEmpty);
    expect(await outbox.waiting('mia'), isEmpty);
    expect(alerts.asked, 0);
  });

  test('moved, it keeps its sentences and asks no model', () async {
    final d = await loaded();
    await save(d);
    final a = d.coming.first;
    await save(d, id: a.id, at: DateTime(2026, 12, 29, 11));
    expect(backend.puts.last['matter'], isNull);
    expect(d.all.single.phrases, a.phrases);
    expect(d.coming.first.at.toLocal(), DateTime(2026, 12, 29, 11));
  });

  test('the private wording stays on this phone and comes along', () async {
    final d = await loaded();
    await save(d, place: 'arzt', matter: 'Rücken');
    final a = d.coming.first;
    expect((a.personal, a.kept), (true, false));
    // The backend has started anew and knows the place's wording alone.
    backend.appointments[a.id] = {
      ...backend.appointments[a.id]!,
      'personal': false,
      'phrases': AppointmentsBackend.places[1]['phrases'],
    };
    await d.load();
    expect(d.coming.first.phrases, a.phrases);
    await d.bring(d.coming.first);
    expect(backend.puts.last['matter'], 'Rücken');
    expect((backend.puts.last['wording'] as Map)['phrases'], hasLength(3));
    expect(d.coming.first.phrases, a.phrases);
  });

  test('one the backend keeps needs nothing before a rehearsal', () async {
    final d = await loaded();
    await save(d);
    final sent = backend.requests.length;
    await d.bring(d.coming.first);
    expect(backend.requests, hasLength(sent));
  });

  test('a new one takes the place of the one to come', () async {
    final d = await loaded();
    await save(d, matter: 'Konto');
    await save(d, place: 'arzt', matter: '');
    expect(d.all.single.place, 'arzt');
    expect(d.matterOf(d.coming.first.id), '');
    expect(docs.peek(AppointmentDesk.mattersKey)!.json, isEmpty);
  });

  test('deleted, all of it goes, the notification too', () async {
    final d = await loaded();
    await save(d);
    await pumpEventQueue();
    expect(alerts.pending, isNotNull);
    expect(await d.delete(d.coming.first), isTrue);
    expect(d.all, isEmpty);
    expect(backend.appointments, isEmpty);
    expect(alerts.pending, isNull);
    expect(docs.peek(AppointmentDesk.mattersKey)!.json, isEmpty);
  });

  test(
    'two weeks after it the phone forgets it, and what was written',
    () async {
      final d = await loaded();
      await save(d, place: 'arzt', matter: 'Rücken');
      backend.appointments.clear();
      host.now = DateTime(2027, 1, 12, 9);
      final later = desk();
      expect(later.all, isEmpty);
      await later.load();
      expect(docs.peek(AppointmentDesk.mattersKey)!.json, isEmpty);
      expect(docs.peek(AppointmentDesk.mineKey)!.json['appointments'], isEmpty);
    },
  );

  test('deleted in the settings, it is gone from this phone, too', () async {
    final d = await loaded();
    await save(d, at: now.add(const Duration(hours: 5)));
    await pumpEventQueue();
    const place = AppointmentsPlace();
    expect(place.today(host), isNotNull);
    expect(alerts.pending, isNotNull);
    expect(docs.peek(AppointmentDesk.mattersKey)!.json, isNotEmpty);
    // (The backend deletes both together, whichever of the two is asked.)
    backend.appointments.clear();
    await AppointmentDesk.readAnew(host, alerts);
    expect(place.today(host), isNull);
    expect(alerts.pending, isNull);
    expect(docs.peek(AppointmentDesk.mattersKey)!.json, isEmpty);
    expect(desk().all, isEmpty);
  });

  test('somebody else signed in: nothing is sent', () async {
    final d = await loaded();
    host.signedIn = false;
    expect(await save(d), Saved.no);
    expect(backend.puts, isEmpty);
    expect(d.all, isEmpty);
  });

  group('the notification', () {
    test('asks after it, and names no place and no matter', () async {
      host.level = CefrLevel.a1;
      final d = await loaded();
      await save(d, place: 'arzt', matter: 'Rücken');
      await pumpEventQueue();
      expect(alerts.asked, 1);
      final set = alerts.pending!;
      expect(set.at.toLocal(), DateTime(2026, 12, 28, 10, 30));
      expect(set.title, 'Nico');
      expect(set.body, 'Wie war der Termin?\nHow was the appointment?');
    });

    test('goes once he has asked', () async {
      final d = await loaded();
      await save(d);
      final id = d.coming.first.id;
      backend.appointments[id] = {...backend.appointments[id]!, 'asked': true};
      await d.load();
      expect(alerts.pending, isNull);
    });

    test('comes between 8 and 20 o\'clock', () {
      DateTime after(int day, int hour, [int minute = 0]) =>
          NoticeRule.held(DateTime(2026, 12, day, hour, minute));
      expect(after(28, 10, 30), DateTime(2026, 12, 28, 10, 30));
      expect(after(28, 6), DateTime(2026, 12, 28, 8));
      expect(after(28, 19, 59), DateTime(2026, 12, 28, 19, 59));
      expect(after(28, 20), DateTime(2026, 12, 29, 8));
      expect(after(31, 23), DateTime(2027, 1, 1, 8));
    });
  });

  group('Heute', () {
    const place = AppointmentsPlace();
    Future<TodayOffer?> offer(DateTime at, {bool asked = false}) async {
      await docs.write(AppointmentDesk.mineKey, {
        'appointments': [
          {
            ...Appointment.here(
              id: 'a',
              place: OfficePlace.fromJson(AppointmentsBackend.places.first),
              at: at,
              dayOnly: false,
            ).toJson(),
            'asked': asked,
          },
        ],
      });
      return place.today(host);
    }

    test('names it the day before and on the day, before all else', () async {
      expect(await offer(DateTime(2026, 12, 26, 9)), isNull);
      final tomorrow = await offer(DateTime(2026, 12, 25, 9));
      expect(tomorrow!.line.de, startsWith('Morgen'));
      expect((tomorrow.turn, tomorrow.item), (TodayTurn.first, 'a'));
      expect(
        (await offer(DateTime(2026, 12, 24, 15)))!.line.de,
        startsWith('Heute'),
      );
    });

    test('and asks after it until he has', () async {
      final over = await offer(DateTime(2026, 12, 23, 9));
      expect(over!.line.de, 'Wie war der Termin?');
      expect(await offer(DateTime(2026, 12, 23, 9), asked: true), isNull);
    });
  });

  group('a letter', () {
    final tuesday = DateTime(2026, 12, 29, 12);
    Future<Saved> letter(AppointmentDesk d, {String place = 'brief_zahlung'}) =>
        save(d, place: place, matter: '240 Euro', at: tuesday, dayOnly: true);

    test('stands beside the appointment, and each keeps its words', () async {
      final d = await loaded();
      await save(d);
      expect(await letter(d), Saved.yes);
      expect([for (final a in d.coming) a.place], ['bank', 'brief_zahlung']);
      final [bank, call] = d.coming;
      expect((bank.letter, call.letter), (false, true));
      expect((d.matterOf(bank.id), d.matterOf(call.id)), ('Konto', '240 Euro'));
      // Another letter takes the letter's place alone.
      await letter(d, place: 'brief_termin');
      expect([for (final a in d.coming) a.place], ['bank', 'brief_termin']);
      expect(d.matterOf(call.id), '');
      expect(d.matterOf(bank.id), 'Konto');
      // Another appointment that of the appointment.
      await save(d, place: 'arzt');
      expect([for (final a in d.coming) a.place], ['arzt', 'brief_termin']);
      // The next run has both, without a connection.
      backend.reachable = false;
      expect([for (final a in desk().coming) a.letter], [false, true]);
    });

    test('what it says stays on this phone and comes along', () async {
      final d = await loaded();
      await letter(d);
      final a = d.coming.single;
      expect((a.personal, a.kept), (true, false));
      await d.bring(a);
      expect(backend.puts.last['matter'], '240 Euro');
      expect(backend.puts.last['wording'], isNotNull);
    });

    test('the notification asks about the call and names no office', () async {
      final d = await loaded();
      await letter(d);
      await pumpEventQueue();
      final set = alerts.pending!;
      expect(set.at.toLocal(), DateTime(2026, 12, 29, 18));
      expect(set.body, startsWith('Wie war der Anruf?'));
      expect(set.body, isNot(contains('Zahlung')));
    });

    test('in Heute it is the call', () async {
      final d = await loaded();
      await letter(d);
      const place = AppointmentsPlace();
      expect(place.today(host), isNull);
      host.now = DateTime(2026, 12, 28, 10);
      expect(place.today(host)!.line.de, startsWith('Morgen rufst du'));
      host.now = DateTime(2026, 12, 29, 10);
      expect(place.today(host)!.line.de, startsWith('Heute rufst du'));
      host.now = DateTime(2026, 12, 29, 19);
      expect(place.today(host)!.line.de, 'Wie war der Anruf?');
    });
  });

  test('an answer this app cannot read takes no other with it', () {
    expect(
      Appointment.listFrom({
        'appointments': [
          {'id': 'new', 'shape': 2},
          Appointment.here(
            id: 'a',
            place: OfficePlace.fromJson(AppointmentsBackend.places.first),
            at: monday,
            dayOnly: true,
          ).toJson(),
        ],
      }).single.overAt,
      monday.add(const Duration(hours: 6)).toUtc(),
    );
  });

  test('every new one has an id the backend takes', () {
    final uuid = RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
    );
    final ids = {for (var i = 0; i < 50; i++) Appointment.newId()};
    expect(ids, hasLength(50));
    expect(ids.every(uuid.hasMatch), isTrue);
  });
}
