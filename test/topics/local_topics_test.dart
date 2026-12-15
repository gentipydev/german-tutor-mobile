import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/config/env.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/topics/local_topics.dart';
import 'package:german_tutor_mobile/topics/topic_api.dart';
import 'package:german_tutor_mobile/topics/topic_store.dart';
import 'package:german_tutor_mobile/tutors/tutor_choice.dart';

/// The device's store, in memory.
class _Device implements ChoiceStore {
  final values = <String, String>{};
  bool broken = false;

  @override
  Future<String?> read(String key) async {
    if (broken) throw StateError('no store');
    return values[key];
  }

  @override
  Future<void> write(String key, String value) async {
    if (broken) throw StateError('no store');
    values[key] = value;
  }
}

/// `TOPICS_LOCAL=true`: the topics from the app itself, results and kept
/// words on the device.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final day = DateTime(2026, 12, 15, 18);

  LocalTopics local(
    _Device device, {
    String owner = 'mia',
    bool help = false,
  }) =>
      LocalTopics(ownerId: owner, help: help, store: device, clock: () => day);

  test('the four topics from the app\'s own copy, with their steps', () async {
    final topics = local(_Device(), help: true);
    final list = await topics.topics();
    expect(list.help, isTrue);
    expect(list.topics.map((t) => t.id), [
      'baecker',
      'arzt',
      'wochenende',
      'bahnhof',
    ]);
    expect(list.topics.every((t) => t.progress == null), isTrue);
    final arzt = await topics.topic('arzt');
    expect(arzt.steps, hasLength(9));
    expect(arzt.questions, 14);
    expect(arzt.help, isTrue);
    await expectLater(
      topics.topic('kochen'),
      throwsA(
        isA<TopicException>().having(
          (e) => e.kind,
          'kind',
          TopicFailure.notFound,
        ),
      ),
    );
  });

  test('results are folded as the backend folds them, and kept on the '
      'device', () async {
    final device = _Device();
    final first = await local(device).finish('baecker', correct: 9, total: 14);
    expect((first.first, first.improved), (true, false));
    final up = await local(device).finish('baecker', correct: 12, total: 14);
    expect((up.first, up.improved), (false, true));
    final down = await local(device).finish('baecker', correct: 3, total: 14);
    expect(down.improved, isFalse);
    // A fresh start of the app: still there.
    final again = await local(device).topics();
    final p = again.topics.first.progress!;
    expect((p.bestCorrect, p.lastCorrect, p.timesDone), (12, 3, 3));
    // Only theirs.
    final other = await local(device, owner: 'jan').topics();
    expect(other.topics.first.progress, isNull);
  });

  test('a total that isn\'t the topic\'s own is refused', () async {
    for (final (correct, total) in [(5, 13), (15, 14), (-1, 14)]) {
      await expectLater(
        local(_Device()).finish('arzt', correct: correct, total: total),
        throwsA(isA<TopicException>()),
      );
    }
  });

  test('Merken keeps one of the topic\'s words on the device', () async {
    final device = _Device();
    expect(await local(device).keep('bahnhof', 'Zug'), isTrue);
    expect(await local(device).keep('bahnhof', 'Zug'), isFalse); // already
    expect((await local(device).topic('bahnhof')).saved, {'Zug'});
    expect((await local(device, owner: 'jan').topic('bahnhof')).saved, isEmpty);
    await expectLater(
      local(device).keep('bahnhof', 'Brezel'),
      throwsA(
        isA<TopicException>().having(
          (e) => e.kind,
          'kind',
          TopicFailure.notFound,
        ),
      ),
    );
  });

  test('a device store that can\'t be read: the topics still show', () async {
    final device = _Device()..broken = true;
    final list = await local(device).topics();
    expect(list.topics, hasLength(4));
    final result = await local(device).finish('arzt', correct: 7, total: 14);
    expect(result.first, isTrue);
  });

  group('TOPICS_LOCAL', () {
    tearDown(dotenv.clean);

    test('off unless set', () {
      dotenv.loadFromString(envString: 'BACKEND_URL=ws://localhost:8000');
      expect(Env.topicsLocal, isFalse);
      dotenv.loadFromString(envString: 'TOPICS_LOCAL=true');
      expect(Env.topicsLocal, isTrue);
      dotenv.loadFromString(envString: 'TOPICS_LOCAL=false');
      expect(Env.topicsLocal, isFalse);
    });

    test(
      'on: the store reads the app\'s own topics, English for A0–A1',
      () async {
        dotenv.loadFromString(envString: 'TOPICS_LOCAL=true');
        final a1 = TopicStore.forLearner('mia', level: CefrLevel.a1);
        addTearDown(a1.dispose);
        await a1.load();
        expect(a1.list!.topics, hasLength(4));
        expect(a1.help, isTrue);
        expect(a1.detailOf('wochenende')!.steps, hasLength(9));
        final b1 = TopicStore.forLearner('mia', level: CefrLevel.b1);
        addTearDown(b1.dispose);
        await b1.load();
        expect(b1.help, isFalse);
      },
    );
  });
}
