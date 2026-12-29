// The rule showing itself in an answered exercise (2026-12-21): its marks and
// lines stand exactly on the words as the page draws them, it says why, and
// the page goes on once that can have been read.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/grammar/scene.dart';
import 'package:german_tutor_mobile/pieces/pieces.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';
import 'package:german_tutor_mobile/widgets/ambient_backdrop.dart';
import 'package:german_tutor_mobile/widgets/exercise/answer_pill.dart';
import 'package:german_tutor_mobile/widgets/exercise/exercise_parts.dart';
import 'package:german_tutor_mobile/widgets/exercise/verdict.dart';
import 'package:german_tutor_mobile/widgets/grammar/stage/answered_sentence.dart';
import 'package:german_tutor_mobile/widgets/grammar/stage/stage_painter.dart';
import 'package:german_tutor_mobile/widgets/placement/answer_card.dart';
import 'package:german_tutor_mobile/widgets/topics/choice_view.dart';
import 'package:german_tutor_mobile/widgets/topics/single_step.dart';
import 'package:german_tutor_mobile/widgets/topics/step_cues.dart';

import '../course/course_harness.dart';
import '../topics/topic_harness.dart';

const _mit = {
  'type': 'gap',
  'sentence': 'Ich fahre mit ___ Bus zur Arbeit.',
  'options': ['dem', 'den', 'der'],
  'en': 'I take the bus to work.',
  'show': {
    'sign': 'link',
    'words': [
      {'at': 2, 'word': 'mit'},
      {'at': 3, 'word': 'd[em]'},
    ],
    'de': 'mit + Dativ',
    'en': 'mit takes the dative',
  },
};
const _lesen = {
  'type': 'build',
  'sentence': 'Meine Schwester ___ ___ ___ ___.',
  'tiles': ['kann', 'schon', 'gut', 'schwimmen'],
  'en': 'My sister can already swim well.',
  'show': {
    'sign': 'bracket',
    'words': [
      {'at': 2, 'word': 'kann'},
      {'at': 5, 'word': 'schwimmen'},
    ],
    'de': 'Der Infinitiv steht am Ende.',
    'en': 'The infinitive goes to the end.',
  },
};
const _zweite = {
  'type': 'choice',
  'prompt': 'Was ist richtig?',
  'options': [
    'Heute gehe ich ins Kino.',
    'Heute ich gehe ins Kino.',
    'Ich heute gehe ins Kino.',
  ],
  'show': {
    'sign': 'place',
    'words': [
      {'at': 1, 'word': 'gehe', 'tag': '2'},
    ],
    'de': 'Das Verb steht auf Position 2.',
    'en': 'The verb stands in second place.',
  },
};

Future<StepRecorder> open(
  WidgetTester tester,
  TopicStep step, {
  bool help = true,
  bool reduceMotion = false,
  double textScale = 1,
  ThemeData? theme,
  Size size = const Size(390, 844),
  String? rule,
  bool explains = true,
}) async {
  final log = StepRecorder();
  await show(
    tester,
    page(
      SingleStepView(
        step: step,
        help: help,
        seed: 3,
        rule: rule,
        explains: explains,
        cues: log.cues,
        onAnswer: (right) => log.answer(0, right),
      ),
    ),
    reduceMotion: reduceMotion,
    textScale: textScale,
    theme: theme,
    size: size,
  );
  await frames(tester, 900);
  return log;
}

/// The sign's painter, and where it paints.
(StagePainter, Rect) signOf(WidgetTester tester) {
  final at = find.byWidgetPredicate(
    (w) => w is CustomPaint && w.painter is StagePainter,
  );
  // (A choice draws every answer so; the right one alone has marks.)
  for (final e in at.evaluate()) {
    final painter = (e.widget as CustomPaint).painter! as StagePainter;
    if (painter.pose.marks.isEmpty && painter.pose.lines.isEmpty) continue;
    return (painter, tester.getRect(find.byElementPredicate((x) => x == e)));
  }
  fail('no sign');
}

