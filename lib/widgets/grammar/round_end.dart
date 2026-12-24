import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import '../../grammar/round_line.dart';
import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../continue_button.dart';
import '../exercise/exercise_metrics.dart';
import '../exercise/exercise_parts.dart';
import '../exercise/set_sentence.dart';
import '../light.dart';
import '../notebook/notebook_parts.dart';
import '../progress_dot.dart';
import '../speech_bubble.dart';
import '../spoken_language.dart';
import '../topics/topic_card.dart';
import 'practice_ring.dart';
import 'stage/stage_change.dart';
import 'stage/stage_painter.dart';

/// The end of a round of a rule (2026-12-23): "Geübt" in the ring of how much
/// of the rule is practised, and under it the round's dots, opened again into
/// the sentences that went into them. What was missed has an edge and says that
/// it comes back. A sentence that is tapped opens with its rule: the line draws
/// itself again, and why stands under it.
///
/// Only the sentences scroll; the way on stays under the thumb.
class RoundEnd extends StatefulWidget {
  const RoundEnd({
    super.key,
    required this.lines,
    required this.missed,
    required this.help,
    required this.opens,
    required this.dots,
    this.shares,
    this.says,
    required this.doneText,
    required this.onDone,
    required this.againText,
    required this.onAgain,
  });

  final List<RoundLine> lines;

  /// Which of them were missed.
  final Set<int> missed;

  /// English under the German (A0–A1).
  final bool help;

  /// The last paper is in its dot: the dots open.
  final bool opens;

  /// Where they are, as the screen has them, and how full each is.
  final List<({Rect place, double full})> dots;

  /// How much of the rule was practised before the round, and is now; null: the
  /// card has no practice to count.
  final ({double before, double now})? shares;

  /// How it goes on with the rule, and its English.
  final (String, String)? says;

  final String doneText, againText;
  final VoidCallback onDone, onAgain;

  static const practised = 'Geübt', practisedEn = 'Practised';
  static const yours = 'Deine Sätze', yoursEn = 'Your sentences';
  static const again = 'Kommt bald wieder.', againEn = 'Comes back soon.';

  /// Between two dots that open; each takes as long as a paper that folds.
  static const step = Duration(milliseconds: 70);
  static const open = ExerciseTiming.fold;

  static Duration openingOf(int count) => open + step * math.max(0, count - 1);

  @override
  State<RoundEnd> createState() => _RoundEndState();
}

class _RoundEndState extends State<RoundEnd> with TickerProviderStateMixin {
  late final _opening = AnimationController(
    vsync: this,
    duration: RoundEnd.openingOf(widget.lines.length),
  )..addStatusListener((_) => setState(() {}));
  late final _check = AnimationController(
    vsync: this,
    duration: TopicCheck.draw,
  );
  final _scroll = ScrollController();

  /// How much of the list is out of sight, over its window and under it.
  final _hidden = ValueNotifier<(double, double)>((0, 0));
  bool _begun = false;

