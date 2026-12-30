import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/data/app_data.dart';
import 'package:german_tutor_mobile/data/db/app_database.dart';
import 'package:german_tutor_mobile/data/notebook_repository.dart';
import 'package:german_tutor_mobile/notebook/notebook_api.dart';
import 'package:german_tutor_mobile/notebook/notebook_store.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import 'fake_backend.dart';

Map<String, dynamic> overviewJson({
  String name = 'Mia',
  bool reviewing = false,
  int conversations = 3,
}) => {
  'name': name,
  'level': 'A2',
  'help': false,
  'stats': {
    'conversations': conversations,
    'minutes': 24,
    'words': 3,
    'saved': 1,
    'practising': 1,
    'improving': 0,
    'mastered': 0,
  },
  'latest': null,
  'just_mastered': [],
  'up_next': null,
  'reviewing': reviewing,
};

Map<String, dynamic> word(int id, String lemma) => {
  'id': id,
  'lemma': lemma,
  'article': 'das',
  'pos': 'noun',
  'gloss': 'x',
  'source': 'taught',
  'saved': false,
  'saved_at': null,
  'times_seen': 1,
  'first_seen_at': '2026-12-15T10:00:00+00:00',
  'last_seen_at': '2026-12-15T10:00:00+00:00',
  'new': false,
  'tutor': 'nico',
};

Map<String, dynamic> talk(String id) => {
  'id': id,
  'started_at': '2026-12-15T10:00:00+00:00',
  'minutes': 8,
  'status': 'done',
  'recap_de': 'Wir haben gesprochen.',
  'recap_en': null,
  'mistakes': 0,
  'words': 0,
  'saved': 0,
  'tutor': 'nico',
};

