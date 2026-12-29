// What belongs into a gap can only be told from what stands around it: "am" from
// "Montag", "ist" from "gegangen". So when it was missed, or not known, that word shows
// itself first, its line runs to the gap, and only then what is right comes there
// (2026-12-29: until then the word was put right first, and its reason came after it).
// Whatever order the sign itself has, picked or written, and every mark stands on its
// letters the whole time, while the words around the gap make room.
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/grammar/rule_task.dart';
import 'package:german_tutor_mobile/grammar/scene.dart';
import 'package:german_tutor_mobile/lab/exercise_kinds.dart' show RoundFrame;
import 'package:german_tutor_mobile/lab/lab_hand.dart';
import 'package:german_tutor_mobile/widgets/exercise/answer_pill.dart';
import 'package:german_tutor_mobile/widgets/exercise/exercise_metrics.dart';
import 'package:german_tutor_mobile/widgets/exercise/turning_word.dart';
import 'package:german_tutor_mobile/widgets/grammar/stage/answered_sentence.dart';
import 'package:german_tutor_mobile/widgets/grammar/stage/stage_painter.dart';
import 'package:german_tutor_mobile/widgets/grammar/stage/stage_pose.dart';
import 'package:german_tutor_mobile/widgets/placement/answer_card.dart';

import 'exercise_kinds.dart';

/// A gap, the wrong word for it, and its rule's sign: the words it names, in its order
/// ([at] their places in the sentence).
typedef _Gap = ({
  String rule,
  String sentence,
  List<String> options,
  String sign,
  List<Map<String, Object>> words,
});

const _gaps = <String, _Gap>{
  'a line to the gap': (
    rule: 'case.dative_preposition',
    sentence: 'Ich fahre mit ___ Bus.',
    options: ['dem', 'den'],
    sign: 'link',
    words: [
      {'at': 2, 'word': 'mit'},
      {'at': 3, 'word': 'd[em]'},
    ],
  ),
  'a line back to the gap': (
    rule: 'negation.nicht_kein',
    sentence: 'Wir haben ___ Zeit.',
    options: ['keine', 'nicht'],
    sign: 'link',
    words: [
      {'at': 3, 'word': 'Zeit'},
      {'at': 2, 'word': '[k]eine'},
    ],
  ),
  'a line that begins in the gap': (
    rule: 'case.dative_verb',
    sentence: 'Das Auto ___ mir.',
    options: ['gehört', 'gehören'],
    sign: 'link',
    words: [
      {'at': 2, 'word': 'gehört'},
      {'at': 3, 'word': 'mir'},
    ],
  ),
  'a bracket to the gap': (
    rule: 'tense.participle',
    sentence: 'Ich habe das Buch ___.',
    options: ['gelesen', 'lesen'],
    sign: 'bracket',
    words: [
      {'at': 1, 'word': 'habe'},
      {'at': 4, 'word': 'gelesen'},
    ],
  ),
  'a bracket that begins in the gap': (
    rule: 'tense.perfekt_auxiliary',
    sentence: 'Er ___ nach Hause gegangen.',
    options: ['ist', 'hat'],
    sign: 'bracket',
    words: [
      {'at': 1, 'word': 'ist'},
      {'at': 4, 'word': 'gegangen'},
    ],
  ),
  'words that light, the first in the gap': (
    rule: 'preposition.choice',
    sentence: 'Wir essen ___ Montag Fisch.',
    options: ['am', 'im'],
    sign: 'light',
    words: [
      {'at': 2, 'word': 'am'},
      {'at': 3, 'word': 'Montag'},
    ],
  ),
  'an article and its noun': (
    rule: 'gender.noun',
    sentence: 'Wo ist ___ Auto?',
    options: ['das', 'der'],
    sign: 'article',
    words: [
      {'at': 2, 'word': 'das', 'article': 'das'},
      {'at': 3, 'word': 'Auto', 'article': 'das'},
    ],
  ),
  'places, the first in the gap': (
    rule: 'connector.main',
    sentence: 'Ich bleibe hier, ___ ich bin müde.',
    options: ['denn', 'weil'],
    sign: 'place',
    words: [
      {'at': 3, 'word': 'denn', 'tag': '0'},
      {'at': 4, 'word': 'ich', 'tag': '1'},
      {'at': 5, 'word': 'bin', 'tag': '2'},
    ],
  ),
  'a place, and not of the gap': (
    rule: 'word_order.verb_final',
    sentence: 'Er sagt, ___ er Zeit hat.',
    options: ['dass', 'denn'],
    sign: 'place',
    words: [
      {'at': 5, 'word': 'hat', 'tag': 'Ende'},
    ],
  ),
};

