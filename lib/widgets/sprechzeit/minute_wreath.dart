import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../theme/theme_context.dart';
import '../spoken_language.dart';
import 'time_ring.dart';

/// The learner's minutes as fine arcs around the orb while a call spends them,
/// one a minute (2026-12-18, "deine 10 Minuten"). It takes the place and the
/// room of [TimeRing], so nothing on the page moves for it. Only in a call:
/// before one the orb is plain (the user's word, 2026-12-21).
///
/// The minutes the call may still use are bright, the current one empties
/// smoothly, a spent one turns to the faint track, clockwise from the top (as
/// [TimeRing] empties); their other minutes stay dim. Never a number.
///
/// More than [mostArcs] minutes is one continuous ring.
class MinuteWreath extends StatelessWidget {
  const MinuteWreath({
    super.key,
    required this.child,
    required this.totalSeconds,
    required this.leftSeconds,
    required this.call,
    required this.callSeconds,
  });

  final Widget child;

  /// The whole allowance (a week's): one arc per minute of it.
  final int totalSeconds;

  /// What was left of it as the call started.
  final int leftSeconds;

  /// The share of the call's time left, 1 to 0 (`LiveTutorSession.timeLeft`),
  /// and its length.
  final ValueListenable<double> call;
  final int callSeconds;

  /// How far outside the orb it runs (as [TimeRing]), and how fine it is.
  static const gap = TimeRing.gap;
  static const stroke = 2.0;

  /// The space between two arcs, in radians at the ring.
  static const space = 0.11;

  /// Above this many minutes the arcs would be too short to read.
  static const mostArcs = 20;

  /// What is shown at a call's [share] of time left: the seconds left
  /// and the seconds that are this call's, bright.
  static ({double left, double bright}) valuesFor({
    required int leftSeconds,
    required double share,
    required int callSeconds,
  }) {
    final toCome = callSeconds * share.clamp(0.0, 1.0);
    final left = math.max(0.0, leftSeconds - (callSeconds - toCome));
    return (left: left, bright: math.min(left, toCome));
  }

  @override
  Widget build(BuildContext context) {
    if (totalSeconds <= 0) return child;
    final scheme = context.colors;
    final green = context.tutorColors.success;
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
            // Read out as words, never a count (as [TimeRing] is).
            child: ValueListenableBuilder<double>(
              valueListenable: call,
              builder: (context, share, _) => Semantics(
                attributedLabel: german(
                  share < 0.15 ? 'Zeit fast um' : 'Zeit läuft',
                ),
                child: CustomPaint(
                  painter: _WreathPainter(
                    values: valuesFor(
                      leftSeconds: leftSeconds,
                      share: share,
                      callSeconds: callSeconds,
                    ),
                    totalSeconds: totalSeconds,
                    // The orb's own green: the minutes are its.
                    bright: green.withValues(alpha: 0.9),
                    kept: green.withValues(alpha: 0.3),
                    track: scheme.outlineVariant.withValues(alpha: 0.35),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _WreathPainter extends CustomPainter {
  _WreathPainter({
    required this.values,
    required this.totalSeconds,
    required this.bright,
    required this.kept,
    required this.track,
  });

  final ({double left, double bright}) values;
  final int totalSeconds;
  final Color bright, kept, track;

  @override
  void paint(Canvas canvas, Size size) {
    final r = math.min(size.width, size.height) / 2 - MinuteWreath.stroke;
    final c = size.center(Offset.zero);
    final rect = Rect.fromCircle(center: c, radius: r);
    final arcs = (totalSeconds / 60).round();
    final v = values;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = MinuteWreath.stroke;
    // Spent from the top, clockwise: what is left ends at the top.
    final spent = (totalSeconds - v.left) / 60;
    final brightTo = spent + v.bright / 60;

    if (arcs < 1 || arcs > MinuteWreath.mostArcs) {
      // One ring: the track, what is kept, and the bright part on it.
      canvas.drawCircle(c, r, paint..color = track);
      final whole = totalSeconds / 60;
      void part(double from, double to, Color color) {
        if (to <= from) return;
        final a = -math.pi / 2 + 2 * math.pi * from / whole;
        final sweep = 2 * math.pi * (to - from) / whole;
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
        canvas.drawArc(rect, from, sweep, false, paint..color = kept);
        canvas.drawArc(
          rect,
          from,
          sweep * brightShare,
          false,
          paint..color = bright,
        );
      } else {
        canvas.drawArc(rect, from, sweep, false, paint..color = color);
      }
    }
  }

  @override
  bool shouldRepaint(_WreathPainter old) =>
      old.totalSeconds != totalSeconds ||
      old.bright != bright ||
      old.kept != kept ||
      old.track != track ||
      old.values != values;
}
