import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/course/course_switches.dart';
import 'package:german_tutor_mobile/course/station.dart';
import 'package:german_tutor_mobile/data/app_data.dart';
import 'package:german_tutor_mobile/data/db/app_database.dart';
import 'package:german_tutor_mobile/data/outbox.dart';
import 'package:german_tutor_mobile/data/topic_repository.dart';
import 'package:german_tutor_mobile/learner/learner_api.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';
import 'package:german_tutor_mobile/topics/topic_store.dart';

import '../data/fake_backend.dart';
import '../topics/fake_topics.dart';

/// The course's data on the phone (2026-12-17, phase 1): the units as the
/// set `topics.v3` gives them, the stations (shown at once, sent through the
/// outbox, wiped with the learner), what a result from before stands for,
/// and the backend's switches.
void main() {
  late FakeBackend backend;
  late AppDatabase db;
  String? session = 'mia';

  setUp(() {
    backend = FakeBackend();
    db = AppDatabase(NativeDatabase.memory());
    session = 'mia';
  });

  tearDown(() => db.close());

  AppData app() => memoryAppData(
    api: backend.api(token: () => session),
    currentUser: () => session,
    database: db,
  );

  Future<void> idle() => Future<void>.delayed(const Duration(milliseconds: 30));

  group('a unit', () {
    test('has its place, its mission and ids on its words and lines', () {
      final cafe = TopicDetail.fromJson(detailJson('cafe'));
      final course = cafe.topic.course!;
      expect(course.unit, 2);
      final m = course.mission;
      expect(
        (m.role(feminine: true), m.role(feminine: false)),
        ('Kellnerin', 'Kellner'),
      );
      expect(
        m.openingF,
        'Wir spielen: Du bist im Café, ich bin die Kellnerin.',
      );
      expect(m.phrases.map((p) => p.de), [
        'Einen Kaffee, bitte.',
        'Ja, bitte.',
        'Und ein Wasser.',
      ]);
      expect(m.situationEn, isNotEmpty);
      expect(cafe.words.map((w) => w.id), [
        'kaffee',
        'tee',
        'milch',
        'zucker',
        'wasser',
        'bitte',
      ]);
      final dialogue = cafe.steps.whereType<DialogueStep>().single;
      expect(dialogue.lines.map((l) => l.id), ['l1', 'l2', 'l3', 'l4']);
    });

    test('a preparation is no unit', () {
      expect(
        TopicDetail.fromJson(detailJson('homeoffice')).topic.course,
        isNull,
      );
    });

    test('a course the app cannot read leaves the topic a topic', () {
      final json = detailJson('cafe');
      json['course'] = {'unit': 2, 'mission': 'later'};
      final detail = TopicDetail.fromJson(json);
      expect(detail.topic.course, isNull);
      expect(detail.steps, isNotEmpty);
    });

    test('its stations are those of the steps this app shows, in order', () {
      // Hören and Grammatik come with later phases: not shown, no station.
      expect(TopicDetail.fromJson(detailJson('baecker')).topic.stations, [
        Station.words,
        Station.dialogue,
        Station.exercises,
      ]);
      expect(TopicDetail.fromJson(detailJson('homeoffice')).topic.stations, [
        Station.reading,
        Station.expressions,
        Station.exercises,
        Station.argue,
      ]);
      final detail = TopicDetail.fromJson(detailJson('baecker'));
      expect(detail.stationOfStep.take(3), [
        Station.words,
        Station.dialogue,
        Station.exercises,
      ]);
      expect(detail.firstStepOf(Station.exercises), 2);
      expect(detail.firstStepOf(Station.argue), isNull);
    });

    test('every step kind the app shows belongs to a station', () {
      for (final kind in TopicStep.shown) {
        expect(Station.ofKind(kind), isNotNull, reason: kind);
      }
      expect(Station.ofKind('essay'), isNull);
      expect(Station.fromWire('sprechzeit'), Station.sprechzeit);
      expect(Station.fromWire('pause'), isNull);
    });
  });

  group('done, next, finished', () {
    Topic topic(
      String id, {
      Set<Station> stations = const {},
      Map<String, dynamic>? progress,
    }) {
      final json = detailJson(id, stations: stations);
      json['progress'] = progress;
      return TopicDetail.fromJson(json).topic;
    }

    test('a new unit: nothing done, its words next', () {
      final t = topic('cafe');
      expect(t.done, isEmpty);
      expect(t.next, Station.words);
      expect(t.finished, isFalse);
    });

    test('stations reported, in any order: the next is the first open one', () {
      final t = topic('cafe', stations: {Station.words, Station.exercises});
      expect(t.next, Station.dialogue);
      expect(t.finished, isFalse);
      expect(
        topic(
          'cafe',
          stations: {Station.words, Station.dialogue, Station.exercises},
        ).finished,
        isTrue,
      );
    });

    test('a training with a result from before counts words, dialogue and '
        'exercises as done', () {
      final t = topic('baecker', progress: progressJson(11, 11));
      expect(t.reported, isEmpty);
      expect(t.done, Station.carried);
      expect(t.finished, isTrue);
      expect(t.next, isNull);
    });

    test('a preparation is finished with every station done; a result alone '
        'does not say so', () {
      final skipped = topic('homeoffice', progress: progressJson(2, 2));
      expect(skipped.done, isEmpty);
      expect(skipped.finished, isFalse);
      final all = topic(
        'homeoffice',
        stations: {
          Station.reading,
          Station.expressions,
          Station.exercises,
          Station.argue,
        },
      );
      expect(all.finished, isTrue);
    });

    test('a station of another format, or one this app does not know, is '
        'ignored', () {
      final json = detailJson('cafe');
      json['stations'] = {
        'argue': '2026-12-17T09:00:00Z',
        'pause': '2026-12-17T09:00:00Z',
        'words': '2026-12-17T09:00:00Z',
      };
      final t = TopicDetail.fromJson(json).topic;
      expect(t.reported, {Station.argue, Station.words});
      expect(t.next, Station.dialogue);
    });
  });

  group('stations through the phone', () {
    test('a station done shows at once, goes to the backend once, and is '
        'there after a restart', () async {
      final data = app();
      final store = TopicStore(data.topicsFor('mia'), ownerId: 'mia');
      await store.load();
      expect(store.topicOf('cafe')!.done, isEmpty);

      await store.stationDone('cafe', Station.words);
      expect(store.topicOf('cafe')!.done, {Station.words});
      expect(store.detailOf('cafe')!.topic.done, {Station.words});
      await idle();
      expect(backend.stations['mia']!['cafe']!.keys, ['words']);
      expect(backend.writes, ['POST /v1/topics/cafe/stations']);
      final sent = backend.requests.lastWhere((r) => r.method == 'POST');
      expect(sent.headers['Idempotency-Key'], isNotNull);

      // Again: already reported, nothing more is sent.
      await store.stationDone('cafe', Station.words);
      await idle();
      expect(backend.writes, hasLength(1));
      store.dispose();

      backend.reachable = false;
      final later = TopicStore(app().topicsFor('mia'), ownerId: 'mia');
      await later.load();
      expect(later.topicOf('cafe')!.done, {Station.words});
      later.dispose();
    });

    test(
      'offline it is kept, shown, and sent when the backend is back',
      () async {
        final data = app();
        final store = TopicStore(data.topicsFor('mia'), ownerId: 'mia');
        await store.load();
        backend.reachable = false;
        await store.stationDone('baecker', Station.dialogue);
        expect(store.topicOf('baecker')!.done, {Station.dialogue});
        expect(backend.stations, isEmpty);
        expect(
          await data.outbox.waiting('mia', kind: OpKind.stationDone),
          hasLength(1),
        );
        store.dispose();

        // A restart, still offline: the mark is there from the queue.
        final again = TopicStore(app().topicsFor('mia'), ownerId: 'mia');
        await again.load();
        expect(again.topicOf('baecker')!.done, {Station.dialogue});

        backend.reachable = true;
        data.outbox.bringForward();
        await idle();
        expect(backend.stations['mia']!['baecker']!.keys, ['dialogue']);
        expect(await data.outbox.waiting('mia'), isEmpty);
        expect(again.topicOf('baecker')!.done, {Station.dialogue});
        again.dispose();
      },
    );

    test('one the backend refuses is taken back', () async {
      final data = app();
      final store = TopicStore(data.topicsFor('mia'), ownerId: 'mia');
      await store.load();
      // Not one of this unit's (a preparation's station).
      await data
          .topicsFor('mia')
          .stationDone('cafe', Station.argue, DateTime.utc(2026, 12, 17));
      await idle();
      expect(await data.outbox.waiting('mia'), isEmpty);
      expect(backend.stations, isEmpty);
      expect(store.topicOf('cafe')!.reported, isEmpty);
      store.dispose();
    });

    test(
      'another learner never sees them: they are wiped with their owner',
      () async {
        final data = app();
        final mia = TopicStore(data.topicsFor('mia'), ownerId: 'mia');
        await mia.load();
        await mia.stationDone('cafe', Station.words);
        await idle();
        mia.dispose();

        session = 'ben';
        final ben = TopicStore(data.topicsFor('ben'), ownerId: 'ben');
        await ben.load();
        expect(ben.topicOf('cafe')!.done, isEmpty);
        expect(data.docsFor('mia'), isNull);
        ben.dispose();
      },
    );

    test(
      'a result from before the course comes with its three stations',
      () async {
        backend.progress['mia'] = {'arzt': progressJson(12, 12, total: 15)};
        final store = TopicStore(app().topicsFor('mia'), ownerId: 'mia');
        await store.load();
        expect(store.topicOf('arzt')!.reported, Station.carried);
        expect(store.topicOf('arzt')!.finished, isTrue);
        store.dispose();
      },
    );

    test(
      'a go is scored on the steps shown, and the backend takes it',
      () async {
        final store = TopicStore(app().topicsFor('mia'), ownerId: 'mia');
        await store.load();
        final detail = store.detailOf('arzt')!;
        // 15 questions in the classic kinds; the unit's whole count is 18.
        expect((detail.questions, detail.topic.questions), (15, 18));
        final result = await store.finished('arzt', 12, detail.questions);
        expect(result!.progress.bestTotal, 15);
        store.dispose();
      },
    );
  });

  group('a source without a queue', () {
    test(
      'a station that could not be sent goes again at the next load',
      () async {
        final source = FakeTopics();
        final store = TopicStore(source, ownerId: 'mia');
        await store.load();
        source.failingStation = const ApiException(ApiFailure.offline, 'x');
        await store.stationDone('cafe', Station.words);
        expect(store.topicOf('cafe')!.done, {Station.words});
        expect(source.stations, isEmpty);

        source.failingStation = null;
        await store.load();
        await idle();
        expect(source.stationsSent, [('cafe', Station.words)]);
        expect(store.topicOf('cafe')!.done, {Station.words});
        store.dispose();
      },
    );
  });

  group('with a backend from before the course', () {
    test(
      'the topics come in the classic kinds, no unit, and work as before',
      () async {
        backend = FakeBackend(course: false);
        final data = app();
        final store = TopicStore(data.topicsFor('mia'), ownerId: 'mia');
        await store.load();
        expect(store.list!.topics, hasLength(28));
        final cafe = store.detailOf('cafe')!;
        expect(cafe.topic.course, isNull);
        expect(cafe.questions, cafe.topic.questions);
        final result = await store.finished('cafe', 5, cafe.questions);
        expect(result!.first, isTrue);
        // A result still stands for its three stations.
        expect(store.topicOf('cafe')!.finished, isTrue);
        store.dispose();
      },
    );

    test('what the phone kept as topics.v2 shows until the course\'s set is '
        'here', () async {
      final data = app();
      await data.claim('mia');
      await data.content.put(
        TopicRepository.setBefore,
        'kept-before',
        backend.classicContent,
      );
      backend.reachable = false;
      final store = TopicStore(data.topicsFor('mia'), ownerId: 'mia');
      await store.load();
      expect(store.list!.topics, hasLength(28));
      expect(store.topicOf('cafe')!.course, isNull);

      backend.reachable = true;
      await store.load();
      expect(store.topicOf('cafe')!.course!.unit, 2);
      store.dispose();
    });
  });

  group('the switches', () {
    test('read from the start-up call, and kept for offline', () async {
      backend.courseLevels = ['A0', 'A1'];
      backend.limitLevels = [];
      final data = app();
      final api = LearnerApi(
        api: data.api,
        data: data.learners,
        userId: () => session,
      );
      expect(api.courseSwitches, CourseSwitches.none);
      await api.me();
      final switches = api.courseSwitches;
      expect(switches.courseFor(CefrLevel.a0), isTrue);
      expect(switches.courseFor(CefrLevel.a2), isFalse);
      expect(switches.limitsFor(CefrLevel.a0), isFalse);

      backend.reachable = false;
      final later = LearnerApi(
        api: data.api,
        data: app().learners,
        userId: () => session,
      );
      expect(await later.onboarded(), isTrue);
      expect(later.courseSwitches.courseFor(CefrLevel.a1), isTrue);
    });

    test('a backend that says nothing switches nothing on', () async {
      backend = FakeBackend(course: false);
      final data = app();
      final api = LearnerApi(
        api: data.api,
        data: data.learners,
        userId: () => session,
      );
      await api.me();
      expect(api.courseSwitches, CourseSwitches.none);
      expect(api.courseSwitches.courseFor(CefrLevel.a0), isFalse);
    });

    test('anything else there reads as nothing', () {
      expect(CourseSwitches.fromBootstrap(null), CourseSwitches.none);
      expect(
        CourseSwitches.fromBootstrap({'course': 'on'}),
        CourseSwitches.none,
      );
      final some = CourseSwitches.fromBootstrap({
        'course': {
          'levels': ['A0', 7, 'B1'],
          'limit_levels': null,
        },
      });
      expect(some.levels, {'A0', 'B1'});
      expect(some.limitLevels, isEmpty);
      expect(some.courseFor(null), isFalse);
      expect(some.courseFor(CefrLevel.b1), isTrue);
    });
  });
}
