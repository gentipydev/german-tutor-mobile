import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../grammar/scene.dart';
import '../../../theme/app_tokens.dart';
import '../../../theme/theme_context.dart';
import '../../exercise/exercise_flow.dart';
import 'stage_painter.dart';
import 'stage_pose.dart';

/// Where a rule's words stand in an answered sentence (2026-12-21): the
/// sentence of a gap or a build as [ExerciseFlow] lays it out, with the
/// learner's pills in its gaps, and in it the letters a sign is about.
class AnsweredSentence {
  /// Null where the sign doesn't find its words: the sentence then simply
  /// stands. [fills]: the right words for its gaps, [on]: what is still in them.
  /// [leads]: what decides shows itself before the right ones are there.
  static AnsweredSentence? maybe({
    required RuleShow show,
    required ExerciseFlow flow,
    required List<String> fills,
    List<String?>? on,
    bool leads = false,
  }) {
    try {
      return AnsweredSentence._(
        show: show,
        flow: flow,
        fills: fills,
        on: on,
        leads: leads,
      );
    } catch (e) {
      debugPrint('AnsweredSentence: no sign ($e)');
      return null;
    }
  }

  AnsweredSentence._({
    required this.show,
    required this.flow,
    required List<String> fills,
    List<String?>? on,
    required bool leads,
  }) {
    // The sentence's words as the sign counts them, letter by letter.
    final FlowLayout(:runs, read: words) = flow.layout(fills, on: on);
    final cardRuns = [
      for (final run in runs)
        if (run.card) run,
    ];
    final around = <int>[], within = <int>[];
    for (final (n, shown) in show.words.indexed) {
      final word = words[shown.at];
      slots.addAll([
        for (final letters in word)
          if (letters.run.card) cardRuns.indexOf(letters.run),
      ]);
      (word.any((letters) => letters.run.card) ? within : around).add(n);
      final whole = word.map((l) => l.text).join();
      final start = whole.indexOf(shown.bare);
      final lit = <Rect>[], cards = <Rect>[];
      Rect? box;
      var from = 0;
      for (final letters in word) {
        final to = from + letters.text.length;
        for (final r in shown.lit) {
          final a = (start + r.from).clamp(from, to) - from;
          final b = (start + r.to).clamp(from, to) - from;
          if (a >= b) continue;
          final at = flow.boxOf(letters, a, b);
          (letters.run.card ? cards : lit).add(at);
          // (A line hangs from the pill's edge, not from its letters.)
          final hangs = letters.run.card
              ? Rect.fromLTRB(
                  at.left,
                  letters.run.rect.top,
                  at.right,
                  letters.run.rect.bottom,
                )
              : at;
          box = box?.expandToInclude(hangs) ?? hangs;
        }
        from = to;
      }
      this.words.add((
        lit: lit,
        box: box!,
        line: word.first.run.line,
        marked: lit.isNotEmpty,
      ));
      // A part of a word in a card ("wohn[st]") has a thin line under it
      // there; a whole one has its card.
      if (!shown.whole && shown.bare != _litOf(shown)) underlined.addAll(cards);
    }
    if (!leads || around.isEmpty) return;
    final turns = [...around, ...within];
    _turns = [for (final n in show.words.indexed) turns.indexOf(n.$1)];
    this.leads = within.isEmpty ? 1 : show.lightsFrom(around.length);
  }

  static String _litOf(ShownWord shown) =>
      [for (final r in shown.lit) shown.bare.substring(r.from, r.to)].join();

  final RuleShow show;
  final ExerciseFlow flow;

  /// The sign's words, in its order.
  final List<SignedWord> words = [];

  /// The gaps whose cards hold any of them.
  final Set<int> slots = {};

  /// The letters that light in a card.
  final List<Rect> underlined = [];

  /// How much of the sign's time (0–1) comes before a word in a gap has its turn: 0
  /// where it waits for the right ones.
  ///
  /// What belongs into a gap can only be told from what stands around it: "am" from
  /// "Montag", "habe" from "gesagt". So after a wrong answer that lights up first,
  /// whatever the sign's own order is, and its line runs to the gap; what is in there
  /// comes last (2026-12-29: until then the word was put right first, and its reason
  /// came after it).
  double leads = 0;

