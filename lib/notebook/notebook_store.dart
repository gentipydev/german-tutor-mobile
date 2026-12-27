import 'dart:async';

import 'package:flutter/foundation.dart';

import '../config/env.dart';
import '../data/app_data.dart';
import '../data/notebook_repository.dart';
import 'demo_notebook.dart';
import 'notebook_api.dart';
import 'notebook_models.dart';

/// What the page shows of a part of the notebook: one of these at a time,
/// never "can't be loaded" and "nothing here yet" together.
enum PartState { loading, failed, empty, there }

/// One part of the notebook as the screen sees it: what was loaded (kept
/// while it refreshes, and when a refresh fails), whether a load is under
/// way, and the last failure.
class NotebookPart<T> {
  T? _data;
  bool _loading = false;
  ApiException? _error;

  /// The backend has answered in this run: [data] isn't only the phone's copy.
  bool _answered = false;

  T? get data => _data;
  bool get loading => _loading;
  ApiException? get error => _error;
  bool get loaded => _data != null;

  /// [isEmpty]: there is nothing in it to show. That is only "empty" once the
  /// backend has said so: an empty copy on the phone may be from before the
  /// first word came.
  PartState state(bool Function(T data) isEmpty) {
    if (_data case final data? when !isEmpty(data)) return PartState.there;
    if (_error != null) return _loading ? PartState.loading : PartState.failed;
    return _data != null && _answered ? PartState.empty : PartState.loading;
  }
}

/// What the notebook shows, for one signed-in learner ([ownerId]), kept for
/// the app run so it opens at once the next time and refreshes behind.
///
/// With a source that keeps the notebook on the phone ([NotebookCache]), it
/// also opens at once the first time in a run, with what it showed last
/// time, and refreshes behind that.
///
/// - [show] when the notebook is on screen, [hide] when it leaves.
/// - While a conversation that just ended is being reviewed
///   (`overview.reviewing`), it looks again every [pollEvery], one request
///   at a time, for at most [pollFor] per visit, only while shown and the
///   app is in the foreground. When the review is done it reloads what the
///   review wrote and tells [reviewDone].
class NotebookStore extends ChangeNotifier {
  NotebookStore(
    this._source, {
    required this.ownerId,
    this.pollEvery = const Duration(seconds: 3),
    this.pollFor = const Duration(seconds: 60),
  }) {
    _fromCache();
  }

  /// Fixtures, no network ([DemoNotebook]).
  factory NotebookStore.demo({String ownerId = 'demo', String level = 'B1'}) =>
      NotebookStore(DemoNotebook(level: level), ownerId: ownerId);

  /// The backend's notebook, kept on the phone ([data]; without it, the
  /// backend's alone), or the demo when `.env` asks for one
  /// (`NOTEBOOK_DEMO`: fixtures, never kept).
  factory NotebookStore.forLearner(String ownerId, {AppData? data}) {
    final demo = Env.notebookDemo;
    if (demo != null) {
      return NotebookStore(DemoNotebook(level: demo), ownerId: ownerId);
    }
    if (data == null || data.failed) {
      return NotebookStore(NotebookApi(api: data?.api), ownerId: ownerId);
    }
    return NotebookStore(data.notebookFor(ownerId), ownerId: ownerId);
  }

  final NotebookSource _source;

  /// The signed-in user this notebook belongs to: never shown to another.
  final String ownerId;
  final Duration pollEvery, pollFor;

  final overview = NotebookPart<NotebookOverview>();
  final practice = NotebookPart<Practice>();
  final words = NotebookPart<List<NotebookWord>>();
  final conversations = NotebookPart<List<ConversationSummary>>();
  final _details = <String, NotebookPart<ConversationDetail>>{};

  String? _wordsNext, _conversationsNext;
  bool _moreWords = false, _moreConversations = false;
  String? _openDetail;

  bool _shown = false,
      _foreground = true,
      _disposed = false,
      _wasReviewing = false;
  Timer? _poll;
  int _polls = 0;
  final _reviewDone = StreamController<void>.broadcast();

  /// Nico's proud moment for a mastered pattern plays once per app run.
  bool celebrated = false;

  /// The newest word (its id) when the vocabulary was last looked at.
  int? _newestWord;

  /// Whether [word] has come since the vocabulary was last looked at. (Before
  /// the first look on this phone: whether the last conversation brought it.)
  bool isFresh(NotebookWord word) => switch (_newestWord) {
    final newest? => word.id > newest,
    null => word.isNew,
  };

