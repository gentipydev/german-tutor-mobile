import 'dart:async';

import '../notebook/notebook_api.dart';
import '../notebook/notebook_models.dart';
import 'app_data.dart';
import 'doc_store.dart';

/// What the notebook keeps on the phone, for its store to show at once
/// (NotebookStore): each part as it was last seen, by this learner.
abstract interface class NotebookCache {
  /// Reads what's kept into memory (the first time); after it, the `kept…`
  /// getters answer at once.
  Future<void> warm();

  NotebookOverview? get keptOverview;
  Practice? get keptPractice;

  /// The words as the page had them: every page read so far, and the next
  /// page's cursor.
  ({List<NotebookWord> items, String? next})? get keptWords;
  ({List<ConversationSummary> items, String? next})? get keptConversations;

  /// A transcript the learner opened before.
  ConversationDetail? keptConversation(String id);

  /// The newest word (its id) when the vocabulary was last looked at; null: it
  /// never was, on this phone.
  int? get keptNewestWord;
  Future<void> keepNewestWord(int id);
}

/// The notebook through the phone's database: every answer from the
/// backend is kept (with its ETag), and asked for again with If-None-Match,
/// so a refresh that finds nothing new costs no transfer (a 304 gives back
/// what's kept). Transcripts are kept once read: opened here, or for their
/// card right after the conversation. Only what the notebook's
/// routes send is kept: the backend's rules already leave out what the
/// learner doesn't see (prompts, the review's raw findings).
///
/// Its store reads [NotebookCache] first, so the notebook opens with what
/// it showed last time, then refreshes behind it, as it did within one run.
class NotebookRepository implements NotebookSource, NotebookCache {
  NotebookRepository(this._data, this.owner);

  final AppData _data;

  /// Whose notebook: never another's.
  final String owner;

  static const overviewKey = 'notebook.overview';
  static const practiceKey = 'notebook.practice';
  static const wordsKey = 'notebook.words.all';
  static const wordsFirstKey = '$wordsKey.first';

  /// The list "Gemerkt", until 2026-12-26: there is one vocabulary now, and
  /// what a phone still keeps of the other goes.
  static const _savedWords = [
    'notebook.words.saved',
    'notebook.words.saved.first',
  ];
  static const newestWordKey = 'notebook.words.newest';
  static const conversationsKey = 'notebook.conversations';
  static const conversationsFirstKey = 'notebook.conversations.first';
  static String conversationKey(String id) => 'notebook.conversation.$id';

  DocStore? get _docs => _data.docsFor(owner);

  bool _guard() => _data.currentUser() == owner && _data.owner == owner;

  @override
  Future<void> warm() async {
    try {
      await _data.claim(owner);
      for (final key in _savedWords) {
        if (_docs?.peek(key) != null) await _docs?.delete(key);
      }
    } catch (_) {
      // No database: the notebook works from the backend, as before.
    }
  }

  Future<DocStore?> _store() async {
    await warm();
    return _docs;
  }

  /// GET [path] with the kept ETag; the answer kept as [key]. A 304 gives
  /// back what's kept.
  Future<Json> _get(String path, String key) async {
    final docs = await _store();
    final kept = docs?.peek(key);
    final answer = await _data.api.get(path, etag: kept?.etag, guard: _guard);
    if (answer.notModified) {
      if (kept != null) return kept.json;
      // Wiped in between: the whole answer again.
      return _get(path, key);
    }
    final json = answer.json!;
    await docs?.write(key, json, etag: answer.etag);
    return json;
  }

  @override
  Future<NotebookOverview> overview() async => NotebookOverview.fromJson(
    await _get(NotebookApi.overviewPath, overviewKey),
  );

  @override
  Future<Practice> practice() async =>
      Practice.fromJson(await _get(NotebookApi.practicePath, practiceKey));

