import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../course/today.dart';
import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../answer_chip.dart';
import '../light.dart';
import '../notebook/notebook_parts.dart';
import '../spoken_language.dart';
import 'hub_card.dart';
import 'hub_drawings.dart';
import 'hub_entries.dart';

/// Heute (the course): the menu's first card, across the page: one
/// suggestion for today and one tap (2026-12-18; until then up to three
/// rows). The daily goal is a fine ring around its drawing; beside it a
/// small "Heute" with the days in a row, once there are two, and under it
/// the suggestion. Nothing is said of a day missed. The card is as tall
/// whatever the plan holds.
///
/// Back in the menu it shows what changed since the menu was last seen
/// ([TodayView.seen]), once the cards are in ([arrived]): the ring fills on
/// from where it was; a new suggestion rises in where the old one was; and
/// the first time today's goal is shown reached, the ring closes, a ring of
/// light leaves it, a light tap under the finger, and "Heute" becomes
/// "Tagesziel geschafft" in sage for the rest of the day (remembered on the
/// phone). With reduce motion each is simply there.
///
/// A tap anywhere on it opens the suggestion ([onItem]).
class TodayCard extends StatefulWidget {
  const TodayCard({
    super.key,
    required this.view,
    required this.help,
    required this.onItem,
    this.drawn = kAlwaysCompleteAnimation,
    this.arrived = kAlwaysCompleteAnimation,
    this.showWords = true,
    this.still = false,
  });

  final TodayView view;

  /// English under the German (A0–A1).
  final bool help;

  /// The suggestion, tapped; null while there is none (the Themen page then).
  final ValueChanged<TodayItem?> onItem;
  final Animation<double> drawn;

  /// The menu's cards coming in (0 → 1): what changed plays once they are.
  final Animation<double> arrived;

  /// Its words show (not while it grows into a page).
  final bool showWords;

  /// A copy of it (growing into its page): the day as it is now, nothing
  /// played and nothing remembered.
  final bool still;

  static const ringSize = 56.0;

  static const heute = 'Heute';
  static const heuteEn = 'Today';
  static const goalReached = 'Tagesziel geschafft';
  static const goalReachedEn = 'Daily goal reached';

  /// How long the ring takes to fill on, and the goal's whole moment (the
  /// ring closing, then its ring of light).
  static const fill = Duration(milliseconds: 900);
  static const goalMoment = Duration(milliseconds: 1800);

  @override
  State<TodayCard> createState() => _TodayCardState();
}

class _TodayCardState extends State<TodayCard> with TickerProviderStateMixin {
  bool _down = false;

  /// The ring fills from [_from] to [_to] as this runs.
  late final _fill = AnimationController(vsync: this, duration: TodayCard.fill);
  late final _filled = CurvedAnimation(parent: _fill, curve: AppMotion.settle);
  double _from = 0, _to = 0;

  /// The goal's ring of light.
  late final _light = AnimationController(
    vsync: this,
    duration: AppMotion.ring,
  );

  /// The suggestion shown now (the one last seen, until the cards are in).
  late ({String de, String en}) _shown;

  /// "Tagesziel geschafft" instead of "Heute".
  late bool _goal;

  /// What changed since the menu was last seen has played.
  bool _played = false;

  TodayView get _view => widget.view;
  double get _share => _view.progress.share.clamp(0.0, 1.0).toDouble();
  ({String de, String en}) get _line => _view.plan.suggestionLine;

  @override
  void initState() {
    super.initState();
    final seen = widget.still ? null : _view.seen;
    _to = _share;
    _from = seen?.share ?? _to;
    _shown = seen?.line ?? _line;
    _goal = _view.progress.reached && (widget.still || !_view.goalMomentDue);
    if (widget.still) _played = true;
    widget.arrived.addListener(_arrivedChanged);
    // (The first frame first: a card already in plays a moment later.)
    WidgetsBinding.instance.addPostFrameCallback((_) => _arrivedChanged());
  }

  @override
  void didUpdateWidget(TodayCard old) {
    super.didUpdateWidget(old);
    if (old.arrived != widget.arrived) {
      old.arrived.removeListener(_arrivedChanged);
      widget.arrived.addListener(_arrivedChanged);
    }
    // The day changed under a card already played: on from what it shows.
    if (_played && !widget.still) _update();
  }

  @override
  void dispose() {
    widget.arrived.removeListener(_arrivedChanged);
    _filled.dispose();
    _fill.dispose();
    _light.dispose();
    super.dispose();
  }

  void _arrivedChanged() {
    if (!mounted || _played || widget.arrived.value < 1) return;
    _played = true;
    _update();
  }

