import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../../topics/topic_models.dart';
import '../exercise/answer_pill.dart';
import '../exercise/exercise_metrics.dart';
import '../exercise/exercise_page.dart';
import '../exercise/exercise_parts.dart';
import '../placement/answer_card.dart';
import '../spoken_language.dart';
import '../topics/step_cues.dart';
import '../topics/topic_parts.dart';
import 'stage/laid_text.dart';
import 'stage/stage_layout.dart';
import 'stage/stage_painter.dart';

/// Endungen (2026-12-21): a small table on its paper, the same word beside
/// "ich", "du", "er", and where the thumb is, the endings to choose from. Row
/// by row the learner picks one: it flies up and docks onto the stem, and the
/// next row opens. At the end the whole table stands, its endings one under
/// the other; those that are the same light up together, once; and under it
/// stands what decides.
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

/// The table's measures: where every row, pill and letter stands. The rows
/// from the paper's top left corner, the pills from the room's.
class _Table {
  /// Its letters as large as they can be, its rows as far apart.
  factory _Table.of(
    EndingsStep step, {
    required TextTheme text,
    required TextScaler scaler,
    required PageRoom room,
    required bool help,
  }) {
    late _Table table;
    for (final way in _ways) {
      for (final air in [16.0, 10.0, 5.0]) {
        table = _Table._(
          step,
          text: text,
          scaler: scaler,
          room: room,
          help: help,
          size: way.size,
          beside: way.beside,
          between: way.between,
          air: air,
        );
        if (table._fits == null) break;
        if (!table.zones.scrolls) break;
      }
      if (table._fits != null) break;
    }
    return table;
  }

  _Table._(
    this.step, {
    required TextTheme text,
    required TextScaler scaler,
    required PageRoom room,
    required bool help,
    required double size,
    required double beside,
    required double between,
    required double air,
  }) : measure = StageMeasure(style: styleOf(text, size), scaler: scaler),
       who = StageMeasure(style: whoStyleOf(text, beside), scaler: scaler) {
    final s = math.min(scaler.scale(1), 1.4);
    rowHeight = (measure.height + air * s).ceilToDouble();
    head = (measure.height + (air + 8) * s).ceilToDouble();
    final whoWidth = [for (final r in step.rows) who.width(r.who)]
        .reduce(math.max);
    final formWidth = [
      for (final r in step.rows)
        measure.width('${r.before}${r.ending}${r.after}'),
      // (An open slot is wider than most endings.)
      for (final r in step.rows)
        measure.width(r.before) + slotOf(r) + measure.width(r.after),
    ].reduce(math.max);
    final width = room.width - 2 * ExerciseMetrics.side;
    final table = whoWidth + between + formWidth;
    _fits = table <= width - 2 * (between < 22 ? 12 : ExerciseMetrics.inset)
        ? table
        : null;
    left = (width - table) / 2;
    formLeft = left + whoWidth + between;
    final paper = (head + rowHeight * step.rows.length + 12).ceilToDouble();
    pills = PillRows.of(
      step.offer,
      text: text,
      scaler: scaler,
      width: width,
      most: math.max(
        room.height / 3,
        room.height - paper - ExerciseMetrics.between - ExerciseMetrics.last,
      ),
    );
    zones = PageZones.of(
      room,
      paper: paper,
      answers: pills.height,
      reason: PageReason.heightOf(
        decides: step.why,
        help: help,
        text: text,
        scaler: scaler,
        width: width - 2 * ExerciseMetrics.inset,
      ),
    );
  }

  /// How large the letters may be, who is beside them, and how far apart: the
  /// smallest only where a row would be wider than the paper.
  static const _ways = [
    (size: 22.0, beside: 17.0, between: 22.0),
    (size: 20.0, beside: 16.0, between: 22.0),
    (size: 20.0, beside: 15.0, between: 14.0),
    (size: 18.0, beside: 14.0, between: 14.0),
    (size: 16.0, beside: 13.0, between: 12.0),
    (size: 14.0, beside: 12.0, between: 12.0),
    (size: 12.0, beside: 11.0, between: 10.0),
    (size: 10.0, beside: 10.0, between: 8.0),
  ];

  static TextStyle styleOf(TextTheme text, double size) =>
      text.titleMedium!.copyWith(fontSize: size, height: 1.35);
  static TextStyle whoStyleOf(TextTheme text, double size) =>
      text.bodyMedium!.copyWith(fontSize: size, height: 1.35);

  final EndingsStep step;
  final StageMeasure measure, who;
  late final double rowHeight, head, left, formLeft;

  /// Null: a row is wider than the paper.
  late final double? _fits;
  late final PillRows pills;
  late final PageZones zones;

  Rect pillAt(int i) => pills.pills[i].shift(zones.answers.topLeft);

