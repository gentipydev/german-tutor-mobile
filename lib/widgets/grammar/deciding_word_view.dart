import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show OrdinalSortKey;

import '../../grammar/deciding_word.dart';
import '../../grammar/scene.dart';
import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../exercise/exercise_metrics.dart';
import '../exercise/exercise_page.dart';
import '../exercise/exercise_parts.dart';
import '../exercise/in_hand.dart';
import '../exercise/set_sentence.dart';
import '../exercise/shows_once.dart';
import '../exercise/verdict.dart';
import '../spoken_language.dart';
import '../topics/step_cues.dart';
import '../topics/topic_parts.dart';
import 'stage/stage_layout.dart';
import 'stage/stage_painter.dart';
import 'stage/stage_pose.dart';
import 'stage/stage_timing.dart';
import 'thread.dart';

/// "Warum?" (2026-12-23): the finished sentence with one part of it lit, and
/// the question which word decides about that ([DecidingWord]).
///
/// A short thread hangs from the lit letters. The learner draws it to a word,
/// from anywhere on the lit one, or simply taps the word. Let go in empty room
/// it goes back, and nothing has happened.
///
/// Right: the thread tightens into the rule's own line. Light runs back along
/// it, from the word that decides to the ending, and the lit letters dip once,
/// one after the other. Wrong: the thread goes back, the picked word fades for
/// a moment, and the right line draws itself. Then the rule under the paper, as
/// after a gap.
class DecidingWordView extends StatefulWidget {
  const DecidingWordView({
    super.key,
    required this.ask,
    required this.cues,
    required this.onAnswer,
    this.help = false,
  });

  final DecidingWord ask;
  final StepCues cues;

  /// The learner answered: right at the first try or not.
  final ValueChanged<bool> onAnswer;

  /// English under the German (A0–A1).
  final bool help;

  /// A word draws the thread from this far.
  static const reach = 44.0;

  @override
  State<DecidingWordView> createState() => _DecidingWordViewState();
}

