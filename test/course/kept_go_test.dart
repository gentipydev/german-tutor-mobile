import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/course/local_marks.dart';
import 'package:german_tutor_mobile/course/station.dart';
import 'package:german_tutor_mobile/course/today.dart';
import 'package:german_tutor_mobile/data/app_data.dart';
import 'package:german_tutor_mobile/data/db/app_database.dart';
import 'package:german_tutor_mobile/screens/topics_screen.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';
import 'package:german_tutor_mobile/topics/topic_run.dart';
import 'package:german_tutor_mobile/topics/topic_store.dart';

import '../data/fake_backend.dart';
import '../topics/fake_topics.dart';

/// The course's pure parts (2026-12-17, phase 1): a unit's go kept between
/// visits, what this phone has shown, the units in course order, and
/// today's plan.
void main() {
  group('a go kept between visits', () {
    test('comes back as it was left', () {
      final run = TopicRun([0, 2, 1, 3])
        ..show(0)
        ..show(1)
        ..answer(1, 0, right: true)
        ..answer(1, 1, right: false);
      expect(run.begun, isTrue);
      expect(run.firstOpen, 2);
      final back = TopicRun.restore(run.toJson(), [0, 2, 1, 3])!;
      expect(back.done(0), isTrue);
      expect(back.done(1), isTrue);
      expect((back.answerOf(1, 0), back.answerOf(1, 1)), (true, false));
      expect(back.open, [2, 3]);
      expect((back.correct, back.answered, back.total), (1, 2, 6));
      // The first answer still stands.
      expect(back.answer(1, 1, right: true), isFalse);
      expect(back.toJson(), run.toJson());
    });

    test('a fresh go has nothing begun and its first step open', () {
      final run = TopicRun([0, 1]);
      expect(run.begun, isFalse);
      expect(run.firstOpen, 0);
      run
        ..show(0)
        ..answer(1, 0, right: true);
      expect(run.firstOpen, isNull);
      expect(run.complete, isTrue);
    });

    test('a go at other steps is not taken up: the topic changed', () {
      final kept = (TopicRun([0, 2, 1])..show(0)).toJson();
      expect(TopicRun.restore(kept, [0, 2]), isNull);
      expect(TopicRun.restore(kept, [0, 3, 1]), isNull);
      expect(TopicRun.restore(kept, [0, 2, 1]), isNotNull);
    });

    test('what cannot be read is a fresh go', () {
      expect(TopicRun.restore(null, [1]), isNull);
      expect(TopicRun.restore('run', [1]), isNull);
      expect(TopicRun.restore({'per': 1}, [1]), isNull);
      expect(
        TopicRun.restore(
          {
            'per': [1],
            'answers': ['yes'],
            'shown': <int>[],
          },
          [1],
        ),
        isNull,
      );
      // An answer that isn't one is simply not given; a step that isn't
      // there is not shown.
      final odd = TopicRun.restore(
        {
          'per': [2],
          'answers': [
            [true, 'maybe'],
          ],
          'shown': [0, 7, 'x'],
        },
        [2],
      )!;
      expect((odd.answerOf(0, 0), odd.answerOf(0, 1)), (true, null));
    });
  });

  group('on the phone', () {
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

    test('a go, the checks shown and the peek are kept, never sent, and '
        'wiped with their owner', () async {
      final data = app();
      final store = TopicStore(data.topicsFor('mia'), ownerId: 'mia');
      await store.load();
      final writes = backend.writes.length;
      final run = (TopicRun([0, 2])..show(0)).toJson();
      await store.runs.keepRun('cafe', run);
      await store.marks.showChecks(['hallo']);
      await store.marks.markPeeked();
      store.dispose();

      backend.reachable = false;
      final again = TopicStore(app().topicsFor('mia'), ownerId: 'mia');
      await again.load();
      expect(again.runs.runOf('cafe'), run);
      expect(again.runs.runOf('hallo'), isNull);
      expect(again.marks.checksShown, {'hallo'});
      expect(again.marks.peeked, isTrue);
      expect(backend.writes, hasLength(writes), reason: 'never sent');

      await again.runs.keepRun('cafe', null);
      expect(again.runs.runOf('cafe'), isNull);
      // What else is kept there stays.
      expect(again.marks.checksShown, {'hallo'});
      again.dispose();

      backend.reachable = true;
      session = 'ben';
      final ben = TopicStore(data.topicsFor('ben'), ownerId: 'ben');
      await ben.load();
      expect(ben.marks.checksShown, isEmpty);
      expect(ben.marks.peeked, isFalse);
      expect(ben.runs.runOf('cafe'), isNull);
      ben.dispose();
    });

    test(
      'a source that keeps nothing on the phone keeps them for the run',
      () async {
        final store = TopicStore(FakeTopics(), ownerId: 'mia');
        expect(store.marks, isA<MemoryMarks>());
        expect(store.runs, isA<MemoryRuns>());
        await store.marks.showChecks(['cafe']);
        await store.runs.keepRun('cafe', {'per': <int>[]});
        expect(store.marks.checksShown, {'cafe'});
        expect(store.runs.runOf('cafe'), isNotNull);
        await store.runs.keepRun('cafe', null);
        expect(store.runs.runOf('cafe'), isNull);
        store.dispose();
      },
    );
  });

  group('the course\'s order and today\'s plan', () {
    List<Topic> level(
      String code, {
      Map<String, Set<Station>> stations = const {},
      Map<String, Json> progress = const {},
    }) =>
        TopicList.fromJson(listJson(stations: stations, progress: progress))
            .at(TopicLevel.fromWire(code)!);

    test('units come in course order; without the course, as they come', () {
      final a1 = level('A1');
      final shuffled = [a1[2], a1[0], a1[3], a1[1]];
      expect(
        TopicsScreen.ordered(shuffled, course: true).map((t) => t.id),
        a1.map((t) => t.id),
      );
      expect(TopicsScreen.ordered(shuffled, course: false), shuffled);
      // A topic without a place (not a unit) comes after the units.
      final b1 = level('B1');
      expect(TopicsScreen.ordered(b1, course: true), b1);
    });

    test('the unit to do next is the first one not finished', () {
      final all = {Station.words, Station.dialogue, Station.exercises};
      expect(TopicsScreen.upNext(level('A0'))!.id, 'hallo');
      expect(
        TopicsScreen.upNext(level('A0', stations: {'hallo': all}))!.id,
        'cafe',
      );
      expect(
        TopicsScreen.upNext(
          level(
            'A0',
            stations: {
              for (final id in ['hallo', 'cafe', 'woher', 'zahlen']) id: all,
            },
          ),
        ),
        isNull,
      );
    });

    test('today: the next station of the next unit', () {
      const today = NextStationToday();
      final fresh = today.planFor(level('A0'));
      expect(fresh.topicId, 'hallo');
      expect(fresh.line.de, 'Hallo! · Wörter');
      expect(fresh.line.en, 'Hello! · Words');

      final midway = today.planFor(
        level(
          'A0',
          stations: {
            'hallo': {Station.words},
          },
        ),
      );
      expect(midway.line.de, 'Hallo! · Dialog');
      expect((midway.next! as TodayStation).station, Station.dialogue);

      // A unit done before the course (a result) is done: the next unit.
      final returning = today.planFor(
        level('A1', progress: {'baecker': progressJson(11, 11)}),
      );
      expect(returning.topicId, 'supermarkt');
      expect(returning.line.de, 'Im Supermarkt · Wörter');
    });

    test('today, with every unit done, says so and leads to the topics', () {
      final all = {Station.words, Station.dialogue, Station.exercises};
      final plan = const NextStationToday().planFor(
        level(
          'A0',
          stations: {
            for (final id in ['hallo', 'cafe', 'woher', 'zahlen']) id: all,
          },
        ),
      );
      expect(plan.next, isA<TodayAllDone>());
      expect(plan.topicId, isNull);
      expect(plan.line.de, 'Alle Themen dieser Stufe sind fertig.');
    });

    test('today, before the topics are on the phone, still leads on', () {
      final plan = const NextStationToday().planFor(const []);
      expect(plan.next, isNull);
      expect(plan.topicId, isNull);
      expect(plan.line.de, isNotEmpty);
      // The tutor page's own words: never du or Sie.
      for (final line in [
        plan.line.de,
        const TodayPlan(TodayAllDone()).line.de,
      ]) {
        expect(line, isNot(matches(RegExp(r'\b(du|dein\w*|Sie|Ihr\w*)\b'))));
      }
    });
  });
}