/// (Its sign says nothing about what stands around the gap.)
const _Gap _alone = (
  rule: 'conjugation.ending',
  sentence: 'Du ___ gut.',
  options: ['kochst', 'kocht'],
  sign: 'light',
  words: [
    {'at': 1, 'word': 'koch[st]'},
  ],
);

/// It as an exercise to pick a word in, or to write it.
Kind _kindOf(_Gap gap, {required bool writes}) {
  final step = {
    'type': 'gap',
    'sentence': gap.sentence,
    'options': gap.options,
    'en': 'What it means.',
    'show': {
      'sign': gap.sign,
      'words': gap.words,
      'de': 'Warum das so ist.',
      'en': 'Why it is so.',
    },
  };
  return Kind(
    'reason',
    rule: gap.rule,
    step: writes ? null : step,
    task: writes
        ? RuleTask.of(Kind('', step: step).exercise, rule: gap.rule)
        : null,
  );
}

/// How the page looks at [ms] after the last touch: the sign, where it is painted, and
/// where the words and the gap are.
typedef _Moment = ({
  int ms,
  StagePose pose,
  Offset origin,
  Map<String, Rect> letters,
  Rect gap,

  /// What is right begins to be there: as a word of its own, or as its letters.
  bool comes,

  /// The sign has come to the word in the gap.
  bool within,
});

/// [gap] answered [how], every 10 ms from its last touch on.
Future<List<_Moment>> _answered(
  WidgetTester tester,
  _Gap gap,
  LabAnswer how, {
  required bool writes,
  bool reduceMotion = false,
  double scale = 1,
}) async {
  final kind = _kindOf(gap, writes: writes);
  await openKind(tester, kind, reduceMotion: reduceMotion, scale: scale);
  final stage = tester.element(find.byType(RoundFrame));
  final hand = LabHand(() => stage);
  var now = 0, touched = 0;
  hand.finger.addListener(() => touched = now);
  final done = hand.answer(how);
  final all = <_Moment>[];
  for (; now < 9000 && (touched == 0 || now < touched + 2600); now += 10) {
    await tester.pump(const Duration(milliseconds: 10));
    if (_momentOf(tester, gap, now) case final moment?) all.add(moment);
  }
  await done;
  if (writes) keyboard(tester, 0);
  return [
    for (final m in all)
      if (m.ms >= touched)
        (
          ms: m.ms - touched,
          pose: m.pose,
          origin: m.origin,
          letters: m.letters,
          gap: m.gap,
          comes: m.comes,
          within: m.within,
        ),
  ];
}

/// Null: no sentence with a gap is there.
_Moment? _momentOf(WidgetTester tester, _Gap gap, int ms) {
  final slot = find.byKey(const ValueKey('slot-0'));
  if (slot.evaluate().isEmpty) return null;
  var pose = const StagePose(marks: [], lines: [], tags: []);
  var origin = Offset.zero, within = false;
  for (final e in find.byType(CustomPaint).evaluate()) {
    switch ((e.widget as CustomPaint).painter) {
      case final StagePainter painter when !painter.words:
        pose = painter.pose;
        origin = (e.renderObject! as RenderBox).localToGlobal(Offset.zero);
      case CardUnderlinePainter(:final sentence, :final t):
        final last = sentence.show.words.length - 1;
        within = sentence.show.litAt(last, t.value) > 0;
      default:
    }
  }
  final first = _place(gap);
  for (final word in gap.words) {
    if (word['at'] == first && pose.tags.any((t) => t.text == word['tag'])) {
      within = true;
    }
  }
  return (
    ms: ms,
    pose: pose,
    origin: origin,
    letters: {for (final word in _around(gap)) word: _lettersOf(tester, word)},
    gap: tester.getRect(slot),
    comes:
        find.byType(TurningWord).evaluate().isNotEmpty ||
        find
            .byWidgetPredicate(
              (w) => w is AnswerPill && w.look == CardLook.reveal,
            )
            .evaluate()
            .isNotEmpty,
    within: within,
  );
}

