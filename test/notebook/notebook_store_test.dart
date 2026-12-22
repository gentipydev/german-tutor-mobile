import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/notebook/demo_notebook.dart';
import 'package:german_tutor_mobile/notebook/notebook_api.dart';
import 'package:german_tutor_mobile/notebook/notebook_models.dart';
import 'package:german_tutor_mobile/notebook/notebook_store.dart';

/// The demo, counting what is asked, and failing on request.
class _Counting implements NotebookSource {
  _Counting({int? reviewPolls})
    : demo = DemoNotebook(delay: Duration.zero, reviewPolls: reviewPolls);

  final DemoNotebook demo;
  final asked = <String>[];
  ApiException? failing;

  /// While set, overview answers wait for it.
  Completer<void>? hold;

  Future<T> _ask<T>(String what, Future<T> Function() answer) async {
    asked.add(what);
    if (hold case final hold?) await hold.future;
    if (failing case final e?) throw e;
    return answer();
  }

  int count(String what) => asked.where((a) => a == what).length;

  @override
  Future<NotebookOverview> overview() => _ask('overview', demo.overview);
  @override
  Future<WordPage> words({String? before, bool savedOnly = false}) =>
      _ask('words', () => demo.words(before: before, savedOnly: savedOnly));
  @override
  Future<Practice> practice() => _ask('practice', demo.practice);
  @override
  Future<ConversationPage> conversations({String? before}) =>
      _ask('conversations', () => demo.conversations(before: before));
  @override
  Future<ConversationDetail> conversation(String id) =>
      _ask('conversation', () => demo.conversation(id));

  bool closed = false;
  @override
  void close() => closed = true;
}

