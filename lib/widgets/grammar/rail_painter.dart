import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

import '../../grammar/loose_word.dart';
import '../../grammar/scene.dart';
import '../../theme/app_tokens.dart';
import '../exercise/exercise_metrics.dart';
import '../exercise/exercise_parts.dart' show EmptyPlace;
import '../exercise/in_hand.dart';
import 'stage/stage_change.dart';
import 'stage/stage_layout.dart';
import 'stage/stage_painter.dart';
import 'stage/stage_pose.dart';
import 'stage/stage_timing.dart';
import 'word_rail.dart';

/// How the words of a sentence with a loose one are drawn, on the paper and on
/// that one's pill.
@immutable
class RailInk {
  const RailInk(this.measure, this.colors);

  final StageMeasure measure;
  final StageColors colors;

  void word(Canvas canvas, String text, Offset at, {double seen = 1}) =>
      StagePainter.paintLetters(
        canvas,
        (word: '', text: text, at: at, opacity: seen, lit: 0, article: null),
        measure,
        colors,
      );

  /// [a] as it is written another way, [b]: with a capital letter, or without a
  /// full stop; [t] of the way.
  void turning(Canvas canvas, String a, String b, Offset at, double t) {
    if (a == b || t >= 1) return word(canvas, b, at);
    if (t <= 0) return word(canvas, a, at);
    var same = 1;
    while (same < a.length && same < b.length && a[same] == b[same]) {
      same++;
    }
    void both(String gone, String come, double from, double to) {
      word(canvas, gone, at + Offset(from, 0), seen: 1 - t);
      word(canvas, come, at + Offset(to, 0), seen: t);
    }

    if (a[0] == b[0]) {
      word(canvas, a[0], at);
    } else {
      both(a[0], b[0], 0, 0);
    }
    final stays = lerpDouble(measure.before(a, 1), measure.before(b, 1), t)!;
    word(canvas, a.substring(1, same), at + Offset(stays, 0));
    both(
      a.substring(same),
      b.substring(same),
      measure.before(a, same),
      measure.before(b, same),
    );
  }

  /// A word that opens the sentence, [t] of the way.
  void heading(Canvas canvas, String word, Offset at, double t) =>
      turning(canvas, word, LooseWord.opening(word), at, t);

  /// The loose [word] in the middle of [rect].
  void loose(Canvas canvas, String word, Rect rect, double heads) => heading(
    canvas,
    word,
    rect.center -
        Offset(
          lerpDouble(
                measure.width(word),
                measure.width(LooseWord.opening(word)),
                heads,
              )! /
              2,
          measure.height / 2,
        ),
    heads,
  );
}

/// The letters of the loose word on its pill, as large as that has them by now:
/// the first one turns into a capital letter as [heads] runs to 1.
class LooseLetters extends StatelessWidget {
  const LooseLetters(
    this.word, {
    super.key,
    required this.heads,
    required this.ink,
  });

  final String word;
  final Animation<double> heads;
  final Color ink;

  @override
  Widget build(BuildContext context) {
    final measure = StageMeasure(
      style: DefaultTextStyle.of(context).style,
      scaler: MediaQuery.textScalerOf(context),
    );
    return CustomPaint(
      size: Size(measure.width(LooseWord.opening(word)), measure.height),
      painter: _LoosePainter(
        word,
        heads,
        RailInk(measure, StageColors.of(context).withInk(ink)),
      ),
    );
  }
}

class _LoosePainter extends CustomPainter {
  _LoosePainter(this.word, this.heads, this.ink) : super(repaint: heads);

  final String word;
  final Animation<double> heads;
  final RailInk ink;

  @override
  void paint(Canvas canvas, Size size) =>
      ink.loose(canvas, word, Offset.zero & size, heads.value);

  @override
  bool shouldRepaint(_LoosePainter old) =>
      old.word != word ||
      old.ink.colors != ink.colors ||
      old.ink.measure.style != ink.measure.style ||
      old.ink.measure.scaler != ink.measure.scaler;
}

/// The sentence on its rail: the old one, and what becomes of it; the others as
/// they make room; and the loose word, once it is one of them.
class RailPainter extends CustomPainter {
  RailPainter({
    required this.rail,
    required this.row,
    required this.comes,
    required this.drops,
    required this.heads,
    required this.loose,
    required this.tile,
    required this.place,
    required this.at,
    required this.sign,
    required this.ruled,
    required this.ink,
  }) : super(
         repaint: Listenable.merge([
           row,
           comes,
           drops,
           heads,
           sign,
           ?tile?.moves,
         ]),
       );

  final WordRail rail;
  final SprungRow row;
  final Animation<double> comes, drops, heads, sign;

  /// False: the old sentence stands there.
  final bool loose;

  /// The loose word as one of the sentence's, [at] from there; null: it is on its
  /// pill still, over the paper. Its [place], or the one that is open for it.
  final TileBody? tile;
  final int? place;
  final Offset at;

  /// The sign is there, or on its way.
  final bool ruled;
  final RailInk ink;

  LooseWord get ask => rail.ask;

