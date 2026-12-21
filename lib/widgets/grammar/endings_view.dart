import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../placement/placement_items.dart';
import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../../topics/topic_models.dart';
import '../light.dart';
import '../placement/answer_card.dart';
import '../placement/placement_metrics.dart';
import '../speech_bubble.dart';
import '../spoken_language.dart';
import '../topics/step_cues.dart';
import '../topics/topic_parts.dart';
import 'answer_parts.dart';
import 'rule_words.dart';
import 'stage/stage_layout.dart';
import 'stage/stage_painter.dart';

/// Endungen (2026-12-21): a small table on its paper, the same word beside
/// "ich", "du", "er", and under it the endings to choose from. Row by row
/// the learner picks one: it flies up and docks onto the stem, and the next
/// row opens. At the end the whole table stands, its endings one under the
/// other, with what decides under it.
///
/// Right: the ending keeps a sage mark. Wrong: it docks, then rolls over
/// into the right one, which keeps the accent's mark: the rows to look at
/// again. The page waits for "Weiter": the table is there to be looked at.
/// With reduce motion an ending stands on its stem at once.
class EndingsStepView extends StatefulWidget {
  const EndingsStepView({
    super.key,
    required this.step,
    required this.help,
    required this.cues,
    required this.onAnswer,
  });

  final EndingsStep step;
  final bool help;
  final StepCues cues;

  /// The learner filled the table: every row right at the first try or not.
  final ValueChanged<bool> onAnswer;

  /// What it asks, by what is missing in its rows: a vowel in the middle of
  /// a word, a whole form, or an ending.
  static (String, String) headingOf(EndingsStep step) {
    bool opens(String s) => s.isNotEmpty && !s.startsWith(' ');
    bool closes(String s) => s.isEmpty || s.endsWith(' ');
    if (step.rows.any((r) => opens(r.after))) {
      return ('Welcher Vokal passt?', 'Which vowel fits?');
    }
    return step.rows.every((r) => closes(r.before))
        ? ('Welche Form passt?', 'Which form fits?')
        : ('Welche Endung passt?', 'Which ending fits?');
  }

  @override
  State<EndingsStepView> createState() => _EndingsStepViewState();
}

/// The table's measures: where every row, chip and letter stands.
class _Table {
  _Table(
    this.step, {
    required TextTheme text,
    required TextScaler scaler,
    required double width,
    required double screenWidth,
  }) : measure = StageMeasure(style: styleOf(text), scaler: scaler),
       who = StageMeasure(style: whoStyleOf(text), scaler: scaler) {
    final s = scaler.scale(1);
    rowHeight = (measure.height + 13 * s).ceilToDouble();
    head = 52 * s;
    final whoWidth = [for (final r in step.rows) who.width(r.who)]
        .reduce(math.max);
    final formWidth = [
      for (final r in step.rows)
        measure.width('${r.before}${r.ending}${r.after}'),
      // (An open slot is wider than most endings.)
      for (final r in step.rows)
        measure.width(r.before) + slotOf(r) + measure.width(r.after),
    ].reduce(math.max);
    final table = whoWidth + _between + formWidth;
    this.width = math.max(width, table + 2 * _pad);
    left = (this.width - table) / 2;
    formLeft = left + whoWidth + _between;
    paper = Rect.fromLTWH(
      0,
      0,
      this.width,
      head + rowHeight * step.rows.length + _pad * 0.6,
    );

    // The chips, in lines of as many as fit, each line in the middle.
    final sizes = [
      for (final o in step.offer)
        PlacementMetrics.card(
          PlacementOption(o),
          PlacementKind.gap,
          text: text,
          scaler: scaler,
          screenWidth: screenWidth,
        ),
    ];
    final lines = <List<int>>[[]];
    var line = 0.0;
    for (final (i, size) in sizes.indexed) {
      if (lines.last.isNotEmpty && line + _gap + size.width > this.width) {
        lines.add([]);
        line = 0;
      }
      line += (lines.last.isEmpty ? 0 : _gap) + size.width;
      lines.last.add(i);
    }
    var top = paper.bottom + Space.lg;
    chips = List.filled(sizes.length, Rect.zero);
    for (final line in lines) {
      final total =
          line.fold(0.0, (w, i) => w + sizes[i].width) +
          _gap * (line.length - 1);
      var x = (this.width - total) / 2;
      for (final i in line) {
        chips[i] = Offset(x, top) & sizes[i];
        x += sizes[i].width + _gap;
      }
      top += sizes[line.first].height + _gap;
    }
    chipsBottom = top - _gap;
    height = chipsBottom + Space.xs + PlacementMetrics.tapHeight * s;
  }