  /// What the card shows now becomes what the day is: the suggestion, the
  /// ring, and once a day the goal reached; then it is what was last seen.
  void _update() {
    final still = context.reduceMotion;
    final line = _line;
    if (line != _shown) setState(() => _shown = line);
    final share = _share;
    if (share != _to) {
      _from = _shownShare;
      _to = share;
    }
    TickerFuture? filling;
    if (_from == _to || still) {
      _fill.value = 1;
    } else if (!_fill.isAnimating) {
      filling = _fill.forward(from: 0);
    }
    if (_view.goalMomentDue && !_goal) {
      _view.seen?.goalShown(_view.day);
      if (filling == null) {
        _reached(still: still);
      } else {
        // Once the ring has closed.
        unawaited(
          filling.whenComplete(() {
            if (mounted) _reached(still: false);
          }),
        );
      }
    }
    final seen = _view.seen;
    if (seen != null) {
      seen
        ..share = share
        ..line = line;
    }
  }

  /// The ring closed: one ring of light leaves it, a light tap, and the
  /// caption says so.
  void _reached({required bool still}) {
    setState(() => _goal = true);
    unawaited(HapticFeedback.lightImpact());
    if (!still) unawaited(_light.forward(from: 0));
  }

  /// The ring's share as it is drawn now.
  double get _shownShare =>
      lerpDouble(_from, _to, _fill.isDismissed ? 0 : _filled.value)!;

  void _press(bool down) {
    if (_down != down) setState(() => _down = down);
  }

  void _open() {
    HapticFeedback.selectionClick();
    widget.onItem(_view.plan.suggestion);
  }

  @override
  Widget build(BuildContext context) {
    final glass = AnswerChip.colorsFor(selected: false, scheme: context.colors);
    final streak = _view.progress.streakLine;
    final line = widget.still ? _line : _shown;
    // (One group to a screen reader: its heading, the ring, its one button.)
    return Semantics(
      container: true,
      child: _card(context, glass, streak, line),
    );
  }

