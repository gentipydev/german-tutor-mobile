import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../course/today.dart';
import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../answer_chip.dart';
import '../notebook/notebook_parts.dart';
import '../spoken_language.dart';
import 'hub_card.dart';
import 'hub_drawings.dart';
import 'hub_entries.dart';

/// Heute (the course): the menu's first card, across the page, with today's
/// plan: what comes first, and quietly under it what else there is. The
/// daily goal is a fine ring around its drawing; the days in a row stand
/// small beside its name, once there are two. Nothing is said of a day
/// missed.
///
/// A tap anywhere on it opens the first thing, a tap on another line that
/// one ([onItem]).
class TodayCard extends StatefulWidget {
  const TodayCard({
    super.key,
    required this.view,
    required this.help,
    required this.onItem,
    this.drawn = kAlwaysCompleteAnimation,
    this.showWords = true,
  });

  final TodayView view;

  /// English under the German (A0–A1).
  final bool help;

  /// What was tapped; null while no plan is known (the Themen page then).
  final ValueChanged<TodayItem?> onItem;
  final Animation<double> drawn;

  /// Its words show (not while it grows into a page).
  final bool showWords;

  static const ringSize = 52.0;

  @override
  State<TodayCard> createState() => _TodayCardState();
}

class _TodayCardState extends State<TodayCard> {
  bool _down = false;

  void _press(bool down) {
    if (_down != down) setState(() => _down = down);
  }

  void _open(TodayItem? item) {
    HapticFeedback.selectionClick();
    widget.onItem(item);
  }

  @override
  Widget build(BuildContext context) {
    final plan = widget.view.plan;
    final progress = widget.view.progress;
    final glass = AnswerChip.colorsFor(selected: false, scheme: context.colors);
    final streak = progress.streakLine;
    final first = plan.line;
    return Listener(
      onPointerDown: (_) => _press(true),
      onPointerUp: (_) => _press(false),
      onPointerCancel: (_) => _press(false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTap: () => _open(plan.next),
        child: AnimatedScale(
          scale: _down ? 0.985 : 1,
          duration: context.motion(AppMotion.quick),
          curve: Curves.easeOutCubic,
          child: Container(
            width: double.infinity,
            decoration: BoxDecoration(
              color: glass.fill,
              borderRadius: BorderRadius.circular(HubCard.radius),
            ),
            foregroundDecoration: BoxDecoration(
              borderRadius: BorderRadius.circular(HubCard.radius),
              border: Border.all(color: glass.edge, width: glass.edgeWidth),
            ),
            padding: const EdgeInsets.fromLTRB(
              Space.md,
              Space.md,
              Space.md,
              Space.sm,
            ),
            child: Opacity(
              opacity: widget.showWords ? 1 : 0,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      GoalRing(
                        share: progress.share,
                        child: HubDrawingView(
                          drawing: HubDrawing.sunrise,
                          progress: widget.drawn,
                        ),
                      ),
                      const SizedBox(width: Space.md - 2),
                      Expanded(
                        child: Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: Space.sm,
                          children: [
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Semantics(
                                  header: true,
                                  child: GermanText(
                                    'Heute',
                                    style: context.text.titleMedium?.copyWith(
                                      color: context.colors.onSurface,
                                    ),
                                  ),
                                ),
                                if (widget.help) const HelpLine('Today'),
                              ],
                            ),
                            if (streak != null)
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  GermanText(
                                    streak.de,
                                    style: context.text.labelMedium?.copyWith(
                                      color: context.colors.onSurfaceVariant,
                                    ),
                                  ),
                                  if (widget.help) HelpLine(streak.en),
                                ],
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: Space.xs),
                  _Line(
                    key: const ValueKey('today-0'),
                    text: first.de,
                    english: widget.help ? first.en : null,
                    first: true,
                    onTap: () => _open(plan.next),
                  ),
                  for (final (i, item) in plan.items.indexed)
                    if (i > 0) ...[
                      Divider(height: 1, thickness: 0.5, color: glass.edge),
                      _Line(
                        key: ValueKey('today-$i'),
                        text: item.line.de,
                        english: widget.help ? item.line.en : null,
                        first: false,
                        onTap: () => _open(item),
                      ),
                    ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One thing of the plan: the first one clear, the others quiet; each a
/// button of its own, tall enough for a finger.
class _Line extends StatelessWidget {
  const _Line({
    super.key,
    required this.text,
    required this.english,
    required this.first,
    required this.onTap,
  });

  final String text;
  final String? english;
  final bool first;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ink = first
        ? context.colors.onSurface
        : context.colors.onSurfaceVariant;
    return Semantics(
      button: true,
      attributedLabel: german(text),
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: Space.xs + 2),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        text,
                        style:
                            (first
                                    ? context.text.bodyLarge
                                    : context.text.bodyMedium)
                                ?.copyWith(
                                  color: ink,
                                  fontWeight: first ? FontWeight.w700 : null,
                                ),
                      ),
                      if (english case final english?) HelpLine(english),
                    ],
                  ),
                ),
                const SizedBox(width: Space.sm),
                Icon(
                  Icons.arrow_forward_rounded,
                  size: first ? 20 : 17,
                  color: first ? context.colors.primary : ink,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The daily goal as a fine ring around [child], filled as far as [share];
/// sage once it is reached. It fills calmly, never with a number.
class GoalRing extends StatelessWidget {
  const GoalRing({super.key, required this.share, required this.child});

  final double share;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final reached = share >= 1;
    final ink = reached ? context.tutorColors.success : context.colors.primary;
    return Semantics(
      attributedLabel: german(
        reached
            ? 'Tagesziel geschafft'
            : 'Tagesziel: ${(share * 100).round()} Prozent',
      ),
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: share.clamp(0, 1).toDouble()),
        duration: context.motion(const Duration(milliseconds: 900)),
        curve: AppMotion.settle,
        builder: (context, value, child) => CustomPaint(
          painter: _GoalPainter(
            share: value,
            ink: ink.withValues(alpha: 0.85),
            track: context.colors.onSurface.withValues(alpha: 0.1),
          ),
          child: child,
        ),
        child: SizedBox.square(
          dimension: TodayCard.ringSize,
          child: Padding(padding: const EdgeInsets.all(11), child: child),
        ),
      ),
    );
  }
}

class _GoalPainter extends CustomPainter {
  const _GoalPainter({
    required this.share,
    required this.ink,
    required this.track,
  });

  final double share;
  final Color ink, track;

  static const _width = 2.0;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(_width / 2);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = _width
      ..strokeCap = StrokeCap.round
      ..color = track;
    canvas.drawOval(rect, paint);
    if (share <= 0) return;
    canvas.drawArc(
      rect,
      -math.pi / 2,
      2 * math.pi * share,
      false,
      paint..color = ink,
    );
  }

  @override
  bool shouldRepaint(_GoalPainter old) =>
      old.share != share || old.ink != ink || old.track != track;
}

/// [entry] as its card in the menu: Heute's own, or a place's.
Widget hubCardOf(
  HubEntry entry, {
  required bool help,
  Animation<double> drawn = kAlwaysCompleteAnimation,
  bool showWords = true,
  bool still = false,
}) => switch (entry.today) {
  final today? => TodayCard(
    view: today,
    help: help,
    drawn: drawn,
    showWords: showWords,
    onItem: still ? (_) {} : entry.onItem ?? (_) => entry.onOpen(),
  ),
  null => HubCard(
    entry: entry,
    help: help,
    drawn: drawn,
    showWords: showWords,
    onTap: still ? () {} : entry.onOpen,
  ),
};