void main() {
  testWidgets('showing loads the overview and the part showing together', (
    tester,
  ) async {
    final source = _Counting(reviewPolls: 0);
    final store = NotebookStore(source, ownerId: 'u1');
    addTearDown(store.dispose);
    store.select(NotebookSection.words);
    await tester.pump();
    store.show();
    await tester.pump();
    expect(source.asked.toSet(), {'overview', 'words'});
    expect(store.overview.data!.level, 'B1');
    expect(store.words.data, hasLength(8));
    expect(store.practice.loaded, isFalse); // only when it's opened
    store.select(NotebookSection.practice);
    await tester.pump();
    expect(store.practice.data!.practising, hasLength(3));
  });

  testWidgets(
    'while a review runs it looks again every 3 s, then reloads what it wrote',
    (tester) async {
      final source = _Counting(reviewPolls: 2);
      final store = NotebookStore(source, ownerId: 'u1');
      addTearDown(store.dispose);
      var done = 0;
      final sub = store.reviewDone.listen((_) => done++);
      addTearDown(sub.cancel);
      store.show();
      await tester.pump();
      store.select(NotebookSection.conversations);
      await tester.pump();
      expect(store.overview.data!.reviewing, isTrue);
      expect(store.conversations.data!.first.status, ReviewStatus.reviewing);
      expect(source.count('overview'), 1);
      await tester.pump(const Duration(seconds: 3));
      expect(source.count('overview'), 2);
      await tester.pump(const Duration(seconds: 3));
      expect(source.count('overview'), 3);
      expect(store.overview.data!.reviewing, isFalse);
      expect(store.overview.data!.latest!.recapDe, isNotNull);
      expect(done, 1);
      expect(store.conversations.data!.first.status, ReviewStatus.done);
      // Done: no more looking.
      await tester.pump(const Duration(seconds: 30));
      expect(source.count('overview'), 3);
    },
  );

  testWidgets(
    'it gives up after a minute, and stops when hidden or in the background',
    (tester) async {
      final source = _Counting(reviewPolls: 1000);
      final store = NotebookStore(source, ownerId: 'u1');
      addTearDown(store.dispose);
      store.show();
      await tester.pump();
      await tester.pump(const Duration(seconds: 90));
      expect(
        source.count('overview'),
        21,
      ); // the first look and 20 more, 3 s apart
      store.hide();
      store.show(); // back on screen: a fresh minute
      await tester.pump();
      await tester.pump(const Duration(seconds: 6));
      expect(source.count('overview'), 24);
      store.foreground = false;
      await tester.pump(const Duration(seconds: 30));
      expect(source.count('overview'), 24);
      store.foreground = true;
      await tester.pump();
      expect(source.count('overview'), 25);
      store.hide();
      await tester.pump(const Duration(seconds: 30));
      expect(source.count('overview'), 25);
    },
  );

  testWidgets('one look at a time: a slow answer is never overtaken', (
    tester,
  ) async {
    final source = _Counting(reviewPolls: 1000)..hold = Completer<void>();
    final store = NotebookStore(source, ownerId: 'u1');
    addTearDown(store.dispose);
    store.show();
    await tester.pump(const Duration(seconds: 20));
    expect(source.count('overview'), 1);
    source.hold!.complete();
    source.hold = null;
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    expect(source.count('overview'), 2);
    store.hide();
  });

  testWidgets('a failure keeps what was loaded, and retry tries again', (
    tester,
  ) async {
    final source = _Counting(reviewPolls: 0);
    final store = NotebookStore(source, ownerId: 'u1');
    addTearDown(store.dispose);
    store.show();
    await tester.pump();
    final loaded = store.overview.data;
    source.failing = const ApiException(ApiFailure.offline);
    await store.refresh();
    expect(store.overview.data, same(loaded));
    expect(store.overview.error!.kind, ApiFailure.offline);
    source.failing = null;
    await store.retry();
    expect(store.overview.error, isNull);
  });

  testWidgets('pages append, and a refresh keeps the pages already read', (
    tester,
  ) async {
    final source = _Counting(reviewPolls: 0);
    final store = NotebookStore(source, ownerId: 'u1');
    addTearDown(store.dispose);
    store.select(NotebookSection.words);
    store.show();
    await tester.pump();
    expect(store.words.data, hasLength(8));
    expect(store.moreWords, isTrue);
    await store.loadMoreWords();
    expect(store.words.data, hasLength(14));
    expect(store.moreWords, isFalse);
    await store.refresh();
    expect(store.words.data, hasLength(14));
    await store.setSavedOnly(true);
    expect(store.words.data!.every((w) => w.saved), isTrue);
    expect(store.words.data, hasLength(4));
  });

  testWidgets('a conversation that is gone closes, and the list refreshes', (
    tester,
  ) async {
    final source = _Counting(reviewPolls: 0);
    final store = NotebookStore(source, ownerId: 'u1');
    addTearDown(store.dispose);
    store.select(NotebookSection.conversations);
    store.show();
    await tester.pump();
    expect(await store.openConversation('demo-hamburg'), isTrue);
    expect(store.detail('demo-hamburg').data!.marks, hasLength(3));
    final asked = source.count('conversation');
    expect(await store.openConversation('demo-hamburg'), isTrue);
    expect(source.count('conversation'), asked); // from the cache
    final before = source.count('conversations');
    expect(await store.openConversation('deleted'), isFalse);
    await tester.pump();
    expect(source.count('conversations'), before + 1);
  });

  testWidgets('read, for the card after a conversation: fresh each time, and '
      'there at once when it opens here; null if it can\'t', (tester) async {
    final source = _Counting(reviewPolls: 0);
    final store = NotebookStore(source, ownerId: 'u1');
    addTearDown(store.dispose);
    expect((await store.read('demo-hamburg'))!.marks, hasLength(3));
    expect((await store.read('demo-hamburg'))!.marks, hasLength(3));
    expect(source.count('conversation'), 2);
    expect(await store.openConversation('demo-hamburg'), isTrue);
    expect(source.count('conversation'), 2);
    expect(await store.read('deleted'), isNull);
    expect(store.detail('deleted').error, isNull);
    source.failing = const ApiException(ApiFailure.offline);
    expect(await store.read('demo-hamburg'), isNull); // not what it had
    expect(store.detail('demo-hamburg').loaded, isTrue);
    expect(source.asked.toSet(), {'conversation'});
  });

  testWidgets('disposed, it asks and tells nothing more', (tester) async {
    final source = _Counting(reviewPolls: 1000)..hold = Completer<void>();
    final store = NotebookStore(source, ownerId: 'u1');
    var told = 0;
    store.addListener(() => told++);
    store.show();
    await tester.pump();
    final heard = told;
    store.dispose();
    expect(source.closed, isTrue);
    source.hold!.complete();
    await tester.pump(const Duration(seconds: 10));
    expect(told, heard);
    expect(source.count('overview'), 1);
  });
}
