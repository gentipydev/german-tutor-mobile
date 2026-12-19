import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../theme/theme_context.dart';
import '../spoken_language.dart';
import 'time_ring.dart';

/// The day's minutes as fine arcs around the orb, one a minute
/// (2026-12-18, "deine 10 Minuten"): the offer and the button are one
/// thing. It takes the place and the room of the call's [TimeRing], so
/// nothing on the page moves for it.
///
/// - **Before a call:** what is left of the day is lit, still (the orb's own
///   breath is the invitation). A Sprechzeit on offer lights the minutes it
///   will use brighter than the rest ([reservedSeconds]).
/// - **During one:** the minutes the call may still use are bright, the
///   current one empties smoothly, a spent one turns to the faint track,
///   clockwise from the top (as [TimeRing] empties); the day's other minutes
///   stay dim. Never a number.
/// - **Used up:** only the track.
/// - **Coming in** ([lit], 0 → 1): the arcs light one after another,
///   clockwise from the top (the first visit, and a new day).
///
/// A day of more than [mostArcs] minutes is one continuous ring.
class MinuteWreath extends StatelessWidget {
  const MinuteWreath({
    super.key,
    required this.child,
    required this.daySeconds,
    required this.leftSeconds,
    this.reservedSeconds,
    this.call,
    this.callSeconds,
    this.lit = kAlwaysCompleteAnimation,
  });

  final Widget child;

  /// The day's whole allowance: one arc per minute of it.
  final int daySeconds;

  /// What is left of the day: now, before a call; at its start, during one.
  final int leftSeconds;

  /// Before a call: what a tap's call will use (a Sprechzeit), lit brighter;
  /// null: all of what is left.
  final int? reservedSeconds;

  /// While a call runs: the share of its time left, 1 to 0
  /// (`LiveTutorSession.timeLeft`), and its length; null: none runs.
  final ValueListenable<double>? call;
  final int? callSeconds;

  /// The arcs lighting up one after another (0 → 1); complete: all lit.
  final Animation<double> lit;

  /// How far outside the orb it runs (as [TimeRing]), and how fine it is.
  static const gap = TimeRing.gap;
  static const stroke = 2.0;

  /// The space between two arcs, in radians at the ring.
  static const space = 0.11;

  /// Above this many minutes the arcs would be too short to read.
  static const mostArcs = 20;

  /// What is shown for a call's share [left] (or before one): the day's
  /// seconds left and the seconds that are this call's, bright.
  static ({double left, double bright}) valuesFor({
    required int leftSeconds,
    int? reservedSeconds,
    double? share,
    int? callSeconds,
  }) {
    if (share != null && callSeconds != null && callSeconds > 0) {
      final used = callSeconds * (1 - share.clamp(0.0, 1.0));
      final left = math.max(0.0, leftSeconds - used);
      return (
        left: left,
        bright: math.min(left, callSeconds * share.clamp(0.0, 1.0)),
      );
    }
    final left = math.max(0, leftSeconds).toDouble();
    return (
      left: left,
      bright: reservedSeconds == null
          ? left
          : math.min(left, reservedSeconds.toDouble()),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (daySeconds <= 0) return child;
    final scheme = context.colors;
    final green = context.tutorColors.success;
    final call = this.call;
    final repaint = Listenable.merge([lit, ?call]);
    return Stack(
      alignment: Alignment.center,
      clipBehavior: Clip.none,
      children: [
        child,
        Positioned.fill(
          left: -gap,
          top: -gap,
          right: -gap,
          bottom: -gap,
          child: IgnorePointer(
            child: call == null
                ? _paint(scheme, green, null, repaint)
                : ValueListenableBuilder<double>(
                    valueListenable: call,
                    // Read out as words during a call, never a count (as
                    // the call's ring is).
                    builder: (context, value, _) => Semantics(
                      attributedLabel: german(
                        value < 0.15 ? 'Zeit fast um' : 'Zeit läuft',
                      ),
                      child: _paint(scheme, green, value, repaint),
                    ),
                  ),
          ),
        ),
      ],
    );
  }

  Widget _paint(
    ColorScheme scheme,
    Color green,
    double? share,
    Listenable repaint,
  ) =>
      CustomPaint(
        painter: _WreathPainter(
          values: () => valuesFor(
            leftSeconds: leftSeconds,
            reservedSeconds: reservedSeconds,
            share: call?.value ?? share,
            callSeconds: callSeconds,
          ),
          daySeconds: daySeconds,
          lit: lit,
          // The orb's own green: the minutes are its.
          bright: green.withValues(alpha: 0.9),
          kept: green.withValues(alpha: 0.3),
          track: scheme.outlineVariant.withValues(alpha: 0.35),
          repaint: repaint,
        ),
      );
}

class _WreathPainter extends CustomPainter {
  _WreathPainter({
    required this.values,
    required this.daySeconds,
    required this.lit,
    required this.bright,
    required this.kept,
    required this.track,
    required Listenable repaint,
  }) : super(repaint: repaint);

