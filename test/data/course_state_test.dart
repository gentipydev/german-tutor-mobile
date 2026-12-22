// The course's state on the phone (phase 4): review cards, grammar marks and
// days of practice, kept at once, sent through the outbox, folded with the
// backend's (a new phone starts where the last one was), wiped with the
// learner; and the grammar cards, kept like the topics.
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/course/station.dart';
import 'package:german_tutor_mobile/data/app_data.dart';
import 'package:german_tutor_mobile/data/course_state_repository.dart';
import 'package:german_tutor_mobile/data/db/app_database.dart';
import 'package:german_tutor_mobile/grammar/grammar.dart';
import 'package:german_tutor_mobile/grammar/practice.dart';
import 'package:german_tutor_mobile/topics/topic_store.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import 'fake_backend.dart';

void main() {
  late FakeBackend backend;
  final databases = <AppDatabase>[];
  var now = DateTime.utc(2026, 12, 17, 18);
  String? session = 'mia';

  setUp(() {
    backend = FakeBackend(grammar: true);
    now = DateTime.utc(2026, 12, 17, 18);
    session = 'mia';
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    GrammarSet.current = GrammarSet.none;
  });
  tearDown(() async {
    GrammarSet.current = GrammarSet.none;
    for (final db in databases) {
      await db.close();
    }
    databases.clear();
  });

  /// A phone of its own (its own database).
  AppData phone() {
    final db = AppDatabase(
      DatabaseConnection(
        NativeDatabase.memory(),
        closeStreamsSynchronously: true,
      ),
    );
    databases.add(db);
    return memoryAppData(
      api: backend.api(token: () => session),
      currentUser: () => session,
      database: db,
      clock: () => now,
    );
  }

  Future<void> idle() => Future<void>.delayed(const Duration(milliseconds: 60));

  test('an answer is kept at once and sent when the review ends', () async {
    final data = phone();
    final mine = data.courseStateFor('mia');
    await mine.keepCards({
      'word:baecker/brot': {'n': 1},
    });
    await mine.keepCards({
      'word:baecker/kasse': {'n': 1},
    });
    expect(mine.cards.keys, hasLength(2));
    await idle();
    expect(backend.writes, isEmpty);
    await mine.sendKept();
    await idle();
    expect(backend.writes, ['POST /v1/me/course/cards']);
    expect(backend.courseCards['mia']!.keys, hasLength(2));
    // Nothing more to send.
    await mine.sendKept();
    await idle();
    expect(backend.writes, hasLength(1));
  });

  test('a new phone gets the same state', () async {
    final first = phone().courseStateFor('mia');
    await first.saveCards({
      'word:baecker/brot': {'n': 3, 's': 12.5},
    });
    first.practisedNow('case.accusative');
    await first.addPractice('2026-12-16', seconds: 300);
    await first.addPractice('2026-12-17', seconds: 120, live: 60);
    await idle();
    final second = phone().courseStateFor('mia');
    await second.warm();
    expect(second.cards, isEmpty);
    await second.refresh();
    expect(second.cards['word:baecker/brot']!.state, {'n': 3, 's': 12.5});
    expect(second.practised('case.accusative'), isTrue);
    expect(second.days.map((k, v) => MapEntry(k, (v.seconds, v.live))), {
      '2026-12-16': (300, 0),
      '2026-12-17': (120, 60),
    });
  });

  test('a round\'s answers are kept as they come; it counts once it is '
      'finished, and goes out then', () async {
    final mine = phone().courseStateFor('mia');
    await mine.warm();
    mine
      ..answered('case.accusative', 'aaaaaa', right: true)
      ..answered('case.accusative', 'bbbbbb', right: false);
    // (Known at once, without a pause between.)
    expect(
      mine.marksOf('case.accusative'),
      const PracticeMarks(right: {'aaaaaa'}, missed: {'bbbbbb'}),
    );
    expect(mine.practised('case.accusative'), isFalse);
    await idle();
    expect(backend.writes, isEmpty);
    mine
      ..answered('case.accusative', 'bbbbbb', right: true)
      ..practisedNow('case.accusative');
    expect(mine.practised('case.accusative'), isTrue);
    await idle();
    expect(backend.writes, ['POST /v1/me/course/cards']);
    final second = phone().courseStateFor('mia');
    await second.refresh();
    expect(
      second.marksOf('case.accusative'),
      PracticeMarks(
        times: 1,
        right: const {'aaaaaa', 'bbbbbb'},
        finishedAt: now.toUtc(),
      ),
    );
  });

  test('two phones: a card\'s later edit wins, a day keeps its most', () async {
    final a = phone().courseStateFor('mia');
    final b = phone().courseStateFor('mia');
    await a.saveCards({
      'word:x/y': {'n': 1},
    });
    now = now.add(const Duration(hours: 1));
    await b.saveCards({
      'word:x/y': {'n': 2},
    });
    await a.addPractice('2026-12-17', seconds: 400);
    await b.addPractice('2026-12-17', seconds: 100);
    await idle();
    await a.refresh();
    expect(a.cards['word:x/y']!.state, {'n': 2});
    expect(a.days['2026-12-17']!.seconds, 400);
    await b.refresh();
    expect(b.days['2026-12-17']!.seconds, 400);
  });

  test('offline it all stays, and goes later', () async {
    backend.reachable = false;
    final data = phone();
    final mine = data.courseStateFor('mia');
    await mine.saveCards({
      'word:x/y': {'n': 1},
    });
    await mine.refresh(); // never throws
    expect(mine.cards, hasLength(1));
    // The app starts again, still offline: the phone has it.
    final again = data.courseStateFor('mia');
    await again.warm();
    expect(again.cards, hasLength(1));
    backend.reachable = true;
    data.outbox.bringForward();
    await idle();
    expect(backend.courseCards['mia'], hasLength(1));
  });

  test('a review cut off (the app closed) is sent at the next start', () async {
    final data = phone();
    await data.courseStateFor('mia').keepCards({
      'word:x/y': {'n': 1},
    });
    final next = data.courseStateFor('mia');
    await next.refresh();
    await idle();
    expect(backend.courseCards['mia'], hasLength(1));
    // And not again after that.
    await next.refresh();
    await next.refresh();
    await idle();
    expect(backend.writes, hasLength(1));
  });

  test('the notebook\'s words and patterns come with it, and stay', () async {
    backend.courseWords['mia'] = [
      {
        'id': 7,
        'lemma': 'Termin',
        'pos': 'noun',
        'article': 'der',
        'gloss': 'appointment',
        'source': 'asked',
      },
      {'id': 'odd'},
    ];
    backend.coursePatterns['mia'] = [
      {
        'key': 'case.accusative',
        'label_de': 'Akkusativ',
        'status': 'active',
        'last_seen_at': '2026-12-16T10:00:00Z',
        'examples': [
          {'said': 'Ich habe ein Bruder', 'correct': 'Ich habe einen Bruder'},
        ],
      },
    ];
    final data = phone();
    await data.courseStateFor('mia').refresh();
    backend.reachable = false;
    final kept = data.courseStateFor('mia');
    await kept.warm();
    expect(kept.words.single.full, 'der Termin');
    expect(kept.ownExample('case.accusative'), (
      said: 'Ich habe ein Bruder',
      correct: 'Ich habe einen Bruder',
    ));
    expect(kept.ownExample('gender.noun'), isNull);
  });

  test('it is the learner\'s alone, and goes with them', () async {
    final data = phone();
    final mine = data.courseStateFor('mia');
    await mine.saveCards({
      'word:x/y': {'n': 1},
    });
    await idle();
    await data.release();
    session = 'tom';
    final toms = data.courseStateFor('tom');
    await toms.refresh();
    expect(toms.cards, isEmpty);
    // Mia's page, still open somewhere, writes nothing into Tom's.
    await mine.keepCards({
      'word:late/one': {'n': 1},
    });
    final tomsAgain = data.courseStateFor('tom');
    await tomsAgain.warm();
    expect(tomsAgain.cards, isEmpty);
  });

  test(
    'a backend from before the course state: the phone\'s own stands',
    () async {
      backend = FakeBackend(course: false);
      final mine = phone().courseStateFor('mia');
      await mine.refresh();
      await mine.keepCards({
        'word:x/y': {'n': 1},
      });
      expect(mine.cards, hasLength(1));
    },
  );

  group('the grammar cards', () {
    test(
      'come when the manifest names them, and make Grammatik a station',
      () async {
        final data = phone();
        final store = TopicStore(data.topicsFor('mia'), ownerId: 'mia')
          ..setCourse(true);
        await store.load();
        expect(GrammarSet.current.isEmpty, isTrue);
        expect(
          store.topicOf('baecker')!.stations,
          isNot(contains(Station.grammar)),
        );
        data.noteManifest({'grammar': backend.grammarSet['version']});
        await idle();
        expect(GrammarSet.current.cards, hasLength(42));
        expect(store.topicOf('baecker')!.stations, contains(Station.grammar));
        // A unit nothing fits has none.
        expect(
          store.topicOf('hallo')!.stations,
          isNot(contains(Station.grammar)),
        );
        // Without the course, the app as it was.
        store.course = false;
        expect(
          store.topicOf('baecker')!.stations,
          isNot(contains(Station.grammar)),
        );
        store.dispose();
        // The next start has them at once, offline too, and asks for nothing.
        GrammarSet.current = GrammarSet.none;
        backend.reachable = false;
        final next = TopicStore(data.topicsFor('mia'), ownerId: 'mia')
          ..setCourse(true);
        await next.load();
        expect(GrammarSet.current.cards, hasLength(42));
        next.dispose();
      },
    );

    test('with their scenes and practice, once the backend has them', () async {
      backend.grammarStages = true;
      final data = phone();
      final store = TopicStore(data.topicsFor('mia'), ownerId: 'mia')
        ..setCourse(true);
      await store.load();
      data.noteManifest({
        'grammar': backend.grammarSet['version'],
        'grammar.v2': backend.grammarSetV2['version'],
      });
      await idle();
      expect(GrammarSet.current.version, backend.grammarSetV2['version']);
      expect(GrammarSet.current.plays, isTrue);
      expect(GrammarSet.current['gender.noun']!.practice, hasLength(3));
      // Asked for once, and the set before it not at all.
      expect(
        [
          for (final r in backend.requests)
            if (r.url.path == '/v1/content/grammar') r.url.query,
        ],
        ['v=2'],
      );
      store.dispose();
      GrammarSet.current = GrammarSet.none;
      backend.reachable = false;
      final next = TopicStore(data.topicsFor('mia'), ownerId: 'mia')
        ..setCourse(true);
      await next.load();
      expect(GrammarSet.current.plays, isTrue);
      next.dispose();
    });

    test('what the phone kept of the set before shows until the newer one is '
        'here, and that stays when the backend goes back', () async {
      final before = backend.grammarSet['version'],
          newer = backend.grammarSetV2['version'];
      final data = phone();
      final store = TopicStore(data.topicsFor('mia'), ownerId: 'mia')
        ..setCourse(true);
      await store.load();
      data.noteManifest({'grammar': before});
      await idle();
      expect(GrammarSet.current.version, before);
      expect(GrammarSet.current.plays, isFalse);
      // The newer one is named, but can't be fetched yet: the old one stands.
      backend.reachable = false;
      data.noteManifest({'grammar.v2': newer});
      await idle();
      expect(GrammarSet.current.version, before);
      backend
        ..reachable = true
        ..grammarStages = true;
      await store.load();
      await idle();
      expect(GrammarSet.current.version, newer);
      store.dispose();
      // An app start later the backend doesn't name it any more.
      GrammarSet.current = GrammarSet.none;
      backend.grammarStages = false;
      data.manifest.remove('grammar.v2');
      final asked = backend.requests.length;
      final next = TopicStore(data.topicsFor('mia'), ownerId: 'mia')
        ..setCourse(true);
      await next.load();
      await idle();
      expect(GrammarSet.current.version, newer);
      expect(
        backend.requests.skip(asked).map((r) => r.url.path),
        isNot(contains('/v1/content/grammar')),
      );
      next.dispose();
    });

    test('an older backend: no Grammatik, and nothing asked for', () async {
      backend = FakeBackend();
      final data = phone();
      final store = TopicStore(data.topicsFor('mia'), ownerId: 'mia')
        ..setCourse(true);
      data.noteManifest({'topics.v3': backend.contentVersion});
      await store.load();
      await idle();
      expect(GrammarSet.current.isEmpty, isTrue);
      expect(
        backend.requests.map((r) => r.url.path),
        isNot(contains('/v1/content/grammar')),
      );
      store.dispose();
    });
  });

  test('a key is one the backend takes', () {
    expect(
      CourseStateRepository.grammarKey('word_order.verb_final'),
      matches(RegExp(r'^[a-z]{1,8}:\S{1,200}$')),
    );
  });
}