/// The gap's place among the sentence's words.
int _place(_Gap gap) =>
    gap.sentence.split(' ').indexWhere((word) => word.startsWith('___'));

/// The words the sign names outside the gap.
List<String> _around(_Gap gap) => [
  for (final word in gap.words)
    if (word['at'] != _place(gap)) word['word']! as String,
];

/// Where the letters of [word] are painted in the sentence. (Some of its words are
/// painted as one, those that never stand on two lines.)
Rect _lettersOf(WidgetTester tester, String word) {
  final its = RegExp('(?<!\\p{L})$word(?!\\p{L})', unicode: true);
  final box = tester.renderObject<RenderParagraph>(
    find.descendant(
      of: find.byWidgetPredicate(
        (w) => switch (w.key) {
          ValueKey<String>(:final value) => value.startsWith('word-'),
          _ => false,
        },
      ),
      matching: find.byWidgetPredicate(
        (w) => w is RichText && its.hasMatch(w.text.toPlainText()),
      ),
    ),
  );
  final at = its.firstMatch(box.text.toPlainText())!;
  final letters = box
      .getBoxesForSelection(
        TextSelection(baseOffset: at.start, extentOffset: at.end),
      )
      .map((b) => b.toRect())
      .reduce((a, b) => a.expandToInclude(b));
  return letters.shift(box.localToGlobal(Offset.zero));
}

