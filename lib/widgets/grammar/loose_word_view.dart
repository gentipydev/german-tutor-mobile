import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../grammar/loose_word.dart';
import '../../grammar/scene.dart';
import '../../review/review_scheduler.dart' show Recall;
import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../../topics/topic_models.dart' show RuleReason;
import '../exercise/answer_pill.dart';
import '../exercise/exercise_metrics.dart';
import '../exercise/exercise_page.dart';
import '../exercise/exercise_parts.dart';
import '../exercise/in_hand.dart';
import '../exercise/shows_once.dart';
import '../exercise/verdict.dart';
import '../placement/answer_card.dart' show CardLook;
import '../rise.dart';
import '../spoken_language.dart';
import '../topics/step_cues.dart';
import '../topics/topic_parts.dart';
import 'answer_parts.dart';
import 'rail_painter.dart';
import 'stage/stage_painter.dart';
import 'stage/stage_timing.dart';
import 'word_rail.dart';

/// "Satzbahn" (2026-12-23): a sentence stands on a thin rail, and one of its
/// words is loose ([LooseWord]). The learner puts it where it belongs.
///
/// The word lies among the answers, on a pill like every other one (2026-12-28;
/// it had been a tile of its own, in plain letters, close under the paper).
/// Dragged over the sentence, the nearest gap opens, as wide as the pill will be
/// there; let go there or thrown at it, the word is in. Tapped, it shows its
/// places as small docks on the rail. The capital letter and the full stop go
/// with the place.
///
/// Where the sentence was another one before, that stands there first. Then the
/// new word drops into it and knocks the other one loose.
///
/// Right: the pill becomes a word of the sentence, still bold, and its tag comes
/// in under the rail. Wrong: one line says where the word stands; then it is
/// lifted, carried and set down. Where people say it so, too, it only goes on to
/// its place.
class LooseWordView extends StatefulWidget {
  const LooseWordView({
    super.key,
    required this.ask,
    required this.cues,
    required this.onAnswer,
    this.help = false,
    this.explains = false,
  });

  final LooseWord ask;
  final StepCues cues;

  /// The learner answered.
  final ValueChanged<Recall> onAnswer;

  /// English under the German (A0–A1).
  final bool help;

  /// Where a wrong word stands is said (A0–A2).
  final bool explains;

  /// So long the old sentence stands there; and in a round, where its page
  /// comes up meanwhile.
  static const reads = Duration(milliseconds: 650);
  static const readsInRound = Duration(milliseconds: 1150);

  /// The word that is knocked loose leaves this long after the new one began to
  /// drop, and the others close up.
  static const knocks = Duration(milliseconds: 150);

  /// At the right place it is seen in sage this long before it begins to become a
  /// word; and this long after that the sign begins.
  static const sage = Duration(milliseconds: 120);
  static const signs = Duration(milliseconds: 200);

  @override
  State<LooseWordView> createState() => _LooseWordViewState();
}