class _DecidingWordViewState extends State<DecidingWordView>
    with TickerProviderStateMixin, StepTimers {
  late final _comes = AnimationController(
    vsync: this,
    duration: StageTiming.draw,
  );
  late final _warms = AnimationController(
    vsync: this,
    duration: AppMotion.quick,
  );

  /// All the words the thread could be drawn to show ([_swings]).
  late final _offers = AnimationController(
    vsync: this,
    duration: AppMotion.standard,
  );
  late final _tells = AnimationController(vsync: this);
  late final _ring = AnimationController(vsync: this, duration: AppMotion.ring);
  late final _thread = Thread(this);
  final _scroll = ScrollController();

  /// Which of the lit words the thread hangs from that is, or was, in the
  /// hand.
  int _of = 0;
  bool _held = false;

  /// Where the finger came down, and the word that is nearest to it.
  Offset _down = Offset.zero;
  int? _near;

  /// The word the finger is on or the thread is drawn to; and the one before,
  /// whose mark goes.
  int? _on, _was;

  _Answer? _answer;
  bool _begun = false, _judged = false, _told = false;

  // The layout, made for one size and text scale.
  (PageRoom, TextScaler)? _laidFor;
  late PageZones _zones;
  late _Sheet _sheet;

  String get _meaning => widget.help ? widget.ask.en : '';

  @override
  bool get stepActive => widget.cues.active;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _thread.calm = context.reduceMotion;
    _begin();
  }

  @override
  void didUpdateWidget(DecidingWordView old) {
    super.didUpdateWidget(old);
    _begin();
    if (widget.cues.active && !old.cues.active) {
      resumeTimers();
    }
  }

  void _begin() {
    if (_begun || !widget.cues.comes) return;
    _begun = true;
    _run(_comes, at: widget.cues.stands ? 1 : 0);
    widget.cues.onEntered();
  }

  /// [c] runs from [at] to its end; with less motion it is there at once.
  void _run(AnimationController c, {double at = 0}) {
    if (context.reduceMotion) {
      c.value = 1;
    } else {
      unawaited(c.forward(from: at));
    }
  }

  @override
  void dispose() {
    for (final c in [_comes, _warms, _offers, _tells, _ring]) {
      c.dispose();
    }
    _thread.dispose();
    _scroll.dispose();
    super.dispose();
  }

  // ---- The finger -------------------------------------------------------------

  void _take(int of) {
    InHand.felt();
    _comes.value = 1;
    _near = null;
    setState(() {
      _of = of;
      _held = true;
    });
    _thread.take(_sheet.hangs[of], _down);
  }

  /// The thread as if a finger had it, a little way to one [side] and then to the
  /// other, under the sentence; and every word shows that it could be drawn to.
  void _swings(int side) {
    _comes.value = 1;
    _offer(1);
    final hangs = _sheet.hangs[_of], rest = Thread.restOf(hangs);
    final to = (rest.dx + side * _swing).clamp(0.0, _sheet.set.width);
    _thread.take(hangs, Offset(to, rest.dy));
  }

  static const _swing = 44.0;

  void _settles() {
    _offer(0);
    if (!_held) _thread.let();
  }

  void _offer(double to) => context.reduceMotion
      ? _offers.value = to
      : unawaited(_offers.animateTo(to));

  void _move(Offset way) {
    if (way.distance > InHand.slop) KnownGestures.current.add(Gesture.thread);
    final at = _down + way;
    _near = _sheet.reach.nearest(at, now: _near);
    // (Over the lit word itself no other one draws it.)
    final word = widget.ask.lit.contains(_near) ? null : _near;
    if (word != null && word != _on) InHand.felt();
    _mark(word);
    _thread.follow(at, to: word == null ? null : _sheet.endAt(word, _of));
  }

  void _let(Offset? speed) {
    final word = _on;
    if (speed != null && word != null) return _give(word);
    _mark(null);
    setState(() => _held = false);
    _thread.let(speed ?? Offset.zero);
  }

  /// The soft mark goes to [word]; null: to none.
  void _mark(int? word) {
    if (word == _on) return;
    setState(() {
      _was = _on;
      _on = word;
    });
    _run(_warms);
  }

  // ---- The answer -------------------------------------------------------------

  /// [word] is the answer; null: "Weiß nicht".
  void _give(int? word) {
    if (_answer != null) return;
    final right = widget.ask.right.contains(word);
    final answer = _Answer(
      word,
      right: right,
      drawn: _thread.held,
      from: _bowsNow,
    );
    _mark(word);
    setState(() {
      _answer = answer;
      _held = false;
    });
    widget.onAnswer(right);
    if (right) {
      InHand.right();
      _thread.stand(_sheet.hangs[_of]);
    } else {
      _thread.let();
    }
    if (context.reduceMotion && !right && word != null) {
      // (It is seen to be the wrong one first; then the right line stands.)
      _tells.value = answer.begins.inMicroseconds / answer.all.inMicroseconds;
      setState(() => _judged = true);
      after(ExerciseTiming.standsWrong, () {
        _tells.value = 1;
        setState(() => _told = true);
      });
      return;
    }
    _tells.duration = answer.all;
    _run(_tells);
    after(context.motion(answer.begins), () {
      setState(() => _judged = true);
      if (right && !context.reduceMotion) unawaited(_ring.forward(from: 0));
    });
    final stands = context.motion(answer.stands);
    after(stands, () => setState(() => _told = true));
    if (!right) return;
    final RuleShow(:de, :en) = widget.ask.show;
    goOnAfter(
      stands + TopicTiming.reading(de, widget.help ? en : ''),
      widget.cues.onNext,
    );
  }

  /// The threads as they hang now, one from each lit word.
  List<Bow> get _bowsNow => [
    for (final (n, letters) in _sheet.hangs.indexed)
      n == _of ? _thread.bow : Thread.hanging(letters, Thread.restOf(letters)),
  ];

  // ---- The layout ---------------------------------------------------------------

  /// Where the sentence begins on its paper.
  static const _origin = Offset(ExerciseMetrics.inset, SentencePaper.top);

  PageZones _lay(BuildContext context, PageRoom room) {
    final scaler = MediaQuery.textScalerOf(context);
    if (_laidFor == (room, scaler)) return _zones;
    _laidFor = (room, scaler);
    final text = context.text, ask = widget.ask;
    final inner =
        room.width - 2 * (ExerciseMetrics.side + ExerciseMetrics.inset);
    final meaning = Meaning.heightOf(
      _meaning,
      text: text,
      scaler: scaler,
      width: inner,
    );
    double paperOf(SetSentence set) =>
        (SentencePaper.top + set.height + meaning + SentencePaper.bottom)
            .ceilToDouble();

    List<SetSentence> setIn(
      List<double> sizes, [
      double Function(List<SetSentence> set)? tall,
    ]) => SetSentence.all(
      [ask.sentence],
      show: ask.show,
      style: (size) => ExerciseMetrics.givenStyle(text, size),
      scaler: scaler,
      width: inner,
      sizes: sizes,
      larger: ExerciseMetrics.larger(scaler, tall: room.tall),
      tall: tall,
      most: room.free,
    );
    var set = setIn(ExerciseMetrics.sentence).single;
    // (With large text on a small phone it is rather smaller than out of sight.)
    if (ExerciseMetrics.belowLeast(scaler) case final small
        when room.last && small.isNotEmpty && paperOf(set) > room.free) {
      set = setIn(small, (set) => paperOf(set.single)).single;
    }
    final paper = paperOf(set);
    _sheet = _Sheet(ask, set);
    _thread.stand(_sheet.hangs[_of]);
    return _zones = PageZones.of(
      room,
      paper: paper,
      middle: PageZones.inReach,
      whole: true,
      reason: PageReason.heightOf(
        show: ask.show,
        help: widget.help,
        text: text,
        scaler: scaler,
        width: inner,
      ),
    );
  }

  // ---- The page -----------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final ask = widget.ask;
    return ExercisePage(
      task: ask.asks,
      taskEn: '${ask.asksEn} ${DecidingWord.howEn}',
      help: widget.help,
      answered: _answer != null,
      zones: _lay,
      scroll: _scroll,
      carrying: _held,
      onStay: stay,
      shows: GestureShow(
        Gesture.thread,
        ready: widget.cues.active && _answer == null,
        steps: [() => _swings(-1), () => _swings(1)],
        ends: _settles,
      ),
      paper: _paper,
      verdict: !_judged
          ? null
          : _answer!.right
          ? Verdict.right
          : Verdict.missed,
      reason: PageReason.says(ask.show, null)
          ? PageReason(shown: _told, help: widget.help, show: ask.show)
          : null,
      foot: PageFoot(
        step: _answer == null ? FootStep.unsure : FootStep.next,
        onUnsure: () => _give(null),
        onNext: widget.cues.onNext,
      ),
    );
  }

  Widget _paper(BuildContext context, PageZones zones) => PagePaper(
    height: zones.paper.height,
    ring: _ring,
    child: SizedBox(
      height: zones.paper.height,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              ExerciseMetrics.inset,
              SentencePaper.top,
              ExerciseMetrics.inset,
              SentencePaper.bottom,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(height: _sheet.set.height, child: _sentence(context)),
                if (_meaning.isNotEmpty) Meaning(_meaning),
              ],
            ),
          ),
          if (_answer == null) ..._touched(),
        ],
      ),
    ),
  );

  Widget _sentence(BuildContext context) => Semantics(
    container: true,
    // (First all of it, then its words. They lie on it, and would come before it as far
    // as they begin higher up.)
    sortKey: const OrdinalSortKey(-1),
    attributedLabel: german(widget.ask.sentence),
    child: RepaintBoundary(
      child: CustomPaint(
        painter: _SheetPainter(
          sheet: _sheet,
          thread: _thread,
          of: _of,
          comes: _comes,
          on: _on,
          was: _was,
          warms: _warms,
          offers: _offers,
          answer: _answer,
          tells: _tells,
          colors: StageColors.of(context),
        ),
      ),
    ),
  );

  /// Every word is a button, but the lit ones: from those a thread is drawn.
  List<Widget> _touched() {
    final ask = widget.ask;
    int? wordAt(Offset at) => _sheet.wordAt(at - _origin);
    return [
      Positioned.fill(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onTapDown: (down) {
            final word = wordAt(down.localPosition);
            if (word == null || ask.lit.contains(word)) return;
            InHand.felt();
            _mark(word);
          },
          onTapUp: (_) => switch (_on) {
            final word? => _give(word),
            null => null,
          },
          onTapCancel: () => _mark(null),
        ),
      ),
      for (final (i, cell) in _sheet.cells.indexed)
        Positioned.fromRect(
          key: ValueKey('word-$i'),
          rect: cell.shift(_origin),
          child: Semantics(
            container: true,
            sortKey: OrdinalSortKey(i.toDouble()),
            attributedLabel: german(bareWord(_sheet.words[i].text)),
            selected: ask.lit.contains(i) ? true : null,
            button: !ask.lit.contains(i),
            onTap: ask.lit.contains(i) ? null : () => _give(i),
            child: switch (_sheet.litOf(i)) {
              final n? => Grip(
                hand: InFinger(
                  onTake: () => _take(n),
                  onMove: _move,
                  onLet: _let,
                ),
                // (A tap on it is no answer: the thread goes back.)
                onTap: () => _let(null),
                child: Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: (down) =>
                      _down = cell.topLeft + down.localPosition,
                  child: const SizedBox.expand(),
                ),
              ),
              null => const SizedBox.expand(),
            },
          ),
        ),
    ];
  }
}

