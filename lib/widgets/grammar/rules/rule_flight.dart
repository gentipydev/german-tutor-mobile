import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

import '../../../theme/app_tokens.dart';
import '../../../theme/theme_context.dart';
import '../showcase/showcase_painters.dart' show ShowcaseInk;
import '../showcase/showcase_words.dart';
import '../stage/stage_painter.dart';
import '../stage/stage_timing.dart';
import 'example_line.dart';

/// When what happens as a row grows into its page (2026-12-24), a group's or a
/// rule's, and as the page becomes its row again. Every `e` is how far the page
/// has grown out of the row, eased already: 0 the row, 1 the page.
abstract final class RuleFlight {
  /// Out of the row, and back into it.
  static const opens = Duration(milliseconds: 600);
  static const closes = Duration(milliseconds: 420);

  /// How far along it is, [v] of its time: soft into place both ways.
  static double eased(double v, {required bool closing}) => closing
      ? 1 - AppMotion.settle.transform((1 - v).clamp(0.0, 1.0))
      : AppMotion.settle.transform(v.clamp(0.0, 1.0));

  /// How much of the page behind is covered.
  static double dims(double e) => 0.6 * e;

  /// How much of the new page is still covered: it comes in once it is nearly
  /// as large as it gets. With [words] on their way it waits until they are
  /// nearly there: a line of the stage would run through them.
  static double covers(double e, {required bool words}) =>
      1 - StageTiming.smooth(words ? (e - 0.88) / 0.11 : (e - 0.55) / 0.4);

  /// How solid the page is that lies over the row: as it leaves, what stands in
  /// the row goes; as it comes back, that is there again before it has arrived.
  static double solid(double e) => StageTiming.smooth(e / 0.14);

  /// How far a word has the look it has in the sentence.
  static double turned(double e) => StageTiming.smooth(e / 0.5);
}

/// A page that grows out of a row of the page behind it, and goes back into it
/// (2026-12-24). At rest it is only its [child].
///
/// Everything is asked for as it is drawn: where the row is now, and where this
/// box is on the screen.
class GrownPage extends StatelessWidget {
  const GrownPage({
    super.key,
    required this.flight,
    required this.moving,
    required this.closing,
    required this.from,
    required this.at,
    required this.child,
    this.front,
  });

  /// In its own time; [closing] turns the way it is eased.
  final Animation<double> flight;
  final bool moving, closing;

  /// The row, from this box's top left corner; null: it can't be found.
  final Rect? Function() from;

  /// Where this box's top left corner is on the screen.
  final Offset Function() at;
  final Widget child;

  /// What flies over all of it while it moves; it catches no touch.
  final CustomPainter? front;

  /// A row's corners.
  static const radius = 16.0;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: flight,
    child: child,
    builder: (context, child) {
      final e = moving ? RuleFlight.eased(flight.value, closing: closing) : 1.0;
      // (At rest nothing asks where it is: it may not be laid out yet.)
      final at = moving ? this.at() : Offset.zero;
      final solid = moving ? RuleFlight.solid(e) : 1.0;
      return Stack(
        fit: StackFit.expand,
        children: [
          // The page behind steps back.
          if (moving)
            IgnorePointer(
              child: WashCover(strength: RuleFlight.dims(e), at: at),
            ),
          ClipRRect(
            key: const ValueKey('grown'),
            clipper: GrowingClip(
              from: moving ? from() : null,
              e: e,
              radius: radius,
            ),
            clipBehavior: moving ? Clip.antiAlias : Clip.none,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (moving) WashCover(strength: solid, at: at),
                Opacity(
                  key: const ValueKey('page'),
                  opacity: solid < 1 ? 0 : 1,
                  child: child,
                ),
                if (moving && solid >= 1)
                  IgnorePointer(
                    child: WashCover(
                      strength: RuleFlight.covers(e, words: front != null),
                      at: at,
                    ),
                  ),
              ],
            ),
          ),
          if (front case final front? when moving)
            IgnorePointer(
              child: RepaintBoundary(
                child: CustomPaint(size: Size.infinite, painter: front),
              ),
            ),
        ],
      );
    },
  );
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

/// The box a page has grown to, from the row it came out of.
class GrowingClip extends CustomClipper<RRect> {
  const GrowingClip({
    required this.from,
    required this.e,
    required this.radius,
  });

  /// The row, from this box's top left corner; null: all of the box.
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

/// The words of a rule's example on their way into the sentence of its stage,
/// or back (2026-12-24): each flies from where it stands in the row to where it
/// stands there, grows to that size, and takes that look on the way.
///
/// Everything is asked for as it is drawn: a phone that is turned in the middle
/// of it doesn't send a word to where something was.
class RuleFlightPainter extends CustomPainter {
  RuleFlightPainter({
    required this.example,
    required this.sentence,
    required this.ink,
    required this.stage,
    required this.e,
    required Listenable repaint,
  }) : super(repaint: repaint);

  /// The example as its row sets it, its place from this painter's top left
  /// corner; null: the row can't be found.
  final ({ExampleLine line, Offset at})? Function() example;

  /// The sentence's words, their place from this painter's top left corner;
  /// null: there is no sentence to fly to.
  final ({ShowcaseWords words, Offset at})? Function() sentence;
  final ExampleInk ink;
  final StageColors stage;

  /// How far the page has grown out of the row.
  final double Function() e;

  /// Where word [place] is at [e], and how large; null: it doesn't fly.
  ({Offset at, double size})? where(int place, double e) {
    final from = example(), to = sentence();
    final standing = to?.words.words[place];
    if (from == null || to == null || standing == null) return null;
    return (
      at: Offset.lerp(
        from.at + from.line.words[place].at,
        to.at + standing.box.topLeft,
        e,
      )!,
      size: lerpDouble(from.line.letters, to.words.size, e)!,
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    final e = this.e(), from = example(), to = sentence();
    if (from == null || to == null) return;
    final turned = RuleFlight.turned(e);
    for (final (place, word) in from.line.words.indexed) {
      final now = where(place, e);
      if (now == null) continue;
      // The row's look goes, the sentence's comes, both where the word is.
      from.line.paint(
        canvas,
        word,
        now.at,
        ink,
        scale: now.size / from.line.letters,
        opacity: 1 - turned,
      );
      final standing = to.words.words[place]!;
      canvas
        ..save()
        ..translate(now.at.dx, now.at.dy)
        ..scale(now.size / to.words.size)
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
          stage,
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
          stage,
        );
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(RuleFlightPainter old) => true;
}
