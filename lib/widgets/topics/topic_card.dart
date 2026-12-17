import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../course/station.dart';
import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../../topics/topic_models.dart';
import '../answer_chip.dart';
import '../notebook/notebook_parts.dart';
import '../spoken_language.dart';
import 'topic_drawing.dart';

/// A topic on the topics page: the soft glass of the answer cards with a
/// hairline edge, its drawing (drawn as far as [drawn]), its title and what
/// it's about, its level and minutes.
///
/// A finished topic (2026-12-17: a unit done, or a preparation with every
/// step done) shows a small check in its corner, in thin strokes, in the
/// success colour: no score, no numbers. The first time the page shows it,
/// the check draws itself with a faint ring of light ([check]); after that
/// it is simply there.
///
/// As a unit of the course ([showStations]) it shows its stations under its
/// text as small marks, the done ones filled, and the unit to do next says
/// "Als Nächstes" over its title ([upNext]).
class TopicCard extends StatefulWidget {
  const TopicCard({
    super.key,
    required this.topic,
    required this.help,
    required this.onTap,
    this.drawn = kAlwaysCompleteAnimation,
    this.check = kAlwaysCompleteAnimation,
    this.drawingKey,
    this.showDrawing = true,
    this.showStations = false,
    this.upNext = false,
  });

  final Topic topic;
  final bool help;
  final VoidCallback onTap;
  final Animation<double> drawn;

  /// How far a finished topic's check is drawn (0: not yet there, 1: there).
  final Animation<double> check;

  /// Where its drawing is (the page carries it from there).
  final GlobalKey? drawingKey;

  /// Its drawing shows (not while it's being carried).
  final bool showDrawing;

  /// The drawing's box: the drawings' own shape, at most this tall.
  static const drawingAspect = 3 / 2;
  static const drawingHeight = 96.0;

  static const radius = 16.0;

  /// Its stations show as marks (a unit of the course).
  final bool showStations;

  /// It is the unit to do next.
  final bool upNext;

  /// What a finished topic's check says to a screen reader.
  static const finishedLabel = 'Fertig';

  static const upNextLabel = 'Als Nächstes';
  static const upNextLabelEn = 'Up next';

  /// "2 von 3 Stationen", for a screen reader.
  static String stationsLabel(int done, int of) => '$done von $of Stationen';

  @override
  State<TopicCard> createState() => _TopicCardState();
}

class _TopicCardState extends State<TopicCard> {
  bool _down = false;

  /// About how long it takes: a unit with all the course added to it.
  int get _minutes =>
      widget.showStations ? widget.topic.unitMinutes : widget.topic.minutes;

