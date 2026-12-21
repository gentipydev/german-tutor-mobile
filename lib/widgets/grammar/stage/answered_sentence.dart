import 'package:flutter/material.dart';

import '../../../grammar/scene.dart';
import '../../placement/answer_card.dart';
import '../../placement/placement_metrics.dart';
import '../../placement/sentence_flow.dart';
import 'stage_layout.dart';
import 'stage_pose.dart';

/// Where a rule's words stand in an answered sentence (2026-12-21): the
/// sentence of a gap or a build as [SentenceFlow] lays it out, with the
/// cards in its slots, and in it the letters a sign is about.
class AnsweredSentence {
  /// Null where the sign doesn't find its words: the sentence then simply
  /// stands.
  static AnsweredSentence? maybe({
    required RuleShow show,
    required SentenceFlow flow,
    required SentenceLayout laid,
    required List<String> fills,
    required TextTheme text,
  }) {
    try {
      return AnsweredSentence._(
        show: show,
        flow: flow,
        laid: laid,
        fills: fills,
        text: text,
      );
    } catch (e) {
      debugPrint('AnsweredSentence: no sign ($e)');
      return null;
    }
  }

  AnsweredSentence._({
    required this.show,
    required SentenceFlow flow,
    required SentenceLayout laid,
    required List<String> fills,
    required TextTheme text,
  }) : plain = StageMeasure(
         style: PlacementMetrics.sentenceStyle(text),
         scaler: flow.scaler,
       ),
       _card = StageMeasure(
         style: PlacementMetrics.wordStyle(text),
         scaler: flow.scaler,
       ),
       right = laid.size.width - PlacementMetrics.sentencePadding.right {
    // The sentence's words as the sign counts them, letter by letter: a card
    // can hold several, and one can be a card and what is written after it.
    final words = <List<_Letters>>[];
    for (final run in flow.runs(laid, fills)) {
      var open = run.glued;
      for (final m in RegExp(r'\s+|\S+').allMatches(run.text)) {
        if (m.group(0)!.trim().isEmpty) {
          open = false;
          continue;
        }
        final letters = _Letters(run, m.start, m.end);
        if (open && words.isNotEmpty) {
          words.last.add(letters);
        } else {
          words.add([letters]);
        }
        open = true;
      }
    }
    for (final shown in show.words) {
      final word = words[shown.at];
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
          final at = _rectOf(letters, a, b);
          (letters.run.card ? cards : lit).add(at);
          // (A line hangs from the card's edge, not from its letters.)
          final hangs = letters.run.card
              ? Rect.fromLTRB(
                  at.left,
                  letters.run.rect.top + PlacementCard.seatedInset / 2,
                  at.right,
                  letters.run.rect.bottom - PlacementCard.seatedInset / 2,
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
  }

  static String _litOf(ShownWord shown) =>
      [for (final r in shown.lit) shown.bare.substring(r.from, r.to)].join();

  final RuleShow show;

  /// How the sentence's own words are measured.
  final StageMeasure plain;
  final StageMeasure _card;

  /// The sign's words, in its order.
  final List<SignedWord> words = [];

  /// The letters that light in a card.
  final List<Rect> underlined = [];

  /// Where the sentence's lines end.
  final double right;

  Rect _rectOf(_Letters letters, int from, int to) {
    final run = letters.run;
    final measure = run.card ? _card : plain;
    // A card's word stands in its middle; the sentence's own where it is.
    final left = run.card
        ? run.rect.center.dx - measure.width(run.text) / 2
        : run.rect.left;
    final middle = run.rect.center.dy, half = measure.height / 2;
    return Rect.fromLTRB(
      left + measure.before(run.text, letters.from + from),
      middle - half,
      left + measure.before(run.text, letters.from + to),
      middle + half,
    );
  }

  /// The sign at [t] of its time (0–1): marks behind the sentence's words,
  /// lines and tags under them.
  StagePose poseAt(double t) => StagePose.over(
    show,
    words,
    t,
    left: PlacementMetrics.sentencePadding.left,
    right: right,
  );
}

class _Letters {
  const _Letters(this.run, this.from, this.to);

  final FlowRun run;
  final int from, to;

  String get text => run.text.substring(from, to);
}

/// The thin lines under the letters a sign lights in the sentence's cards,
/// drawn on top of them.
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