  final ({double left, double bright}) Function() values;
  final int daySeconds;
  final Animation<double> lit;
  final Color bright, kept, track;

  @override
  void paint(Canvas canvas, Size size) {
    final r = math.min(size.width, size.height) / 2 - MinuteWreath.stroke;
    final c = size.center(Offset.zero);
    final rect = Rect.fromCircle(center: c, radius: r);
    final arcs = (daySeconds / 60).round();
    final v = values();
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = MinuteWreath.stroke;
    // Spent from the top, clockwise: what is left ends at the top.
    final spent = (daySeconds - v.left) / 60;
    final brightTo = spent + v.bright / 60;
    final shown = lit.value * (arcs <= MinuteWreath.mostArcs ? arcs : 1);

    if (arcs < 1 || arcs > MinuteWreath.mostArcs) {
      // One ring: the track, what is kept, and the bright part on it.
      canvas.drawCircle(c, r, paint..color = track);
      final whole = daySeconds / 60;
      void part(double from, double to, Color color) {
        if (to <= from) return;
        final a = -math.pi / 2 + 2 * math.pi * from / whole;
        final sweep = 2 * math.pi * (to - from) / whole * shown.clamp(0, 1);
        canvas.drawArc(rect, a, sweep, false, paint..color = color);
      }

      part(spent, whole, kept);
      part(spent, brightTo, bright);
      return;
    }

    final step = 2 * math.pi / arcs;
    // Rounded caps reach past an arc's ends: leave room for them.
    final capAngle = MinuteWreath.stroke / r;
    final room = math.max(0.0, step - MinuteWreath.space - capAngle);
    for (var i = 0; i < arcs; i++) {
      final start = -math.pi / 2 + i * step + (step - room) / 2;
      // The track always, under everything.
      canvas.drawArc(rect, start, room, false, paint..color = track);
      // Coming in: this arc lights as the light gets to it.
      final on = (shown - i).clamp(0.0, 1.0);
      if (on <= 0) continue;
      // What of this minute is spent (from its start, clockwise).
      final gone = (spent - i).clamp(0.0, 1.0);
      if (gone >= 1) continue;
      final from = start + room * gone;
      final sweep = room * (1 - gone);
      final isBright = i + gone < brightTo - 1e-6;
      final color = isBright ? bright : kept;
      // A bright minute that is only partly this call's: bright as far as
      // the call goes, kept after it.
      final brightShare = isBright
          ? ((brightTo - (i + gone)) / (1 - gone)).clamp(0.0, 1.0)
          : 0.0;
      if (isBright && brightShare < 1) {
        canvas.drawArc(
          rect,
          from,
          sweep,
          false,
          paint..color = kept.withValues(alpha: kept.a * on),
        );
        canvas.drawArc(
          rect,
          from,
          sweep * brightShare,
          false,
          paint..color = bright.withValues(alpha: bright.a * on),
        );
      } else {
        canvas.drawArc(
          rect,
          from,
          sweep,
          false,
          paint..color = color.withValues(alpha: color.a * on),
        );
      }
    }
  }

  @override
  bool shouldRepaint(_WreathPainter old) =>
      old.daySeconds != daySeconds ||
      old.lit != lit ||
      old.bright != bright ||
      old.kept != kept ||
      old.track != track ||
      old.values() != values();
}