  @override
  void paint(Canvas canvas, Size size) {
    final lefts = row.at;
    _rails(canvas, lefts);
    // (The word may have its seat before the new one is all the way down.)
    void words(PlacedFrame frame) => ask.before != null && drops.value < 1
        ? _old(canvas, lefts)
        : _words(canvas, frame.words);
    final tile = this.tile;
    if (tile == null) return words(rail.frame(lefts));
    final bare = Rect.fromCenter(
      center: tile.at + at,
      width: rail.bareAt(place!),
      height: rail.measure.height,
    );
    final frame = rail.frame(
      lefts,
      place: place,
      bare: bare,
      show: ruled ? ask.show : null,
    );
    final its = RailInk(rail.bold, ink.colors);
    if (!ruled) {
      words(frame);
      return its.loose(canvas, ask.word, bare, heads.value);
    }
    final pose = StageChange(null, frame, rail.measure).poseAt(sign.value);
    bool isLoose(PosedLetters run) => run.word == WordRail.loose;
    StagePainter(
      pose: StagePose(
        marks: pose.marks,
        lines: pose.lines,
        letters: [
          for (final run in pose.letters)
            if (!isLoose(run)) run,
        ],
        tags: [
          for (final t in pose.tags)
            (
              text: t.text,
              at: t.at + const Offset(0, WordRail.rail + WordRail.tag - 2),
              opacity: t.opacity,
            ),
        ],
      ),
      measure: rail.measure,
      colors: ink.colors,
      tag: rail.tags,
    ).paint(canvas, size);
    for (final run in pose.letters.where(isLoose)) {
      StagePainter.paintLetters(canvas, run, rail.bold, ink.colors);
    }
  }

  /// The words, but the loose one.
  void _words(Canvas canvas, Iterable<PlacedWord> words) {
    for (final word in words) {
      if (word.id == WordRail.loose) continue;
      word.id == WordRail.idOf(0)
          ? ink.heading(
              canvas,
              ask.others.first,
              word.rect.topLeft,
              1 - heads.value,
            )
          : ink.word(canvas, word.text, word.rect.topLeft);
    }
  }

  /// Under the loose word's clause, on each of its lines. Where the rule draws a
  /// bracket there, that takes its place.
  void _rails(Canvas canvas, List<double> lefts) {
    final gives = ask.show?.sign == RuleSign.bracket
        ? 1 - StageTiming.smooth(sign.value * 3)
        : 1.0;
    final seen = AppMotion.settle.transform(comes.value) * gives;
    if (seen <= 0) return;
    final paint = Paint()
      ..strokeWidth = Hairline.state
      ..color = ink.colors.line.withValues(alpha: EmptyPlace.edge * seen);
    final measure = rail.measure, n = ask.others.length;
    for (final line in {for (final spot in rail.spots) spot.line}) {
      final starts =
          rail.lineOf(ask.from) == line &&
          ask.from > 0 &&
          rail.lineOf(ask.from - 1) == line;
      final ends = ask.to < n && rail.lineOf(ask.to) == line;
      final y = rail.railOf(line);
      canvas.drawLine(
        Offset(
          starts
              ? lefts[ask.from - 1] +
                    measure.width(rail.otherAt(ask.from - 1, place)) +
                    measure.space
              : 0,
          y,
        ),
        Offset(ends ? lefts[ask.to] - measure.space : rail.width, y),
        paint,
      );
    }
  }

  /// The old sentence, and the new word as it drops into it.
  void _old(Canvas canvas, List<double> lefts) {
    final was = rail.was!, added = ask.before!.added;
    final ms = drops.value * ExerciseTiming.way.inMilliseconds;
    final turned = StageTiming.smooth(ms / 200);
    final down = AppMotion.settle.transform(drops.value);
    final stood = {for (final w in was.words) ?w.other: w.text};
    for (var i = 0; i < ask.others.length; i++) {
      final at = Offset(lefts[i], rail.topOf(rail.lineOf(i)));
      final text = rail.otherAt(i, null), before = stood[i];
      if (i != added) {
        ink.turning(canvas, before!, text, at, turned);
        continue;
      }
      if (before != null) {
        ink.word(canvas, before, at, seen: 1 - StageTiming.smooth(ms / 150));
      }
      if (drops.value > 0) {
        ink.word(
          canvas,
          text,
          at - Offset(0, rail.measure.scaler.scale(_high) * (1 - down)),
          seen: down,
        );
      }
    }
    if (ask.mark.isNotEmpty) {
      ink.word(
        canvas,
        ask.mark,
        Offset(lefts.last, rail.topOf(rail.lineOf(ask.to - 1))),
        seen: was.mark == null ? turned : 1,
      );
    }
    if (loose) return;
    for (final word in was.words) {
      if (word.other != null) continue;
      ink.word(canvas, word.text, Offset(word.left, rail.topOf(word.line)));
    }
  }

  /// From so high the new word drops.
  static const _high = 34.0;

  @override
  bool shouldRepaint(RailPainter old) =>
      !identical(old.rail, rail) ||
      old.loose != loose ||
      !identical(old.tile, tile) ||
      old.place != place ||
      old.at != at ||
      old.ruled != ruled ||
      old.ink.colors != ink.colors;
}
