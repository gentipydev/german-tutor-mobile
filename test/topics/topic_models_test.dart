import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';
import 'package:german_tutor_mobile/topics/topic_run.dart';

import 'fake_topics.dart';

const _ids = ['baecker', 'arzt', 'wochenende', 'bahnhof'];

void main() {
  test('the list reads as the backend sends it', () {
    final list = TopicList.fromJson(
      listJson(help: true, progress: {'arzt': progressJson(12, 9, times: 3)}),
    );
    expect(list.help, isTrue);
    expect(list.topics.map((t) => t.id), _ids);
    final first = list.topics.first;
    expect(first.titleDe, 'Beim Bäcker');
    expect(first.level, TopicLevel.a1);
    expect(first.format, TopicFormat.training);
    expect(first.drawing, 'bakery');
    expect((first.minutes, first.stepCount, first.questions), (4, 9, 14));
    expect(first.progress, isNull);
    final arzt = list.topics[1].progress!;
    expect((arzt.bestCorrect, arzt.bestTotal, arzt.lastCorrect), (12, 14, 9));
    expect(arzt.timesDone, 3);
    expect(list.topics.map((t) => t.drawing).take(4), [
      'bakery',
      'doctor',
      'weekend',
      'station',
    ]);
  });

  for (final id in _ids) {
    test('$id: every step reads, and scores 14 questions', () {
      final detail = TopicDetail.fromJson(detailJson(id, saved: const []));
      expect(detail.steps, hasLength(9));
      expect(detail.steps.first, isA<WordsStep>());
      expect(detail.steps[1], isA<DialogueStep>());
      expect(detail.questions, 14);
      expect(detail.topic.questions, 14);
      expect(detail.words, hasLength(8));
      final kinds = detail.steps.skip(2).map((s) => s.runtimeType).toList();
      expect(kinds.where((k) => k == GapStep), hasLength(2));
      expect(kinds.where((k) => k == ArticleStep), hasLength(2));
      expect(kinds.where((k) => k == BuildStep), hasLength(2));
      expect(kinds.where((k) => k == MatchStep), hasLength(1));
      final dialogue = detail.steps[1] as DialogueStep;
      expect(dialogue.questions, 4);
      for (final line in dialogue.lines.where((l) => l.asks)) {
        expect(line.choices, hasLength(3));
        expect(line.partner, isFalse);
      }
      expect(dialogue.lines.first.partner, isTrue);
    });
  }

  test('a word knows its article, its plural, and how it is said whole', () {
    final words = TopicDetail.fromJson(detailJson('baecker')).words;
    final brezel = words.firstWhere((w) => w.de == 'Brezel');
    expect(
      (brezel.article, brezel.plural, brezel.en),
      ('die', 'Brezeln', 'pretzel'),
    );
    expect(brezel.full, 'die Brezel');
    final pay = words.firstWhere((w) => w.de == 'bezahlen');
    expect((pay.article, pay.plural, pay.full), (null, null, 'bezahlen'));
  });

  test('saved words come with the topic', () {
    final detail = TopicDetail.fromJson(
      detailJson('bahnhof', saved: ['Zug', 'umsteigen']),
    );
    expect(detail.saved, {'Zug', 'umsteigen'});
  });

  test('a step the app cannot show makes the topic unreadable', () {
    final json = detailJson('baecker');
    (json['steps'] as List).add({'kind': 'essay', 'prompt': 'Schreib!'});
    expect(() => TopicDetail.fromJson(json), throwsFormatException);
  });

  test('steps that disagree with the topic\'s questions are refused', () {
    final json = detailJson('arzt');
    (json['steps'] as List).removeLast();
    expect(() => TopicDetail.fromJson(json), throwsFormatException);
  });

  test('an article step needs der, die or das', () {
    expect(
      () => TopicStep.fromJson({'kind': 'article', 'noun': 'Zug'}),
      throwsFormatException,
    );
    final step = TopicStep.fromJson({
      'kind': 'article',
      'noun': 'Zug',
      'article': 'der',
      'en': 'the train',
    });
    expect(step, isA<ArticleStep>());
  });

  group('results', () {
    final at = DateTime(2026, 12, 15);

    test('the first finish is the best and the last', () {
      final p = TopicProgress.fold(null, 9, 14, at);
      expect((p.bestCorrect, p.lastCorrect, p.timesDone), (9, 9, 1));
    });

    test('a better share becomes the best; a worse one only the last', () {
      final first = TopicProgress.fold(null, 9, 14, at);
      final up = TopicProgress.fold(first, 12, 14, at);
      expect((up.bestCorrect, up.lastCorrect, up.timesDone), (12, 12, 2));
      final down = TopicProgress.fold(up, 3, 14, at);
      expect((down.bestCorrect, down.lastCorrect, down.timesDone), (12, 3, 3));
      // By share, exactly: 6 of 7 is 12 of 14, not better.
      expect(TopicProgress.better(6, 7, 12, 14), isFalse);
      expect(TopicProgress.better(13, 14, 12, 14), isTrue);
      expect(TopicProgress.better(12, 14, 12, 14), isFalse);
    });
  });

  group('scoring a go', () {
    test('one answer per question, right only at the first pick, in any '
        'order', () {
      final run = TopicRun([0, 2, 1, 1])..show(0);
      expect(run.total, 4);
      expect(run.answer(2, 0, right: true), isTrue);
      expect(run.answer(1, 1, right: false), isTrue);
      expect(run.answer(1, 0, right: true), isTrue);
      expect((run.answered, run.correct, run.complete), (3, 2, false));
      // A second answer to a question is ignored, as is one it doesn't have.
      expect(run.answer(1, 1, right: true), isFalse);
      expect(run.answer(3, 1, right: true), isFalse);
      expect(run.answer(3, 0, right: true), isTrue);
      expect((run.answered, run.correct, run.complete), (4, 3, true));
    });

    test('a step without questions is done once shown; a skipped one stays '
        'open', () {
      final run = TopicRun([0, 2, 1]);
      expect(run.open, [0, 1, 2]);
      run.show(0);
      run.answer(2, 0, right: true);
      expect(run.open, [1]);
      expect((run.done(0), run.done(1), run.done(2)), (true, false, true));
      // Its questions count as not answered.
      expect((run.correct, run.total), (1, 3));
    });

    test('a build is right only in the right order', () {
      expect(TopicRun.inOrder([0, 1, 2]), isTrue);
      expect(TopicRun.inOrder([1, 0, 2]), isFalse);
    });

    test('a topic\'s run asks its questions, step by step', () {
      final detail = TopicDetail.fromJson(detailJson('wochenende'));
      final run = TopicRun.of(detail);
      expect(run.total, detail.questions);
      expect(run.steps, detail.steps.length);
      expect(
        [for (var i = 0; i < run.steps; i++) run.questionsIn(i)],
        [for (final s in detail.steps) s.questions],
      );
    });
  });
}