/// An answer, and when what shows it happens, from the moment it is given.
@immutable
class _Answer {
  const _Answer(
    this.word, {
    required this.right,
    required this.drawn,
    required this.from,
  });

  /// The picked word's place; null: "Weiß nicht".
  final int? word;
  final bool right;

  /// A finger drew the thread there; else it goes there by itself.
  final bool drawn;

  /// The threads as they hung then.
  final List<Bow> from;

  /// The thread is tight, or gone: now light runs back along it, or the right
  /// line draws itself.
  Duration get begins => switch (word) {
    _ when right => Duration(milliseconds: drawn ? 220 : 320),
    null => const Duration(milliseconds: 60),
    _ => ExerciseTiming.seesWrong,
  };

  /// The rule's line stands.
  Duration get stands => begins + (right ? light : StageTiming.draw);
  Duration get all => stands + (right ? _dips : _back);

  static const light = Duration(milliseconds: 420);

  /// The lit letters dip, the next one this much later, but the last one no
  /// later than that; and a word that was picked wrongly comes back.
  static const _dips = Duration(milliseconds: 480);
  static const dip = 260.0, _next = 55.0, _last = 200.0;
  static const _back = Duration(milliseconds: 240);

  /// How far letter [k] of [count] is down, [at] this moment (ms), of all the
  /// way.
  double dipAt(double at, int k, int count) {
    if (!right) return 0;
    final each = count < 2 ? 0.0 : math.min(_next, _last / (count - 1));
    final t = (at - stands.inMilliseconds + 40 - k * each) / dip;
    return t <= 0 || t >= 1 ? 0 : math.sin(math.pi * t);
  }
}

