import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../../topics/topic_models.dart';
import '../exercise/answer_pill.dart';
import '../exercise/exercise_metrics.dart';
import '../exercise/exercise_page.dart';
import '../exercise/exercise_parts.dart';
import '../exercise/in_hand.dart';
import '../exercise/shows_once.dart';
import '../exercise/verdict.dart';
import '../placement/answer_card.dart';
import '../spoken_language.dart';
import '../topics/step_cues.dart';
import '../topics/topic_parts.dart';
import 'stage/laid_text.dart';
import 'stage/stage_layout.dart';
import 'stage/stage_painter.dart';

/// Endungen (2026-12-21): a small table on its paper, the same word beside
/// "ich", "du", "er", and where the thumb is, the endings to choose from. Row
/// by row the learner carries one to the open stem, throws it there or taps it
/// ([InHand]): it docks onto the stem. Its pill stays, for it can be needed
/// again. The next row is open at once, and can be filled while others still
/// fly. At the end the whole table stands, its endings one under the other;
/// those that are the same light up together, once; and under it stands what
/// decides.
///
/// Right: the ending keeps a sage mark. Wrong: it docks, then rolls over
/// into the right one, which keeps the mark of what was put right (amber, its edge
/// a broken line): the rows to look at again. The page waits for the learner: the
/// table is there to be looked at.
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

  /// How a row looks before its turn: grey, and its place has only a line. (Its
  /// words hold 4.5:1 on the paper, the line 3:1: the table is there to be read then,
  /// too.)
  static ({Color words, Color line}) waiting(Color muted) => (
    words: muted.withValues(alpha: muted.a * 0.8),
    line: muted.withValues(alpha: muted.a * 0.65),
  );

  @override
  State<EndingsStepView> createState() => _EndingsStepViewState();
}