  /// An open slot's width in [row]: roomier for a whole form.
  double slotOf(EndingRow row) => math.max(
    1.5 * measure.scaler.scale(measure.style.fontSize!),
    math.min(measure.width(row.ending) + 12, 64),
  );

  double rowTop(int i) => head + rowHeight * i;

  /// The top of the letters in row [i].
  double textTop(int i) => rowTop(i) + (rowHeight - measure.height) / 2;

  double endingLeft(int i) => formLeft + measure.width(step.rows[i].before);
}

class _EndingsStepViewState extends State<EndingsStepView>
    with TickerProviderStateMixin, StepTimers {
  static const _fly = ExerciseTiming.way;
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

  /// The rows whose endings are the same, once more together, one group after
  /// the other, as the table is full.
  late final _groups = <List<int>>[
    for (final ending in {for (final r in _rows) r.ending})
      [
        for (final (i, r) in _rows.indexed)
          if (r.ending == ending) i,
      ],
  ].where((rows) => rows.length > 1).toList();
  late final _alike = AnimationController(
    vsync: this,
    duration: _together * math.max(1, _groups.length),
  );
  static const _together = Duration(milliseconds: 640);
  final _scroll = ScrollController();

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
  bool _begun = false, _busy = false;
  bool get _full => _row == _rows.length;

  _Table? _table;
  (PageRoom, TextScaler)? _tableFor;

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
    for (final c in [_in, _ring, _open, _dock, _mend, _alike, ..._marks]) {
      c.dispose();
    }
    _scroll.dispose();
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
      _reveal(_row);
      return;
    }
    final all = !_right.contains(false);
    widget.onAnswer(all);
    if (all && !reduce) {
      after(TopicTiming.ringAfter, () => unawaited(_ring.forward(from: 0)));
    }
    // (The table is there to be looked at, from its top.)
    if (_groups.isNotEmpty && !reduce) {
      after(TopicTiming.ringAfter, () => unawaited(_alike.forward()));
    }
  }

  /// On a table that is longer than its window: row [i] comes into sight, and
  /// the one after it.
  void _reveal(int i) {
    final table = _table;
    if (table == null || !table.zones.scrolls || !_scroll.hasClients) return;
    final at = _scroll.position;
    final top = table.zones.paper.top + table.rowTop(i);
    final low = top + table.rowHeight * 2 - at.viewportDimension;
    final to = math
        .max(at.pixels, math.min(low, top))
        .clamp(0.0, at.maxScrollExtent)
        .toDouble();
    if ((to - at.pixels).abs() < 1) return;
    if (context.reduceMotion) {
      at.jumpTo(to);
    } else {
      unawaited(
        at.animateTo(to, duration: ExerciseTiming.way, curve: AppMotion.settle),
      );
    }
  }

  PageZones _lay(BuildContext context, PageRoom room) {
    final scaler = MediaQuery.textScalerOf(context);
    if (_table == null || _tableFor != (room, scaler)) {
      _tableFor = (room, scaler);
      _table = _Table.of(
        widget.step,
        text: context.text,
        scaler: scaler,
        room: room,
        help: widget.help,
      );
    }
    return _table!.zones;
  }

  @override
  Widget build(BuildContext context) {
    final (de, en) = EndingsStepView.headingOf(widget.step);
    return ExercisePage(
      task: de,
      taskEn: en,
      help: widget.help,
      answered: _full,
      zones: _lay,
      scroll: _scroll,
      paper: (context, zones) => RiseIn(
        progress: _in,
        index: 0,
        count: widget.step.offer.length + 1,
        child: _paper(context, _table!),
      ),
      reason: switch (widget.step.why) {
        final why? => PageReason(shown: _full, help: widget.help, decides: why),
        null => null,
      },
      over: (context, zones) => _over(context, _table!),
      foot: PageFoot(
        step: _full ? FootStep.next : FootStep.unsure,
        onUnsure: () => unawaited(_pick(null)),
        onNext: widget.cues.onNext,
      ),
    );
  }

  Widget _paper(BuildContext context, _Table table) {
    final scheme = context.colors;
    return PagePaper(
      height: table.zones.paper.height,
      ring: _ring,
      child: SizedBox(
        height: table.zones.paper.height,
        child: Stack(
          children: [
            Positioned(
              left: ExerciseMetrics.inset,
              right: ExerciseMetrics.inset,
              top: 0,
              height: table.head,
              child: _title(context, table),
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
                    groups: _groups,
                    alike: _alike,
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
    );
  }

  List<Widget> _over(BuildContext context, _Table table) => [
    for (var i = 0; i < widget.step.offer.length; i++)
      Positioned.fromRect(
        rect: table.pillAt(i),
        child: RiseIn(
          progress: _in,
          index: i + 1,
          count: widget.step.offer.length + 1,
          child: _pill(i, table),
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
                from: table.pillAt(picked).center,
                row: _row,
                dock: _dock,
                scroll: _scroll,
                ink: context.colors.onSurface,
              ),
            ),
          ),
        ),
      ),
  ];

  Widget _title(BuildContext context, _Table table) {
    final style = table.measure.style;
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

  Widget _pill(int i, _Table table) => AnimatedOpacity(
    opacity: _full ? 0 : 1,
    duration: context.motion(TopicTiming.away),
    child: IgnorePointer(
      ignoring: _full,
      child: ExcludeSemantics(
        excluding: _full,
        child: AnswerPill(
          key: ValueKey('ending-$i'),
          text: widget.step.offer[i],
          style: ExerciseMetrics.answerStyle(context.text, table.pills.size),
          look: _picked == i ? CardLook.chosen : CardLook.offered,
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
    required this.groups,
    required this.alike,
    required this.colors,
    required this.muted,
    required this.sage,
    required this.onSage,
  }) : right = List.of(right),
       super(repaint: Listenable.merge([open, dock, mend, alike, ...marks]));

  final _Table table;

  /// How each filled row went.
  final List<bool> right;

  /// What is docking in the open row; null with [busy]: "Weiß nicht".
  final String? picked;
  final bool busy;
  final Animation<double> open, dock, mend;
  final List<Animation<double>> marks;

  /// Rows with the same ending, and their moment together.
  final List<List<int>> groups;
  final Animation<double> alike;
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
          ..color = colors.line.withValues(alpha: EmptyPlace.edge * shown),
      );
  }

  void _filled(Canvas canvas, int i, EndingRow row, double top) {
    final measure = table.measure;
    final lit = _settle(marks[i].value);
    final left = table.endingLeft(i), width = measure.width(row.ending);
    final fill = right[i] ? sage : colors.mark;
    // Together with the others that are the same: a line around it, and it
    // swells a little.
    final together = _together(i);
    _mark(
      canvas,
      left,
      top,
      width,
      fill.withValues(alpha: fill.a * lit),
      swell: 2.5 * together,
      line: colors.line.withValues(alpha: 0.8 * together),
    );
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

  /// How brightly row [i] shines with those that have its ending.
  double _together(int i) {
    final n = groups.indexWhere((rows) => rows.contains(i));
    if (n < 0 || alike.value <= 0 || alike.value >= 1) return 0;
    final t = alike.value * groups.length - n;
    return t <= 0 || t >= 1 ? 0 : math.sin(math.pi * t);
  }

  void _mark(
    Canvas canvas,
    double left,
    double top,
    double width,
    Color fill, {
    double swell = 0,
    Color? line,
  }) {
    final box = RRect.fromRectAndRadius(
      Rect.fromLTRB(
        left - StagePainter.reach,
        top,
        left + width + StagePainter.reach,
        top + table.measure.height,
      ).inflate(swell).translate(swell, 0),
      const Radius.circular(6),
    );
    canvas.drawRRect(box, Paint()..color = fill);
    if (line == null || line.a == 0) return;
    canvas.drawRRect(
      box,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = Hairline.state
        ..color = line,
    );
  }

  static void _text(
    Canvas canvas,
    String text,
    StageMeasure measure,
    Offset at,
    Color color,
  ) {
    if (text.isEmpty) return;
    LaidText.shared
        .of(
          text,
          measure.style.copyWith(
            color: color.withValues(alpha: LaidText.step(color.a)),
          ),
          measure.scaler,
        )
        .paint(canvas, at);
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
    required this.scroll,
    required this.ink,
  }) : super(repaint: Listenable.merge([dock, scroll]));

  final _Table table;
  final String text;

  /// The middle of its pill.
  final Offset from;
  final int row;
  final Animation<double> dock;

  /// How far the table is scrolled.
  final ScrollController scroll;
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    if (dock.value >= 1 || row >= table.step.rows.length) return;
    final p = AppMotion.settle.transform(dock.value);
    final measure = table.measure;
    final to =
        table.zones.paper.topLeft +
        Offset(
          table.endingLeft(row) + measure.width(text) / 2,
          table.textTop(row) +
              measure.height / 2 -
              (scroll.hasClients ? scroll.offset : 0),
        );
    final at = Offset.lerp(from, to, p)!;
    // (Laid out once, as it stands in its row; drawn as large as it is.)
    final start = table.pills.size / measure.style.fontSize!;
    final laid = LaidText.shared.of(
      text,
      measure.style.copyWith(color: ink),
      measure.scaler,
    );
    canvas
      ..save()
      ..translate(at.dx, at.dy)
      ..scale(start + (1 - start) * p);
    laid.paint(canvas, Offset(-laid.width / 2, -laid.height / 2));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_FlightPainter old) =>
      old.text != text ||
      old.row != row ||
      old.ink != ink ||
      !identical(old.table, table);
}