/// The notebook on the phone (NotebookRepository, NotebookStore with it):
/// it opens with what it showed last time, also offline, refreshes behind
/// with ETags, keeps pages merged and transcripts once opened, and is only
/// ever its learner's.
void main() {
  late FakeBackend backend;
  late AppDatabase db;
  String? session = 'mia';

  setUp(() {
    backend = FakeBackend();
    db = AppDatabase(
      DatabaseConnection(
        NativeDatabase.memory(),
        closeStreamsSynchronously: true,
      ),
    );
    session = 'mia';
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    backend.notebook['mia'] = {
      '/v1/notebook': overviewJson(),
      '/v1/notebook/words': {
        'items': [word(2, 'Brot'), word(1, 'Zug')],
        'next': 'c1',
      },
      '/v1/notebook/words?before=c1': {
        'items': [word(0, 'Kuchen')],
        'next': null,
      },
      '/v1/notebook/practice': {
        'help': false,
        'practising': [],
        'improving': [],
        'mastered': [],
      },
      '/v1/notebook/conversations': {
        'items': [talk('t1')],
        'next': null,
      },
      '/v1/notebook/conversations/t1': {
        ...talk('t1'),
        'turns': [
          {'seq': 0, 'speaker': 'tutor', 'text': 'Hallo!'},
        ],
        'corrections': [],
        'words': [],
        'name': 'Mia',
      },
    };
  });
  tearDown(() => db.close());

  AppData app() => memoryAppData(
    api: backend.api(token: () => session),
    currentUser: () => session,
    database: db,
  );

  Future<NotebookStore> shown(AppData data, String owner) async {
    final store = NotebookStore(data.notebookFor(owner), ownerId: owner);
    store.show();
    bool loads() =>
        !store.overview.loaded ||
        store.overview.loading ||
        store.words.loading ||
        store.practice.loading ||
        store.conversations.loading;
    for (var i = 0; i < 50 && loads(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    return store;
  }

  test('after a first load, it opens with it at once, offline too', () async {
    final first = await shown(app(), 'mia');
    expect(first.overview.data!.name, 'Mia');
    await Future<void>.delayed(const Duration(milliseconds: 30));
    await first.loadMoreWords();
    first.dispose();

    backend.reachable = false;
    final data = app();
    await data.claim('mia'); // as at sign-in: the phone's data is warm
    final store = NotebookStore(data.notebookFor('mia'), ownerId: 'mia');
    // In its first frame, before any answer.
    expect(store.overview.data!.name, 'Mia');
    expect(store.words.data!.map((w) => w.lemma), ['Brot', 'Zug', 'Kuchen']);
    expect(store.moreWords, isFalse, reason: 'every page was read');
    store.show();
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(
      store.overview.data!.name,
      'Mia',
      reason: 'kept while the refresh fails',
    );
    expect(store.overview.error!.kind, ApiFailure.offline);
    store.dispose();
  });

  test('which words were seen is kept, for this learner', () async {
    final data = app();
    await data.claim('mia');
    final first = NotebookStore(data.notebookFor('mia'), ownerId: 'mia');
    first.show();
    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(first.words.data, isNotEmpty);
    first.wordsSeen();
    await Future<void>.delayed(const Duration(milliseconds: 30));
    first.dispose();

    // The next start of the app; a new word has come.
    backend.notebook['mia']!['/v1/notebook/words'] = {
      'items': [word(3, 'Stern'), word(2, 'Brot'), word(1, 'Zug')],
      'next': 'c1',
    };
    final again = app();
    await again.claim('mia');
    final store = NotebookStore(again.notebookFor('mia'), ownerId: 'mia');
    store.show();
    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(
      [
        for (final word in store.words.data!)
          if (store.isFresh(word)) word.lemma,
      ],
      ['Stern'],
    );
    store.dispose();
  });

  test(
    'a refresh that finds nothing new is a 304, and changes nothing',
    () async {
      final store = await shown(app(), 'mia');
      backend.requests.clear();
      await store.refresh();
      expect(backend.requests.map((r) => r.url.path).toSet(), {
        '/v1/notebook',
        '/v1/notebook/words',
        '/v1/notebook/practice',
        '/v1/notebook/conversations',
      });
      expect(backend.requests, hasLength(4)); // each once
      for (final r in backend.requests) {
        expect(r.headers['If-None-Match'], isNotNull, reason: r.url.path);
      }
      expect(store.overview.data!.name, 'Mia');
      // Something new: the whole answer.
      backend.notebook['mia']!['/v1/notebook'] = overviewJson(conversations: 4);
      await store.refresh();
      expect(store.overview.data!.stats.conversations, 4);
      store.dispose();
    },
  );

  test(
    'polling during a review stays, and a stale review never starts it',
    () async {
      backend.notebook['mia']!['/v1/notebook'] = overviewJson(reviewing: true);
      final first = await shown(app(), 'mia');
      first.dispose();
      // Later: the kept overview says "reviewing"; the backend says it's done.
      backend.notebook['mia']!['/v1/notebook'] = overviewJson();
      backend.requests.clear();
      final data = app();
      await data.claim('mia');
      final store = NotebookStore(
        data.notebookFor('mia'),
        ownerId: 'mia',
        pollEvery: const Duration(milliseconds: 10),
      );
      expect(store.overview.data!.reviewing, isTrue);
      store.show();
      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(store.overview.data!.reviewing, isFalse);
      expect(
        backend.requests.where((r) => r.url.path == '/v1/notebook'),
        hasLength(1),
        reason: 'no polling: the fresh answer says the review is done',
      );
      store.dispose();
    },
  );

  test('one vocabulary: what a phone still keeps of "Gemerkt" goes, the '
      'words stay', () async {
    final first = await shown(app(), 'mia');
    await Future<void>.delayed(const Duration(milliseconds: 30));
    first.dispose();
    final before = app();
    await before.claim('mia');
    for (final key in ['notebook.words.saved', 'notebook.words.saved.first']) {
      await before.docsFor('mia')!.write(key, {
        'items': [word(2, 'Brot')],
        'next': null,
      });
    }

    final store = await shown(app(), 'mia');
    final keys = (await db.select(db.docs).get()).map((d) => d.key);
    expect(keys.where((k) => k.contains('saved')), isEmpty);
    expect(keys, contains(NotebookRepository.wordsKey));
    expect(store.words.data!.map((w) => w.lemma), ['Brot', 'Zug']);
    store.dispose();
  });

  // (The user's notebook of 2026-12-26: a list kept empty from the first
  // look, then a backend that didn't answer: "can't be loaded" and "no words
  // yet" stood on the page together.)
  test('a list kept empty is only "nothing here yet" once the backend has '
      'said so again', () async {
    backend.notebook['mia']!['/v1/notebook/words'] = {
      'items': <Object?>[],
      'next': null,
    };
    PartState words(NotebookStore store) =>
        store.words.state((all) => all.isEmpty);
    final first = await shown(app(), 'mia');
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(words(first), PartState.empty);
    first.dispose();

    backend.reachable = false;
    final data = app();
    await data.claim('mia');
    final later = NotebookStore(data.notebookFor('mia'), ownerId: 'mia');
    expect(later.words.data, isEmpty, reason: 'the copy is there');
    expect(words(later), PartState.loading);
    later.show();
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(words(later), PartState.failed);
    backend.reachable = true;
    await later.retry();
    expect(words(later), PartState.empty);
    later.dispose();
  });

  test('a transcript is kept once opened, and only then', () async {
    final store = await shown(app(), 'mia');
    expect(
      db.select(db.docs).get().then((d) => d.map((x) => x.key)),
      completion(isNot(contains('notebook.conversation.t1'))),
    );
    expect(await store.openConversation('t1'), isTrue);
    store.dispose();
    backend.reachable = false;
    final data = app();
    await data.claim('mia');
    final offline = NotebookStore(data.notebookFor('mia'), ownerId: 'mia');
    expect(await offline.openConversation('t1'), isTrue);
    expect(offline.detail('t1').data!.turns.single.text, 'Hallo!');
    offline.dispose();
  });

  test('another learner never sees this one\'s notebook', () async {
    final mia = await shown(app(), 'mia');
    mia.dispose();
    session = 'leo';
    backend.notebook['leo'] = {'/v1/notebook': overviewJson(name: 'Leo')};
    backend.reachable = false;
    final data = app();
    await data.claim('leo');
    final leo = NotebookStore(data.notebookFor('leo'), ownerId: 'leo');
    expect(leo.overview.data, isNull);
    expect(leo.words.data, isNull);
    expect(await db.select(db.docs).get(), isEmpty);
    leo.dispose();
  });

  test('the demo notebook is never kept', () async {
    final store = NotebookStore.demo(ownerId: 'mia');
    store.show();
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(store.overview.loaded, isTrue);
    expect(await db.select(db.docs).get(), isEmpty);
    store.dispose();
  });
}