  /// The sentences that are open. (Each until it is tapped again: nothing
  /// over the one that opens moves.)
  final _shows = <int>{};

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _begin();
  }

  @override
  void didUpdateWidget(RoundEnd old) {
    super.didUpdateWidget(old);
    _begin();
  }

  void _begin() {
    if (_begun || !widget.opens && !context.reduceMotion) return;
    _begun = true;
    if (context.reduceMotion) {
      _opening.value = _check.value = 1;
    } else {
      unawaited(_opening.forward());
      unawaited(_check.forward());
    }
  }

  @override
  void dispose() {
    _opening.dispose();
    _check.dispose();
    _scroll.dispose();
    _hidden.dispose();
    super.dispose();
  }

  void _tap(int i) {
    unawaited(HapticFeedback.selectionClick());
    setState(() => _shows.remove(i) || _shows.add(i));
  }

  /// The time of the [i]th dot that opens.
  Animation<double> _of(int i) {
    final all = _opening.duration!.inMicroseconds;
    final from = (RoundEnd.step * i).inMicroseconds / all;
    return _opening.drive(
      CurveTween(
        curve: Interval(
          from,
          math.min(1, from + RoundEnd.open.inMicroseconds / all),
        ),
      ),
    );
  }

  /// What isn't a sentence comes in as they open, and can be touched once it is
  /// in sight.
  Widget _comes(Widget child) => AnimatedBuilder(
    animation: _opening,
    builder: (context, child) =>
        IgnorePointer(ignoring: _opening.value < 0.25, child: child),
    child: FadeTransition(
      opacity: _opening.drive(
        CurveTween(curve: const Interval(0, 0.5, curve: Curves.easeOut)),
      ),
      child: child,
    ),
  );

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      // (With large text on a small phone what is said about the rule goes
      // along with the sentences, so that there is still room for them.)
      final said = _said(context);
      final tight =
          said != null &&
          constraints.maxHeight - _restOf(context, constraints.maxWidth) <
              constraints.maxHeight * _sentences;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _comes(_top(context)),
          Expanded(child: _list(context, tight ? said : null)),
          _comes(_foot(context, tight ? null : said)),
        ],
      );
    },
  );

  /// The sentences have at least this much of the page.
  static const _sentences = 0.48;
  static const _ring = 44.0;

  /// How tall the rest is, with what is said at the foot.
  double _restOf(BuildContext context, double width) {
    final scaler = MediaQuery.textScalerOf(context);
    final text = context.text;
    double tall(String s, TextStyle? style, double width) =>
        ExerciseMetrics.heightOf(s, style, scaler: scaler, width: width);
    final inner = width - 2 * Space.lg;
    final (de, en) = widget.says!;
    return math.max(
          _ring,
          tall(RoundEnd.practised, text.titleLarge, inner) +
              (widget.help
                  ? tall(RoundEnd.practisedEn, text.bodySmall, inner)
                  : 0),
        ) +
        tall(de, text.bodyMedium, inner) +
        (widget.help ? tall(en, text.bodySmall, inner) : 0) +
        2 * ContinueButton.height +
        Space.xl;
  }

  Widget _top(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.xs),
    child: Row(
      children: [
        _mark(context),
        const SizedBox(width: Space.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                liveRegion: true,
                child: GermanText(
                  RoundEnd.practised,
                  style: context.text.titleLarge?.copyWith(
                    color: context.colors.onSurface,
                  ),
                ),
              ),
              if (widget.help) const HelpLine(RoundEnd.practisedEn),
            ],
          ),
        ),
      ],
    ),
  );

  /// The ring goes on from where it stood; closed, light leaves it.
  Widget _mark(BuildContext context) {
    final check = Center(
      child: TopicCheck(progress: _check, size: _ring / 2),
    );
    return switch (widget.shares) {
      null => SizedBox.square(dimension: _ring, child: check),
      (:final before, :final now) => LightRing(
        progress: now >= 1 ? _check : kAlwaysDismissedAnimation,
        color: context.tutorColors.success,
        child: AnimatedBuilder(
          animation: _check,
          builder: (context, child) => PracticeRing(
            share:
                before +
                (now - before) * AppMotion.settle.transform(_check.value),
            size: _ring,
            stroke: 2.5,
            child: child,
          ),
          child: check,
        ),
      ),
    };
  }

  /// The list, fading out at the edges it goes on behind.
  Widget _list(BuildContext context, Widget? said) =>
      NotificationListener<Notification>(
        onNotification: (now) {
          final metrics = switch (now) {
            ScrollMetricsNotification(:final metrics) ||
            ScrollUpdateNotification(:final metrics) => metrics,
            _ => null,
          };
          if (metrics != null) {
            _hidden.value = (metrics.extentBefore, metrics.extentAfter);
          }
          return false;
        },
        child: ValueListenableBuilder(
          valueListenable: _hidden,
          builder: (context, hidden, child) => ShaderMask(
            shaderCallback: (bounds) {
              final (before, after) = hidden;
              final fade = math.min(0.5, _fade / bounds.height);
              Color edge(double beyond) =>
                  Color.fromRGBO(0, 0, 0, 1 - math.min(1, beyond / _fade));
              return LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  edge(before),
                  const Color(0xFF000000),
                  const Color(0xFF000000),
                  edge(after),
                ],
                stops: [0, fade, 1 - fade, 1],
              ).createShader(bounds);
            },
            blendMode: BlendMode.dstIn,
            child: child,
          ),
          child: _sentencesOf(context, said),
        ),
      );

  static const _fade = 24.0;

  Widget _sentencesOf(BuildContext context, Widget? said) => ClipRect(
    // (Until they are open the sentences come from over it.)
    clipper: _ListClip(open: _opening.isCompleted),
    child: RawScrollbar(
      controller: _scroll,
      thickness: 3,
      radius: const Radius.circular(2),
      crossAxisMargin: Space.sm,
      thumbColor: context.colors.primary.withValues(alpha: 0.4),
      child: SingleChildScrollView(
        controller: _scroll,
        clipBehavior: Clip.none,
        padding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _comes(
              SectionHeading(
                RoundEnd.yours,
                help: widget.help ? RoundEnd.yoursEn : null,
              ),
            ),
            for (final (i, line) in widget.lines.indexed)
              Padding(
                padding: const EdgeInsets.only(top: Space.sm),
                child: _LineCard(
                  begun: _begun,
                  line: line,
                  missed: widget.missed.contains(i),
                  help: widget.help,
                  opens: _of(i),
                  dot: widget.dots[i],
                  shows: _shows.contains(i),
                  onTap: () => _tap(i),
                ),
              ),
            if (said != null) ...[
              const SizedBox(height: Space.md),
              _comes(said),
            ],
          ],
        ),
      ),
    ),
  );

  Widget? _said(BuildContext context) => switch (widget.says) {
    (final de, final en) => Column(
      children: [
        GermanText(
          de,
          textAlign: TextAlign.center,
          style: context.text.bodyMedium?.copyWith(
            color: context.colors.onSurface,
          ),
        ),
        if (widget.help) HelpLine(en, textAlign: TextAlign.center),
      ],
    ),
    null => null,
  };

  Widget _foot(BuildContext context, Widget? said) => Padding(
    padding: const EdgeInsets.fromLTRB(Space.lg, Space.sm, Space.lg, Space.sm),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (said != null)
          Padding(
            padding: const EdgeInsets.only(bottom: Space.md),
            child: said,
          ),
        ContinueButton(onPressed: widget.onDone, text: widget.doneText),
        TextButton(
          onPressed: widget.onAgain,
          child: Semantics(
            attributedLabel: german(widget.againText),
            excludeSemantics: true,
            child: Text(widget.againText),
          ),
        ),
      ],
    ),
  );
}