void main() {
  /// Every mark stands on its letters, and each line ends at the gap, in this moment.
  void expectInPlace(_Moment m, _Gap gap, String what) {
    for (final mark in m.pose.marks) {
      // (Nothing can be seen of it yet: the words come to rest under it.)
      if (mark.strength < 0.3) continue;
      final at = mark.rect.shift(m.origin);
      expect(
        m.letters.values.any(
          (word) =>
              (word.left - at.left).abs() < 1 &&
              // (A full stop stands closer to an "r" than it is measured.)
              (word.right - at.right).abs() < 2.5,
        ),
        isTrue,
        reason: '$what, ${m.ms} ms: a mark at $at, its word in ${m.letters}',
      );
    }
    for (final line in m.pose.lines) {
      final way = line.path.computeMetrics().toList();
      final starts = way.first.getTangentForOffset(0)!.position.dx;
      final ends = way.last.getTangentForOffset(way.last.length)!.position.dx;
      expect(
        [starts, ends].any(
          (x) => x + m.origin.dx > m.gap.left && x + m.origin.dx < m.gap.right,
        ),
        isTrue,
        reason: '$what, ${m.ms} ms: a line from $starts to $ends',
      );
    }
  }

  int firstMs(List<_Moment> all, bool Function(_Moment) test, String what) =>
      all.firstWhere(test, orElse: () => throw TestFailure('never: $what')).ms;

  bool showsAround(_Moment m) => m.pose.marks.isNotEmpty;
  bool arrived(_Moment m) => m.pose.lines.every((line) => line.drawn >= 1);

  for (final writes in [false, true]) {
    group(writes ? 'written' : 'picked', () {
      for (final MapEntry(key: name, value: gap) in _gaps.entries) {
        testWidgets('$name: what decides shows itself first', (tester) async {
          for (final how in [LabAnswer.wrong, LabAnswer.unsure]) {
            final all = await _answered(tester, gap, how, writes: writes);
            final what = '$name, ${how.name}';
            // Every word around it has its mark (it has one more only where the rule
            // needs none of the gap's), and none comes late.
            final marks = firstMs(all, showsAround, 'a mark');
            final comes = firstMs(all, (m) => m.comes, 'what is right');
            expect(marks, lessThan(560), reason: what);
            expect(comes, greaterThanOrEqualTo(marks + 300), reason: what);
            // (Its line has come to the gap when what is right can be read there.)
            final there = all.firstWhere(
              (m) => m.ms >= comes + TurningWord.reads.inMilliseconds,
            );
            expect(there.pose.marks, hasLength(_around(gap).length));
            expect(arrived(there), isTrue, reason: what);
            if (gap.sign == 'link' || gap.sign == 'bracket') {
              expect(there.pose.lines, hasLength(1), reason: what);
              // (It grows out of the word it is told from.)
              expect(
                there.pose.lines.single.back,
                gap.words.first['at'] == _place(gap),
                reason: what,
              );
            }
            for (final m in all) {
              if (m.within) expect(m.ms, greaterThan(comes), reason: what);
              expectInPlace(m, gap, what);
            }
            expect(all.last.comes, isTrue, reason: what);
            expect(tester.takeException(), isNull);
            await tester.pumpWidget(const SizedBox());
          }
        });
      }

      testWidgets('right: the sign keeps its own order', (tester) async {
        for (final MapEntry(key: name, value: gap) in _gaps.entries) {
          final all = await _answered(
            tester,
            gap,
            LabAnswer.right,
            writes: writes,
          );
          // (Not before the word has come to its place.)
          final marks = firstMs(all, showsAround, 'a mark');
          expect(
            marks,
            greaterThanOrEqualTo(ExerciseTiming.way.inMilliseconds - 40),
            reason: name,
          );
          if (all.last.pose.lines.singleOrNull case final line?) {
            expect(line.back, isFalse, reason: name);
            final lines = firstMs(
              all,
              (m) => m.pose.lines.isNotEmpty,
              'a line',
            );
            expect(
              lines < marks,
              gap.words.first['at'] == _place(gap),
              reason: name,
            );
          }
          for (final m in all) {
            expectInPlace(m, gap, name);
          }
          await tester.pumpWidget(const SizedBox());
        }
      });

      testWidgets('a sign of nothing but the gap\'s own word waits for it', (
        tester,
      ) async {
        for (final how in [LabAnswer.wrong, LabAnswer.unsure]) {
          final all = await _answered(tester, _alone, how, writes: writes);
          final comes = firstMs(all, (m) => m.comes, 'what is right');
          expect(firstMs(all, (m) => m.within, 'its sign'), greaterThan(comes));
          // (And nothing is waited for that never comes.)
          expect(
            comes,
            lessThan(
              (ExerciseTiming.takeIn + ExerciseTiming.seesWhy).inMilliseconds +
                  40,
            ),
          );
          await tester.pumpWidget(const SizedBox());
        }
      });

      testWidgets('with less motion all of it is there at once', (
        tester,
      ) async {
        for (final MapEntry(key: name, value: gap) in _gaps.entries) {
          for (final how in [LabAnswer.wrong, LabAnswer.unsure]) {
            final all = await _answered(
              tester,
              gap,
              how,
              writes: writes,
              reduceMotion: true,
            );
            final marks = all.firstWhere(showsAround);
            expect(marks.comes, isTrue, reason: name);
            expect(arrived(marks), isTrue, reason: name);
            expect(marks.pose.marks, hasLength(_around(gap).length));
            for (final m in all) {
              expectInPlace(m, gap, name);
            }
            await tester.pumpWidget(const SizedBox());
          }
        }
      });
    });
  }

  test('all the ways a sign can be told are among them', () {
    expect(
      {for (final gap in _gaps.values) gap.sign},
      {for (final sign in RuleSign.values) sign.name},
    );
  });
}
