import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/appointments/appointment.dart';
import 'package:german_tutor_mobile/appointments/appointment_desk.dart';
import 'package:german_tutor_mobile/appointments/appointments_place.dart';
import 'package:german_tutor_mobile/appointments/practised.dart';
import 'package:german_tutor_mobile/course/allowance.dart';
import 'package:german_tutor_mobile/course/minutes_reminder.dart';
import 'package:german_tutor_mobile/course/notice_rule.dart';
import 'package:german_tutor_mobile/data/db/app_database.dart';
import 'package:german_tutor_mobile/data/doc_store.dart';
import 'package:german_tutor_mobile/data/outbox.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/live/call_request.dart';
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

    test('the next one comes before the question about the last', () async {
      Map<String, dynamic> of(String id, DateTime at) => Appointment.here(
        id: id,
        place: OfficePlace.fromJson(AppointmentsBackend.places.first),
        at: at,
        dayOnly: false,
      ).toJson();
      Future<TodayOffer?> of2(DateTime next) async {
        await docs.write(AppointmentDesk.mineKey, {
          'appointments': [
            of('before', DateTime(2026, 12, 22, 9)),
            of('last', DateTime(2026, 12, 23, 9)),
            of('next', next),
          ],
        });
        return place.today(host);
      }

      final today = await of2(DateTime(2026, 12, 24, 15));
      // (On the day itself: its card, day_card_test.)
      expect((today!.item, today.turn), ('next/card', TodayTurn.first));
      expect(today.line.de, startsWith('Heute'));
      final tomorrow = await of2(DateTime(2026, 12, 25, 9));
      expect((tomorrow!.item, tomorrow.turn), ('next', TodayTurn.first));
      // Not today and not tomorrow: he asks about the last one.
      final later = await of2(DateTime(2026, 12, 26, 9));
      expect((later!.item, later.turn), ('last', TodayTurn.turn));
    });
  });

  group('the reasons a place has a scene for', () {
    const lost = 'Ich habe meine Karte verloren.';
    setUp(() => backend.rounds = true);

    test('picked, one has its own sentences and facts, also without a '
        'connection', () async {
      final d = await loaded();
      backend.reachable = false;
      expect(await save(d, matter: lost), Saved.later);
      final here = d.coming.first;
      expect(here.phrases.first.de, lost);
      expect((here.personal, here.reason), (true, 'karte_verloren'));
      final bank = d.placeOf('bank')!;
      expect(bank.factsOf(here.reason).single.source, '§ 675l BGB');
      // Words of their own have the place's until the backend has written some.
      expect(bank.offered('Konto'), isNull);
      expect(bank.factsOf(null).single.source, '§ 34 ZKG');
      expect(bank.factsOf('general').single.source, '§ 34 ZKG');
      // The next run has it, too, and the backend gets the same.
      expect(desk().coming.first.reason, 'karte_verloren');
      backend.reachable = true;
      outbox.bringForward();
      while ((await outbox.waiting('mia')).isNotEmpty) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      await d.load();
      expect(backend.puts.last['matter'], lost);
      final there = d.coming.first;
      expect((there.waiting, there.reason), (false, 'karte_verloren'));
      expect(there.phrases, here.phrases);
    });

    test('where it is private, the phone sends the reason with the wording, '
        'and in no address', () async {
      final d = await loaded();
      await save(d, place: 'arzt', matter: 'Ich habe Schmerzen.');
      final a = d.coming.first;
      expect((a.personal, a.kept, a.reason), (true, false, 'schmerzen'));
      expect(d.placeOf('arzt')!.private, isTrue);
      expect(d.placeOf('bank')!.private, isFalse);
      await d.bring(a);
      expect((backend.puts.last['wording'] as Map)['reason'], 'schmerzen');
      for (final r in backend.requests) {
        expect('${r.url}', isNot(contains('schmerzen')));
      }
    });

    test('a backend from before has none, and no rounds', () async {
      backend.rounds = false;
      final d = await loaded();
      expect(d.rounds, 0);
      expect(d.placeOf('bank')!.reasons, isEmpty);
      await save(d, matter: lost);
      final a = d.coming.first;
      expect((a.reason, a.toJson().containsKey('reason')), (null, false));
      expect(d.placeOf('bank')!.factsOf(a.reason).single.source, '§ 34 ZKG');
      // Once it has them, so has the app; they stay without a connection.
      backend.rounds = true;
      await d.load();
      expect(d.rounds, 3);
      backend.reachable = false;
      expect(desk().rounds, 3);
      await d.load();
      expect(d.rounds, 3);
    });
  });

  group('the backend has lost it', () {
    setUp(() => backend.rounds = true);

    test('all of it is sent again, what is private too', () async {
      final d = await loaded();
      await save(d, place: 'arzt', matter: 'Ich habe Schmerzen.');
      final a = d.coming.first;
      backend.appointments.clear();
      final again = await d.sendAgain(a.id);
      expect(again!.phrases, a.phrases);
      expect(backend.appointments[a.id]!['reason'], 'schmerzen');
      expect(backend.puts.last['matter'], 'Ich habe Schmerzen.');
    });

    test('one it keeps itself, too', () async {
      final d = await loaded();
      await save(d);
      final a = d.coming.first;
      expect(a.kept, isTrue);
      backend.appointments.clear();
      expect((await d.sendAgain(a.id))!.phrases, a.phrases);
      expect(backend.appointments[a.id]!['phrases'], hasLength(3));
    });

    test('not sent, and one this phone does not have: nothing', () async {
      final d = await loaded();
      await save(d);
      backend.reachable = false;
      expect(await d.sendAgain(d.coming.first.id), isNull);
      backend.reachable = true;
      expect(await d.sendAgain('somebody-else'), isNull);
    });
  });

  group('what has worked', () {
    setUp(() => backend.rounds = true);

    /// How a rehearsal went, as the backend answers it.
    Map<String, dynamic> result(
      String call, {
      int round = 1,
      List<int> used = const [],
      bool done = true,
      bool ended = true,
    }) => {
      'id': call,
      'mode': 'mission',
      'end_reason': ended ? 'idle' : null,
      'mission': !ended
          ? null
          : {
              'appointment': 'x',
              'round': round,
              'used': used,
              'done': done,
              'turns': 7,
              'seconds': 120,
            },
    };
    Future<void> rehearsed(AppointmentDesk d, String call, {int? round = 1}) {
      final a = d.coming.first;
      return AppointmentDesk.rehearsed(
        host,
        alerts,
        CallRequest(
          play: 'appointments',
          item: a.id,
          round: round,
          phrases: a.phrases,
        ),
        call,
      );
    }

    test('stays with its sentences and its rounds', () async {
      final d = await loaded();
      await save(d, matter: 'Ich möchte ein Konto eröffnen.');
      var done = d.practised(d.coming.first);
      expect([done.sentences, done.rounds], [<int>{}, <int>{}]);
      backend.calls['c1'] = result('c1', used: [0, 2]);
      await rehearsed(d, 'c1');
      done = d.practised(d.coming.first);
      expect(
        [done.sentences, done.rounds],
        [
          {0, 2},
          {1},
        ],
      );
      expect(done.calls, isEmpty);
      // The next round adds to it. One that wasn't finished has its sentences.
      backend.calls['c2'] = result('c2', round: 2, used: [1], done: false);
      await rehearsed(d, 'c2', round: 2);
      done = desk().practised(d.coming.first);
      expect(
        [done.sentences, done.rounds],
        [
          {0, 1, 2},
          {1},
        ],
      );
      // Only moved: the same sentences.
      await save(
        d,
        id: d.coming.first.id,
        matter: 'Ich möchte ein Konto eröffnen.',
        at: DateTime(2026, 12, 29, 11),
      );
      expect(d.practised(d.coming.first).sentences, {0, 1, 2});
    });

    test('goes with the sentences', () async {
      final d = await loaded();
      await save(d, matter: 'Ich möchte ein Konto eröffnen.');
      final id = d.coming.first.id;
      backend.calls['c1'] = result('c1', used: [0, 1, 2]);
      await rehearsed(d, 'c1');
      await save(d, id: id, matter: 'Ich habe meine Karte verloren.');
      final done = d.practised(d.coming.first);
      expect([done.sentences, done.rounds], [<int>{}, <int>{}]);
      await d.delete(d.coming.first);
      expect(docs.peek(AppointmentDesk.practisedKey)!.json, isEmpty);
    });

    test('a result that comes late never lands on other sentences', () async {
      final d = await loaded();
      await save(d, matter: 'Ich möchte ein Konto eröffnen.');
      final id = d.coming.first.id;
      backend.calls['old'] = result('old', ended: false);
      await rehearsed(d, 'old');
      await save(d, id: id, matter: 'Ich habe meine Karte verloren.');
      backend.calls['old'] = result('old', used: [0, 1, 2]);
      final later = await loaded();
      expect(later.practised(later.coming.first).sentences, isEmpty);
      // Nor when the next rehearsal has begun while it was on its way.
      final other = const Practised(said: ['Neu.']).waitingFor('new');
      final late = MissionResult.fromJson(result('old', used: [0])['mission']);
      expect(other.heard('old', late), same(other));
    });

    test('a call that has only begun has no result yet', () {
      // As the row stands from its first moment on, before anybody has spoken.
      const begun = {'appointment': 'a1', 'round': 2, 'begun': true};
      expect(MissionResult.fromJson(begun), isNull);
      final record = CallRecord.fromJson({
        'id': 'c1',
        'mode': 'mission',
        'mission': begun,
      })!;
      expect(record.ended, isFalse);
      expect(record.mission, isNull);
      final how = MissionResult.fromJson({
        ...begun,
        'used': [1],
        'done': true,
        'turns': 4,
        'seconds': 80.0,
      })!;
      expect(
        [how.usedAt, how.round, how.done],
        [
          [1],
          2,
          true,
        ],
      );
    });

    test('no more than three calls are waited for', () {
      var all = const Practised(said: ['Eins.']);
      for (final call in ['a', 'b', 'c', 'b', 'd']) {
        all = all.waitingFor(call);
      }
      expect(all.calls, ['c', 'b', 'd']);
      final how = MissionResult.fromJson({
        'used': [0, 7],
        'round': 3,
        'done': true,
      });
      final kept = Practised.fromJson(all.heard('b', how).toJson())!;
      expect(kept.calls, ['c', 'd']);
      expect(
        [kept.sentences, kept.rounds],
        [
          {0},
          {3},
        ],
      );
      expect(Practised.fromJson('something else'), isNull);
    });

    test('is asked for again while the backend writes it', () async {
      final d = await loaded();
      await save(d);
      backend.calls['c1'] = result('c1', ended: false);
      await rehearsed(d, 'c1');
      expect(d.practised(d.coming.first).calls, ['c1']);
      expect(d.practised(d.coming.first).rounds, isEmpty);
      // The page, opened again, asks for it itself.
      backend.calls['c1'] = result('c1', used: [1]);
      final later = await loaded();
      expect(later.practised(later.coming.first).sentences, {1});
      expect(later.practised(later.coming.first).calls, isEmpty);
    });

    test('one the backend knows nothing of is asked for once', () async {
      final d = await loaded();
      await save(d);
      await rehearsed(d, 'gone');
      expect(d.practised(d.coming.first).calls, isEmpty);
      // Without a connection it waits.
      backend.reachable = false;
      await rehearsed(d, 'c2');
      expect(d.practised(d.coming.first).calls, ['c2']);
    });

    test('of a call that stopped in the middle there is nothing', () async {
      final d = await loaded();
      await save(d);
      // (Ended by the backend's tidying up: a row without a result.)
      backend.calls['c1'] = {
        ...result('c1', ended: false),
        'end_reason': 'error',
      };
      await rehearsed(d, 'c1');
      final done = d.practised(d.coming.first);
      expect(
        [done.sentences, done.rounds, done.calls],
        [<int>{}, <int>{}, <String>[]],
      );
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
      expect(place.today(host)!.line.de, startsWith('Heute: alles für den'));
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