/// The table's measures: where every row, pill and letter stands. The rows
/// from the paper's top left corner, the pills from the room's.
class _Table {
  /// Its letters as large as they can be, its rows as far apart. (On a page with
  /// the height for it larger still, as long as nothing has to be scrolled.)
  factory _Table.of(
    EndingsStep step, {
    required TextTheme text,
    required TextScaler scaler,
    required PageRoom room,
    required bool help,
  }) {
    late _Table table;
    final larger = [
      for (final size in ExerciseMetrics.larger(
        scaler,
        tall: room.tall,
        sizes: const [28, 25],
      ))
        (size: size, beside: 0.72 * size, between: 24.0),
    ];
    for (final way in [...larger, ..._ways]) {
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
      if (table._fits != null &&
          !(larger.contains(way) && table.zones.scrolls)) {
        break;
      }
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
        room.free / 3,
        room.free - paper - ExerciseMetrics.between - ExerciseMetrics.last,
      ),
    );
    final inner = width - 2 * ExerciseMetrics.inset;
    zones = PageZones.of(
      room,
      paper: paper,
      answers: pills.height,
      reason: PageReason.heightOf(
        decides: step.why,
        help: help,
        text: text,
        scaler: scaler,
        width: inner,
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

  /// Where an ending so wide stands on the stem of row [i], from the room's
  /// top left corner while the table isn't scrolled: as large as its mark.
  Rect markAt(int i, double width) => Rect.fromLTRB(
    endingLeft(i) - StagePainter.reach,
    textTop(i),
    endingLeft(i) + width + StagePainter.reach,
    textTop(i) + measure.height,
  ).shift(zones.paper.topLeft);

  /// The place of what is missing in a row still to come is this wide
  /// ("schl▢fst" is no word without it); one that opens for an ending is this
  /// much wider than that.
  static const narrow = 15.0, roomier = 12.0;
}

/// A copy of one of the endings offered, away from its pill: in the hand, on
/// its way to a row, or back.
class _Tile {
  _Tile(this.ending, TickerProvider vsync)
    : body = TileBody(vsync),
      lift = AnimationController(vsync: vsync, duration: AppMotion.quick);

  /// Which one of them.
  final int ending;
  final TileBody body;
  final AnimationController lift;

  /// How far the table was scrolled when it set off to its row.
  double from = 0;

  void dispose() {
    body.dispose();
    lift.dispose();
  }
}

/// What has become of a row: nothing is in it yet; what was picked is on its
/// way; it is on the stem; the right one comes in for it; that stands.
enum _Now { waits, flies, docked, turns, stands }

/// A row of the table on its way.
class _Line {
  _Line(TickerProvider vsync)
    : open = AnimationController(vsync: vsync, duration: AppMotion.standard),
      land = AnimationController(vsync: vsync, duration: ExerciseTiming.joins),
      mend = AnimationController(vsync: vsync, duration: _rolls),
      mark = AnimationController(vsync: vsync, duration: AppMotion.standard),
      width = AnimationController.unbounded(vsync: vsync, value: _Table.narrow);

  /// One ending rolls away, the other in.
  static const _rolls = Duration(milliseconds: 620);

  _Now now = _Now.waits;

  /// What was picked for it (null: "Weiß nicht"), and whether that was right.
  _Tile? tile;
  bool right = false;

  /// Its turn has come; what was picked becomes a part of the word; a wrong
  /// one rolls over into the right one; its mark.
  final AnimationController open, land, mend, mark;

  /// How wide the place of its ending is.
  final AnimationController width;

  late final all = [open, land, mend, mark, width];
}

class _EndingsStepViewState extends State<EndingsStepView>
    with TickerProviderStateMixin, StepTimers {
  late final _rows = widget.step.rows;
  late final _lines = [for (final _ in _rows) _Line(this)];
  late final _in = AnimationController(
    vsync: this,
    duration: RiseIn.total(widget.step.offer.length + 2),
  );
  late final _ring = AnimationController(vsync: this, duration: AppMotion.ring);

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

  /// An ending is in the hand: the open row's place brightens for it.
  late final _expects = AnimationController(
    vsync: this,
    duration: AppMotion.quick,
  );
  final _scroll = ScrollController();

  /// The row to fill now; as many as there are once the table is full.
  int _row = 0;
  bool get _full => _row == _rows.length;

  /// [_ready]: an answer counts. [_told]: the table is full, and all of it
  /// stands.
  bool _begun = false, _ready = true, _told = false;

  /// Each pill's copy, once it was needed, and which of them are away: in the
  /// hand, or on their way back from there.
  final _copies = <int, _Tile>{};
  final _away = <int>{};

  /// The one in the learner's hand, where it was picked up, whether it has been
  /// carried at all and is near its place.
  _Tile? _held;
  Offset _heldAt = Offset.zero;
  bool _carried = false, _near = false;

  /// The pills, each at its place; but as they show themselves what can be done with
  /// them ([_rises]).
  late final _pills = [for (final _ in widget.step.offer) TileBody(this)];
  bool _shown = false;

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
    _begin();
    if (widget.cues.active && !old.cues.active) {
      resumeTimers();
    }
  }

  void _begin() {
    if (_begun || !widget.cues.comes) return;
    _begun = true;
    if (context.reduceMotion || widget.cues.stands) {
      _in.value = _lines.first.open.value = 1;
    } else {
      unawaited(_in.forward());
      after(TopicTiming.cardIn, () => _opens(0));
    }
    widget.cues.onEntered();
  }

  @override
  void dispose() {
    for (final c in [
      _in,
      _ring,
      _alike,
      _expects,
      for (final line in _lines) ...line.all,
    ]) {
      c.dispose();
    }
    for (final tile in [..._copies.values, for (final l in _lines) ?l.tile]) {
      tile.dispose();
    }
    for (final pill in _pills) {
      pill.dispose();
    }
    _scroll.dispose();
    super.dispose();
  }

  double get _offset => _scroll.hasClients ? _scroll.offset : 0;
  String _textOf(_Tile tile) => widget.step.offer[tile.ending];

  // ---- The rows' places -----------------------------------------------------

  /// Row [i]'s turn has come.
  void _opens(int i) {
    if (context.reduceMotion) {
      _lines[i].open.value = 1;
    } else {
      unawaited(_lines[i].open.forward());
    }
    _widens(i);
  }

  /// How wide the place of row [i]'s ending is now.
  double _widthOf(int i) {
    final line = _lines[i], table = _table!, measure = table.measure;
    switch (line.now) {
      case _Now.turns || _Now.stands:
        return measure.width(_rows[i].ending);
      case _Now.docked:
        return measure.width(_textOf(line.tile!));
      case _Now.flies || _Now.waits:
        if (line.open.isDismissed) return _Table.narrow;
        // (Wide enough for what comes; for a short one it is already.)
        final comes = line.tile ?? (_near ? _held : null);
        return math.max(
          table.slotOf(_rows[i]),
          comes == null ? 0 : measure.width(_textOf(comes)) + _Table.roomier,
        );
    }
  }

  void _widens(int i) {
    final width = _lines[i].width, to = _widthOf(i);
    if (context.reduceMotion) {
      width.value = to;
    } else {
      unawaited(
        width.animateTo(
          to,
          duration: ExerciseTiming.way,
          curve: AppMotion.settle,
        ),
      );
    }
  }

  // ---- In the hand ----------------------------------------------------------

  /// All of them rise towards the table, one after the other, and the place that is
  /// open there expects them.
  void _rises() {
    setState(() => _shown = true);
    _runs(_expects, 1);
    for (var i = 0; i < _pills.length; i++) {
      after(context.motion(ExerciseTiming.showsNext * i), () {
        if (_shown) _sends(i, -ExerciseMetrics.shows);
      });
    }
  }

  void _settles() {
    setState(() => _shown = false);
    if (_held == null) _runs(_expects, 0);
    for (var i = 0; i < _pills.length; i++) {
      _sends(i, 0);
    }
  }

  /// Pill [i] goes to its place, or so far [down] from it.
  void _sends(int i, double down) {
    final to = _table!.pillAt(i).shift(Offset(0, down));
    context.reduceMotion ? _pills[i].stand(to) : _pills[i].go(to);
  }

  InFinger _handOn(int i) => InFinger(
    onTake: () => _take(i),
    onMove: (way) => _carry(i, way),
    onLet: (speed) => _let(i, speed),
  );

  /// The copy of ending [i], from its pill.
  _Tile _copyOf(int i) =>
      (_copies[i] ??= _Tile(i, this))..body.stand(_pills[i].rect);

  void _take(int i) {
    InHand.felt();
    // (While another finger holds one, the others can only be tapped.)
    if (_held != null) return;
    setState(() {
      _held = _copyOf(i);
      _away.add(i);
      _heldAt = _held!.body.at;
      _carried = _near = false;
    });
    _lifts(_held!, 1);
  }

  void _carry(int i, Offset way) {
    final tile = _held;
    if (tile == null || tile.ending != i) return;
    tile.body.follow(_heldAt + way);
    // (A finger that only taps opens nothing.)
    if (_full || !_carried && way.distance < InHand.slop) return;
    _carried = true;
    KnownGestures.current.add(Gesture.endings);
    final at = tile.body.at + Offset(0, _offset);
    final near =
        Magnet.pills(
          [_placeOf(tile)],
          rest: _table!.pillAt(i).center + Offset(0, _offset),
        ).nearest(at, now: _near ? 0 : null) !=
        null;
    if (near == _near) return;
    setState(() => _near = near);
    _widens(_row);
    if (near) InHand.felt();
  }

  /// Where [tile] would stand in the open row, on a table that isn't scrolled.
  Rect _placeOf(_Tile tile) =>
      _table!.markAt(_row, _table!.measure.width(_textOf(tile)));

  /// It is let go: at the open row, or thrown at the table; else it goes back
  /// to its pill.
  void _let(int i, Offset? speed) {
    final tile = _held;
    if (tile == null || tile.ending != i) return;
    var docks = false;
    if (speed != null && _ready && !_full) {
      final at = tile.body.at, up = Offset(0, -_offset);
      docks = _near
          // (Thrown back down, it isn't to stay there.)
          ? speed.dy < InHand.flick || speed.dy <= speed.dx.abs()
          : InHand.throwsAt(_table!.zones.paper.shift(up), at, speed) ||
                InHand.thrownTo([_placeOf(tile).center + up], at, speed) !=
                    null;
    }
    docks ? _pick(i, speed: speed) : _goesBack(tile, speed ?? Offset.zero);
  }

  void _tap(int i) {
    if (_ready) return _pick(i);
    if (_held case final tile? when tile.ending == i) {
      _goesBack(tile, Offset.zero);
    }
  }

  void _goesBack(_Tile tile, Offset speed) {
    setState(() {
      if (identical(tile, _held)) _putDown();
      if (context.reduceMotion) _away.remove(tile.ending);
    });
    if (!context.reduceMotion) {
      // (There it lies exactly on its pill, which looks the same by then.)
      tile.body.go(
        _table!.pillAt(tile.ending),
        speed: speed,
        near: 0.5,
        onDock: () => setState(() => _away.remove(tile.ending)),
      );
    }
    if (!_full) _widens(_row);
  }

  /// Nothing is in the hand any more.
  void _putDown() {
    if (_held case final tile?) _lifts(tile, 0);
    _held = null;
    _near = false;
  }

  void _lifts(_Tile tile, double to) {
    _runs(tile.lift, to);
    _runs(_expects, to);
  }

  void _runs(AnimationController c, double to) =>
      context.reduceMotion ? c.value = to : unawaited(c.animateTo(to));

  // ---- Answers --------------------------------------------------------------

  /// The ending [i] of those offered is for the open row, let go with [speed];
  /// null: "Weiß nicht". The next row is open at once.
  void _pick(int? i, {Offset? speed}) {
    if (_full || !_ready) return;
    final at = _row, line = _lines[at], reduce = context.reduceMotion;
    setState(() {
      if (i != null) {
        final held = _held?.ending == i;
        line.tile = held ? _held : _copyOf(i);
        _copies.remove(i);
        _away.remove(i);
        if (held) _putDown();
      }
      line
        ..right = i != null && widget.step.offer[i] == _rows[at].ending
        ..now = _Now.flies;
      _ready = false;
      _row++;
    });
    if (_held case final other? when _full) _goesBack(other, Offset.zero);
    // (Sooner than that, a second tap is a slip.)
    after(InHand.slip, () => _ready = true);
    if (_full) {
      widget.onAnswer(_lines.every((l) => l.right));
    } else {
      _near = false;
      _opens(_row);
      _reveal(_row);
    }
    final tile = line.tile;
    if (reduce) return _stands(line);
    if (tile == null) return _turns(line);
    _widens(at);
    tile
      ..from = _offset
      ..body.go(
        _table!
            .markAt(at, _table!.measure.width(_textOf(tile)))
            .shift(Offset(0, -_offset)),
        speed: speed,
        onDock: () => _docks(line),
      );
  }

  /// What was picked is on the stem. (A wrong one is seen there, then it turns into
  /// the right one.)
  void _docks(_Line line) {
    if (line.now != _Now.flies) return;
    unawaited(line.land.forward());
    if (line.right) return _stands(line);
    setState(() => line.now = _Now.docked);
    _widens(_lines.indexOf(line));
    after(ExerciseTiming.seesWrong, () => _turns(line));
  }

  /// The right ending rolls in.
  void _turns(_Line line) {
    if (line.now == _Now.stands) return;
    setState(() => line.now = _Now.turns);
    _widens(_lines.indexOf(line));
    unawaited(line.land.forward());
    unawaited(line.mend.forward().whenComplete(() => _stands(line)));
  }

  /// The right ending stands in it; at the last one, the whole table does.
  void _stands(_Line line) {
    if (!mounted || line.now == _Now.stands) return;
    final reduce = context.reduceMotion;
    setState(() {
      line.now = _Now.stands;
      _told = _lines.every((l) => l.now == _Now.stands);
    });
    _widens(_lines.indexOf(line));
    if (reduce) {
      line.land.value = line.mark.value = 1;
      if (!line.right) line.mend.value = 1;
    } else {
      unawaited(line.mark.forward());
    }
    final all = _lines.every((l) => l.right);
    if (_told && all) {
      InHand.right();
    } else if (line.right) {
      InHand.docked();
    }
    if (!_told || reduce) return;
    if (all) {
      after(TopicTiming.ringAfter, () => unawaited(_ring.forward(from: 0)));
    }
    // (The table is there to be looked at, from its top.)
    if (_groups.isNotEmpty) {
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
      _settle();
    }
    return _table!.zones;
  }

  /// The page was measured anew: every row is as it will be at once, and what
  /// was in the hand is with its pill again.
  void _settle() {
    final going = <_Line>[];
    _held?.lift.value = _expects.value = 0;
    _held = null;
    _near = false;
    _away.clear();
    for (final (i, pill) in _pills.indexed) {
      pill.stand(_table!.pillAt(i));
    }
    for (final (i, line) in _lines.indexed) {
      if (line.tile case final tile? when line.now != _Now.stands) {
        final width = _table!.measure.width(_textOf(tile));
        tile
          ..from = 0
          ..body.stand(_table!.markAt(i, width));
        going.add(line);
      }
      line.width.value = _widthOf(i);
    }
    if (going.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      for (final line in going) {
        line.land.value = 1;
        if (!line.right) line.mend.value = 1;
        _stands(line);
      }
    });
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
      carrying: _held != null,
      shows: GestureShow(
        Gesture.endings,
        ready: widget.cues.active && _row == 0,
        steps: [_rises],
        ends: _settles,
      ),
      paper: (context, zones) => RiseIn(
        progress: _in,
        index: 0,
        count: widget.step.offer.length + 1,
        child: _paper(context, _table!),
      ),
      verdict: _told
          ? Verdict.ofAll([for (final line in _lines) line.right])
          : null,
      verdicts: const [Verdict.right, Verdict.some],
      reason: switch (widget.step.why) {
        final why? => PageReason(shown: _told, help: widget.help, decides: why),
        null => null,
      },
      over: (context, zones) => _over(context, _table!),
      foot: PageFoot(
        step: _full ? FootStep.next : FootStep.unsure,
        onUnsure: () => _pick(null),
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
                    lines: _lines,
                    row: _row,
                    expects: _expects,
                    groups: _groups,
                    alike: _alike,
                    colors: StageColors.of(context),
                    muted: scheme.onSurfaceVariant,
                    sage: context.tutorColors.successContainer,
                    onSage: context.tutorColors.onSuccessContainer,
                    mended: exerciseLook(
                      CardLook.reveal,
                      scheme: scheme,
                      tutor: context.tutorColors,
                    ),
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
    for (final (i, pill) in _pills.indexed)
      CarriedTile(
        body: pill,
        child: RiseIn(
          progress: _in,
          index: i + 1,
          count: widget.step.offer.length + 1,
          child: _pill(i, table),
        ),
      ),
    // What is away from its pill, over everything; what is in the hand, over
    // that.
    for (final (tile, line) in [
      for (final line in _lines)
        if (line.tile case final tile? when line.land.value < 1) (tile, line),
      for (final i in _away)
        if (i != _held?.ending) (_copies[i]!, null),
      if (_held case final tile?) (tile, null),
    ])
      Positioned.fill(
        key: ObjectKey(tile),
        child: IgnorePointer(
          child: ExcludeSemantics(
            child: RepaintBoundary(
              child: CustomPaint(
                painter: _TilePainter(
                  tile: tile,
                  line: line,
                  table: table,
                  text: _textOf(tile),
                  scroll: _scroll,
                  colors: StageColors.of(context),
                  onSage: context.tutorColors.onSuccessContainer,
                ),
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
  /// it is filled, and then whether that wasn't known. The open one says first how
  /// the one before it went.
  Widget _said(int i) {
    String whole(int i) =>
        '${_rows[i].before}${_rows[i].ending}${_rows[i].after}';
    final EndingRow(:who, :before, :after) = _rows[i];
    final open = i == _row, line = _lines[i];
    return Semantics(
      container: true,
      liveRegion: open,
      attributedLabel: german(
        [
          if (open && i > 0)
            Verdict.before(right: _lines[i - 1].right, its: whole(i - 1)),
          '$who: ',
          line.now == _Now.stands ? whole(i) : '$before … $after',
          if (line.now == _Now.stands && !line.right)
            ', ${Verdict.missed.de.toLowerCase()}',
        ].join(),
      ),
    );
  }

  Widget _pill(int i, _Table table) => AnimatedOpacity(
    opacity: _full ? 0 : 1,
    duration: context.motion(ExerciseTiming.leaves),
    child: IgnorePointer(
      ignoring: _full,
      child: ExcludeSemantics(
        excluding: _full,
        child: AnswerPill(
          key: ValueKey('ending-$i'),
          text: widget.step.offer[i],
          style: ExerciseMetrics.answerStyle(context.text, table.pills.size),
          look: _isLit(i) ? CardLook.chosen : CardLook.offered,
          onTap: _full ? null : () => _tap(i),
          hand: _handOn(i),
          held: _shown,
        ),
      ),
    ),
  );

  /// A pill is lit as long as a copy of it is away; no longer than until that comes
  /// back, or it would still be when it lies there again.
  bool _isLit(int i) =>
      _held?.ending == i ||
      _lines.any((l) => l.now == _Now.flies && l.tile?.ending == i);
}

/// The rows: who, the form, and its ending where it stands by now.
class _RowsPainter extends CustomPainter {
  _RowsPainter({
    required this.table,
    required this.lines,
    required this.row,
    required this.expects,
    required this.groups,
    required this.alike,
    required this.colors,
    required this.muted,
    required this.sage,
    required this.onSage,
    required this.mended,
  }) : super(
         repaint: Listenable.merge([
           expects,
           alike,
           for (final line in lines) ...line.all,
           for (final line in lines) ?line.tile?.body.moves,
         ]),
       );

  final _Table table;
  final List<_Line> lines;

  /// The row that is open, and how far its place expects something.
  final int row;
  final Animation<double> expects;

  /// Rows with the same ending, and their moment together.
  final List<List<int>> groups;
  final Animation<double> alike;
  final StageColors colors;
  final Color muted, sage, onSage;

  /// How an ending looks that was put there for the learner.
  final ExerciseLook mended;


  static double _settle(double t) =>
      AppMotion.settle.transform(t.clamp(0.0, 1.0));

  @override
  void paint(Canvas canvas, Size size) {
    for (final (i, row) in table.step.rows.indexed) {
      final line = lines[i];
      final top = table.textTop(i), left = table.endingLeft(i);
      final open = _settle(line.open.value);
      final waits = EndingsStepView.waiting(muted).words;
      _text(
        canvas,
        row.who,
        table.who,
        Offset(table.left, top + (table.measure.height - table.who.height) / 2),
        Color.lerp(waits, muted, open)!,
      );
      final ink = Color.lerp(waits, colors.ink, open)!;
      _text(
        canvas,
        row.before,
        table.measure,
        Offset(table.formLeft, top),
        ink,
      );
      final width = line.width.value;
      _place(
        canvas,
        Rect.fromLTRB(
          left + 1.5,
          top - 2,
          left + width - 1.5,
          top + table.measure.height + 2,
        ),
        open: open,
        shown: 1 - _settle(line.land.value),
        expects: i == this.row ? expects.value : 0,
      );
      _ending(canvas, i, Offset(left, top));
      _text(canvas, row.after, table.measure, Offset(left + width, top), ink);
    }
  }

  /// The place of an ending, [shown] of it: a thin line, and once its row is [open] a
  /// soft pill in the colour of what can be filled.
  void _place(
    Canvas canvas,
    Rect at, {
    required double open,
    required double shown,
    required double expects,
  }) {
    if (shown <= 0) return;
    final round = Radius.circular(math.min(9, (at.width + 3) / 2));
    final box = RRect.fromRectAndRadius(at, round);
    final now = EmptyPlace.look(colors.line, expects, shown: shown);
    final waits = EndingsStepView.waiting(muted).line;
    final fill = now.fill.withValues(alpha: now.fill.a * open);
    final line = Color.lerp(
      waits.withValues(alpha: waits.a * shown),
      now.line,
      open,
    )!;
    canvas
      ..drawRRect(box, Paint()..color = fill)
      ..drawRRect(
        box,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = Hairline.state
          ..color = line,
      );
  }

  /// What stands on the stem of row [i], from [at] on: what was picked, once
  /// it isn't a tile any more; the right one, rolling in for a wrong one.
  void _ending(Canvas canvas, int i, Offset at) {
    final line = lines[i], row = table.step.rows[i], measure = table.measure;
    final lit = _settle(line.mark.value), m = line.mend.value;
    if (lit > 0) {
      final fill = line.right ? sage : mended.fill;
      // Together with the others that are the same: a line around it, and it
      // swells a little.
      final together = _together(i);
      _mark(
        canvas,
        at,
        measure.width(row.ending),
        fill.withValues(alpha: fill.a * lit),
        swell: 2.5 * together,
        line: colors.line.withValues(alpha: 0.8 * together),
        broken: line.right
            ? null
            : mended.edge.withValues(alpha: mended.edge.a * lit),
      );
    }
    if (m == 0 && line.land.value < 1) return;
    final ink = Color.lerp(
      colors.ink,
      line.right ? onSage : mended.ink,
      LaidText.step(lit),
    )!;
    void letters(String text, Offset at, double part) =>
        _text(canvas, text, measure, at, ink.withValues(alpha: ink.a * part));

    // (The last hair of its way it is a part of the word already.)
    final docked = at + (line.tile?.body.off ?? Offset.zero);
    final picked = switch (line.tile) {
      final tile? => table.step.offer[tile.ending],
      null => '',
    };
    if (m == 0 || line.right) return letters(picked, docked, 1);
    final roll = measure.height * 0.55;
    final go = const Interval(0, 0.35, curve: Curves.easeOut).transform(m);
    final come = _settle(const Interval(0.2, 1).transform(m));
    if (go < 1) letters(picked, docked - Offset(0, roll * go), 1 - go);
    letters(row.ending, at + Offset(0, roll * (1 - come)), come);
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
    Offset at,
    double width,
    Color fill, {
    required double swell,
    required Color line,
    Color? broken,
  }) {
    final box = RRect.fromRectAndRadius(
      Rect.fromLTRB(
        at.dx - StagePainter.reach,
        at.dy,
        at.dx + width + StagePainter.reach,
        at.dy + table.measure.height,
      ).inflate(swell).translate(swell, 0),
      const Radius.circular(_round),
    );
    canvas.drawRRect(box, Paint()..color = fill);
    if (broken != null) {
      paintEdge(
        canvas,
        box,
        color: broken,
        width: LookEdge.widthOf(CardLook.reveal),
        gaps: 1,
      );
    }
    if (line.a == 0) return;
    canvas.drawRRect(
      box,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = Hairline.state
        ..color = line,
    );
  }

  /// The corners of a mark.
  static const _round = 6.0;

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

  // (The rows change in place.)
  @override
  bool shouldRepaint(_RowsPainter old) => true;
}

/// The copy of an ending while it is a tile: as its pill looks, in the hand;
/// on its way to its row as large as its mark there, where it dissolves.
class _TilePainter extends CustomPainter {
  _TilePainter({
    required this.tile,
    required this.line,
    required this.table,
    required this.text,
    required this.scroll,
    required this.colors,
    required this.onSage,
  }) : super(
         repaint: Listenable.merge([
           tile.body.moves,
           tile.lift,
           line?.land,
           line?.mark,
           scroll,
         ]),
       );

  final _Tile tile;

  /// The row it is for; null: it is in the hand, or on its way back.
  final _Line? line;
  final _Table table;
  final String text;

  /// How far the table is scrolled.
  final ScrollController scroll;
  final StageColors colors;
  final Color onSage;

  @override
  void paint(Canvas canvas, Size size) {
    final landed = line?.land.value ?? 0.0;
    if (landed >= 1) return;
    // How far it is from a pill to a part of its row, which goes along with the
    // table.
    final p = line == null ? 0.0 : tile.body.grown.clamp(0.0, 1.0);
    final along = scroll.hasClients ? (tile.from - scroll.offset) * p : 0.0;
    final Offset(:dx, :dy) = tile.body.at;
    final box = Rect.fromCenter(
      center: Offset.zero,
      width: tile.body.size.width,
      height: tile.body.size.height,
    );
    final round = box.height / 2;
    final radius = round + (_RowsPainter._round - round) * p;
    canvas
      ..save()
      ..translate(dx, dy + along)
      ..scale(1 + (InHand.lift - 1) * tile.lift.value);
    StagePainter.paintShadow(
      canvas,
      box,
      colors,
      strength: tile.lift.value,
      radius: radius,
    );
    StagePainter.paintTile(
      canvas,
      box,
      colors,
      solid: 1 - _RowsPainter._settle(landed),
      radius: radius,
      edge: 0.8,
    );
    // (Laid out once, as it stands in its row; drawn as large as it is.)
    final measure = table.measure;
    final start = table.pills.size / measure.style.fontSize!;
    final lit = switch (line) {
      final line? when line.right => _RowsPainter._settle(line.mark.value),
      _ => 0.0,
    };
    final laid = LaidText.shared.of(
      text,
      measure.style.copyWith(
        color: Color.lerp(colors.ink, onSage, LaidText.step(lit)),
      ),
      measure.scaler,
    );
    canvas.scale(start + (1 - start) * p);
    laid.paint(canvas, Offset(-laid.width / 2, -laid.height / 2));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_TilePainter old) => true;
}