  static const _pad = 20.0, _between = 22.0, _gap = 8.0;

  static TextStyle styleOf(TextTheme text) =>
      text.titleMedium!.copyWith(fontSize: 18, height: 1.35);
  static TextStyle whoStyleOf(TextTheme text) =>
      text.bodyMedium!.copyWith(height: 1.35);

  final EndingsStep step;
  final StageMeasure measure, who;
  late final double rowHeight, head, width, height, left, formLeft;
  late final double chipsBottom;
  late final Rect paper;
  late final List<Rect> chips;

  /// An open slot's width in [row]: roomier for a whole form.
  double slotOf(EndingRow row) => math.max(
    34 * measure.scaler.scale(1),
    math.min(measure.width(row.ending) + 12, 64),
  );

  double rowTop(int i) => head + rowHeight * i;

  /// The top of the letters in row [i].
  double textTop(int i) => rowTop(i) + (rowHeight - measure.height) / 2;

  double endingLeft(int i) => formLeft + measure.width(step.rows[i].before);
}

class _EndingsStepViewState extends State<EndingsStepView>
    with TickerProviderStateMixin, StepTimers {
  static const _fly = Duration(milliseconds: 460);
  static const _mending = Duration(milliseconds: 620);

  late final _rows = widget.step.rows;
  late final _in = AnimationController(
    vsync: this,
    duration: RiseIn.total(widget.step.offer.length + 2),
  );
  late final _ring = AnimationController(vsync: this, duration: AppMotion.ring);

  /// The row's slot opens; what was picked flies to it and docks; a wrong
  /// one rolls over into the right one.
  late final _open = AnimationController(
    vsync: this,
    duration: AppMotion.standard,
  );
  late final _dock = AnimationController(vsync: this, duration: _fly);
  late final _mend = AnimationController(vsync: this, duration: _mending);

  /// Each row's mark, once its ending stands.
  late final _marks = [
    for (final _ in _rows)
      AnimationController(vsync: this, duration: AppMotion.standard),
  ];

  /// How each filled row went.
  final _right = <bool>[];

  /// The row to fill now, and what is on its way there.
  int get _row => _right.length;
  int? _picked;
  bool _begun = false, _waiting = false, _busy = false;
  bool get _full => _row == _rows.length;

  _Table? _table;
  (double, TextScaler)? _tableFor;

  @override
  bool get stepActive => widget.cues.active;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _begin();
  }

  @override
  void didUpdateWidget(EndingsStepView old) {
    super.didUpdateWidget(old);
    if (widget.cues.active && !old.cues.active) {
      _begin();
      resumeTimers();
    }
  }

  void _begin() {
    if (_begun || !widget.cues.active) return;
    _begun = true;
    if (context.reduceMotion || widget.cues.entered) {
      _in.value = 1;
      _open.value = 1;
    } else {
      unawaited(_in.forward());
      after(TopicTiming.cardIn, () => unawaited(_open.forward()));
    }
    widget.cues.onEntered();
  }

  @override
  void dispose() {
    for (final c in [_in, _ring, _open, _dock, _mend, ..._marks]) {
      c.dispose();
    }
    super.dispose();
  }

  /// The ending [i] of those offered, for the row that is open; null:
  /// "Weiß nicht".
  Future<void> _pick(int? i) async {
    if (_busy || _full) return;
    final row = _row;
    final right = i != null && widget.step.offer[i] == _rows[row].ending;
    if (right) unawaited(HapticFeedback.lightImpact());
    if (context.reduceMotion) return _stands(row, right);
    setState(() {
      _busy = true;
      _picked = i;
      _dock.value = 0;
      _mend.value = 0;
    });
    try {
      if (i != null) await _dock.forward().orCancel;
      if (!right) {
        // (Taken in, then it turns into the right one.)
        if (i != null) await _beat(const Duration(milliseconds: 260));
        if (mounted) await _mend.forward().orCancel;
      }
    } on TickerCanceled {
      return;
    }
    if (mounted) _stands(row, right);
  }

  Future<void> _beat(Duration d) {
    final done = Completer<void>();
    after(d, done.complete);
    return done.future;
  }

  /// Row [row] has its ending: the next one opens, or the table is full.
  void _stands(int row, bool right) {
    final reduce = context.reduceMotion;
    setState(() {
      _right.add(right);
      _picked = null;
      _busy = false;
      _open.value = reduce && !_full ? 1 : 0;
    });
    if (reduce) {
      _marks[row].value = 1;
    } else {
      unawaited(_marks[row].forward());
    }
    if (!_full) {
      if (!reduce) unawaited(_open.forward());
      return;
    }
    final all = !_right.contains(false);
    widget.onAnswer(all);
    if (all && !reduce) {
      after(TopicTiming.ringAfter, () => unawaited(_ring.forward(from: 0)));
    }
    after(
      reduce ? Duration.zero : AppMotion.standard,
      () => setState(() => _waiting = true),
    );
  }

  _Table _lay(BuildContext context, double width) {
    final scaler = MediaQuery.textScalerOf(context);
    if (_table == null || _tableFor != (width, scaler)) {
      _tableFor = (width, scaler);
      _table = _Table(
        widget.step,
        text: context.text,
        scaler: scaler,
        width: width,
        screenWidth: width + 2 * Space.lg,
      );
    }
    return _table!;
  }

  @override
  Widget build(BuildContext context) {
    final (de, en) = EndingsStepView.headingOf(widget.step);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StepHeading(de, english: en, help: widget.help),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.lg),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final table = _lay(context, constraints.maxWidth);
                final free = constraints.maxHeight - table.height;
                return Padding(
                  padding: EdgeInsets.only(
                    top: free > 0 ? math.min(Space.lg, free * 0.3) : 0,
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.topCenter,
                    child: SizedBox(
                      width: table.width,
                      height: table.height,
                      child: _stack(context, table),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        WaitingButton(shown: _waiting, onPressed: widget.cues.onNext),
      ],
    );
  }

  Widget _stack(BuildContext context, _Table table) {
    final scheme = context.colors;
    final count = table.chips.length + 2;
    final why = widget.step.why;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fromRect(
          rect: table.paper,
          child: RiseIn(
            progress: _in,
            index: 0,
            count: count,
            child: LightRing(
              progress: _ring,
              color: context.tutorColors.success,
              radius: 20,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: SpeechBubble.fillFor(scheme),
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: SpeechBubble.shadowsFor(scheme),
                ),
                child: Stack(
                  children: [
                    Positioned(
                      left: _Table._pad,
                      right: _Table._pad,
                      top: 0,
                      height: table.head,
                      child: _title(context),
                    ),
                    Positioned.fill(
                      child: ExcludeSemantics(
                        child: CustomPaint(
                          painter: _RowsPainter(
                            table: table,
                            right: _right,
                            picked: switch (_picked) {
                              final i? => widget.step.offer[i],
                              null => null,
                            },
                            busy: _busy,
                            open: _open,
                            dock: _dock,
                            mend: _mend,
                            marks: _marks,
                            colors: StageColors.of(context),
                            muted: scheme.onSurfaceVariant,
                            sage: context.tutorColors.successContainer,
                            onSage: context.tutorColors.onSuccessContainer,
                          ),
                        ),
                      ),
                    ),
                    for (var i = 0; i < _rows.length; i++)
                      Positioned(
                        left: 0,
                        right: 0,
                        top: table.rowTop(i),
                        height: table.rowHeight,
                        child: _said(i),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
        for (final (i, rect) in table.chips.indexed)
          Positioned.fromRect(
            rect: rect,
            child: RiseIn(
              progress: _in,
              index: i + 1,
              count: count,
              child: _chip(i, rect.size),
            ),
          ),
        Positioned(
          left: 0,
          right: 0,
          top: table.chipsBottom + Space.xs,
          child: RiseIn(
            progress: _in,
            index: count - 1,
            count: count,
            child: Center(
              child: UnsureButton(
                shown: !_full,
                onPressed: () => unawaited(_pick(null)),
              ),
            ),
          ),
        ),
        if (why != null)
          Positioned(
            left: 0,
            right: 0,
            top: table.paper.bottom + Space.md,
            child: AnswerWords(
              shown: _full,
              child: RuleWords(
                de: why.de,
                en: why.en,
                help: widget.help,
                large: true,
              ),
            ),
          ),
        // The letters on their way, over everything.
        if (_picked case final picked?)
          Positioned.fill(
            child: IgnorePointer(
              child: ExcludeSemantics(
                child: CustomPaint(
                  painter: _FlightPainter(
                    table: table,
                    text: widget.step.offer[picked],
                    from: table.chips[picked].center,
                    row: _row,
                    dock: _dock,
                    ink: scheme.onSurface,
                    chip: PlacementMetrics.wordStyle(context.text),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _title(BuildContext context) {
    final style = PlacementMetrics.wordStyle(context.text);
    return Semantics(
      container: true,
      attributedLabel: widget.help
          ? german(widget.step.word) + english(', ${widget.step.en}')
          : german(widget.step.word),
      excludeSemantics: true,
      child: Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: widget.step.word,
                  style: style.copyWith(color: context.colors.onSurface),
                ),
                if (widget.help)
                  TextSpan(
                    text: '   ${widget.step.en}',
                    style: context.text.bodySmall?.copyWith(
                      color: context.colors.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
            maxLines: 1,
          ),
        ),
      ),
    );
  }

  /// Row [i] for a screen reader: with its gap while it is open, whole once
  /// it is filled.
  Widget _said(int i) {
    final row = _rows[i];
    final filled = i < _row;
    return Semantics(
      container: true,
      liveRegion: i == _row,
      attributedLabel: german(
        '${row.who}: ${row.before}${filled ? row.ending : ' … '}${row.after}',
      ),
    );
  }

  Widget _chip(int i, Size size) => AnimatedOpacity(
    opacity: _full ? 0 : 1,
    duration: context.motion(TopicTiming.away),
    child: IgnorePointer(
      ignoring: _full,
      child: ExcludeSemantics(
        excluding: _full,
        child: PlacementCard(
          key: ValueKey('ending-$i'),
          option: PlacementOption(widget.step.offer[i]),
          kind: PlacementKind.gap,
          size: size,
          look: _picked == i ? CardLook.chosen : CardLook.idle,
          onTap: _busy || _full ? null : () => unawaited(_pick(i)),
        ),
      ),
    ),
  );
}

/// The rows: who, the form, and its ending where it stands by now.
class _RowsPainter extends CustomPainter {
  _RowsPainter({
    required this.table,
    required List<bool> right,
    required this.picked,
    required this.busy,
    required this.open,
    required this.dock,
    required this.mend,
    required this.marks,
    required this.colors,
    required this.muted,
    required this.sage,
    required this.onSage,
  }) : right = List.of(right),
       super(repaint: Listenable.merge([open, dock, mend, ...marks]));

  final _Table table;

  /// How each filled row went.
  final List<bool> right;

  /// What is docking in the open row; null with [busy]: "Weiß nicht".
  final String? picked;
  final bool busy;
  final Animation<double> open, dock, mend;
  final List<Animation<double>> marks;
  final StageColors colors;
  final Color muted, sage, onSage;

  /// Of the rows still to come, this much shows; the place of what is
  /// missing in them is this wide ("schl▢fst" is no word without it).
  static const _later = 0.4, _narrow = 15.0;

  static double _settle(double t) =>
      AppMotion.settle.transform(t.clamp(0.0, 1.0));
  static double _lerp(double a, double b, double t) => a + (b - a) * t;

  @override
  void paint(Canvas canvas, Size size) {
    for (final (i, row) in table.step.rows.indexed) {
      final top = table.textTop(i);
      final at = i < right.length
          ? 1.0
          : i == right.length
          ? _lerp(_later, 1, _settle(open.value))
          : _later;
      _text(
        canvas,
        row.who,
        table.who,
        Offset(table.left, top + (table.measure.height - table.who.height) / 2),
        muted.withValues(alpha: muted.a * at),
      );
      final ink = colors.ink.withValues(alpha: colors.ink.a * at);
      _text(
        canvas,
        row.before,
        table.measure,
        Offset(table.formLeft, top),
        ink,
      );
      if (i < right.length) {
        _filled(canvas, i, row, top);
      } else if (i == right.length) {
        _opened(canvas, i, row, top, ink);
      } else {
        final left = table.endingLeft(i);
        _slot(canvas, left, top, _narrow, _later);
        _text(
          canvas,
          row.after,
          table.measure,
          Offset(left + _narrow, top),
          ink,
        );
      }
    }
  }

  /// The place of an ending: a soft pill with a thin line, [shown] of it.
  void _slot(
    Canvas canvas,
    double left,
    double top,
    double width,
    double shown,
  ) {
    final box = RRect.fromRectAndRadius(
      Rect.fromLTRB(
        left + 1.5,
        top - 2,
        left + width - 1.5,
        top + table.measure.height + 2,
      ),
      Radius.circular(math.min(9, width / 2)),
    );
    canvas
      ..drawRRect(
        box,
        Paint()..color = colors.line.withValues(alpha: 0.08 * shown),
      )
      ..drawRRect(
        box,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = Hairline.state
          ..color = colors.line.withValues(alpha: 0.45 * shown),
      );
  }

  void _filled(Canvas canvas, int i, EndingRow row, double top) {
    final measure = table.measure;
    final lit = _settle(marks[i].value);
    final left = table.endingLeft(i), width = measure.width(row.ending);
    final fill = right[i] ? sage : colors.mark;
    _mark(canvas, left, top, width, fill.withValues(alpha: fill.a * lit));
    _text(
      canvas,
      row.ending,
      measure,
      Offset(left, top),
      Color.lerp(colors.ink, right[i] ? onSage : colors.onMark, lit)!,
    );
    _text(canvas, row.after, measure, Offset(left + width, top), colors.ink);
  }

  void _opened(Canvas canvas, int i, EndingRow row, double top, Color ink) {
    final measure = table.measure;
    final left = table.endingLeft(i);
    final picked = this.picked;
    final docked = _settle(dock.value);
    // How wide its place is: the slot, then what docks, then what is right.
    final opened = _settle(open.value);
    var width = _lerp(_narrow, table.slotOf(row), opened);
    if (picked != null) width = _lerp(width, measure.width(picked), docked);
    final roll = measure.height * 0.55;
    final m = mend.value;
    if (busy && m > 0) {
      final go = const Interval(0, 0.35, curve: Curves.easeOut).transform(m);
      final come = _settle(const Interval(0.2, 1).transform(m));
      if (picked != null && go < 1) {
        _text(
          canvas,
          picked,
          measure,
          Offset(left, top - roll * go),
          ink.withValues(alpha: ink.a * (1 - go)),
        );
      }
      _text(
        canvas,
        row.ending,
        measure,
        Offset(left, top + roll * (1 - come)),
        ink.withValues(alpha: ink.a * come),
      );
      width = _lerp(width, measure.width(row.ending), _settle(m));
    } else if (picked != null && dock.value >= 1) {
      _text(canvas, picked, measure, Offset(left, top), ink);
    }
    final shown =
        _lerp(_later, 1, opened) *
        (picked != null ? 1 - docked : 1) *
        (busy ? 1 - m : 1);
    if (shown > 0) _slot(canvas, left, top, width, shown);
    _text(canvas, row.after, measure, Offset(left + width, top), ink);
  }

  void _mark(Canvas canvas, double left, double top, double width, Color c) =>
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTRB(
            left - StagePainter.reach,
            top,
            left + width + StagePainter.reach,
            top + table.measure.height,
          ),
          const Radius.circular(6),
        ),
        Paint()..color = c,
      );

  static void _text(
    Canvas canvas,
    String text,
    StageMeasure measure,
    Offset at,
    Color color,
  ) {
    if (text.isEmpty) return;
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: measure.style.copyWith(color: color),
      ),
      textDirection: TextDirection.ltr,
      textScaler: measure.scaler,
      maxLines: 1,
    )..layout();
    painter
      ..paint(canvas, at)
      ..dispose();
  }

  @override
  bool shouldRepaint(_RowsPainter old) =>
      !identical(old.table, table) ||
      old.right.length != right.length ||
      old.picked != picked ||
      old.busy != busy ||
      old.colors != colors;
}

/// The ending on its way from its chip onto the stem.
class _FlightPainter extends CustomPainter {
  _FlightPainter({
    required this.table,
    required this.text,
    required this.from,
    required this.row,
    required this.dock,
    required this.ink,
    required this.chip,
  }) : super(repaint: dock);

  final _Table table;
  final String text;

  /// The middle of its chip.
  final Offset from;
  final int row;
  final Animation<double> dock;
  final Color ink;

  /// Its style on the chip.
  final TextStyle chip;

  @override
  void paint(Canvas canvas, Size size) {
    if (dock.value >= 1 || row >= table.step.rows.length) return;
    final p = AppMotion.settle.transform(dock.value);
    final measure = table.measure;
    final to = Offset(
      table.endingLeft(row) + measure.width(text) / 2,
      table.textTop(row) + measure.height / 2,
    );
    final style = TextStyle.lerp(chip, measure.style, p)!;
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: style.copyWith(color: ink),
      ),
      textDirection: TextDirection.ltr,
      textScaler: measure.scaler,
      maxLines: 1,
    )..layout();
    final at = Offset.lerp(from, to, p)!;
    painter
      ..paint(canvas, at - Offset(painter.width / 2, painter.height / 2))
      ..dispose();
  }

  @override
  bool shouldRepaint(_FlightPainter old) =>
      old.text != text || old.row != row || old.ink != ink;
}