class _LooseWordViewState extends State<LooseWordView>
    with TickerProviderStateMixin, StepTimers {
  // ---- What moves --------------------------------------------------------------

  /// The loose word's pill, in the page's room; and the others on their rail.
  late final _tile = TileBody(this);
  late final _row = SprungRow(this);

  /// The rail comes in; the new word drops into the old sentence.
  late final _comes = AnimationController(vsync: this, duration: _in);
  late final AnimationController _drops;

  /// How much of a pill the loose word is, and how far it is the one that opens
  /// the sentence.
  late final AnimationController _solid;
  late final _heads = AnimationController(
    vsync: this,
    duration: AppMotion.quick,
  );

  /// It is lifted, carried and set down.
  late final _mends = AnimationController(vsync: this, duration: _carries)
    ..addListener(_carryOn);
  late final _sign = AnimationController(
    vsync: this,
    duration: StageTiming.sign,
  );
  late final _ring = AnimationController(vsync: this, duration: AppMotion.ring);
  final _scroll = ScrollController();

  static const _in = AppMotion.enter;
  static final _carries = ExerciseTiming.mends * StageTiming.landed;

  // ---- What is known -----------------------------------------------------------

  /// The word is loose; till then the old sentence stands there.
  late bool _loose = widget.ask.before == null || widget.cues.entered;
  bool _begun = false;

  /// It has just come out of the line there, or is on its way into it: as large as
  /// the sentence's words. And what it said, if that was another form.
  bool _inLine = false;
  String? _was;

  /// The spot that is open for it, or that it is in; whether its places show as
  /// docks. [_shown]: that is because it shows itself what can be done with it.
  int? _open;
  bool _docks = false, _shown = false;

  /// It is in the learner's hand; where it was picked up; whether it has been
  /// carried at all.
  bool _held = false, _carried = false;
  Offset _heldAt = Offset.zero;

  /// The answer, and why it is wrong; [_told]: that is said by now. [_asked]: the
  /// learner knew a place for it.
  Recall? _answer;
  RuleReason? _why;
  bool _told = false, _asked = false;

  /// It has its seat in the sentence, and is judged; by itself it goes from one
  /// spot ([_mendsFrom]) to another; and then it is a word of the sentence.
  bool _seated = false, _joined = false, _sage = false, _ruled = false;
  int? _mendsFrom;

  // The layout, made for one size and text scale.
  (PageRoom, TextScaler)? _laidFor;
  late PageZones _zones;
  late WordRail _rail;
  late PillRows _rows;
  late Rect _home;
  late Magnet _magnet;

  /// How far the paper was scrolled when the pill set off to it.
  double _from = 0;

  String get _meaning => widget.help ? widget.ask.en : '';

  @override
  bool get stepActive => widget.cues.active;

  @override
  void initState() {
    super.initState();
    // (Made now, not when they are first asked for: what they begin with is whether
    // the word is loose yet. Nothing looks at the pill before it is, and it came as
    // a whole one, in one frame.)
    final from = _loose ? 1.0 : 0.0;
    _drops = AnimationController(
      vsync: this,
      duration: ExerciseTiming.way,
      value: from,
    );
    _solid =
        AnimationController(
          vsync: this,
          duration: AppMotion.standard,
          value: from,
        )..addStatusListener((status) {
          // (Its pill is gone.)
          if (status == AnimationStatus.dismissed && _joined) setState(() {});
        });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _begin();
  }

  @override
  void didUpdateWidget(LooseWordView old) {
    super.didUpdateWidget(old);
    _begin();
    if (widget.cues.active && !old.cues.active) {
      resumeTimers();
    }
  }

  void _begin() {
    if (_begun || !widget.cues.comes) return;
    _begun = true;
    if (!_loose) {
      after(
        widget.cues.brought && !context.reduceMotion
            ? LooseWordView.readsInRound
            : LooseWordView.reads,
        _knock,
      );
    } else if (widget.cues.stands) {
      _comes.value = 1;
    } else {
      _run(_comes);
    }
    widget.cues.onEntered();
  }

  /// [c] runs to [to]; with less motion it is there at once.
  void _run(AnimationController c, {double to = 1}) {
    if (context.reduceMotion) {
      c.value = to;
    } else if (c.value != to || c.isAnimating) {
      unawaited(to > c.value ? c.forward() : c.reverse());
    }
  }

  @override
  void dispose() {
    for (final c in [_comes, _drops, _solid, _heads, _mends, _sign, _ring]) {
      c.dispose();
    }
    _tile.dispose();
    _row.dispose();
    _scroll.dispose();
    super.dispose();
  }

  // ---- The layout --------------------------------------------------------------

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
    double paperOf(WordRail rail) =>
        (SentencePaper.top + rail.height + meaning + SentencePaper.bottom)
            .ceilToDouble();
    PillRows pillOf(WordRail rail) => PillRows.of(
      [ask.word],
      text: text,
      scaler: scaler,
      width: room.width - 2 * ExerciseMetrics.side,
      most: double.infinity,
      largest: rail.size,
    );

    // (With the pill under it: both are what the learner touches.)
    double all(WordRail rail) =>
        paperOf(rail) +
        ExerciseMetrics.between +
        pillOf(rail).height +
        ExerciseMetrics.last;
    WordRail railIn(
      List<double> sizes, [
      double Function(WordRail rail)? tall,
    ]) => WordRail.of(
      ask,
      style: (size) => ExerciseMetrics.givenStyle(text, size),
      bold: (size) => ExerciseMetrics.answerStyle(text, size),
      tags: text.labelMedium!.copyWith(height: 1.2),
      scaler: scaler,
      width: inner,
      sizes: sizes,
      larger: ExerciseMetrics.larger(scaler, tall: room.tall),
      tall: tall,
      most: room.free,
    );
    _rail = railIn(ExerciseMetrics.sentence);
    // (With large text on a small phone it is rather smaller than out of sight.)
    if (ExerciseMetrics.belowLeast(scaler) case final small
        when room.last && small.isNotEmpty && all(_rail) > room.free) {
      _rail = railIn(small, all);
    }
    _rows = pillOf(_rail);
    double tall(RuleReason? why) => PageReason.heightOf(
      show: ask.show,
      why: why,
      help: widget.help,
      text: text,
      scaler: scaler,
      width: inner,
    );
    _zones = PageZones.of(
      room,
      paper: paperOf(_rail),
      answers: _rows.height,
      whole: true,
      over: math.max(
        0,
        _rail.lift + WordRail.seat + Space.xs - SentencePaper.top,
      ),
      reason: [
        tall(null),
        for (final place in ask.places)
          if (place.why case final why? when widget.explains) tall(why),
      ].reduce(math.max),
    );
    _home = _rows.pills.single.shift(_zones.answers.topLeft);
    _magnet = Magnet(_rail.places, rest: _home.center - _wordsAt);
    _put();
    return _zones;
  }

  /// Everyone is where they belong at once. (What was in the hand is among the
  /// answers again.)
  void _put() {
    if (_held) {
      _held = false;
      _open = null;
    }
    _row.stand(_lefts);
    _from = _offset;
    _tile.stand(switch (_open) {
      final open? when _joined => _inRoom(_rail.bareRectAt(open)),
      final open? => _inRoom(_rail.seatAt(open)),
      null => _home,
    });
  }

  /// Where the others belong now.
  List<double> get _lefts {
    if (!_loose) return _oldLefts;
    final gap = switch (_open) {
      final open? when _joined => _rail.bareAt(_rail.spots[open].place),
      _ => _rail.seated.width,
    };
    return _rail.lay(open: _open, gap: gap, docks: _docks).lefts;
  }

  /// The same in the old sentence. (The new word has its place already.)
  List<double> get _oldLefts {
    final was = _rail.was!, lefts = [..._rail.closed.lefts];
    for (final (:left, other: at, line: _, text: _) in was.words) {
      if (at != null) lefts[at] = left;
    }
    if (was.mark case final mark?) lefts.last = mark;
    return lefts;
  }

  double get _offset => _scroll.hasClients ? _scroll.offset : 0;

  /// Where the sentence begins in the room, on a paper that isn't scrolled; and
  /// something of it, as the paper was scrolled when the pill set off.
  Offset get _wordsAt => _zones.paper.topLeft + _origin;
  Rect _inRoom(Rect rect) => rect.shift(_wordsAt - Offset(0, _from));

  /// All its places come into sight: where text is large and the phone small, the
  /// task goes out of it for them.
  void _show() {
    final last = _rail.railOf(_rail.spots.last.line) + WordRail.touch / 2;
    if (_wordsAt.dy + last - _offset <= _zones.openEnd) return;
    final lead = _laidFor!.$1.lead;
    if (lead > _offset) ExercisePage.bring(context, _scroll, lead);
  }

  /// The others go to where they belong, and the capital letter with them.
  void _slide() {
    context.reduceMotion ? _row.stand(_lefts) : _row.go(_lefts);
    final open = _open;
    _run(_heads, to: open != null && _rail.spots[open].place == 0 ? 1 : 0);
  }

  // ---- The old sentence --------------------------------------------------------

  /// The new word drops into the old sentence and knocks the other one loose.
  void _knock() {
    // (A finger on the paper did it already.)
    if (_loose) return;
    final was = _rail.was!;
    final word = was.words.firstWhere((w) => w.other == null);
    final stood = Rect.fromLTWH(
      word.left,
      _rail.topOf(word.line),
      _rail.measure.width(word.text),
      _rail.measure.height,
    );
    setState(() {
      _loose = true;
      _inLine = !context.reduceMotion;
      _was = context.reduceMotion ? null : word.text;
    });
    _run(_drops);
    if (context.reduceMotion) {
      _solid.value = _comes.value = 1;
      return _put();
    }
    _from = _offset;
    _tile.stand(_inRoom(stood));
    // Where the new word takes its place, it is pushed out of the line; else it
    // is lifted out of it.
    final pushed = was.words.every((w) => w.other != widget.ask.before!.added);
    unawaited(_solid.animateTo(1, duration: LooseWordView.knocks));
    _tile.go(
      _inRoom(
        Rect.fromCenter(
          center: stood.center - Offset(0, pushed ? 0 : _rail.lift),
          width: _rail.seated.width,
          height: _rail.seated.height,
        ),
      ),
    );
    after(LooseWordView.knocks, () {
      setState(() {
        _was = null;
        _inLine = _answer != null;
      });
      if (!_held && _answer == null) _tile.go(_home);
      _slide();
      _run(_comes);
    });
  }

  // ---- In the hand -------------------------------------------------------------

  void _take() {
    InHand.felt();
    if (_answer != null) return;
    setState(() {
      _tile.hold();
      _held = true;
      _carried = false;
      _heldAt = _tile.at;
    });
    _show();
  }

  void _carry(Offset way) {
    if (!_held) return;
    _tile.follow(_heldAt + way);
    // (A finger that only taps opens nothing.)
    if (!_carried && way.distance < InHand.slop) return;
    _carried = true;
    KnownGestures.current.add(Gesture.loose);
    final paper = _wordsAt - Offset(0, _offset);
    var open = _magnet.nearest(_tile.at - paper, now: _open);
    // (From below the window it finds no place that isn't in sight.)
    if (open != null &&
        _rail.railOf(_rail.spots[open].line) + paper.dy > _zones.openEnd) {
      open = null;
    }
    if (open == _open && !_docks) return;
    if (open != null && open != _open) InHand.felt();
    setState(() {
      _open = open;
      _docks = false;
    });
    _slide();
  }

  /// It is let go: in the gap that opened for it or thrown at a place, there;
  /// else it goes home.
  void _let(Offset? speed) {
    if (!_held) return;
    final open = _open, how = speed ?? Offset.zero;
    final paper = _wordsAt - Offset(0, _offset);
    // (Thrown back down, it isn't to stay there.)
    final away = how.dy >= InHand.flick && how.dy > how.dx.abs();
    final spot = speed == null || away
        ? null
        : open ??
              InHand.thrownTo(
                [
                  for (final (s, spot) in _rail.spots.indexed)
                    paper +
                        Offset(
                          _rail.closed.middles[s],
                          _rail.middleOf(spot.line),
                        ),
                ],
                _tile.at,
                how,
              );
    if (spot != null) return _give(spot, speed: how);
    _goHome(how);
  }

  /// Tapped, it shows its places; and with a second tap it doesn't any more.
  void _tap() {
    if (_answer != null) return;
    setState(() => _docks = !_docks);
    if (_docks) _show();
    _goHome();
  }

  void _goHome([Offset speed = Offset.zero]) {
    setState(() {
      _held = false;
      _open = null;
    });
    context.reduceMotion ? _tile.stand(_home) : _tile.go(_home, speed: speed);
    _slide();
  }

  /// It rises half way to its sentence, and all of its places there show.
  void _rises() {
    setState(() => _docks = _shown = true);
    final to = _home.shift(
      Offset(0, (_zones.paper.center.dy - _home.center.dy) * _half),
    );
    context.reduceMotion ? _tile.stand(to) : _tile.go(to);
    _slide();
  }

  static const _half = 0.4;

  void _settles() {
    setState(() => _docks = _shown = false);
    if (_answer != null) return;
    _held ? _slide() : _goHome();
  }

  // ---- The answer --------------------------------------------------------------

  /// It goes to the spot [s], from the hand with its [speed]; null: "Weiß
  /// nicht", so it goes where it belongs.
  void _give(int? s, {Offset? speed}) {
    if (_answer != null) return;
    final place = s == null ? null : widget.ask.placeAt(_rail.spots[s].place);
    final answer = place?.counts ?? Recall.notYet;
    _from = _offset;
    setState(() {
      _held = _docks = false;
      _inLine = true;
      _answer = answer;
      _asked = s != null;
      _why = widget.explains ? place?.why : null;
      _open = s ?? _rail.right;
    });
    widget.onAnswer(answer);
    final seat = _inRoom(_rail.seatAt(_open!));
    if (context.reduceMotion) {
      _tile.stand(seat);
      if (speed != null) InHand.docked();
    } else {
      _tile.go(
        seat,
        speed: speed,
        onDock: speed == null
            ? null
            : () {
                if (!_seated) InHand.docked();
              },
      );
    }
    _slide();
    after(
      context.motion(ExerciseTiming.takeIn),
      () => _seat(place == null ? null : answer),
    );
  }

  /// It has docked, and is judged; [answer] null: nothing was answered.
  void _seat(Recall? answer) {
    setState(() {
      _seated = true;
      _told = _why != null;
      _sage = answer == Recall.knew;
    });
    switch (answer) {
      case null:
        _join();
      case Recall.knew:
        InHand.right();
        if (!context.reduceMotion) unawaited(_ring.forward(from: 0));
        after(context.motion(LooseWordView.sage), _join);
      case Recall.nearly || Recall.notYet:
        after(
          ExerciseTiming.beforeMending(context, ExerciseTiming.seesWrong),
          _mend,
        );
    }
  }

  /// It is lifted, carried and set down where it belongs, and the others make
  /// room.
  void _mend() {
    setState(() {
      _mendsFrom = _open;
      _open = _rail.right;
    });
    if (context.reduceMotion) {
      _put();
      _slide();
      return _join();
    }
    after(LooseWordView.knocks, _slide);
    unawaited(_mends.forward(from: 0));
    after(_carries, _join);
  }

  /// It is where it is by now on its way.
  void _carryOn() {
    if (_joined) return;
    final t = _mends.value * StageTiming.landed;
    final at = Offset.lerp(
      _rail.seatAt(_mendsFrom!).center,
      _rail.seatAt(_open!).center,
      StageTiming.along(t),
    )!;
    _tile.follow(_wordsAt - Offset(0, _from + _rail.lift * _up) + at);
  }

  /// How high it is lifted on that way (0–1).
  double get _up => StageTiming.up(_mends.value * StageTiming.landed);

  /// The pill becomes a word of the sentence, and its sign shows itself.
  void _join() {
    setState(() => _joined = true);
    final bare = _inRoom(_rail.bareRectAt(_open!));
    _run(_solid, to: 0);
    context.reduceMotion ? _tile.stand(bare) : _tile.go(bare);
    _slide();
    after(context.motion(LooseWordView.signs), () {
      setState(() => _ruled = true);
      if (widget.ask.show != null) _run(_sign);
    });
    if (!_sage) return;
    goOnAfter(
      context.motion(LooseWordView.signs) +
          switch (widget.ask.show) {
            RuleShow(:final de, :final en) => TopicTiming.reading(
              de,
              widget.help ? en : '',
            ),
            null => TopicTiming.onAfterRight,
          },
      widget.cues.onNext,
    );
  }

  // ---- The page ------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final ask = widget.ask;
    return ExercisePage(
      task: ask.asks,
      taskEn: ask.asksEn,
      help: widget.help,
      answered: _answer != null,
      zones: _lay,
      scroll: _scroll,
      carrying: _held || _answer != null && !_seated,
      onStay: stay,
      shows: GestureShow(
        Gesture.loose,
        ready: widget.cues.active && _loose && !_inLine && _answer == null,
        steps: [_rises],
        ends: _settles,
      ),
      paper: _paper,
      over: _over,
      verdict: _seated ? Verdict.of(_answer!) : null,
      reason: PageReason.says(ask.show, _why)
          ? PageReason(
              shown: _ruled,
              told: _told,
              help: widget.help,
              show: ask.show,
              why: _why,
            )
          : null,
      foot: PageFoot(
        step: _answer == null ? FootStep.unsure : FootStep.next,
        onUnsure: () {
          _knock();
          _give(null);
        },
        onNext: widget.cues.onNext,
      ),
    );
  }

  /// What stands on the paper, for a screen reader.
  String get _reads => !_loose
      ? widget.ask.before!.words.map((w) => w.text).join(' ')
      : _rail.textAt(_answer == null ? null : _rail.spots[_open!].place);

  Widget _paper(BuildContext context, PageZones zones) {
    final sentence = Semantics(
      container: true,
      liveRegion: _answer != null,
      attributedLabel: german(_reads),
      child: CustomPaint(
        painter: RailPainter(
          rail: _rail,
          row: _row,
          comes: _comes,
          drops: _drops,
          heads: _heads,
          loose: _loose,
          tile: _joined ? _tile : null,
          place: _open == null ? null : _rail.spots[_open!].place,
          at: Offset(0, _from) - _wordsAt,
          sign: _sign,
          ruled: _ruled,
          ink: RailInk(_rail.measure, StageColors.of(context)),
        ),
      ),
    );
    return PagePaper(
      height: zones.paper.height,
      ring: _ring,
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: _loose ? null : (_) => _knock(),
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
                    SizedBox(height: _rail.height, child: sentence),
                    // (Of the new sentence: not under the old one.)
                    if (_meaning.isNotEmpty)
                      ExcludeSemantics(
                        excluding: !_loose,
                        child: AnimatedOpacity(
                          opacity: _loose ? 1 : 0,
                          duration: context.motion(ExerciseTiming.words),
                          child: Meaning(_meaning),
                        ),
                      ),
                  ],
                ),
              ),
              if (_answer == null)
                for (final MapEntry(key: place, value: at)
                    in _rail.docks.entries)
                  Positioned.fromRect(
                    key: ValueKey('dock-$place'),
                    rect: Rect.fromCenter(
                      center: _origin + at,
                      width: WordRail.touch,
                      height: WordRail.touch,
                    ),
                    child: _Dock(
                      shown: _docks,
                      says: widget.ask.placeAt(place).sentence,
                      onTap: () => _give(
                        _rail.spots.indexWhere(
                          (s) => s.docks && s.place == place,
                        ),
                      ),
                    ),
                  ),
            ],
          ),
        ),
      ),
    );
  }

  /// How the loose word looks, like every other pill: taken in, it is the
  /// learner's own; at a wrong place it only stands there; and where the page
  /// takes it itself, it is what was right.
  CardLook get _look => switch (_answer) {
    null => _docks ? CardLook.chosen : CardLook.offered,
    _ when _asked && !_seated => CardLook.chosen,
    Recall.knew => CardLook.right,
    _ when _asked && _mendsFrom == null => CardLook.idle,
    _ => CardLook.reveal,
  };

  /// The loose word's pill, until it is a word of the sentence.
  List<Widget> _over(BuildContext context, PageZones zones) {
    if (!_loose || _joined && _solid.isDismissed) return const [];
    final ask = widget.ask, answered = _answer != null;
    final size = _inLine ? _rail.size : _rows.size;
    final pill = ExcludeSemantics(
      // (It is read with its sentence then.)
      excluding: answered,
      child: MergeSemantics(
        child: Semantics(
          selected: _docks,
          child: ListenableBuilder(
            listenable: _mends,
            builder: (context, _) => AnswerPill(
              text: _was ?? ask.word,
              style: ExerciseMetrics.answerStyle(context.text, size),
              look: _look,
              move: context.motion(ExerciseTiming.takeIn),
              onTap: answered ? null : _tap,
              hand: InFinger(onTake: _take, onMove: _carry, onLet: _let),
              held: _held || _shown || _mends.isAnimating && _up > 0.5,
              drawn: (ink) =>
                  LooseLetters(_was ?? ask.word, heads: _heads, ink: ink),
            ),
          ),
        ),
      ),
    );
    return [
      CarriedTile(
        key: const ValueKey('loose'),
        body: _tile,
        scroll: answered ? _scroll : null,
        from: _from,
        window: answered && zones.scrolls
            ? (Offset.zero & Size(zones.room.width, zones.answeredEnd)).shift(
                -_inRoom(_rail.seatAt(_open!)).topLeft,
              )
            : null,
        child: Stack(
          fit: StackFit.expand,
          clipBehavior: Clip.none,
          children: [
            FadeTransition(
              opacity: _solid,
              child: RepaintBoundary(
                child: ask.before != null
                    ? pill
                    : Rise(
                        progress: _comes.drive(
                          CurveTween(curve: AppMotion.settle),
                        ),
                        rise: AppMotion.enterRise,
                        fromScale: AppMotion.enterScale,
                        child: pill,
                      ),
              ),
            ),
            // (As it stood in the old sentence.)
            if (_was case final was?)
              IgnorePointer(
                child: FadeTransition(
                  opacity: ReverseAnimation(_solid),
                  child: Center(
                    child: OverflowBox(
                      maxWidth: double.infinity,
                      maxHeight: double.infinity,
                      child: ExcludeSemantics(
                        child: Text(
                          was,
                          maxLines: 1,
                          softWrap: false,
                          style: _rail.measure.style.copyWith(
                            color: context.colors.onSurface,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    ];
  }
}

/// A place the loose word can be tapped to: a small dock on the rail.
class _Dock extends StatelessWidget {
  const _Dock({required this.shown, required this.says, required this.onTap});

  final bool shown;

  /// The sentence it makes.
  final String says;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final primary = context.colors.primary;
    final duration = context.motion(
      shown ? AppMotion.standard : AppMotion.quick,
    );
    return IgnorePointer(
      ignoring: !shown,
      child: ExcludeSemantics(
        excluding: !shown,
        child: Semantics(
          container: true,
          button: true,
          attributedLabel: german(says),
          onTap: onTap,
          excludeSemantics: true,
          child: Pressable(
            onTap: onTap,
            child: Center(
              child: AnimatedScale(
                scale: shown ? 1 : 0.6,
                duration: duration,
                curve: AppMotion.settle,
                child: AnimatedOpacity(
                  opacity: shown ? 1 : 0,
                  duration: duration,
                  child: Container(
                    width: WordRail.dot,
                    height: WordRail.dot,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Color.alphaBlend(
                        primary.withValues(alpha: 0.14),
                        StageColors.of(context).paper,
                      ),
                      border: Border.all(
                        color: primary.withValues(alpha: 0.8),
                        width: Hairline.state,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