/// The sentence on its paper: where its words stand, the letters that are lit,
/// and which word a finger means.
class _Sheet {
  _Sheet(DecidingWord ask, this.set) : show = ask.show, by = ask.by {
    for (final (i, word) in words.indexed) {
      final bare = bareWord(word.text);
      final from = math.max(0, word.text.indexOf(bare));
      boxes.add(_boxOf(i, from, from + bare.length));
      final shown = show.words.indexWhere((w) => w.at == i);
      final lit = shown < 1
          ? const <({int from, int to})>[]
          : show.words[shown].lit;
      runs.add([
        for (final (a, b, bright) in _cut(word.text, from, from + bare.length, [
          for (final r in lit) (from + r.from, from + r.to),
        ]))
          (
            text: word.text.substring(a, b),
            at: Offset(
              word.rect.left + set.measure.before(word.text, a),
              word.rect.top,
            ),
            marked: a >= from && b <= from + bare.length,
            lit: bright,
          ),
      ]);
    }
    for (final shown in show.words.skip(1)) {
      final from = words[shown.at].text.indexOf(shown.bare);
      final box = [
        for (final r in shown.lit) _boxOf(shown.at, from + r.from, from + r.to),
      ];
      lit.add(box);
      hangs.add(box.reduce((a, b) => a.expandToInclude(b)));
    }
    bows = [for (var n = 0; n < hangs.length; n++) _bowFrom(by, n)];
    lines = [for (final bow in bows) bow.path];
    reach = Magnet(boxes, draws: DecidingWordView.reach);
    cells = [
      for (final (i, word) in words.indexed)
        Rect.fromLTRB(
          _besideOf(i, i - 1),
          word.rect.top - (word.line == 0 ? SentencePaper.top : _over),
          _besideOf(i, i + 1),
          word.rect.bottom + set.under - _over,
        ),
    ];
  }

