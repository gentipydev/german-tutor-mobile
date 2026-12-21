// A rule's practice on the phone and on its way (2026-12-21): kept at once,
// sent once with the review's cards, the same on a new phone; and the path
// that says which rule a unit's exercise tests, kept like the grammar cards.
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/data/app_data.dart';
import 'package:german_tutor_mobile/data/db/app_database.dart';
import 'package:german_tutor_mobile/grammar/grammar.dart';
import 'package:german_tutor_mobile/grammar/path.dart';
import 'package:german_tutor_mobile/grammar/practice.dart';
import 'package:german_tutor_mobile/grammar/rule_practice.dart';
import 'package:german_tutor_mobile/review/review_scheduler.dart';
import 'package:german_tutor_mobile/topics/topic_store.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import 'fake_backend.dart';

void main() {
  late FakeBackend backend;
  final databases = <AppDatabase>[];
  var now = DateTime(2026, 12, 21, 18);

  setUp(() {
    backend = FakeBackend(grammar: true);
    now = DateTime(2026, 12, 21, 18);
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    GrammarSet.current = GrammarSet.none;
    GrammarPath.current = GrammarPath.none;
  });
  tearDown(() async {
    GrammarSet.current = GrammarSet.none;
    GrammarPath.current = GrammarPath.none;
    for (final db in databases) {
      await db.close();
    }
    databases.clear();
  });

  AppData phone([AppDatabase? had]) {
    final db =
        had ??
        AppDatabase(
          DatabaseConnection(
            NativeDatabase.memory(),
            closeStreamsSynchronously: true,
          ),
        );
    if (had == null) databases.add(db);
    return memoryAppData(
      api: backend.api(token: () => 'mia'),
      currentUser: () => 'mia',
      database: db,
      clock: () => now,
    );
  }

  Future<void> idle() => Future<void>.delayed(const Duration(milliseconds: 60));

  test('an answer on a rule\'s card counts for the rule, one in a unit does '
      'too; all of it goes out in one request', () async {
    final mine = phone().courseStateFor('mia');
    await mine.warm();
    mine
      ..answered('case.accusative', 'aaaaaa', right: true)
      ..practisedRule('case.accusative', right: false)
      ..practisedRule('conjugation.ending', right: true);
    expect(
      mine.practiceOf('case.accusative'),
      const RulePractice(
        right: 1,
        wrong: 1,
        days: 1,
        day: '2026-12-21',
        lately: '10',
      ),
    );
    // The card's own marks know of its exercises alone.
    expect(
      mine.marksOf('case.accusative'),
      const PracticeMarks(right: {'aaaaaa'}),
    );
    expect(mine.practised('conjugation.ending'), isFalse);
    await idle();
    expect(backend.writes, isEmpty);
    await mine.sendKept();
    await idle();
    expect(backend.writes, ['POST /v1/me/course/cards']);
    expect(backend.courseCards['mia']!.keys, {
      'g:case.accusative',
      'rule:case.accusative',
      'rule:conjugation.ending',
    });
    // Another phone starts from there; a day later, another day counts.
    now = now.add(const Duration(days: 1));
    final second = phone().courseStateFor('mia');
    await second.refresh();
    expect(second.practiceOf('conjugation.ending').days, 1);
    second.practisedRule('conjugation.ending', right: true);
    expect(second.practiceOf('conjugation.ending').days, 2);
    await idle();
  });

  test(
    'a round puts its rule into the review, in the one card with its '
    'practice; a review\'s answer moves it on; another phone knows',
    () async {
      final mine = phone().courseStateFor('mia');
      await mine.warm();
      const rule = 'case.accusative';
      mine
        ..answered(rule, 'aaaaaa', right: true)
        ..practisedNow(rule, how: Recall.knew);
      await idle();
      expect(backend.writes, ['POST /v1/me/course/cards']);
      expect(backend.courseCards['mia']!.keys, {'g:$rule', 'rule:$rule'});
      final first = mine.memoryOf(rule);
      expect(first.practice.right, 1);
      expect(first.schedule!.reps, 1);
      now = first.schedule!.due.toLocal();
      mine.recalled(rule, 'bbbbbb', Recall.knew);
      await mine.sendKept();
      await idle();
      final second = phone().courseStateFor('mia');
      await second.refresh();
      final there = second.memoryOf(rule);
      expect(there.practice.right, 2);
      expect(there.schedule!.reps, 2);
      expect(there.schedule!.due.isAfter(first.schedule!.due), isTrue);
      expect(second.marksOf(rule).right, {'aaaaaa', 'bbbbbb'});
      // A round that says nothing of how it went leaves the review alone.
      second.practisedNow('gender.noun');
      await idle();
      expect(second.memoryOf('gender.noun').schedule, isNull);
    },
  );

  test('the path comes when the manifest names it, is kept, and is fetched '
      'again only for a new version', () async {
    Map<String, dynamic> path(String version, String rule) => {
      'version': version,
      'exercises': {'baecker.gap.2': rule},
    };
    backend.grammarPath = path('v1', 'conjugation.ending');
    final data = phone();
    final store = TopicStore(data.topicsFor('mia'), ownerId: 'mia')
      ..setCourse(true);
    addTearDown(store.dispose);
    await store.load();
    expect(GrammarPath.current.ruleOf('baecker.gap.2'), isNull);
    data.noteManifest({'grammar.path': 'v1'});
    await idle();
    expect(GrammarPath.current.ruleOf('baecker.gap.2'), 'conjugation.ending');
    int asked() => backend.calls.where((c) => c.contains('/path')).length;
    expect(asked(), 1);
    await store.load();
    expect(asked(), 1);
    // From the phone, in another run of the app, without a connection.
    GrammarPath.current = GrammarPath.none;
    final again = phone(databases.first);
    await again.topicsFor('mia').warm();
    expect(GrammarPath.current.version, 'v1');
    expect(asked(), 1);
    backend.grammarPath = path('v2', 'word_order.question');
    again.noteManifest({'grammar.path': 'v2'});
    await idle();
    expect(GrammarPath.current.ruleOf('baecker.gap.2'), 'word_order.question');
  });

  test(
    'a backend from before the path: nothing is asked, nothing breaks',
    () async {
      final data = phone();
      final store = TopicStore(data.topicsFor('mia'), ownerId: 'mia');
      addTearDown(store.dispose);
      await store.load();
      data.noteManifest({'grammar': backend.grammarSet['version']});
      await idle();
      expect(backend.calls.where((c) => c.contains('/path')), isEmpty);
      expect(GrammarPath.current, same(GrammarPath.none));
    },
  );
}