  /// Whose turn each of the sign's words has; null: its own order.
  List<int>? _turns;

  /// The sign at [t] of its time (0–1): marks behind the sentence's words,
  /// lines and tags under them; its words stand [at] those places.
  StagePose poseAt(double t, {List<SignedWord>? at}) => StagePose.over(
    show,
    at ?? words,
    t,
    left: 0,
    right: flow.width,
    turns: _turns,
    by: _turns == null ? SignTiming.arrives : leads,
    back: (_turns?.first ?? 0) > 0,
  );
}

/// The sign of an answered sentence, behind its words, as far as [t] says.
///
/// Where these make room because another word takes a gap ([signed] is laid out anew
/// then), its marks and lines go along with them: over [move], on [curve].
class SentenceSign extends StatelessWidget {
  const SentenceSign(
    this.signed, {
    super.key,
    required this.t,
    this.move = Duration.zero,
    this.curve = AppMotion.settle,
  });

  final AnsweredSentence signed;
  final Animation<double> t;
  final Duration move;
  final Curve curve;

  @override
  Widget build(BuildContext context) {
    final colors = StageColors.of(context);
    final tag = context.text.labelMedium!.copyWith(height: 1.2);
    return TweenAnimationBuilder(
      tween: _GoesAlong(end: _Places(signed.words)),
      duration: move,
      curve: curve,
      builder: (context, places, _) => AnimatedBuilder(
        animation: t,
        builder: (context, _) => CustomPaint(
          painter: StagePainter(
            pose: signed.poseAt(t.value, at: places.words),
            measure: signed.flow.plain,
            colors: colors,
            tag: tag,
            words: false,
          ),
        ),
      ),
    );
  }
}

/// Where a sign's words stand: the same as another where nothing has to move.
@immutable
class _Places {
  const _Places(this.words);

  final List<SignedWord> words;

  List<Rect> get _all => [
    for (final w in words) ...[...w.lit, w.box],
  ];

  @override
  bool operator ==(Object other) =>
      other is _Places && listEquals(other._all, _all);

  @override
  int get hashCode => Object.hashAll(_all);
}

/// From where they stood to where they stand: the same letters on the same lines, for
/// no word of an exercise ever changes its line.
class _GoesAlong extends Tween<_Places> {
  _GoesAlong({super.end});

  @override
  _Places lerp(double t) => _Places([
    for (final (i, (:lit, :box, :line, :marked)) in end!.words.indexed)
      (
        lit: [
          for (final (n, at) in lit.indexed)
            Rect.lerp(begin!.words[i].lit[n], at, t)!,
        ],
        box: Rect.lerp(begin!.words[i].box, box, t)!,
        line: line,
        marked: marked,
      ),
  ]);
}

/// The letters a sign lights in the sentence's cards, on top of them: each part of a
/// word has a thin line under it.
class SignedLetters extends StatelessWidget {
  const SignedLetters(this.signed, {super.key, required this.t});

  final AnsweredSentence signed;
  final Animation<double> t;

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: signed.underlined.isEmpty
        ? null
        : CardUnderlinePainter(
            sentence: signed,
            t: t,
            color: context.colors.primary,
          ),
  );
}

/// The thin lines under them.
class CardUnderlinePainter extends CustomPainter {
  CardUnderlinePainter({
    required this.sentence,
    required this.t,
    required this.color,
  }) : super(repaint: t);

  final AnsweredSentence sentence;
  final Animation<double> t;
  final Color color;

  static const _stroke = 1.6;

  @override
  void paint(Canvas canvas, Size size) {
    final last = sentence.show.words.length - 1;
    final drawn = sentence.show.litAt(last, t.value);
    if (drawn <= 0) return;
    final paint = Paint()
      ..color = color
      ..strokeWidth = _stroke
      ..strokeCap = StrokeCap.round;
    for (final letters in sentence.underlined) {
      // (Just under the letters, above the card's edge.)
      final y = letters.bottom - letters.height * 0.1;
      canvas.drawLine(
        Offset(letters.left + _stroke / 2, y),
        Offset(
          letters.left + _stroke / 2 + (letters.width - _stroke) * drawn,
          y,
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(CardUnderlinePainter old) =>
      !identical(old.sentence, sentence) || old.color != color;
}