  final SetSentence set;
  final RuleShow show;
  final int by;

  List<PlacedWord> get words => set.frame.words;

  /// Each word without the marks around it, and what is drawn of it: letter by
  /// letter where it is lit.
  final boxes = <Rect>[];
  final runs = <List<({String text, Offset at, bool marked, bool lit})>>[];

  /// One per word the rule's sign lights: its letters' marks, and the box from
  /// which its thread hangs.
  final lit = <List<Rect>>[];
  final hangs = <Rect>[];

  /// The rule's lines to those, from the word that decides.
  late final List<Bow> bows;
  late final List<Path> lines;

  /// Which word draws the thread; and what of the paper is each word's.
  late final Magnet reach;
  late final List<Rect> cells;

  /// What a word has over it, but in the first line; and beside it at a line's
  /// end.
  static const _over = 4.0, _aside = 12.0;

  Rect _boxOf(int word, int from, int to) {
    final Rect(:left, :top, :bottom) = words[word].rect;
    double x(int at) => left + set.measure.before(words[word].text, at);
    return Rect.fromLTRB(x(from), top, x(to), bottom);
  }

  /// Half way to the word beside it, if that is on its line.
  double _besideOf(int word, int other) {
    final box = words[word].rect, before = other < word;
    final near = other >= 0 && other < words.length ? words[other] : null;
    if (near == null || near.line != words[word].line) {
      return before ? box.left - _aside : box.right + _aside;
    }
    return before
        ? (near.rect.right + box.left) / 2
        : (box.right + near.rect.left) / 2;
  }

  Bow _bowFrom(int word, int n) => RuleLines.bow(
    boxes[word],
    hangs[n],
    sameLine: words[word].line == words[show.words[n + 1].at].line,
  );

  /// Where the [n]th thread would end at [word].
  Offset endAt(int word, int n) => _bowFrom(word, n).from;

  int? wordAt(Offset at) {
    final i = cells.indexWhere((cell) => cell.contains(at));
    return i < 0 ? null : i;
  }

  /// Which of the lit words the one at [word] is; null: none of them.
  int? litOf(int word) {
    final n = show.words.indexWhere((w) => w.at == word);
    return n < 1 ? null : n - 1;
  }

  /// [text] in parts: what is around its bare word ([from] to [to]) by itself,
  /// and every letter of [bright].
  static Iterable<(int, int, bool)> _cut(
    String text,
    int from,
    int to,
    List<(int, int)> bright,
  ) sync* {
    var at = 0;
    for (final end in [from, to, text.length]) {
      while (at < end) {
        final lit = bright.any((r) => at >= r.$1 && at < r.$2);
        var next = at + 1;
        while (!lit && next < end && !bright.any((r) => r.$1 == next)) {
          next++;
        }
        yield (at, next, lit);
        at = next;
      }
    }
  }
}

/// Draws the sentence and its threads, and what an answer makes of them.
class _SheetPainter extends CustomPainter {
  _SheetPainter({
    required this.sheet,
    required this.thread,
    required this.of,
    required this.comes,
    required this.on,
    required this.was,
    required this.warms,
    required this.offers,
    required this.answer,
    required this.tells,
    required this.colors,
  }) : super(repaint: Listenable.merge([thread, comes, warms, offers, tells]));