  void _press(bool down) {
    if (_down != down) setState(() => _down = down);
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.topic;
    final glass = AnswerChip.colorsFor(selected: false, scheme: context.colors);
    final muted = context.colors.onSurfaceVariant;
    final marks = widget.showStations && t.stations.isNotEmpty;
    final minutes = _minutes;
    final label = [
      if (widget.upNext) TopicCard.upNextLabel,
      t.titleDe,
      t.blurbDe,
      '${t.level.code}, $minutes Minuten',
      if (marks && !t.finished)
        TopicCard.stationsLabel(
          t.stations.where(t.done.contains).length,
          t.stations.length,
        ),
      if (t.finished) TopicCard.finishedLabel,
    ].join('. ');
    return Semantics(
      button: true,
      attributedLabel: german(label),
      excludeSemantics: true,
      onTap: widget.onTap,
      child: Listener(
        onPointerDown: (_) => _press(true),
        onPointerUp: (_) => _press(false),
        onPointerCancel: (_) => _press(false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onTap: () {
            HapticFeedback.selectionClick();
            widget.onTap();
          },
          child: AnimatedScale(
            scale: _down ? 0.98 : 1,
            duration: context.motion(AppMotion.quick),
            curve: Curves.easeOutCubic,
            child: Stack(
              children: [
                _card(context, t, glass, muted),
                if (t.finished)
                  Positioned(
                    top: Space.sm,
                    right: Space.sm,
                    child: TopicCheck(progress: widget.check),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _card(
    BuildContext context,
    Topic t,
    ({Color fill, Color edge, double edgeWidth, Color ink}) glass,
    Color muted,
  ) {
    return Container(
      // As wide as its column, whatever its words.
      width: double.infinity,
      decoration: BoxDecoration(
        color: glass.fill,
        borderRadius: BorderRadius.circular(TopicCard.radius),
      ),
      foregroundDecoration: BoxDecoration(
        borderRadius: BorderRadius.circular(TopicCard.radius),
        border: Border.all(color: glass.edge, width: glass.edgeWidth),
      ),
      padding: const EdgeInsets.fromLTRB(
        Space.md,
        Space.md,
        Space.md,
        Space.sm + 4,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // In one wide column (large text) it stays the size
          // it is in two.
          ConstrainedBox(
            constraints: const BoxConstraints(
              maxHeight: TopicCard.drawingHeight,
            ),
            child: AspectRatio(
              aspectRatio: TopicCard.drawingAspect,
              child: KeyedSubtree(
                key: widget.drawingKey,
                child: Opacity(
                  opacity: widget.showDrawing ? 1 : 0,
                  child: TopicDrawingView(
                    drawing: t.drawing,
                    progress: widget.drawn,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: Space.sm),
          if (widget.upNext) ...[
            Text(
              TopicCard.upNextLabel,
              style: context.text.labelMedium?.copyWith(
                color: context.colors.primary,
              ),
            ),
            if (widget.help) const HelpLine(TopicCard.upNextLabelEn),
            const SizedBox(height: 2),
          ],
          _Title(t.titleDe),
          if (widget.help && t.titleEn.isNotEmpty) HelpLine(t.titleEn),
          const SizedBox(height: 2),
          Text(
            t.blurbDe,
            style: context.text.bodySmall?.copyWith(color: muted),
          ),
          if (widget.help && t.blurbEn.isNotEmpty) HelpLine(t.blurbEn),
          const SizedBox(height: Space.sm),
          if (widget.showStations && t.stations.isNotEmpty) ...[
            StationMarks(
              stations: t.stations,
              done: t.done,
              live: t.hasSprechzeit ? t.sprechzeitDone : null,
            ),
            const SizedBox(height: Space.sm),
          ],
          Text(
            '${t.level.code} · $_minutes Min.',
            style: context.text.labelMedium?.copyWith(color: muted),
          ),
        ],
      ),
    );
  }
}

/// The card's title; a little smaller where its longest word is wider than
/// the card ("Bewerbungsgespräch"), so that no word breaks in two.
class _Title extends StatelessWidget {
  const _Title(this.text);

  final String text;

  /// Never smaller than this share of its size.
  static const _least = 0.75;

  @override
  Widget build(BuildContext context) {
    final style = context.text.titleMedium?.copyWith(
      color: context.colors.onSurface,
    );
    return LayoutBuilder(
      builder: (context, box) {
        var widest = 0.0;
        for (final word in text.split(' ')) {
          final painter = TextPainter(
            text: TextSpan(text: word, style: style),
            textDirection: TextDirection.ltr,
            textScaler: MediaQuery.textScalerOf(context),
            maxLines: 1,
          )..layout();
          if (painter.width > widest) widest = painter.width;
          painter.dispose();
        }
        final size = style?.fontSize;
        final share = widest > box.maxWidth && size != null
            ? (0.98 * box.maxWidth / widest).clamp(_least, 1.0)
            : 1.0;
        return Text(
          text,
          style: share < 1 ? style?.copyWith(fontSize: size! * share) : style,
        );
      },
    );
  }
}

/// A finished topic's check: thin strokes in the success colour, drawn as
/// far as [progress] (the stroke first, a faint ring of light spreading from
/// it as it lands). At 1 it is simply there.
class TopicCheck extends StatelessWidget {
  const TopicCheck({super.key, required this.progress, this.size = 20});

  final Animation<double> progress;
  final double size;

  /// How long it takes to draw itself, the first time.
  static const draw = Duration(milliseconds: 900);

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: CustomPaint(
      painter: _CheckPainter(
        progress: progress,
        color: context.tutorColors.success,
      ),
    ),
  );
}

class _CheckPainter extends CustomPainter {
  _CheckPainter({required this.progress, required this.color})
    : super(repaint: progress);

  final Animation<double> progress;
  final Color color;

  static const _line = 1.8;

  /// The stroke is drawn over the first part; the ring spreads from then.
  static const _strokeEnd = 0.55, _ringStart = 0.4;

  @override
  void paint(Canvas canvas, Size size) {
    final t = progress.value.clamp(0.0, 1.0);
    if (t <= 0) return;
    final s = size.shortestSide;
    final centre = size.center(Offset.zero);
    // A check within the box: down to the low point, up to the right.
    final path = Path()
      ..moveTo(s * 0.18, s * 0.54)
      ..lineTo(s * 0.42, s * 0.76)
      ..lineTo(s * 0.84, s * 0.26);
    final drawn = Curves.easeOutCubic.transform((t / _strokeEnd).clamp(0, 1));
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = _line
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = color;
    for (final metric in path.computeMetrics()) {
      canvas.drawPath(metric.extractPath(0, metric.length * drawn), paint);
    }
    if (t >= 1 || t <= _ringStart) return;
    final r = (t - _ringStart) / (1 - _ringStart);
    canvas.drawCircle(
      centre,
      s * (0.45 + 0.75 * Curves.easeOutCubic.transform(r)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = color.withValues(alpha: 0.32 * (1 - r)),
    );
  }

  @override
  bool shouldRepaint(_CheckPainter old) =>
      old.progress != progress || old.color != color;
}

/// A unit's stations as small marks in a row, in order: a done one filled
/// in the success colour, one still to do a hairline ring. After them, a
/// little apart, the Sprechzeit's own mark ([live]: a fine sound wave, in
/// the success colour once done), outside the unit's "finished".
class StationMarks extends StatelessWidget {
  const StationMarks({
    super.key,
    required this.stations,
    required this.done,
    this.live,
  });

  final List<Station> stations;
  final Set<Station> done;

  /// The Sprechzeit's mark: null, none (a topic without one); else whether
  /// it was done.
  final bool? live;

  static const size = 7.0;
  static const gap = 6.0;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    final dark = scheme.brightness == Brightness.dark;
    final filled = context.tutorColors.success;
    final open = scheme.onSurface.withValues(alpha: dark ? 0.34 : 0.26);
    return ExcludeSemantics(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (i, station) in stations.indexed) ...[
            if (i > 0) const SizedBox(width: gap),
            AnimatedContainer(
              duration: context.motion(AppMotion.standard),
              curve: AppMotion.settle,
              width: size,
              height: size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: done.contains(station) ? filled : null,
                border: done.contains(station)
                    ? null
                    : Border.all(color: open, width: 1),
              ),
            ),
          ],
          if (live case final talked?) ...[
            const SizedBox(width: gap + 4),
            Icon(
              Icons.graphic_eq_rounded,
              size: size + 5,
              color: talked ? filled : open,
            ),
          ],
        ],
      ),
    );
  }
}
