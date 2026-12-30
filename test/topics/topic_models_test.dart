import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';
import 'package:german_tutor_mobile/topics/topic_run.dart';

import 'fake_topics.dart';

void main() {
  test('the list reads as the backend sends it', () {
    final list = TopicList.fromJson(
      listJson(help: true, progress: {'arzt': progressJson(12, 9, times: 3)}),
    );
    expect(list.help, isTrue);
    expect(list.topics.map((t) => t.id), fixtureIds);
    final first = list.topics.first;
    expect(first.titleDe, 'Hallo!');
    expect(first.level, TopicLevel.a0);
    expect(first.format, TopicFormat.training);
    expect(first.drawing, 'hallo');
    // (The backend's count of the whole unit: with the course, its dialogue
    // to listen to and two listening exercises.)
    expect((first.minutes, first.stepCount), (2, 8));
    expect(first.progress, isNull);
    final arzt = list.topics.firstWhere((t) => t.id == 'arzt').progress!;
    expect((arzt.bestCorrect, arzt.bestTotal, arzt.lastCorrect), (12, 14, 9));
    expect(arzt.timesDone, 3);
    expect(list.topics.map((t) => t.drawing), contains('bakery'));
    // Eight for every level, in level order.
    expect(
      [for (final l in TopicLevel.values) list.at(l).length],
      [8, 8, 8, 8, 8, 8, 8],
    );
    expect(
      list.topics.map((t) => t.level.index),
      orderedEquals([...list.topics.map((t) => t.level.index)]..sort()),
    );
  });

  for (final id in fixtureIds) {
    test('$id: every step reads, and scores its questions', () {
      final detail = TopicDetail.fromJson(detailJson(id, saved: const []));
      // A go scores the steps this app shows: the classic kinds. The
      // backend's count is the whole unit's, its listening exercises too.
      final listening = _listening(id);
      expect(detail.questions, detail.topic.questions - listening);
      expect(
        detail.steps.map(TopicDetail.kindOf),
        everyElement(isIn(TopicStep.shown)),
      );
      if (detail.topic.format == TopicFormat.training) {
        expect(detail.steps.first, isA<WordsStep>());
        expect(detail.steps[1], isA<DialogueStep>());
        expect(
          detail.words,
          everyElement(
            predicate<TopicWord>(
              (w) => w.drawing != null && (w.noun || w.example != null),
            ),
          ),
        );
        final dialogue = detail.steps[1] as DialogueStep;
        for (final line in dialogue.lines.where((l) => l.asks)) {
          expect(line.choices, hasLength(3));
          expect(line.partner, isFalse);
        }
        expect(dialogue.lines.first.partner, isTrue);
      } else {
        expect(detail.steps.first, isA<ReadingStep>());
        expect(detail.steps[1], isA<ExpressionsStep>());
        expect(detail.steps.last, isA<ArgueStep>());
        expect(detail.expressions, isNotEmpty);
      }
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

  // The course (2026-12-17) changed this: a unit gains stations as the app
  // learns them, so a step of a kind the app doesn't know is left out (it
  // used to make the topic unreadable), and a go counts what it showed.
  test('a step of a kind the app does not know is left out', () {
    final json = detailJson('baecker');
    final known = TopicDetail.fromJson(json);
    (json['steps'] as List).add({'kind': 'essay', 'prompt': 'Schreib!'});
    final detail = TopicDetail.fromJson(json);
    expect(detail.steps, hasLength(known.steps.length));
    expect(detail.questions, known.questions);
  });

  test('a step of a kind it knows that is incomplete still makes the topic '
      'unreadable', () {
    final json = detailJson('baecker');
    (json['steps'] as List).add({'kind': 'article', 'noun': 'Zug'});
    expect(() => TopicDetail.fromJson(json), throwsFormatException);
  });

  test('a topic with no step the app can show is unreadable', () {
    final json = detailJson('arzt');
    json['steps'] = [
      {'kind': 'listen'},
      {'kind': 'essay'},
    ];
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

/// How many listening exercises [id] has in the fixture (one question each).
int _listening(String id) => [
  for (final s in detailJson(id)['steps'] as List)
    if (const {'hear_pick', 'hear_build', 'hear_word'}.contains(s['kind'])) s,
].length;