  final _Sheet sheet;
  final Thread thread;
  final int of;
  final Animation<double> comes, warms, offers, tells;
  final int? on, was;
  final _Answer? answer;
  final StageColors colors;

  /// The mark under the finger, and that of every word it could go to; and the knob
  /// at a thread's end.
  static const _warm = 0.8, _offer = 0.45, _knob = 6.0;

  /// How faint a wrong word becomes, and how far lit letters dip, of their
  /// size.
  static const _faint = 0.58, _dip = 0.14;

  /// The share that has passed at [ms] of what takes [long] from [start] on.
  static double _share(double ms, num start, num long) =>
      ((ms - start) / long).clamp(0.0, 1.0);

  @override
  void paint(Canvas canvas, Size size) {
    final answer = this.answer;
    final ms = answer == null ? 0.0 : tells.value * answer.all.inMilliseconds;
    _marks(canvas, ms);
    if (answer == null) {
      _hang(canvas);
    } else {
      answer.right ? _tighten(canvas, answer, ms) : _mend(canvas, answer, ms);
    }
    _letters(canvas, ms);
    if (answer == null) {
      _knobs(canvas, [for (var n = 0; n < sheet.hangs.length; n++) _bow(n)]);
    }
  }

  // ---- Marks and letters ---------------------------------------------------------

  /// How strong the mark behind [word] is, if the sign doesn't light it.
  double _markOf(int word, double ms) {
    final warm = math.max(
      _warm *
          (word == on
              ? warms.value
              : word == was
              ? 1 - warms.value
              : 0),
      sheet.litOf(word) == null ? _offer * offers.value : 0.0,
    );
    final answer = this.answer;
    if (answer == null) return warm;
    final begins = answer.begins.inMilliseconds;
    if (word != sheet.by) {
      return warm * (1 - StageTiming.smooth(_share(ms, 0, 160)));
    }
    final come = answer.right ? _share(ms, 0, begins) : _share(ms, begins, 180);
    return warm + (sheet.show.strengthOf(0) - warm) * StageTiming.smooth(come);
  }

  void _marks(Canvas canvas, double ms) {
    void mark(Rect rect, double strength) => StagePainter.paintMark(canvas, (
      rect: rect,
      strength: strength,
      article: null,
      before: null,
      turn: 1,
    ), colors);
    for (final (i, box) in sheet.boxes.indexed) {
      mark(box, _markOf(i, ms));
    }
    for (final box in sheet.lit.expand((boxes) => boxes)) {
      mark(box, 1);
    }
  }

  void _letters(Canvas canvas, double ms) {
    final answer = this.answer;
    final style = sheet.set.measure.style.fontSize!;
    final deep = sheet.set.measure.scaler.scale(style) * _dip;
    for (final (i, runs) in sheet.runs.indexed) {
      final marked = _markOf(i, ms) / sheet.show.strengthOf(0);
      var seen = 1.0;
      if (answer != null && !answer.right && answer.word == i) {
        final stands = answer.stands.inMilliseconds;
        seen -=
            _faint *
            (StageTiming.smooth(_share(ms, 0, 200)) -
                StageTiming.smooth(_share(ms, stands, 240)));
      }
      final count = runs.where((run) => run.lit).length;
      var k = 0;
      for (final run in runs) {
        final down = run.lit && answer != null
            ? answer.dipAt(ms, k++, count) * deep
            : 0.0;
        StagePainter.paintLetters(
          canvas,
          (
            word: '',
            text: run.text,
            at: run.at + Offset(0, down),
            opacity: seen,
            lit: run.lit
                ? 1
                : run.marked
                ? marked.clamp(0.0, 1.0)
                : 0,
            article: null,
          ),
          sheet.set.measure,
          colors,
        );
      }
    }
  }

  // ---- Threads and lines ---------------------------------------------------------

  /// The [n]th thread as it hangs now; it lets itself down as it comes in.
  Bow _bow(int n) {
    if (n == of && comes.value == 1) return thread.bow;
    final letters = sheet.hangs[n];
    final bow = Thread.hanging(letters, Thread.restOf(letters));
    return Bow.lerp(
      Bow(bow.from, bow.from, bow.from, bow.from),
      bow,
      AppMotion.settle.transform(comes.value),
    );
  }

