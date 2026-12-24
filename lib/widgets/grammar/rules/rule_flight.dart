import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

import '../../../grammar/rule_groups.dart';
import '../../../theme/app_tokens.dart';
import '../../../theme/theme_context.dart';
import '../showcase/showcase_painters.dart' show ShowcaseInk;
import '../showcase/showcase_words.dart';
import '../stage/stage_painter.dart';
import '../stage/stage_timing.dart';
import 'glimpse_line.dart';

/// When what happens as a tile becomes its rule (2026-12-24), and as the rule
/// becomes its tile again. Every `e` is how far the page has grown out of the
/// tile, eased already: 0 the tile, 1 the page.
abstract final class RuleFlight {
  /// Out of the tile, and back into it.
  static const opens = Duration(milliseconds: 600);
  static const closes = Duration(milliseconds: 420);

  /// How far along it is, [v] of its time: soft into place both ways.
  static double eased(double v, {required bool closing}) => closing
      ? 1 - AppMotion.settle.transform((1 - v).clamp(0.0, 1.0))
      : AppMotion.settle.transform(v.clamp(0.0, 1.0));

  /// How much of the list behind is covered.
  static double dims(double e) => 0.6 * e;

  /// How much of the rule's page is still covered: the rest of it comes in
  /// around the words once they are nearly there.
  static double covers(double e) => 1 - StageTiming.smooth((e - 0.55) / 0.4);

  /// How solid the page is that lies over the tile: as it leaves, the tile's
  /// title and marks go; as it comes back, they are there again before it has
  /// arrived.
  static double solid(double e) => StageTiming.smooth(e / 0.14);

  /// How far a word has the look it has in the sentence.
  static double turned(double e) => StageTiming.smooth(e / 0.5);

  /// How much is left of a word that has no place in the sentence.
  static double stays(double e) => 1 - StageTiming.smooth(e / 0.3);
}

/// The page's own background (`AmbientWash`), [strength] of it, drawn where
/// the page has it: what covers something on the page while another thing
/// comes over it, without an opacity layer.
class WashCover extends StatelessWidget {
  const WashCover({super.key, required this.strength, required this.at});

  final double strength;

  /// Where this box's top left corner is on the screen.
  final Offset at;

  @override
  Widget build(BuildContext context) {
    final colors = context.tutorColors;
    return CustomPaint(
      painter: _WashPainter(
        top: colors.ambientWashTop,
        bottom: colors.ambientWashBottom,
        strength: strength,
        at: at,
        screen: MediaQuery.sizeOf(context),
      ),
      child: const SizedBox.expand(),
    );
  }
}

class _WashPainter extends CustomPainter {
  const _WashPainter({
    required this.top,
    required this.bottom,
    required this.strength,
    required this.at,
    required this.screen,
  });

  final Color top, bottom;
  final double strength;
  final Offset at;
  final Size screen;

  @override
  void paint(Canvas canvas, Size size) {
    if (strength <= 0) return;
    Color of(Color c) => c.withValues(alpha: c.a * strength.clamp(0.0, 1.0));
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [of(top), of(bottom)],
        ).createShader((Offset.zero - at) & screen),
    );
  }

  @override
  bool shouldRepaint(_WashPainter old) =>
      old.strength != strength ||
      old.at != at ||
      old.top != top ||
      old.bottom != bottom ||
      old.screen != screen;
}

/// The box a rule's page has grown to, from the tile it came out of.
class GrowingClip extends CustomClipper<RRect> {
  const GrowingClip({
    required this.from,
    required this.e,
    required this.radius,
  });

  /// The tile, from this box's top left corner; null: all of the box.
  final Rect? from;
  final double e, radius;

  @override
  RRect getClip(Size size) {
    final all = Offset.zero & size;
    final from = this.from;
    if (from == null || e >= 1) {
      return RRect.fromRectAndRadius(all, Radius.zero);
    }
    return RRect.fromRectAndRadius(
      Rect.lerp(from, all, e)!,
      Radius.circular(lerpDouble(radius, 0, e)!),
    );
  }

  @override
  bool shouldReclip(GrowingClip old) =>
      old.from != from || old.e != e || old.radius != radius;
}

/// A tile's words on their way into the sentence of their rule, or back
/// (2026-12-24): each flies from where it stands on the tile to where it
/// stands in the sentence, grows to the sentence's size, and takes the
/// sentence's look on the way. A word that has no place in that sentence (a
/// second state's, or what stands between two words) goes where it is.
///
/// Everything is asked for as it is drawn: where the tile is now, and where
/// the sentence is now. A phone that is turned in the middle of it doesn't
/// send a word to where something was.
class RuleFlightPainter extends CustomPainter {
  RuleFlightPainter({
    required this.glimpse,
    required this.tile,
    required this.tileAt,
    required this.sentence,
    required this.ink,
    required this.e,
    required Listenable repaint,
  }) : super(repaint: repaint);

  final RuleGlimpse glimpse;

  /// The words as the tile sets them.
  final GlimpseLine tile;

  /// Where the tile's words begin, from this painter's top left corner; null:
  /// the tile can't be found.
  final Offset? Function() tileAt;

  /// The sentence's words, their place from this painter's top left corner;
  /// null: there is no sentence to fly to.
  final ({ShowcaseWords words, Offset at})? Function() sentence;
  final GlimpseInk ink;

  /// How far the page has grown out of the tile.
  final double Function() e;

  /// Where piece [j] of the tile's words is at [e], and how large; null: it
  /// doesn't fly.
  ({Offset at, double size})? where(int j, double e) {
    final from = tileAt(), to = sentence();
    final piece = tile.pieces[j], word = piece.word;
    if (from == null || to == null || word == null) return null;
    if (word.state != glimpse.state) return null;
    final standing = to.words.words[word.place];
    if (standing == null) return null;
    return (
      at: Offset.lerp(from + piece.at, to.at + standing.box.topLeft, e)!,
      size: lerpDouble(tile.size, to.words.size, e)!,
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    final e = this.e();
    final from = tileAt();
    if (from == null) return;
    final to = sentence();
    final turned = RuleFlight.turned(e);
    for (final (j, piece) in tile.pieces.indexed) {
      final now = where(j, e);
      if (now == null || to == null) {
        ink.paint(
          canvas,
          tile,
          piece,
          from + piece.at,
          opacity: RuleFlight.stays(e),
        );
        continue;
      }
      // The tile's look goes, the sentence's comes, both where the word is.
      ink.paint(
        canvas,
        tile,
        piece,
        now.at,
        scale: now.size / tile.size,
        opacity: 1 - turned,
      );
      final standing = to.words.words[piece.word!.place]!;
      final scale = now.size / to.words.size;
      canvas
        ..save()
        ..translate(now.at.dx, now.at.dy)
        ..scale(scale)
        ..translate(-standing.box.left, -standing.box.top);
      for (final mark in standing.marks) {
        StagePainter.paintMark(
          canvas,
          (
            rect: mark.rect,
            strength: mark.strength * turned,
            article: mark.article,
            before: mark.before,
            turn: mark.turn,
          ),
          ink.stage,
          reach: ShowcaseInk.reach,
          radius: ShowcaseInk.markRadius,
        );
      }
      for (final run in standing.letters) {
        StagePainter.paintLetters(
          canvas,
          (
            word: run.word,
            text: run.text,
            at: run.at,
            opacity: run.opacity * turned,
            lit: run.lit,
            article: run.article,
          ),
          to.words.measure,
          ink.stage,
        );
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(RuleFlightPainter old) => true;
}