  @override
  Future<WordPage> words({String? before}) async {
    if (before == null) {
      final page = await _get(NotebookApi.wordsPath, wordsFirstKey);
      await _keepFirstPage(wordsKey, page);
      return WordPage.fromJson(page);
    }
    final page = (await _data.api.get(
      NotebookApi.wordsPath,
      query: {'before': before},
      guard: _guard,
    )).json!;
    await _keepNextPage(wordsKey, page);
    return WordPage.fromJson(page);
  }

  @override
  Future<ConversationPage> conversations({String? before}) async {
    if (before == null) {
      final page = await _get(
        NotebookApi.conversationsPath,
        conversationsFirstKey,
      );
      await _keepFirstPage(conversationsKey, page);
      return ConversationPage.fromJson(page);
    }
    final page = (await _data.api.get(
      NotebookApi.conversationsPath,
      query: {'before': before},
      guard: _guard,
    )).json!;
    await _keepNextPage(conversationsKey, page);
    return ConversationPage.fromJson(page);
  }

  @override
  Future<ConversationDetail> conversation(String id) async {
    try {
      return ConversationDetail.fromJson(
        await _get(NotebookApi.conversationPath(id), conversationKey(id)),
      );
    } on ApiException catch (e) {
      if (e.kind == ApiFailure.notFound) {
        await (await _store())?.delete(conversationKey(id));
      }
      rethrow;
    }
  }

  /// The pages the notebook showed, kept merged as its store merges them:
  /// the first page's items first, then the ones read before that it no
  /// longer has; the next page as it was.
  Future<void> _keepFirstPage(String key, Json page) async {
    final docs = _docs;
    if (docs == null) return;
    final items = _items(page);
    final kept = docs.peek(key)?.json;
    if (kept == null) {
      await docs.write(key, {'items': items, 'next': page['next']});
      return;
    }
    final fresh = {for (final i in items) i['id']};
    await docs.write(key, {
      'items': [
        ...items,
        ..._items(kept).where((i) => !fresh.contains(i['id'])),
      ],
      'next': kept['next'],
    });
  }

  Future<void> _keepNextPage(String key, Json page) async {
    final docs = _docs;
    if (docs == null) return;
    final kept = _items(docs.peek(key)?.json ?? const {});
    final have = {for (final i in kept) i['id']};
    await docs.write(key, {
      'items': [...kept, ..._items(page).where((i) => !have.contains(i['id']))],
      'next': page['next'],
    });
  }

  static List<Json> _items(Json page) => [
    for (final i in switch (page['items']) {
      final List<dynamic> l => l,
      _ => const <dynamic>[],
    })
      if (i is Json) i,
  ];

  // ---- What's kept, at once --------------------------------------------------

  T? _kept<T>(String key, T Function(Json) parse) {
    final json = _docs?.peek(key)?.json;
    if (json == null) return null;
    try {
      return parse(json);
    } catch (_) {
      return null;
    }
  }

  @override
  NotebookOverview? get keptOverview =>
      _kept(overviewKey, NotebookOverview.fromJson);

  @override
  Practice? get keptPractice => _kept(practiceKey, Practice.fromJson);

  @override
  ({List<NotebookWord> items, String? next})? get keptWords =>
      _kept(wordsKey, (json) {
        final page = WordPage.fromJson(json);
        return (items: page.items, next: page.next);
      });

  @override
  ({List<ConversationSummary> items, String? next})? get keptConversations =>
      _kept(conversationsKey, (json) {
        final page = ConversationPage.fromJson(json);
        return (items: page.items, next: page.next);
      });

  @override
  ConversationDetail? keptConversation(String id) =>
      _kept(conversationKey(id), ConversationDetail.fromJson);

  @override
  int? get keptNewestWord => _kept(newestWordKey, (json) => json['id'] as int);

  @override
  Future<void> keepNewestWord(int id) async {
    await (await _store())?.write(newestWordKey, {'id': id});
  }

  /// Its database and client are the app's: nothing of its own to close.
  @override
  void close() {}
}