  Paint _ink([double opacity = 1]) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = StagePainter.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..color = colors.line.withValues(alpha: StagePainter.lineInk * opacity);

  void _hang(Canvas canvas, {double seen = 1}) {
    for (var n = 0; n < sheet.hangs.length; n++) {
      canvas.drawPath(_bow(n).path, _ink(seen));
    }
  }

  /// What one takes hold of, at the end of each thread: a small ring.
  void _knobs(Canvas canvas, List<Bow> bows, {double size = 1}) {
    final grown = size * comes.value.clamp(0.0, 1.0);
    if (grown <= 0) return;
    for (final bow in bows) {
      canvas
        ..drawCircle(bow.to, _knob * grown, Paint()..color = colors.paper)
        ..drawCircle(bow.to, _knob * grown, _ink(grown));
    }
  }

  void _line(Canvas canvas, int n, double drawn) =>
      StagePainter.paintLine(canvas, (
        path: sheet.lines[n],
        drawn: drawn,
        opacity: 1,
        end: sheet.show.end,
        back: false,
      ), colors.line);

  /// Right: each thread becomes the rule's line, and light runs back along it.
  void _tighten(Canvas canvas, _Answer answer, double ms) {
    final begins = answer.begins.inMilliseconds;
    if (ms < begins) {
      final p = AppMotion.settle.transform(_share(ms, 0, begins));
      final bows = [
        for (final (n, bow) in sheet.bows.indexed)
          Bow.lerp(answer.from[n], bow.back, p),
      ];
      for (final bow in bows) {
        canvas.drawPath(bow.path, _ink());
      }
      return _knobs(canvas, bows, size: 1 - p);
    }
    final t = StageTiming.smooth(
      _share(ms, begins, _Answer.light.inMilliseconds),
    );
    for (final (n, path) in sheet.lines.indexed) {
      if (t < 1) {
        final way = path.computeMetrics().single;
        canvas.drawPath(way.extractPath(way.length * t, way.length), _ink());
        _line(canvas, n, t);
        _light(canvas, way, t);
      } else {
        _line(canvas, n, 1);
      }
    }
  }

  /// The light at [t] of its way along a line, and what it leaves behind.
  void _light(Canvas canvas, ui.PathMetric way, double t) {
    const parts = 7, tail = 0.3;
    final bright = math.sin(math.pi * t);
    for (var i = 0; i < parts; i++) {
      final from = t - tail * (1 - i / parts), to = from + tail / parts;
      if (to <= 0) continue;
      final near = (i + 1) / parts;
      canvas.drawPath(
        way.extractPath(math.max(0, from) * way.length, to * way.length),
        _ink()
          ..strokeWidth = StagePainter.stroke * (1 + near * bright)
          ..color = colors.line.withValues(alpha: near),
      );
    }
    canvas.drawCircle(
      way.getTangentForOffset(way.length * t)!.position,
      8,
      Paint()
        ..color = colors.line.withValues(alpha: 0.5 * bright)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
    );
  }

  /// Wrong, or "Weiß nicht": the thread is gone, and the right line draws
  /// itself.
  void _mend(Canvas canvas, _Answer answer, double ms) {
    final begins = answer.begins.inMilliseconds;
    final seen =
        1 - StageTiming.smooth(_share(ms, math.max(0, begins - 120), 120));
    if (seen > 0) {
      _hang(canvas, seen: seen);
      _knobs(canvas, [
        for (var n = 0; n < sheet.hangs.length; n++) _bow(n),
      ], size: seen);
    }
    final drawn = Curves.easeInOutCubic.transform(
      _share(ms, begins, StageTiming.draw.inMilliseconds),
    );
    for (var n = 0; n < sheet.lines.length; n++) {
      _line(canvas, n, drawn);
    }
  }

  @override
  bool shouldRepaint(_SheetPainter old) =>
      !identical(old.sheet, sheet) ||
      !identical(old.answer, answer) ||
      old.of != of ||
      old.on != on ||
      old.was != was ||
      old.colors != colors;
}