/// The list's window, open to the top until all of it is there.
class _ListClip extends CustomClipper<Rect> {
  const _ListClip({required this.open});

  final bool open;

  @override
  Rect getClip(Size size) =>
      Rect.fromLTRB(0, open ? 0 : -1000, size.width, size.height);

  @override
  bool shouldReclip(_ListClip old) => old.open != open;
}

/// One sentence of the round on its own small paper.
class _LineCard extends StatefulWidget {
  const _LineCard({
    required this.begun,
    required this.line,
    required this.missed,
    required this.help,
    required this.opens,
    required this.dot,
    required this.shows,
    required this.onTap,
  });

  final RoundLine line;
  final bool missed, help, shows;

  /// Until then its [dot] is the header's, and nothing of it is here.
  final bool begun;

  /// It grows out of its [dot] as this runs 0 → 1.
  final Animation<double> opens;
  final ({Rect place, double full}) dot;
  final VoidCallback onTap;

  @override
  State<_LineCard> createState() => _LineCardState();
}

class _LineCardState extends State<_LineCard> with TickerProviderStateMixin {
  static const _padding = EdgeInsets.fromLTRB(Space.md, 10, Space.md, 10);
  static const _chevron = 22.0;

  /// It opens with what its rule shows and says; and its sign draws itself.
  late final _more = AnimationController(vsync: this, duration: AppMotion.enter)
    ..addListener(_keepInSight);
  late final _sign = AnimationController(vsync: this);
  late final _grows = CurvedAnimation(parent: _more, curve: AppMotion.settle);
  final _paper = GlobalKey();
  bool _down = false;