  /// The vocabulary has shown its words: from now on none of them is fresh.
  void wordsSeen() {
    final newest = words.data?.fold(
      _newestWord ?? 0,
      (newest, word) => word.id > newest ? word.id : newest,
    );
    if (newest == null || newest == _newestWord) return;
    _newestWord = newest;
    if (_source case final NotebookCache cache) {
      // (What isn't kept only comes in once more.)
      unawaited(cache.keepNewestWord(newest).catchError((Object _) {}));
    }
  }

  bool get moreWords => _wordsNext != null;
  bool get moreConversations => _conversationsNext != null;

  /// A review finished while the notebook was showing.
  Stream<void> get reviewDone => _reviewDone.stream;

  NotebookPart<ConversationDetail> detail(String id) =>
      _details.putIfAbsent(id, NotebookPart<ConversationDetail>.new);

  /// What is known of a conversation before it is opened; null: nothing yet.
  TalkHead? headOf(String id) =>
      _details[id]?.data ??
      switch (overview.data?.latest) {
        final latest? when latest.id == id => latest,
        _ => conversations.data?.where((talk) => talk.id == id).firstOrNull,
      };

  /// The notebook is on screen: what it shows refreshes, all four parts, as its
  /// first page shows something of each (at once if it was loaded before,
  /// behind what's there).
  void show() {
    _shown = true;
    _polls = 0;
    unawaited(_warmThenRefresh());
  }

  Future<void> _warmThenRefresh() async {
    if (_source case final NotebookCache cache) {
      await cache.warm();
      if (_disposed) return;
      _fromCache();
    }
    await refresh();
  }

  /// Fills what isn't loaded yet from the phone's copy, if the source keeps
  /// one: the parts as they were last seen.
  void _fromCache() {
    final cache = switch (_source) {
      final NotebookCache c => c,
      _ => null,
    };
    if (cache == null || _disposed) return;
    _newestWord ??= cache.keptNewestWord;
    var changed = false;
    if (cache.keptOverview case final kept? when !overview.loaded) {
      overview._data = kept;
      changed = true;
    }
    if (cache.keptPractice case final kept? when !practice.loaded) {
      practice._data = kept;
      changed = true;
    }
    if (cache.keptWords case final kept? when !words.loaded) {
      words._data = kept.items;
      _wordsNext = kept.next;
      changed = true;
    }
    if (cache.keptConversations case final kept? when !conversations.loaded) {
      conversations._data = kept.items;
      _conversationsNext = kept.next;
      changed = true;
    }
    if (changed) _notify();
  }

  /// The notebook has left the screen: no more looking again.
  void hide() {
    _shown = false;
    _openDetail = null;
    _stopPolling();
  }

  /// The app went to the background, or came back.
  set foreground(bool on) {
    if (_foreground == on) return;
    _foreground = on;
    if (!on) {
      _stopPolling();
    } else if (_shown) {
      _polls = 0;
      unawaited(_loadOverview());
    }
  }

  /// Reloads the four parts, at the same time.
  Future<void> refresh() => Future.wait([
    _loadOverview(),
    _loadWords(),
    _loadPractice(),
    _loadConversations(),
  ]);

  /// "Nochmal versuchen".
  Future<void> retry() => refresh();

  /// The next page of the words, as the end of the list comes near. After one
  /// that failed not again by itself, only once [retry] has got through: the
  /// list would ask without end.
  Future<void> loadMoreWords() async {
    final next = _wordsNext;
    if (next == null || _moreWords || words.loading) return;
    if (words.error != null) return;
    _moreWords = true;
    _notify();
    try {
      final page = await _source.words(before: next);
      if (_disposed) return;
      final have = {for (final w in words.data ?? const <NotebookWord>[]) w.id};
      words._data = [
        ...?words.data,
        ...page.items.where((w) => !have.contains(w.id)),
      ];
      _wordsNext = page.next;
      words._error = null;
    } on ApiException catch (e) {
      if (!_disposed) words._error = e;
    } finally {
      _moreWords = false;
      _notify();
    }
  }

  Future<void> loadMoreConversations() async {
    final next = _conversationsNext;
    if (next == null || _moreConversations || conversations.loading) return;
    if (conversations.error != null) return;
    _moreConversations = true;
    _notify();
    try {
      final page = await _source.conversations(before: next);
      if (_disposed) return;
      final have = {for (final c in conversations.data ?? const []) c.id};
      conversations._data = [
        ...?conversations.data,
        ...page.items.where((c) => !have.contains(c.id)),
      ];
      _conversationsNext = page.next;
      conversations._error = null;
    } on ApiException catch (e) {
      if (!_disposed) conversations._error = e;
    } finally {
      _moreConversations = false;
      _notify();
    }
  }

