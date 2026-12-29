import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import '../../grammar/round_line.dart';
import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../edge_fade.dart';
import '../exercise/exercise_metrics.dart';
import '../exercise/exercise_parts.dart';
import '../exercise/page_turn.dart';
import '../exercise/set_sentence.dart';
import '../exercise/verdict.dart';
import '../light.dart';
import '../notebook/notebook_parts.dart';
import '../progress_dot.dart';
import '../speech_bubble.dart';
import '../spoken_language.dart';
import '../topics/step_swipe.dart';
import '../topics/topic_card.dart';
import 'practice_ring.dart';
import 'showcase_foot.dart';
import 'stage/stage_change.dart';
import 'stage/stage_painter.dart';

/// The end of a round of a rule (2026-12-23), to be taken in at one glance: what
/// was practised, what comes back, and how it goes on (2026-12-28).
///
/// "Geübt" stands under the rule's title, and the round's dots open again into the
/// sentences that went into them. What was missed has the sign it had on its page
/// ([VerdictSign]) and says that it comes back. Where the dots were, the ring shows
/// how much of the rule is practised by now. A sentence that is tapped opens with
/// its rule: the line draws itself again, and why stands under it.
///
/// Only the sentences scroll; how the rule is asked next time stands over the way
/// on, and that stays where every page of the round had it.
class RoundEnd extends StatefulWidget {
  const RoundEnd({
    super.key,
    required this.lines,
    required this.missed,
    required this.help,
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

  /// Where the round's dots are, as the screen has them, and how full each is. (From
  /// now on they are drawn here.)
  final List<({Rect place, double full})> dots;

  /// How much of the rule was practised before the round, and is now; null: the
  /// card has no practice to count.
  final ({double before, double now})? shares;

  /// How it goes on with the rule, and its English.
  final (String, String)? says;

  final String doneText, againText;
  final VoidCallback onDone, onAgain;

  static const practised = 'Geübt', practisedEn = 'Practised';
  static const again = 'Kommt bald wieder.', againEn = 'Comes back soon.';

  /// Between two dots that open; and how long each takes.
  static const step = Duration(milliseconds: 70);
  static const open = Duration(milliseconds: 460);

  /// The first of [count] dots opens this long after the last page has begun to go: as
  /// soon as that has given way, and never so early that the last dot would open
  /// before the last sentence is in it.
  static Duration leadOf(int count) {
    const least = Duration(milliseconds: 100);
    final last = TurningPages.folds - step * (count - 1);
    return last > least ? last : least;
  }

  /// The last of them begins to open.
  static Duration lastOf(int count) => leadOf(count) + step * (count - 1);

  @override
  State<RoundEnd> createState() => _RoundEndState();
}

class _RoundEndState extends State<RoundEnd>
    with SingleTickerProviderStateMixin {
  /// The dots open; and where they were the ring grows, with its check.
  late final _opening = AnimationController(
    vsync: this,
    duration: RoundEnd.lastOf(widget.lines.length) + TopicCheck.draw,
  );
  final _scroll = ScrollController();
  bool _begun = false;

  /// The sentences that are open. (Each until it is tapped again: nothing
  /// over the one that opens moves.)
  final _shows = <int>{};

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _begin();
  }

  void _begin() {
    if (_begun) return;
    _begun = true;
    if (context.reduceMotion) {
      _opening.value = 1;
      return;
    }
    // (Beside the page that goes, once this one is built.)
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_opening.forward());
    });
  }

  @override
  void dispose() {
    _opening.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _tap(int i) {
    unawaited(HapticFeedback.selectionClick());
    setState(() => _shows.remove(i) || _shows.add(i));
  }

  /// So much of the opening, from a moment on.
  Animation<double> _part(
    Duration from,
    Duration takes, [
    Curve curve = Curves.linear,
  ]) {
    double at(Duration moment) =>
        math.min(1, moment.inMicroseconds / _opening.duration!.inMicroseconds);
    return _opening.drive(
      CurveTween(curve: Interval(at(from), at(from + takes), curve: curve)),
    );
  }

  /// The time of each dot that opens.
  late final _dots = [
    for (final (i, _) in widget.lines.indexed)
      _part(
        RoundEnd.leadOf(widget.lines.length) + RoundEnd.step * i,
        RoundEnd.open,
      ),
  ];

  /// The ring comes in as the last of them leaves its place.
  late final _ringComes = _part(
    RoundEnd.lastOf(widget.lines.length),
    AppMotion.enter,
    Curves.easeOut,
  );
  late final _check = _part(
    RoundEnd.lastOf(widget.lines.length),
    TopicCheck.draw,
  );

  /// What else there is comes in as they open, and can be touched once it is in
  /// sight.
  late final _rest = _part(
    RoundEnd.leadOf(widget.lines.length),
    AppMotion.enter,
    Curves.easeOut,
  );
  Widget _comes(Widget child) => AnimatedBuilder(
    animation: _rest,
    builder: (context, child) =>
        IgnorePointer(ignoring: _rest.value < 1, child: child),
    child: FadeTransition(opacity: _rest, child: child),
  );

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final said = _said(context);
      final tight =
          said != null &&
          constraints.maxHeight - _restOf(context, constraints.maxWidth) <
              constraints.maxHeight * _sentences;
      return Column(
        // (From below, as the sentences: on their way they pass behind what stands
        // over them.)
        verticalDirection: VerticalDirection.up,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _comes(_foot(context, tight ? null : said)),
          Expanded(
            child: EdgeFade(child: _sentencesOf(context, tight ? said : null)),
          ),
          _top(context),
        ],
      );
    },
  );

  /// The sentences have at least this much of the page: with large text on a small
  /// phone what is said about the rule goes along with them.
  static const _sentences = 0.48;
  static const _ring = 44.0;

  /// How tall the rest is, with what is said at the foot.
  double _restOf(BuildContext context, double width) {
    final scaler = MediaQuery.textScalerOf(context);
    final text = context.text, inner = width - 2 * Space.lg;
    double tall(String s, TextStyle? style) =>
        ExerciseMetrics.heightOf(s, style, scaler: scaler, width: inner);
    final (de, en) = widget.says!;
    return tall(RoundEnd.practised, text.titleLarge) +
        Space.xs +
        Space.sm +
        tall(de, text.bodyMedium) +
        (widget.help ? tall(en, text.bodySmall) : 0) +
        Space.md +
        FootWithLink.heightOf(
          context,
          wide: StepOn.widthOf(context, widget.doneText),
          link: widget.againText,
          width: inner,
        ) +
        Space.md;
  }

  Widget _top(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.xs),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: _comes(
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                spacing: Space.sm,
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
          ),
        ),
        const SizedBox(width: Space.md),
        // (Up beside the title, where the dots were.)
        SizedBox(
          width: _ring,
          height: 0,
          child: OverflowBox(
            alignment: Alignment.bottomCenter,
            minHeight: _ring,
            maxHeight: _ring,
            child: FadeTransition(opacity: _ringComes, child: _mark(context)),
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

  Widget _sentencesOf(BuildContext context, Widget? said) => ClipRect(
    clipper: _ListClip(_dots.lastOrNull ?? kAlwaysCompleteAnimation),
    child: RawScrollbar(
      controller: _scroll,
      thickness: 3,
      radius: const Radius.circular(2),
      crossAxisMargin: Space.sm,
      thumbColor: context.colors.primary.withValues(alpha: 0.4),
      child: SingleChildScrollView(
        controller: _scroll,
        clipBehavior: Clip.none,
        padding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.sm),
        child: Column(
          verticalDirection: VerticalDirection.up,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (said != null) ...[
              _comes(said),
              const SizedBox(height: Space.md),
            ],
            for (final (i, line) in widget.lines.indexed.toList().reversed)
              Padding(
                padding: const EdgeInsets.only(top: Space.sm),
                child: _LineCard(
                  begun: _begun,
                  line: line,
                  missed: widget.missed.contains(i),
                  help: widget.help,
                  opens: _dots[i],
                  dot: widget.dots[i],
                  shows: _shows.contains(i),
                  onTap: () => _tap(i),
                ),
              ),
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
    padding: const EdgeInsets.fromLTRB(Space.lg, Space.sm, Space.lg, Space.md),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (said != null)
          Padding(
            padding: const EdgeInsets.only(bottom: Space.md),
            child: said,
          ),
        FootWithLink(
          pinned: true,
          button: StepOn(onNext: widget.onDone, text: widget.doneText),
          wide: StepOn.widthOf(context, widget.doneText),
          link: FootLink(widget.againText, onTap: widget.onAgain),
        ),
      ],
    ),
  );
}

/// The list's window, open to the top until all of it is there: the sentences come
/// from over it.
class _ListClip extends CustomClipper<Rect> {
  const _ListClip(this.last) : super(reclip: last);

  /// The last of them opens.
  final Animation<double> last;

  @override
  Rect getClip(Size size) =>
      Rect.fromLTRB(0, last.value < 1 ? -1000 : 0, size.width, size.height);

  @override
  bool shouldReclip(_ListClip old) => old.last != last;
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
  static const _padding = EdgeInsets.symmetric(
    horizontal: Space.md,
    vertical: Space.sm,
  );
  static const _chevron = 22.0;

  /// The size of the sign that it comes back.
  static const _loop = 16.0;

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
          shadows: SpeechBubble.shadowsFor(context.colors),
        ),
        child: IgnorePointer(ignoring: widget.opens.value < 0.5, child: child),
      ),
      child: FadeTransition(
        // (Its words, once the paper is as good as in its place.)
        opacity: widget.opens.drive(
          CurveTween(curve: const Interval(0.6, 1, curve: Curves.easeInOut)),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: ExerciseMetrics.touch),
          child: Padding(
            padding: _padding,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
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
    if (line.words.isNotEmpty && !widget.shows) {
      said += german(' ${line.words}');
    }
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
        if (line.words.isNotEmpty) _words(context),
        if (widget.missed)
          Padding(
            padding: const EdgeInsets.only(top: Space.xs),
            child: _comesBack(context),
          ),
      ],
    );
  }

  /// Which words were sorted, until the table opens and says where each belongs.
  Widget _words(BuildContext context) {
    final shut = ReverseAnimation(_grows);
    return SizeTransition(
      sizeFactor: shut,
      alignment: Alignment.topLeft,
      child: FadeTransition(
        opacity: shut,
        child: Padding(
          padding: const EdgeInsets.only(top: Space.xs),
          child: Text(
            widget.line.words,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: context.text.bodySmall?.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }

  /// It comes back: with the sign it had on its page.
  Widget _comesBack(BuildContext context) {
    final ink = Verdict.missed.ink(context.tutorColors);
    return Wrap(
      spacing: Space.sm,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        SizedBox.square(
          dimension: MediaQuery.textScalerOf(context).scale(_loop),
          child: AnimatedBuilder(
            animation: widget.opens,
            builder: (context, _) => CustomPaint(
              painter: VerdictSign(
                Verdict.missed,
                t: ((widget.opens.value - 0.6) / 0.4).clamp(0.0, 1.0),
                ink: ink,
                paper: SpeechBubble.fillFor(context.colors),
              ),
            ),
          ),
        ),
        GermanText(
          RoundEnd.again,
          style: context.text.labelMedium?.copyWith(color: ink),
        ),
        if (widget.help) const HelpLine(RoundEnd.againEn),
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
    // (Sentences stand under each other: there a column has to be told from the next.)
    final apart = lines.any((line) => line.holds.contains('\n'));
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
              Padding(
                padding: EdgeInsets.only(
                  bottom: apart && line != lines.last ? Space.sm : 0,
                ),
                child: GermanText(
                  line.holds,
                  style: style.copyWith(color: context.colors.onSurface),
                ),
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
    required this.shadows,
  }) : super(repaint: opens);

  final bool begun;
  final Animation<double> opens;

  /// Its dot, seen from the card.
  final Rect Function() from;
  final Color dot, paper;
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
  }

  @override
  bool shouldRepaint(_OpeningPaper old) =>
      old.begun != begun || old.dot != dot || old.paper != paper;
}