  /// The sentence closed and open, set for one width and text scale.
  (double, TextScaler)? _setFor;
  late SetSentence _closed, _open;
  late StageChange _change;

  @override
  void didUpdateWidget(_LineCard old) {
    super.didUpdateWidget(old);
    if (widget.shows == old.shows) return;
    // (A table has no sign.)
    final signs = widget.line.table.isEmpty;
    if (context.reduceMotion) {
      _more.value = widget.shows ? 1 : 0;
      if (signs) _sign.value = _more.value;
    } else if (widget.shows) {
      unawaited(_more.forward());
      // (Its line draws itself anew each time.)
      if (signs) unawaited(_sign.forward(from: 0));
    } else {
      unawaited(_more.reverse());
      if (signs) {
        unawaited(_sign.animateBack(0, duration: AppMotion.standard));
      }
    }
  }

  @override
  void dispose() {
    _grows.dispose();
    _more.dispose();
    _sign.dispose();
    super.dispose();
  }

  /// As it grows the list goes along, so that all of it can be seen, or its
  /// beginning.
  void _keepInSight() {
    if (!widget.shows) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !widget.shows) return;
      final box = context.findRenderObject(), list = Scrollable.of(context);
      if (box == null) return;
      for (final edge in const [
        ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        ScrollPositionAlignmentPolicy.keepVisibleAtStart,
      ]) {
        unawaited(list.position.ensureVisible(box, alignmentPolicy: edge));
      }
    });
  }

  void _setSentence(double width) {
    final scaler = MediaQuery.textScalerOf(context);
    if (_setFor == (width, scaler)) return;
    _setFor = (width, scaler);
    final line = widget.line;
    SetSentence set({required bool hangs}) => SetSentence.all(
      [line.text],
      show: hangs || line.signed ? line.show : null,
      hangs: hangs ? null : false,
      style: (size) =>
          context.text.bodyLarge!.copyWith(fontSize: size, height: 1.35),
      scaler: scaler,
      width: width,
      sizes: const [17, 16, 15, 14],
    ).single;
    _closed = set(hangs: false);
    _open = set(hangs: true);
    _change = StageChange(
      line.signed ? null : _closed.frame,
      _open.frame,
      _open.measure,
    );
    _sign.duration = _change.duration;
  }

  @override
  Widget build(BuildContext context) {
    final line = widget.line, opens = line.opens;
    final card = AnimatedBuilder(
      animation: widget.opens,
      builder: (context, child) => CustomPaint(
        key: _paper,
        painter: _OpeningPaper(
          begun: widget.begun,
          opens: widget.opens,
          from: _dotFrom,
          dot: context.colors.primary.withValues(alpha: widget.dot.full),
          paper: Color.alphaBlend(
            context.colors.primary.withValues(alpha: _down ? 0.06 : 0),
            SpeechBubble.fillFor(context.colors),
          ),
          edge: widget.missed
              ? context.colors.primary.withValues(alpha: 0.8)
              : null,
          shadows: SpeechBubble.shadowsFor(context.colors),
        ),
        child: IgnorePointer(ignoring: widget.opens.value < 0.5, child: child),
      ),
      child: FadeTransition(
        opacity: widget.opens.drive(
          CurveTween(curve: const Interval(0.45, 0.9, curve: Curves.easeOut)),
        ),
        child: Padding(
          padding: _padding,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                container: true,
                button: opens,
                expanded: opens ? widget.shows : null,
                onTap: opens ? widget.onTap : null,
                attributedLabel: _spoken(),
                excludeSemantics: true,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, constraints) =>
                            _head(context, constraints.maxWidth),
                      ),
                    ),
                    if (opens)
                      Padding(
                        padding: const EdgeInsets.only(left: Space.sm),
                        child: RotationTransition(
                          turns: _grows.drive(Tween(begin: 0, end: 0.5)),
                          child: Icon(
                            Icons.expand_more_rounded,
                            size: _chevron,
                            color: context.colors.onSurfaceVariant,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              if (opens) _rest(context),
            ],
          ),
        ),
      ),
    );
    if (!opens) return card;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      onTap: widget.onTap,
      onTapDown: (_) => setState(() => _down = true),
      onTapUp: (_) => setState(() => _down = false),
      onTapCancel: () => setState(() => _down = false),
      child: card,
    );
  }

  /// The dot it comes from, as the card itself has it.
  Rect _dotFrom() {
    final own = _paper.currentContext!.findRenderObject()! as RenderBox;
    final place = widget.dot.place;
    return own.globalToLocal(place.topLeft) & place.size;
  }

  AttributedString _spoken() {
    final line = widget.line;
    var said = german(line.text);
    if (widget.help && line.en.isNotEmpty) said += english(' ${line.en}');
    if (widget.missed) {
      said += german(' ${RoundEnd.again}');
      if (widget.help) said += english(' ${RoundEnd.againEn}');
    }
    return said;
  }

  /// The sentence, what it means, and that it comes back.
  Widget _head(BuildContext context, double width) {
    final line = widget.line;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (line.table.isEmpty) _sentence(context, width) else _TableName(line),
        if (widget.help && line.en.isNotEmpty)
          line.table.isEmpty ? Meaning(line.en) : HelpLine(line.en),
        if (widget.missed)
          Padding(
            padding: const EdgeInsets.only(top: Space.xs),
            child: Wrap(
              spacing: Space.sm,
              crossAxisAlignment: WrapCrossAlignment.end,
              children: [
                GermanText(
                  RoundEnd.again,
                  style: context.text.labelMedium?.copyWith(
                    color: context.colors.primary,
                  ),
                ),
                if (widget.help) const HelpLine(RoundEnd.againEn),
              ],
            ),
          ),
      ],
    );
  }

  Widget _sentence(BuildContext context, double width) {
    _setSentence(width);
    final colors = StageColors.of(context);
    final tag = context.text.labelMedium!.copyWith(height: 1.2);
    return AnimatedBuilder(
      animation: Listenable.merge([_grows, _sign]),
      builder: (context, _) => CustomPaint(
        size: Size(
          width,
          lerpDouble(_closed.height, _open.height, _grows.value)!,
        ),
        painter: StagePainter(
          pose: _change.poseAt(widget.line.signed ? 1 : _sign.value),
          measure: _open.measure,
          colors: colors,
          tag: tag,
        ),
      ),
    );
  }

  /// What comes in under it as it opens.
  Widget _rest(BuildContext context) {
    final line = widget.line;
    return ExcludeSemantics(
      excluding: !widget.shows,
      child: SizeTransition(
        sizeFactor: _grows,
        alignment: Alignment.topLeft,
        child: Padding(
          padding: const EdgeInsets.only(top: Space.sm),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (line.table.isNotEmpty) _TableLines(line.table),
              if (PageReason.says(line.show, null, line.note) ||
                  line.why != null)
                Padding(
                  padding: EdgeInsets.only(
                    top: line.table.isEmpty ? 0 : Space.sm,
                  ),
                  child: PageReason(
                    shown: widget.shows,
                    help: widget.help,
                    show: line.show,
                    decides: line.why,
                    note: line.note,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The names of a table's columns, der, die and das in their colours; or the
/// word it is about.
class _TableName extends StatelessWidget {
  const _TableName(this.line);

  final RoundLine line;

  @override
  Widget build(BuildContext context) {
    if (line.table.any((column) => column.article != null)) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 1),
        child: Wrap(
          spacing: Space.xs + 2,
          runSpacing: Space.xs,
          children: [
            for (final (:name, :article, holds: _) in line.table)
              ArticleChip(article!, text: name),
          ],
        ),
      );
    }
    return GermanText(
      line.text,
      style: context.text.bodyLarge!.copyWith(
        fontSize: 17,
        height: 1.35,
        color: context.colors.onSurface,
      ),
    );
  }
}

/// What stands in a table: a line for each of its columns, or of its rows.
class _TableLines extends StatelessWidget {
  const _TableLines(this.lines);

  final List<TableLine> lines;

  @override
  Widget build(BuildContext context) {
    final style = ExerciseMetrics.reasonStyle(context.text);
    return Table(
      defaultVerticalAlignment: lines.any((line) => line.article != null)
          ? TableCellVerticalAlignment.middle
          : TableCellVerticalAlignment.top,
      columnWidths: const {
        0: MinColumnWidth(IntrinsicColumnWidth(), FractionColumnWidth(0.45)),
        1: FlexColumnWidth(),
      },
      children: [
        for (final line in lines)
          TableRow(
            children: [
              Padding(
                padding: const EdgeInsets.only(right: Space.md),
                child: switch (line.article) {
                  final article? => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: ArticleChip(article, text: line.name),
                    ),
                  ),
                  null => GermanText(
                    line.name,
                    style: style.copyWith(
                      color: context.colors.onSurfaceVariant,
                    ),
                  ),
                },
              ),
              GermanText(
                line.holds,
                style: style.copyWith(color: context.colors.onSurface),
              ),
            ],
          ),
      ],
    );
  }
}

/// The paper of a sentence as it grows out of its dot.
class _OpeningPaper extends CustomPainter {
  _OpeningPaper({
    required this.begun,
    required this.opens,
    required this.from,
    required this.dot,
    required this.paper,
    required this.edge,
    required this.shadows,
  }) : super(repaint: opens);

  final bool begun;
  final Animation<double> opens;

  /// Its dot, seen from the card.
  final Rect Function() from;
  final Color dot, paper;
  final Color? edge;
  final List<BoxShadow> shadows;

  static const _radius = 16.0;

  @override
  void paint(Canvas canvas, Size size) {
    if (!begun) return;
    final t = opens.value, own = Offset.zero & size;
    final way = AppMotion.settle.transform(t);
    final rect = way >= 1 ? own : Rect.lerp(from(), own, way)!;
    final shape = RRect.fromRectAndRadius(
      rect,
      Radius.circular(lerpDouble(ProgressDot.size / 2, _radius, way)!),
    );
    for (final shadow in shadows) {
      if (way <= 0) break;
      canvas.drawRRect(
        shape.shift(shadow.offset),
        shadow.toPaint()
          ..color = shadow.color.withValues(alpha: shadow.color.a * way),
      );
    }
    canvas.drawRRect(
      shape,
      Paint()..color = Color.lerp(dot, paper, math.min(1, way * 1.6))!,
    );
    if (edge case final edge?) {
      canvas.drawRRect(
        shape.deflate(Hairline.state / 2),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = Hairline.state
          ..color = edge.withValues(
            alpha: edge.a * ((way - 0.7) / 0.3).clamp(0.0, 1.0),
          ),
      );
    }
  }

  @override
  bool shouldRepaint(_OpeningPaper old) =>
      old.begun != begun ||
      old.dot != dot ||
      old.paper != paper ||
      old.edge != edge;
}
