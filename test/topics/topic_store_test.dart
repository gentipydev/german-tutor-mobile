import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/topics/topic_api.dart';
import 'package:german_tutor_mobile/topics/topic_store.dart';

import 'fake_topics.dart';

void main() {
  final day = DateTime(2026, 12, 15, 12);

  TopicStore storeOf(FakeTopics source) =>
      TopicStore(source, ownerId: 'mia', clock: () => day);

  test('the list, then every topic\'s steps behind it', () async {
    final source = FakeTopics(help: true);
    final store = storeOf(source);
    expect(store.list, isNull);
    await store.load();
    expect(store.help, isTrue);
    expect(store.list!.topics, hasLength(4));
    expect(source.topicReads.keys, [
      'baecker',
      'arzt',
      'wochenende',
      'bahnhof',
    ]);
    expect(store.detailOf('arzt')!.questions, 14);
    // Opened again: kept, not read again.
    await store.open('arzt');
    expect(source.topicReads['arzt'], 1);
    store.dispose();
    expect(source.closed, isTrue);
  });

  test('a failed list read is kept as an error, the list as it was', () async {
    final source = FakeTopics();
    final store = storeOf(source);
    await store.load();
    source.failing = const TopicException(TopicFailure.offline);
    await store.load();
    expect(store.error!.kind, TopicFailure.offline);
    expect(store.list!.topics, hasLength(4));
    source.failing = null;
    await store.load();
    expect(store.error, isNull);
  });

  test('a topic that can\'t be read says so, and can be tried again', () async {
    final source = FakeTopics()
      ..failingTopic = const TopicException(TopicFailure.server);
    final store = storeOf(source);
    await store.load();
    expect(store.detailOf('baecker'), isNull);
    expect(store.detailError('baecker')!.kind, TopicFailure.server);
    source.failingTopic = null;
    expect(await store.open('baecker'), isNotNull);
    expect(store.detailError('baecker'), isNull);
  });

  test('a finished go shows at once, then as the backend has it', () async {
    final source = FakeTopics(delay: const Duration(milliseconds: 20));
    final store = storeOf(source);
    await store.load();
    final sent = store.finished('baecker', 11, 14);
    // At once, before the backend answers.
    expect(store.topicOf('baecker')!.progress!.bestCorrect, 11);
    final result = await sent;
    expect(result!.first, isTrue);
    expect(source.finished, [('baecker', 11, 14)]);
    expect(store.topicOf('baecker')!.progress!.timesDone, 1);
    // Worse next time: the best stays.
    await store.finished('baecker', 4, 14);
    final p = store.topicOf('baecker')!.progress!;
    expect((p.bestCorrect, p.lastCorrect, p.timesDone), (11, 4, 2));
  });

  test('a go that couldn\'t be sent stays on the page and goes at the next '
      'load', () async {
    final source = FakeTopics();
    final store = storeOf(source);
    await store.load();
    source.failingFinish = const TopicException(TopicFailure.offline);
    expect(await store.finished('arzt', 13, 14), isNull);
    expect(source.finished, isEmpty);
    expect(store.topicOf('arzt')!.progress!.bestCorrect, 13);
    // The backend doesn't have it yet: a reload keeps it on the page...
    source.failingFinish = null;
    await store.load();
    await Future<void>.delayed(Duration.zero);
    // ...and sends it.
    expect(source.finished, [('arzt', 13, 14)]);
    expect(store.topicOf('arzt')!.progress!.bestCorrect, 13);
    await store.load();
    expect(source.finished, hasLength(1)); // once
  });

  test('a go the backend refused is not sent again', () async {
    final source = FakeTopics()
      ..failingFinish = const TopicException(TopicFailure.server);
    final store = storeOf(source);
    await store.load();
    await store.finished('bahnhof', 5, 14);
    source.failingFinish = null;
    await store.load();
    await Future<void>.delayed(Duration.zero);
    expect(source.finished, isEmpty);
  });

  test('Merken shows at once; a word the backend couldn\'t keep is taken '
      'back', () async {
    final source = FakeTopics();
    final store = storeOf(source);
    await store.load();
    expect(store.kept('baecker', 'Brezel'), isFalse);
    final keeping = store.keep('baecker', 'Brezel');
    expect(store.kept('baecker', 'Brezel'), isTrue);
    expect(await keeping, isTrue);
    expect(source.keeps, [('baecker', 'Brezel')]);
    // Kept already: nothing sent.
    expect(await store.keep('baecker', 'Brezel'), isTrue);
    expect(source.keeps, hasLength(1));

    source.failingKeep = const TopicException(TopicFailure.offline);
    final failing = store.keep('baecker', 'Tüte');
    expect(store.kept('baecker', 'Tüte'), isTrue);
    expect(await failing, isFalse);
    expect(store.kept('baecker', 'Tüte'), isFalse);
  });

  test('what the backend has kept comes with the topic', () async {
    final source = FakeTopics()..kept.add('arzt/Fieber');
    final store = storeOf(source);
    await store.load();
    expect(store.kept('arzt', 'Fieber'), isTrue);
    expect(store.kept('arzt', 'Husten'), isFalse);
  });
}