bool hasSign(WidgetTester tester) => tester
    .widgetList<CustomPaint>(find.byType(CustomPaint))
    .any(
      (p) => switch (p.painter) {
        StagePainter(:final pose) =>
          pose.marks.isNotEmpty || pose.lines.isNotEmpty,
        _ => false,
      },
    );

/// The words that say why, as far as they show.
double shownWhy(WidgetTester tester) {
  final reason = find.byType(PageReason);
  if (reason.evaluate().isEmpty) return 0;
  return tester
      .widget<AnimatedOpacity>(
        find
            .descendant(of: reason, matching: find.byType(AnimatedOpacity))
            .first,
      )
      .opacity;
}

void main() {
  testWidgets('the mark stands on the sentence\'s own word, the line runs from '
      'it to the letters in the card, and they have a thin line', (
    tester,
  ) async {
    final step = Pieces.parse(_mit);
    await open(tester, step, rule: 'case.dative_preposition');
    expect(hasSign(tester), isFalse);
    expect(shownWhy(tester), 0);
    await answer(tester, step);
    await frames(tester, 1600);
    final (painter, at) = signOf(tester);
    final word = tester.getRect(find.text('mit'));
    final mark = painter.pose.marks.single.rect.shift(at.topLeft);
    expect(mark.left, closeTo(word.left, 0.6));
    expect(mark.right, closeTo(word.right, 0.6));
    expect(mark.top, closeTo(word.top, 0.6));
    // The line: from under "mit" to under "em" in its card.
    final line = painter.pose.lines.single;
    expect(line.drawn, 1);
    expect(line.end, LineEnd.point);
    final metric = line.path.computeMetrics().single;
    final from = metric.getTangentForOffset(0)!.position + at.topLeft;
    final to = metric.getTangentForOffset(metric.length)!.position + at.topLeft;
    final card = tester.getRect(cardOf('dem'));
    final text = tester.getRect(
      find.descendant(of: cardOf('dem'), matching: find.text('dem')),
    );
    expect(from.dx, closeTo(word.center.dx, 0.6));
    expect(from.dy, greaterThan(word.bottom));
    expect(to.dx, inExclusiveRange(text.center.dx, text.right));
    final pill = tester.widget<AnswerPill>(cardOf('dem'));
    expect(to.dy, greaterThan(card.bottom - pill.inset));
    final under = tester
        .widgetList<CustomPaint>(find.byType(CustomPaint))
        .map((p) => p.painter)
        .whereType<CardUnderlinePainter>()
        .single
        .sentence
        .underlined
        .single
        .shift(at.topLeft);
    expect(under.right, closeTo(text.right, 0.8));
    expect(under.left, inExclusiveRange(text.left + 5, text.center.dx));
    // All of it on the paper.
    expect(at.contains(from) && at.contains(to), isTrue);
    expect(shownWhy(tester), 1);
    expect(find.text('mit + Dativ'), findsOneWidget);
    expect(find.text('mit takes the dative'), findsOneWidget);
  });

  testWidgets('right: "Weiter" is there with the rule, and the page goes on by '
      'itself once it can have been read', (tester) async {
    final step = Pieces.parse(_mit);
    final log = await open(tester, step);
    await answer(tester, step);
    expect(find.text('Weiter').hitTestable(), findsOneWidget);
    // (31 letters to read: 2.7 s from when the rule begins to show.)
    await frames(tester, 2200);
    expect(log.nexts, isEmpty);
    await frames(tester, 1200);
    expect(log.firsts, [true]);
  });

  testWidgets('wrong: the rule says why once the right word is in its place, '
      'under the struck one its reason, and the page waits', (tester) async {
    final step = Pieces.parse(_mit);
    final log = await open(tester, step);
    await answer(tester, step, wrong: true);
    // (What decides shows itself before that: reason_first_test.dart.)
    expect(shownWhy(tester), 0);
    await frames(tester, 2000);
    expect(shownWhy(tester), 1);
    expect(hasSign(tester), isTrue);
    final struck = tester.getRect(cardOf('den'));
    final why = tester.getRect(find.text('mit + Dativ'));
    expect(lookOf(tester, 'den'), CardLook.struck);
    expect(why.top, greaterThan(struck.center.dy + 15));
    await frames(tester, 6000);
    expect(log.nexts, isEmpty);
    await tester.tap(find.text('Weiter').hitTestable());
    expect(log.firsts, [false]);
  });

  testWidgets('a bracket over a line\'s end runs out and comes in again', (
    tester,
  ) async {
    final step = Pieces.parse(_lesen);
    await open(tester, step);
    await answer(tester, step);
    await frames(tester, 1800);
    final (painter, at) = signOf(tester);
    expect(
      tester.getRect(cardOf('kann')).top,
      isNot(tester.getRect(cardOf('schwimmen')).top),
    );
    // (Two strokes: one under each line.)
    final strokes = painter.pose.lines.single.path.computeMetrics().toList();
    expect(strokes, hasLength(2));
    for (final s in strokes) {
      final bounds = s.extractPath(0, s.length).getBounds().shift(at.topLeft);
      expect(at.inflate(0.5).contains(bounds.topLeft), isTrue);
      expect(at.inflate(0.5).contains(bounds.bottomRight), isTrue);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('one of three: all as tall from the start; the one picked is the '
      'paper then, marked where its words stand, "2" under it', (tester) async {
    final step = Pieces.parse(_zweite) as ChoiceStep;
    await open(tester, step);
    final cards = [for (final o in step.options) tester.getRect(replyOf(o))];
    expect({for (final c in cards) c.height}, hasLength(1));
    expect({for (final c in cards) c.width}, hasLength(1));
    await answer(tester, step);
    await frames(tester, 1500);
    expect(find.byType(OptionCard).hitTestable(), findsNothing);
    final paper = tester.getRect(find.byType(PagePaper));
    expect(paper.bottom, lessThan(cards.map((c) => c.top).reduce(math.min)));
    final (painter, at) = signOf(tester);
    expect(paper.contains(at.topLeft), isTrue);
    expect(painter.pose.tags.single.text, '2');
    final tag = painter.pose.tags.single.at + at.topLeft;
    expect(tag.dy + 14, lessThan(paper.bottom));
    expect(verdictOf(tester), Verdict.right);
  });

  testWidgets('der, die, das have their colours from the start; answered, the '
      'noun takes its article\'s', (tester) async {
    const step = ArticleStep(noun: 'Schule', article: 'die', en: 'the school');
    await open(tester, step);
    for (final a in ['der', 'die', 'das']) {
      expect(tester.widget<AnswerPill>(cardOf(a)).article, a);
    }
    expect(hasSign(tester), isFalse);
    await answer(tester, step);
    await frames(tester, 1200);
    expect(tester.widget<AnswerPill>(cardOf('die')).article, 'die');
    final (painter, _) = signOf(tester);
    expect(painter.pose.marks.single.article, 'die');
  });

  testWidgets('and after "Weiß nicht" and a wrong one as well: that is when '
      'it helps', (tester) async {
    const step = ArticleStep(noun: 'Haus', article: 'das', en: 'the house');
    for (final (picked, rule) in [
      ('Weiß nicht', null),
      ('Weiß nicht', 'gender.noun'),
      ('der', null),
      ('der', 'gender.noun'),
    ]) {
      await show(
        tester,
        page(
          SingleStepView(
            step: step,
            help: true,
            seed: 1,
            cues: StepCues.alone(),
            rule: rule,
            onAnswer: (_) {},
          ),
        ),
      );
      await frames(tester, 1500);
      await tester.tap(find.text(picked).hitTestable());
      await frames(tester, 3500);
      final (painter, _) = signOf(tester);
      expect(
        painter.pose.marks.single.article,
        'das',
        reason: '$picked, $rule',
      );
      await tester.pumpWidget(const SizedBox());
      await frames(tester, 300);
    }
  });

  testWidgets('with reduce motion the sign is there at once', (tester) async {
    for (final data in [_mit, _lesen, _zweite]) {
      final step = Pieces.parse(data);
      await open(tester, step, reduceMotion: true);
      await answer(tester, step);
      await frames(tester, 200);
      final (painter, _) = signOf(tester);
      expect(painter.pose.lines.every((l) => l.drawn == 1), isTrue);
      expect(painter.pose.marks.every((m) => m.strength > 0.5), isTrue);
      await tester.pumpWidget(const SizedBox());
    }
  });

  test('a sign that doesn\'t fit the finished sentence is left out', () {
    Json with_(Object show) => {..._mit, 'show': show};
    final fits = Pieces.parse(_mit) as GapStep;
    expect(fits.show!.sign, RuleSign.link);
    for (final show in [
      // "den": the wrong answer's sentence.
      {
        ..._mit['show']! as Json,
        'words': [
          {'at': 2, 'word': 'mit'},
          {'at': 3, 'word': 'd[en]'},
        ],
      },
      {..._mit['show']! as Json, 'sign': 'sparkle'},
      'mit + Dativ',
    ]) {
      final step = Pieces.parse(with_(show)) as GapStep;
      expect(step.show, isNull);
      expect(step.sentence, fits.sentence);
    }
  });

  testWidgets('large text on a small phone: everything fits', (tester) async {
    for (final data in [_mit, _lesen, _zweite]) {
      final step = Pieces.parse(data);
      await open(
        tester,
        step,
        textScale: 1.8,
        size: const Size(320, 568),
        reduceMotion: true,
      );
      await answer(tester, step, wrong: true);
      await frames(tester, 600);
      expect(tester.takeException(), isNull);
      expect(shownWhy(tester), 1);
      await tester.pumpWidget(const SizedBox());
    }
  });

  const mit = 'case.dative_preposition', zweite = 'word_order.verb_second';
  for (final (name, data, rule, theme, scale, wrong) in [
    ('gap_light', _mit, mit, AppTheme.light, 1.0, false),
    ('gap_wrong_dark', _mit, mit, AppTheme.dark, 1.0, true),
    ('build_light', _lesen, null, AppTheme.light, 1.0, false),
    ('choice_light', _zweite, zweite, AppTheme.light, 1.0, false),
    ('choice_dark_large', _zweite, zweite, AppTheme.dark, 1.5, true),
  ]) {
    testWidgets('looks: $name', (tester) async {
      final step = Pieces.parse(data);
      await open(
        tester,
        step,
        theme: theme,
        textScale: scale,
        rule: rule,
        explains: false,
      );
      await answer(tester, step, wrong: wrong);
      await frames(tester, wrong ? 3400 : 1700);
      await expectLater(
        find.byType(AmbientWash),
        matchesGoldenFile('goldens/answered_$name.png'),
      );
    });
  }

  // (With why the wrong one is wrong, for A0 to A2: why_wrong_test.dart.)
  for (final (name, data, rule, theme, scale) in [
    ('gap_light', _mit, mit, AppTheme.light, 1.0),
    ('build_dark', _lesen, 'word_order.verb_final', AppTheme.dark, 1.0),
    ('choice_light', _zweite, zweite, AppTheme.light, 1.0),
    ('gap_dark_large', _mit, mit, AppTheme.dark, 1.6),
  ]) {
    testWidgets('looks: why $name', (tester) async {
      final step = Pieces.parse(data);
      await open(tester, step, theme: theme, textScale: scale, rule: rule);
      await answer(tester, step, wrong: true);
      await frames(tester, 3400);
      await expectLater(
        find.byType(AmbientWash),
        matchesGoldenFile('goldens/why_$name.png'),
      );
    });
  }
}