  Widget _card(
    BuildContext context,
    ({Color fill, Color edge, double edgeWidth, Color ink}) glass,
    ({String de, String en})? streak,
    ({String de, String en}) line,
  ) {
    return Listener(
      onPointerDown: (_) => _press(true),
      onPointerUp: (_) => _press(false),
      onPointerCancel: (_) => _press(false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTap: _open,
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
            padding: const EdgeInsets.all(Space.md),
            child: Opacity(
              opacity: widget.showWords ? 1 : 0,
              child: Row(
                children: [
                  LightRing(
                    progress: _light,
                    color: context.tutorColors.success,
                    child: AnimatedBuilder(
                      animation: _filled,
                      builder: (context, drawing) => GoalRing(
                        share: _shownShare,
                        said: _to,
                        child: drawing!,
                      ),
                      child: HubDrawingView(
                        drawing: HubDrawing.sunrise,
                        progress: widget.drawn,
                      ),
                    ),
                  ),
                  const SizedBox(width: Space.md - 2),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _Caption(
                          goal: _goal,
                          help: widget.help,
                          streak: streak,
                        ),
                        const SizedBox(height: 2),
                        _Suggestion(
                          line: line,
                          help: widget.help,
                          onTap: _open,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: Space.sm),
                  Icon(
                    Icons.arrow_forward_rounded,
                    size: 20,
                    color: context.colors.primary,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// "Heute" (with "· Today" for A0–A1), or "Tagesziel geschafft" in sage once
/// the goal is reached; the days in a row at the end, once there are two.
class _Caption extends StatelessWidget {
  const _Caption({required this.goal, required this.help, this.streak});

  final bool goal, help;
  final ({String de, String en})? streak;

  @override
  Widget build(BuildContext context) {
    final (de, en) = goal
        ? (TodayCard.goalReached, TodayCard.goalReachedEn)
        : (TodayCard.heute, TodayCard.heuteEn);
    final ink = goal
        ? context.tutorColors.success
        : context.colors.onSurfaceVariant;
    final streak = this.streak;
    final caption = AnimatedSwitcher(
      duration: context.motion(AppMotion.standard),
      layoutBuilder: (current, previous) => Stack(
        alignment: Alignment.topLeft,
        children: [...previous, ?current],
      ),
      child: Wrap(
        key: ValueKey(goal),
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: Space.xs,
        children: [
          Semantics(
            container: true,
            header: true,
            child: GermanText(
              de,
              style: context.text.labelMedium?.copyWith(color: ink),
            ),
          ),
          if (help) HelpLine('· $en'),
        ],
      ),
    );
    if (streak == null) return caption;
    Widget days(CrossAxisAlignment align) => Column(
      crossAxisAlignment: align,
      mainAxisSize: MainAxisSize.min,
      children: [
        GermanText(
          streak.de,
          style: context.text.labelMedium?.copyWith(
            color: context.colors.onSurfaceVariant,
          ),
        ),
        if (help) HelpLine(streak.en),
      ],
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final scaler = MediaQuery.textScalerOf(context);
        double width(String text, TextStyle? style) {
          final painter = TextPainter(
            text: TextSpan(text: text, style: style),
            textDirection: TextDirection.ltr,
            textScaler: scaler,
          )..layout();
          final w = painter.width;
          painter.dispose();
          return w;
        }

        final daysWidth = math.max(
          width(streak.de, context.text.labelMedium),
          help ? width(streak.en, context.text.bodySmall) : 0.0,
        );
        // Side by side while the German of both fits one line (the
        // caption's English may go under it); else the days under it.
        if (width(de, context.text.labelMedium) + Space.sm + daysWidth >
            constraints.maxWidth) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              caption,
              const SizedBox(height: 2),
              days(CrossAxisAlignment.start),
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: caption),
            const SizedBox(width: Space.sm),
            days(CrossAxisAlignment.end),
          ],
        );
      },
    );
  }
}

/// The suggestion, in bold (two lines at most), its English under it for
/// A0–A1: the card's one button to a screen reader. A new one rises in
/// where the old one was, on the one settling curve.
class _Suggestion extends StatelessWidget {
  const _Suggestion({
    required this.line,
    required this.help,
    required this.onTap,
  });

  final ({String de, String en}) line;
  final bool help;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: context.motion(AppMotion.enter),
    switchInCurve: AppMotion.settle,
    switchOutCurve: AppMotion.curve,
    layoutBuilder: (current, previous) =>
        Stack(alignment: Alignment.topLeft, children: [...previous, ?current]),
    transitionBuilder: (child, animation) => FadeTransition(
      opacity: animation,
      child: AnimatedBuilder(
        animation: animation,
        builder: (context, child) => Transform.translate(
          offset: Offset(0, AppMotion.enterRise * (1 - animation.value)),
          child: child,
        ),
        child: child,
      ),
    ),
    child: Semantics(
      key: ValueKey(line.de),
      container: true,
      button: true,
      attributedLabel: german(line.de),
      excludeSemantics: true,
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            line.de,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: context.text.bodyLarge?.copyWith(
              color: context.colors.onSurface,
              fontWeight: FontWeight.w700,
            ),
          ),
          if (help) HelpLine(line.en, maxLines: 2),
        ],
      ),
    ),
  );
}

/// The daily goal as a fine ring around [child], filled as far as [share];
/// sage once it closes. It never says a number on the page; to a screen
/// reader it says how far the day is ([said]).
class GoalRing extends StatelessWidget {
  const GoalRing({
    super.key,
    required this.share,
    required this.child,
    double? said,
  }) : said = said ?? share;

  /// As far as it is drawn now.
  final double share;

  /// How far the day is (the ring may still be filling to it).
  final double said;
  final Widget child;

  /// The ring's line, and its track's share of the ink.
  static const stroke = 3.0;
  static const track = 0.16;

  @override
  Widget build(BuildContext context) {
    final closed = share >= 1;
    final ink = closed ? context.tutorColors.success : context.colors.primary;
    return Semantics(
      container: true,
      attributedLabel: german(
        said >= 1
            ? TodayCard.goalReached
            : 'Tagesziel: ${(said * 100).round()} Prozent',
      ),
      child: CustomPaint(
        painter: _GoalPainter(
          share: share.clamp(0, 1).toDouble(),
          ink: ink.withValues(alpha: 0.85),
          track: context.colors.onSurface.withValues(alpha: track),
        ),
        child: SizedBox.square(
          dimension: TodayCard.ringSize,
          child: Padding(padding: const EdgeInsets.all(12), child: child),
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

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(GoalRing.stroke / 2);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = GoalRing.stroke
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

/// [entry] as its card in the menu: Heute's own, or a place's. [arrived]:
/// the menu's cards coming in.
Widget hubCardOf(
  HubEntry entry, {
  required bool help,
  Animation<double> drawn = kAlwaysCompleteAnimation,
  Animation<double> arrived = kAlwaysCompleteAnimation,
  bool showWords = true,
  bool still = false,
}) => switch (entry.today) {
  final today? => TodayCard(
    view: today,
    help: help,
    drawn: drawn,
    arrived: arrived,
    showWords: showWords,
    still: still,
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
