import 'dart:async';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter/widgets.dart' show SizedBox;
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/course/station.dart';
import 'package:german_tutor_mobile/course/today.dart';
import 'package:german_tutor_mobile/data/app_data.dart';
import 'package:german_tutor_mobile/data/db/app_database.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/screens/topics_screen.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';
import 'package:german_tutor_mobile/topics/topic_run.dart';
import 'package:german_tutor_mobile/topics/topic_store.dart';
import 'package:german_tutor_mobile/widgets/progress_dot.dart';
import 'package:german_tutor_mobile/widgets/topics/exercise_view.dart';
import 'package:german_tutor_mobile/widgets/topics/topic_card.dart';
import 'package:german_tutor_mobile/widgets/topics/training_view.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../data/fake_backend.dart';
import '../topics/topic_harness.dart';
import 'course_harness.dart';
import 'fake_today.dart';

/// The course offline (2026-12-17), through the real repository on a
/// database in memory: after one load with the backend there, the phone
/// alone shows the course's page (marks, "Als Nächstes"), takes a station
/// done and sends it when the backend is back, takes up a kept go, and
/// knows today's plan.
void main() {
  late FakeBackend backend;
  late AppDatabase db;
  const session = 'mia';

  setUp(() {
    backend = FakeBackend()..profile(session, level: 'A0');
    db = AppDatabase(
      DatabaseConnection(
        NativeDatabase.memory(),
        closeStreamsSynchronously: true,
      ),
    );
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
  });
  tearDown(() => db.close());

  /// The app, started (again) on the same phone.
  AppData app() => memoryAppData(
    api: backend.api(token: () => session),
    currentUser: () => session,
    database: db,
  );

  /// Real time for the database and the backend's answers.
  Future<void> real(WidgetTester tester, [int ms = 60]) =>
      tester.runAsync(() => Future<void>.delayed(Duration(milliseconds: ms)));

  /// The pages on the test's clock, the database and the backend in real
  /// time, by turns.
  Future<void> settle(WidgetTester tester, [int turns = 4]) async {
    for (var i = 0; i < turns; i++) {
      await real(tester);
      await frames(tester, 200);
    }
  }

  /// A run of the app with the backend there: the topics read, and [did]
  /// done; everything it sends is sent before it ends. (All of it in real
  /// time, with an app of its own: nothing of it is awaited on the test's
  /// clock.)
  Future<void> online(
    WidgetTester tester, [
    Future<void> Function(TopicStore store)? did,
  ]) async {
    backend.reachable = true;
    await tester.runAsync(() async {
      final store = TopicStore(app().topicsFor(session), ownerId: session);
      await store.load();
      await did?.call(store);
      await Future<void>.delayed(const Duration(milliseconds: 80));
      store.dispose();
    });
  }

  /// The app started again without the backend: the topics as the phone
  /// has them, read as the page reads them.
  Future<({AppData data, TopicStore store})> offline(
    WidgetTester tester,
  ) async {
    backend.reachable = false;
    final data = app();
    final store = TopicStore(data.topicsFor(session), ownerId: session);
    addTearDown(() {
      if (!store.isDisposed) store.dispose();
    });
    unawaited(store.load());
    for (var i = 0; i < 20; i++) {
      await settle(tester, 1);
      if (!store.loading && (store.list != null || store.error != null)) break;
    }
    return (data: data, store: store);
  }

  /// The end of a run of the app: nothing of it is tried again later.
  Future<void> ends(WidgetTester tester, AppData data) async {
    data.outbox.stop();
    await settle(tester, 1);
  }

  /// What waits on the phone to be sent.
  Future<int> waiting(WidgetTester tester) async => (await tester.runAsync(
    () async => (await db.select(db.outboxEntries).get()).length,
  ))!;

  testWidgets('the course\'s page from the phone: marks, the check, "Als '
      'Nächstes" on the right unit, in course order', (tester) async {
    await online(tester, (store) async {
      for (final station in allThree) {
        await store.stationDone('hallo', station);
      }
      await store.stationDone('cafe', Station.words);
    });
    expect(backend.stations[session]!['hallo']!.keys, hasLength(3));
    final writes = backend.writes.length;

    final phone = await offline(tester);
    expect(phone.store.list, isNotNull, reason: 'the phone has the topics');
    await showTopics(tester, phone.store, settle: 600);
    await settle(tester);
    await frames(tester, 2000);
    expect(shownOrder(tester), unitsOf('A0'));
    expect(filledOn(tester, 'hallo'), 3);
    expect(filledOn(tester, 'cafe'), 1);
    expect(filledOn(tester, 'woher'), 0);
    expect(upNextOn(tester), ['cafe']);
    expect(find.text(TopicCard.upNextLabel), findsOneWidget);
    expect(
      find.descendant(of: unitCard('hallo'), matching: find.byType(TopicCheck)),
      findsOneWidget,
    );
    // An A0 learner's English, as the backend said it when it was there.
    expect(find.text(TopicCard.upNextLabelEn), findsOneWidget);
    expect(find.text(TopicsScreen.courseSubtitleEn), findsOneWidget);
    expect(backend.writes, hasLength(writes), reason: 'nothing was sent');
    expect(tester.takeException(), isNull);
    await ends(tester, phone.data);
  });

  testWidgets('a station done offline shows at once, waits on the phone, '
      'and goes when the backend is back', (tester) async {
    await online(tester);
    expect(backend.stations, isEmpty);

    final phone = await offline(tester);
    await showTopics(tester, phone.store, settle: 600);
    await settle(tester);
    await frames(tester, 1500);
    expect(filledOn(tester, 'hallo'), 0);

    // The first unit: its words looked at, then left.
    await openUnit(tester, 'hallo');
    await settle(tester, 2);
    expect(training(tester).course, isTrue);
    await leave(tester);
    await settle(tester);
    expect(find.byType(TrainingView), findsNothing);
    expect(filledOn(tester, 'hallo'), 1);
    expect(phone.store.topicOf('hallo')!.done, {Station.words});
    expect(backend.stations, isEmpty, reason: 'not sent yet');
    expect(await waiting(tester), 1);

    // The backend is back.
    backend.reachable = true;
    phone.data.outbox.bringForward();
    await settle(tester);
    expect(backend.stations[session]!['hallo']!.keys, ['words']);
    expect(await waiting(tester), 0);
    // The page shows the same: nothing jumped.
    expect(filledOn(tester, 'hallo'), 1);
    expect(upNextOn(tester), ['hallo']);
    expect(tester.takeException(), isNull);
    await ends(tester, phone.data);
  });

  testWidgets('a station done offline is there after a restart, still '
      'offline', (tester) async {
    await online(tester);
    final first = await offline(tester);
    unawaited(first.store.stationDone('hallo', Station.words));
    await settle(tester, 2);
    unawaited(first.store.stationDone('hallo', Station.dialogue));
    await settle(tester, 2);
    expect(await waiting(tester), 2);
    await ends(tester, first.data);
    first.store.dispose();

    final again = await offline(tester);
    await showTopics(tester, again.store, settle: 600);
    await settle(tester);
    await frames(tester, 1500);
    expect(filledOn(tester, 'hallo'), 2);
    expect(upNextOn(tester), ['hallo']);
    expect(backend.stations, isEmpty);
    await ends(tester, again.data);
  });

  testWidgets('a kept go is taken up offline, after a restart: the same '
      'step, the earlier ones done', (tester) async {
    await online(tester);
    // The first visit, offline: the words, and the dialogue's two picks.
    final first = await offline(tester);
    await showTopics(tester, first.store, settle: 600);
    await settle(tester);
    await frames(tester, 1500);
    final detail = first.store.detailOf('cafe')!;
    await openUnit(tester, 'cafe');
    await settle(tester, 2);
    await swipe(tester);
    await answer(tester, detail.steps[1]);
    await settle(tester, 2);
    await leave(tester);
    await settle(tester);
    expect(filledOn(tester, 'cafe'), 2);
    await tester.pumpWidget(const SizedBox());
    await settle(tester, 2);
    await ends(tester, first.data);
    first.store.dispose();

    // The app again, still offline.
    final again = await offline(tester);
    final kept = TopicRun.restore(again.store.runs.runOf('cafe'), [
      for (final s in detail.steps) s.questions,
    ]);
    expect(kept, isNotNull, reason: 'the phone kept the go');
    expect(kept!.open, [2, 3, 4]);
    await showTopics(tester, again.store, settle: 600);
    await settle(tester);
    await frames(tester, 1500);
    expect(filledOn(tester, 'cafe'), 2);
    await openUnit(tester, 'cafe');
    await settle(tester, 2);
    expect(pageOf(tester), 2);
    expect(marks(tester), [
      StepMark.done,
      StepMark.done,
      StepMark.current,
      StepMark.waiting,
      StepMark.waiting,
    ]);
    expect(find.byType(ExerciseStepView).hitTestable(), findsOneWidget);
    // Never sent: a go is the phone's own.
    expect(backend.stations, isEmpty);
    expect(backend.progress, isEmpty);
    expect(tester.takeException(), isNull);
    await ends(tester, again.data);
  });

  testWidgets('a unit finished offline: its result waits with its stations, '
      'and all of it goes when the backend is back', (tester) async {
    await online(tester);
    final phone = await offline(tester);
    await showTopics(tester, phone.store, settle: 600);
    await settle(tester);
    await frames(tester, 1500);
    final detail = phone.store.detailOf('cafe')!;
    await openUnit(tester, 'cafe');
    await settle(tester, 2);
    await swipe(tester);
    for (var i = 1; i < detail.steps.length; i++) {
      await doStep(tester, detail, i);
      await real(tester);
    }
    expect(onFertig(tester), isTrue);
    await settle(tester);
    expect(phone.store.topicOf('cafe')!.finished, isTrue);
    expect(phone.store.runs.runOf('cafe'), isNull);
    expect(backend.progress, isEmpty);

    backend.reachable = true;
    phone.data.outbox.bringForward();
    await settle(tester, 6);
    expect(backend.stations[session]!['cafe']!.keys.toSet(), {
      'words',
      'dialogue',
      'exercises',
    });
    final sent = backend.progress[session]!['cafe']!;
    expect((sent['last_correct'], sent['last_total']), (7, 7));
    expect(sent['times_done'], 1);
    expect(await waiting(tester), 0);
    expect(tester.takeException(), isNull);
    await ends(tester, phone.data);
  });

  group('today\'s plan, offline', () {
    List<Topic> units(TopicStore store, CefrLevel level) =>
        TopicsScreen.ordered(
          store.list!.at(TopicLevel.ofLearner(level)),
          course: true,
        );

    /// The topics read once with the backend there ([did] done then), then
    /// the app again without it.
    Future<TopicStore> restarted([
      Future<void> Function(TopicStore store)? did,
    ]) async {
      final first = TopicStore(app().topicsFor(session), ownerId: session);
      await first.load();
      await did?.call(first);
      await Future<void>.delayed(const Duration(milliseconds: 60));
      first.dispose();
      backend.reachable = false;
      final store = TopicStore(app().topicsFor(session), ownerId: session);
      addTearDown(store.dispose);
      await store.load();
      return store;
    }

    test('from the phone\'s topics: the next station of the first unit not '
        'finished', () async {
      final store = await restarted((store) async {
        for (final station in allThree) {
          await store.stationDone('hallo', station);
        }
        await store.stationDone('cafe', Station.words);
      });
      final plan = planOver(units(store, CefrLevel.a0));
      expect(unitOf(plan), 'cafe');
      expect(plan.line, (de: 'Im Café · Dialog', en: 'At the café · Dialogue'));

      // A station done offline moves it on at once.
      await store.stationDone('cafe', Station.dialogue);
      final next = planOver(units(store, CefrLevel.a0));
      expect(unitOf(next), 'cafe');
      expect(next.line.de, 'Im Café · Übungen');
      await store.stationDone('cafe', Station.exercises);
      expect(
        unitOf(planOver(units(store, CefrLevel.a0), offline: true)),
        'woher',
      );
      expect(backend.stations[session]!['cafe']!.keys, ['words']);

      // Another level's plan is its own.
      final a2 = planOver(units(store, CefrLevel.a2));
      expect(a2.line.de, 'Beim Arzt · Wörter');
    });

    test('a unit with a result from before the course is done, offline '
        'too', () async {
      backend.progress[session] = {
        'hallo': {
          'best_correct': 6,
          'best_total': 7,
          'last_correct': 6,
          'last_total': 7,
          'times_done': 1,
          'first_done_at': '2026-12-15T10:00:00+00:00',
          'last_done_at': '2026-12-15T10:00:00+00:00',
        },
      };
      final store = await restarted();
      final plan = planOver(units(store, CefrLevel.a0));
      expect(plan.line.de, 'Im Café · Wörter');
    });

    test('a phone that never had the topics has no plan yet, and says so '
        'without a unit', () async {
      backend.reachable = false;
      final store = TopicStore(app().topicsFor(session), ownerId: session);
      addTearDown(store.dispose);
      await store.load();
      expect(store.list, isNull);
      final plan = planOver(const []);
      expect(plan.next, isNull);
      expect(unitOf(plan), isNull);
      expect(plan.line.de, 'Weiter im Kurs.');
    });

    // (The Stufen-Check since the course's phase 4: it needs no network.)
    test('every unit done on the phone: the Stufen-Check, offline', () async {
      final store = await restarted((store) async {
        for (final id in unitsOf('A0')) {
          for (final station in allThree) {
            await store.stationDone(id, station);
          }
        }
      });
      final plan = planOver(
        units(store, CefrLevel.a0),
        level: CefrLevel.a0,
        offline: true,
      );
      expect(plan.items.single, isA<TodayLevelCheck>());
    });
  });
}