  /// Loads one conversation (from the cache, unless it was still being
  /// reviewed). Returns false when it isn't there anymore: the list is
  /// refreshed and the screen closes it.
  Future<bool> openConversation(String id, {bool reload = false}) async {
    _openDetail = id;
    final part = detail(id);
    if (_source case final NotebookCache cache when part.data == null) {
      if (cache.keptConversation(id) case final kept?) {
        part._data = kept;
        _notify();
      }
    }
    final cached = part.data;
    if (cached != null && !reload && cached.status != ReviewStatus.reviewing) {
      return true;
    }
    await _run(part, () => _source.conversation(id));
    if (part.error?.kind == ApiFailure.notFound) {
      _details.remove(id);
      if (_openDetail == id) _openDetail = null;
      unawaited(_loadConversations());
      return false;
    }
    return true;
  }

  void closeConversation() => _openDetail = null;

  /// One conversation as the backend has it now, for its card on the tutor
  /// page (and there at once when it's opened here); null if it isn't there
  /// (nothing was said in it) or can't be read.
  Future<ConversationDetail?> read(String id) async {
    final part = detail(id);
    final read = await _run(part, () => _source.conversation(id));
    if (part.error?.kind == ApiFailure.notFound) _details.remove(id);
    return read ? part.data : null;
  }

  // ---- Loading ----------------------------------------------------------------

  Future<void> _loadOverview() async {
    _poll?.cancel();
    final ok = await _run(overview, _source.overview);
    if (!ok || _disposed) return;
    final reviewing = overview.data?.reviewing ?? false;
    if (_wasReviewing && !reviewing) _reviewFinished();
    _wasReviewing = reviewing;
    _schedulePoll();
  }

  Future<void> _loadPractice() => _run(practice, _source.practice);

  /// The first page, merged into what's loaded: newer words come first and
  /// pages already read stay.
  Future<void> _loadWords() => _run(words, () async {
    final page = await _source.words();
    final have = words.data;
    if (have == null) {
      _wordsNext = page.next;
      return page.items;
    }
    final fresh = {for (final w in page.items) w.id};
    return [...page.items, ...have.where((w) => !fresh.contains(w.id))];
  });

  Future<void> _loadConversations() => _run(conversations, () async {
    final page = await _source.conversations();
    final have = conversations.data;
    if (have == null) {
      _conversationsNext = page.next;
      return page.items;
    }
    final fresh = {for (final c in page.items) c.id};
    return [...page.items, ...have.where((c) => !fresh.contains(c.id))];
  });

  /// The review wrote the recap (already in the overview), words, practice
  /// and the conversation's corrections: reload what's been read.
  void _reviewFinished() {
    _details.removeWhere(
      (id, part) =>
          id != _openDetail && part.data?.status == ReviewStatus.reviewing,
    );
    unawaited(
      Future.wait([
        if (practice.loaded || practice.error != null) _loadPractice(),
        if (words.loaded) _loadWords(),
        if (conversations.loaded) _loadConversations(),
        if (_openDetail case final id?) openConversation(id, reload: true),
      ]),
    );
    if (!_reviewDone.isClosed) _reviewDone.add(null);
  }

  void _schedulePoll() {
    _poll?.cancel();
    final reviewing = overview.data?.reviewing ?? false;
    final most = pollFor.inMilliseconds ~/ pollEvery.inMilliseconds;
    if (!reviewing || !_shown || !_foreground || _disposed || _polls >= most) {
      return;
    }
    _poll = Timer(pollEvery, () {
      _polls++;
      unawaited(_loadOverview());
    });
  }

  void _stopPolling() {
    _poll?.cancel();
    _poll = null;
  }

  /// Runs one load of [part]; false if it was already loading or failed.
  Future<bool> _run<T>(NotebookPart<T> part, Future<T> Function() fetch) async {
    if (part._loading || _disposed) return false;
    part._loading = true;
    _notify();
    try {
      final data = await fetch();
      if (_disposed) return false;
      part
        .._data = data
        .._error = null
        .._answered = true;
      return true;
    } on ApiException catch (e) {
      if (!_disposed) part._error = e;
      return false;
    } finally {
      part._loading = false;
      _notify();
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _stopPolling();
    unawaited(_reviewDone.close());
    _source.close();
    super.dispose();
  }
}
