import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../grammar/scene.dart';
import '../../grammar/word_parts.dart';
import '../../review/review_scheduler.dart' show Recall;
import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../../topics/topic_models.dart' show RuleReason;
import '../exercise/answer_pill.dart';
import '../exercise/exercise_flow.dart';
import '../exercise/exercise_metrics.dart';
import '../exercise/exercise_page.dart';
import '../exercise/exercise_parts.dart';
import '../exercise/in_hand.dart';
import '../exercise/shows_once.dart';
import '../exercise/verdict.dart';
import '../placement/answer_card.dart' show CardLook;
import '../spoken_language.dart';
import '../topics/step_cues.dart';
import '../topics/topic_parts.dart';
import 'answer_parts.dart';
import 'site_painter.dart';
import 'stage/answered_sentence.dart';
import 'stage/stage_layout.dart' show StageMeasure;
import 'stage/stage_painter.dart';
import 'stage/stage_timing.dart';
import 'word_site.dart';

/// "Wortbau" (2026-12-23): the learner builds a word out of its parts
/// ([WordParts]), and it flies into its sentence.
///
/// The stem stands large between the sentence and the parts. A part is carried
/// to a place, which opens for it, or thrown there, or tapped: then it flies.
/// One that could go to two places shows them both when it is tapped.
///
/// Each part is judged as it docks. A right one becomes letters of the word; two
/// dots fall onto their letter. A wrong one sits there for a moment, goes home
/// and dims, and the word it would have made gets its reason under the
/// sentence. The learner goes on meanwhile: the next tile can be taken at once.
///
/// With all of them in, they light, and the word shrinks and flies into its gap.
/// From there on everything is as after any gap: the rule shows itself in the
/// sentence. It was known if nothing wrong was tried.
class WordPartsView extends StatefulWidget {
  const WordPartsView({
    super.key,
    required this.ask,
    required this.seed,
    required this.cues,
    required this.onAnswer,
    this.help = false,
    this.explains = false,
  });

  final WordParts ask;

  /// The order the parts are shown in.
  final int seed;
  final StepCues cues;

  /// The learner answered: once, as the last part is in, or with "Weiß nicht".
  final ValueChanged<Recall> onAnswer;

  /// English under the German (A0–A1).
  final bool help;

  /// Why a wrong part is wrong is said (A0–A2).
  final bool explains;

  /// So long a wrong part sits at its place; and so long after that it is on its
  /// way home before it dims.
  static const sits = Duration(milliseconds: 420);
  static const dims = Duration(milliseconds: 260);

  /// Two dots fall onto their letter.
  static const fall = Duration(milliseconds: 330);

  /// Once the last part is in: they begin to light (after dots, a little later),
  /// are lit, and the word flies.
  static const lightsAfter = Duration(milliseconds: 100);
  static const lightsAfterDots = Duration(milliseconds: 150);
  static const light = Duration(milliseconds: 200);
  static const rests = Duration(milliseconds: 40);
  static const flight = Duration(milliseconds: 380);

  /// With less motion the finished word stands there so long before it is in its
  /// sentence.
  static const stands = Duration(milliseconds: 600);

  /// "Weiß nicht": the parts come one after the other.
  static const next = Duration(milliseconds: 260);

  /// A tile is so wide at least, and the word stands so far over the first ones
  /// at least, and at most.
  static const leastTile = 56.0, overTiles = 12.0, mostOverTiles = 56.0;

  /// So tall a word is large.
  static const large = 54.0;

  @override
  State<WordPartsView> createState() => _WordPartsViewState();
}

/// A part, and what became of it.
class _Tile {
  _Tile(this.part, this.index, TickerProvider vsync) : body = TileBody(vsync);

  final PartTile part;
  final int index;
  final TileBody body;
  Rect home = Rect.zero;

  /// The place it is at, or on its way to; null: it is at home, or on its way
  /// there. [docked]: it has arrived.
  PartPlace? at;
  bool docked = false;

  /// It has become letters of the word; it was wrong at its [PartTile.trap]; it
  /// has nowhere to go any more, and shows it.
  bool used = false, missed = false, dims = false;

  /// It is wrong where it is going.
  bool get strays => at != null && at != part.home;
}

class _WordPartsViewState extends State<WordPartsView>
    with TickerProviderStateMixin, StepTimers {
  WordParts get ask => widget.ask;

  late final List<_Tile> _tiles = [
    for (final (i, part) in ([
      ...widget.ask.tiles,
    ]..shuffle(math.Random(widget.seed))).indexed)
      _Tile(part, i, this),
  ];

  // ---- What moves --------------------------------------------------------------

  late final _dealt = AnimationController(
    vsync: this,
    duration: RiseIn.total(_tiles.length + 1),
  );

  /// The pieces of the word, and its places.
  late final _row = SprungRow(this);
  late final _falls = AnimationController(
    vsync: this,
    duration: WordPartsView.fall,
  );
  late final _lights = AnimationController(
    vsync: this,
    duration: WordPartsView.light,
  );
  late final _flies = AnimationController(
    vsync: this,
    duration: WordPartsView.flight,
  );
  late final _sign = AnimationController(
    vsync: this,
    duration: StageTiming.draw,
  );
  late final _ring = AnimationController(vsync: this, duration: AppMotion.ring);
  final _scroll = ScrollController();

  // ---- What is known -----------------------------------------------------------

  bool _begun = false;

  /// The parts that are in, and the tiles they came on.
  Map<PartPlace, String> _on = const {};
  Map<PartPlace, TileBody> _bodies = const {};

  /// The tile in the learner's hand, where it was picked up, whether it has been
  /// carried at all, the places it can go to, and the one that draws it.
  _Tile? _held;
  Offset _heldAt = Offset.zero;
  bool _carried = false;
  List<PartPlace> _drawing = const [];
  Magnet? _magnet;
  PartPlace? _near;

  /// The tile that was tapped and could go to two places: they show.
  _Tile? _picked;

  /// They show themselves what can be done with them.
  bool _shown = false;

  /// The one that moved last lies over the others.
  _Tile? _last;
  Timer? _slip;

  /// Something wrong was tried, and why the last one is wrong.
  bool _missed = false;
  RuleReason? _why;

  /// How it went; null: it is open. [_helped]: after "Weiß nicht".
  Recall? _answer;
  bool _helped = false;

  /// The word is on its way into its sentence; it is there, and the rule shows
  /// itself.
  bool _leaves = false, _landed = false;

  // The layout, made for one size and text scale.
  (PageRoom, TextScaler)? _laidFor;
  late ExerciseFlow _flow;
  late PillRows _rows;
  late PageZones _zones;
  late WordSite _site;

  /// Where the site begins in the room; and the gap, seen from the first line of
  /// the sentence.
  Offset _siteAt = Offset.zero;
  Rect _gap = Rect.zero;

  String get _meaning => widget.help ? ask.en : '';

  /// All of its parts are in.
  bool get _whole => _on.length == ask.parts.length;

  @override
  bool get stepActive => widget.cues.active;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _begin();
  }

  @override
  void didUpdateWidget(WordPartsView old) {
    super.didUpdateWidget(old);
    _begin();
    if (widget.cues.active && !old.cues.active) {
      resumeTimers();
    }
  }

  void _begin() {
    if (_begun || !widget.cues.comes) return;
    _begun = true;
    if (widget.cues.stands) {
      _dealt.value = 1;
    } else {
      _run(_dealt);
    }
    widget.cues.onEntered();
  }

  /// [c] runs to its end; with less motion it is there at once.
  void _run(AnimationController c) =>
      context.reduceMotion ? c.value = 1 : unawaited(c.forward());

  @override
  void dispose() {
    for (final c in [_dealt, _falls, _lights, _flies, _sign, _ring]) {
      c.dispose();
    }
    for (final tile in _tiles) {
      tile.body.dispose();
    }
    _slip?.cancel();
    _row.dispose();
    _scroll.dispose();
    super.dispose();
  }

  // ---- The layout --------------------------------------------------------------

  PageZones _lay(BuildContext context, PageRoom room) {
    final scaler = MediaQuery.textScalerOf(context);
    if (_laidFor == (room, scaler)) return _zones;
    _laidFor = (room, scaler);
    final text = context.text;
    final width = room.width - 2 * ExerciseMetrics.side;
    final inner = width - 2 * ExerciseMetrics.inset;
    TextStyle bold(double size) => ExerciseMetrics.answerStyle(text, size);
    ExerciseFlow flowIn(List<double> sizes) => ExerciseFlow.of(
      ask.sentence,
      [ask.word],
      plain: (size) => ExerciseMetrics.givenStyle(text, size),
      bold: bold,
      scaler: scaler,
      width: inner,
      sizes: sizes,
      larger: ExerciseMetrics.larger(scaler, tall: room.tall),
      hangs: hangsUnder(ask.show),
    );
    double paperOf(ExerciseFlow flow) => SentencePaper.heightOf(
      flow,
      meaning: _meaning,
      text: text,
      scaler: scaler,
    );

    PillRows rowsBy(ExerciseFlow flow) => PillRows.of(
      [for (final tile in _tiles) tile.part.text],
      text: text,
      scaler: scaler,
      width: width,
      largest: flow.size,
      least: WordPartsView.leastTile,
      most: room.free / 2,
    );
    WordSite siteIn(double most, ExerciseFlow flow) => WordSite.of(
      ask,
      style: bold,
      width: width,
      least: scaler.scale(flow.size),
      most: most,
    );
    // What stands on the page besides the word itself.
    double besides(ExerciseFlow flow) =>
        paperOf(flow) +
        ExerciseMetrics.between +
        WordPartsView.overTiles +
        rowsBy(flow).height +
        ExerciseMetrics.last;
    _flow = flowIn(ExerciseMetrics.sentence);
    if (room.last) {
      // (With large text on a small phone it is rather smaller than out of
      // sight.)
      for (final size in ExerciseMetrics.belowLeast(scaler)) {
        if (besides(_flow) + siteIn(0, _flow).height <= room.free) break;
        _flow = flowIn([size]);
      }
    }
    final paper = paperOf(_flow), free = room.free - besides(_flow);
    _rows = rowsBy(_flow);
    // (The gap is as wide as its word from the start: nothing in the sentence
    // moves as that comes.)
    _gap = _flow.layout([ask.word]).slots.single;
    double tall(RuleReason? why, [RuleShow? show]) => PageReason.heightOf(
      show: show,
      why: why,
      help: widget.help,
      text: text,
      scaler: scaler,
      width: inner,
    );
    // Why a part is wrong stands over the word (there is room for it, if that is
    // still large then; if not, it is brought into sight). The rule comes under
    // it, once the word has left.
    final whys = [
      if (widget.explains)
        for (final tile in ask.tiles)
          if (tile.trap != null)
            for (final on in [ask.parts, const <PartPlace, String>{}])
              ?ask.whyNot(tile, on),
    ];
    final told = whys.fold(0.0, (most, why) => math.max(most, tall(why)));
    final reason = [
      for (final why in [null, ...whys]) tall(why, ask.show),
    ].reduce(math.max);
    final under = PageZones.said(room.verdict, told);
    final kept = room.height - room.lead - besides(_flow) - under;
    final keeps = kept >= siteIn(WordPartsView.large, _flow).height;
    _site = siteIn(keeps ? kept : free, _flow);
    _zones = PageZones.of(
      room,
      paper: paper,
      told: told,
      reason: reason,
      answers: _site.height + WordPartsView.overTiles + _rows.height,
      whole: true,
    );
    final first = _zones.answers.bottom - _rows.height;
    for (final tile in _tiles) {
      tile.home = _rows.pills[tile.index].shift(
        Offset(_zones.answers.left, first),
      );
    }
    // The word stands in the middle of what is left over the tiles, near enough
    // for a thumb.
    final from = math.min(
      _zones.answers.top,
      math.max(_zones.sheet.bottom, _zones.paper.bottom + under),
    );
    final spare = first - from - _site.height;
    _siteAt = Offset(
      _zones.answers.left,
      first -
          _site.height -
          (spare / 2).clamp(
            WordPartsView.overTiles,
            WordPartsView.mostOverTiles,
          ),
    );
    _put();
    return _zones;
  }

  /// Everyone is where they belong at once. (What was in the hand is at home
  /// again, and what was on its way has arrived.)
  void _put() {
    _held = _near = null;
    _row.stand(_site.goals(_state));
    for (final tile in _tiles) {
      final place = tile.used ? tile.part.home : tile.at;
      tile.body.stand(place == null ? tile.home : _seatOf(tile, place));
      if (tile.at == null || tile.docked) continue;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _dock(tile);
      });
    }
  }

  double get _offset => _scroll.hasClients ? _scroll.offset : 0;

  /// Where the sentence's first line begins in the room, on a paper that isn't
  /// scrolled.
  Offset get _wordsAt =>
      _zones.paper.topLeft +
      const Offset(ExerciseMetrics.inset, SentencePaper.top);

  /// How the word is to stand. (Once it is whole, nothing can go to it any more.)
  SiteState get _state => SiteState(
    on: _on,
    open: {
      if (!_whole)
        for (final tile in _tiles)
          if (!tile.used) ...{?tile.at, ..._placesOf(tile)},
    },
    near: {
      // (Each as wide as the widest that could go there: none of them is meant.)
      if (_shown)
        for (final tile in [
          ..._tiles,
        ]..sort((a, b) => a.home.width.compareTo(b.home.width)))
          for (final place in _placesOf(tile)) place: tile.part.text,
      if (_picked case final tile?)
        for (final place in _placesOf(tile)) place: tile.part.text,
      for (final tile in _tiles) ?tile.at: tile.part.text,
      ?_near: ?_held?.part.text,
    },
  );

  /// Where [tile] can go now: not where it was wrong, nor where another part is,
  /// or is about to be.
  Set<PartPlace> _placesOf(_Tile tile) => {
    if (!tile.used)
      for (final place in tile.part.places)
        if (!(tile.missed && place == tile.part.trap) &&
            !_on.containsKey(place) &&
            !_tiles.any(
              (other) =>
                  !identical(other, tile) &&
                  other.at == place &&
                  other.part.home == place,
            ))
          place,
  };

  /// [tile] at [place], in the room.
  Rect _seatOf(_Tile tile, PartPlace place) => Rect.fromCenter(
    center: _siteAt + _site.seatOf(place, _state, tall: tile.home.height),
    width: tile.home.width,
    height: tile.home.height,
  );

  /// The word makes room for what is at it now, and whoever is on the way to it
  /// goes on to where its place will be.
  void _slide() {
    final goals = _site.goals(_state);
    context.reduceMotion ? _row.stand(goals) : _row.go(goals);
    for (final tile in _tiles) {
      if (tile.at != null) _aim(tile);
    }
    if (_held case final tile?) _drawsTo(tile);
  }

  void _aim(_Tile tile, {Offset? speed}) {
    final seat = _seatOf(tile, tile.at!);
    if (context.reduceMotion) return tile.body.stand(seat);
    tile.body.go(
      seat,
      speed: speed,
      onDock: tile.docked ? null : () => _dock(tile),
    );
  }

  // ---- In the hand -------------------------------------------------------------

  /// [tile] can be taken and tapped: at home, on its way there, and right where it
  /// is wrong, as long as there is somewhere else for it.
  bool _can(_Tile tile) =>
      _answer == null &&
      (tile.at == null || tile.docked && tile.strays) &&
      _placesOf(tile).isNotEmpty;

  void _take(_Tile tile) {
    InHand.felt();
    // (While another finger holds one, the others can only be tapped.)
    if (_held != null || !_can(tile)) return;
    _clear();
    setState(() {
      tile.body.hold();
      _held = _last = tile;
      _heldAt = tile.body.at;
      _carried = false;
      if (!identical(_picked, tile)) _picked = null;
    });
    _drawsTo(tile);
  }

  /// The places that draw [tile], each as it is with that in it: so none runs
  /// away from it as it opens.
  void _drawsTo(_Tile tile) {
    final state = _state;
    _drawing = _placesOf(tile).toList();
    _magnet = Magnet([
      for (final place in _drawing)
        _site
            .slotOf(
              WordSite.at(
                _site.rest(
                  SiteState(
                    on: state.on,
                    open: state.open,
                    near: {place: tile.part.text},
                  ),
                ),
                place,
              ),
            )
            .outerRect
            .shift(_siteAt),
    ], rest: tile.home.center);
  }

  void _carry(_Tile tile, Offset way) {
    if (!identical(tile, _held)) return;
    tile.body.follow(_heldAt + way);
    // (A finger that only taps opens nothing.)
    if (!_carried && way.distance < InHand.slop) return;
    _carried = true;
    KnownGestures.current.add(Gesture.parts);
    final now = _near == null ? -1 : _drawing.indexOf(_near!);
    final at = _magnet!.nearest(tile.body.at, now: now < 0 ? null : now);
    final near = at == null ? null : _drawing[at];
    if (near == _near && _picked == null) return;
    if (near != null && near != _near) InHand.felt();
    setState(() {
      _near = near;
      _picked = null;
    });
    _slide();
  }

  /// It is let go: at the place that opened for it or thrown at one, there; else
  /// it goes home.
  void _let(_Tile tile, Offset? speed) {
    if (!identical(tile, _held)) return;
    final how = speed ?? Offset.zero;
    // (Thrown back down, it isn't to stay there.)
    final away = how.dy >= InHand.flick && how.dy > how.dx.abs();
    PartPlace? place;
    if (speed != null && !away) {
      place = _near;
      if (place == null) {
        final at = InHand.thrownTo(
          [for (final slot in _magnet!.places) slot.center],
          tile.body.at,
          how,
        );
        place = at == null ? null : _drawing[at];
      }
    }
    place == null ? _home(tile, how) : _give(tile, place, speed: how);
  }

  /// [tile] is tapped: it goes to its place. If there are two, they show, until
  /// one of them is tapped, or the tile again.
  void _tap(_Tile tile) {
    final mine = identical(tile, _held);
    if (!mine && !_can(tile)) return;
    final places = _placesOf(tile);
    // (A second tap right after another is a slip.)
    if (places.isEmpty || (_slip?.isActive ?? false)) {
      if (mine) _home(tile);
      return;
    }
    if (places.length == 1) return _give(tile, places.single);
    _clear();
    setState(() => _picked = identical(_picked, tile) ? null : tile);
    _home(tile);
  }

  /// [tile] goes home.
  void _home(_Tile tile, [Offset speed = Offset.zero]) {
    setState(() {
      if (identical(tile, _held)) _held = _near = null;
      tile
        ..at = null
        ..docked = false;
    });
    context.reduceMotion
        ? tile.body.stand(tile.home)
        : tile.body.go(tile.home, speed: speed == Offset.zero ? null : speed);
    _slide();
  }

  /// They rise towards the word, one after the other, and every place that is open
  /// there expects them.
  void _rises() {
    setState(() => _shown = true);
    _slide();
    for (final tile in _tiles) {
      after(context.motion(ExerciseTiming.showsNext * tile.index), () {
        if (!_shown || identical(tile, _held) || !_can(tile)) return;
        final to = tile.home.shift(const Offset(0, -ExerciseMetrics.shows));
        context.reduceMotion ? tile.body.stand(to) : tile.body.go(to);
      });
    }
  }

  void _settles() {
    setState(() => _shown = false);
    for (final tile in _tiles) {
      if (tile.used || tile.at != null || identical(tile, _held)) continue;
      context.reduceMotion
          ? tile.body.stand(tile.home)
          : tile.body.go(tile.home);
    }
    _slide();
  }

  // ---- A part goes to its place ------------------------------------------------

  /// [tile] goes to [place], from the hand with its [speed].
  void _give(_Tile tile, PartPlace place, {Offset? speed}) {
    _clear(place);
    _slip?.cancel();
    _slip = Timer(InHand.slip, () {});
    setState(() {
      if (identical(tile, _held)) _held = _near = null;
      _picked = null;
      _last = tile;
      tile
        ..at = place
        ..docked = false;
    });
    if (context.reduceMotion) {
      _slide();
      return _dock(tile);
    }
    _aim(tile, speed: speed);
    _slide();
  }

  /// Whoever sits at a wrong place goes home for the next one, and whoever is on
  /// the way to [place]: that one was given, too.
  void _clear([PartPlace? place]) {
    for (final tile in _tiles) {
      if (tile.used || !tile.strays) continue;
      if (!tile.docked) {
        if (tile.at != place) continue;
        _judge(tile);
      }
      _back(tile);
    }
  }

  /// [tile] is at its place, and is judged.
  void _dock(_Tile tile) {
    if (tile.at == null || tile.docked) return;
    tile.docked = true;
    if (!tile.strays) return _fits(tile);
    _judge(tile);
    after(WordPartsView.sits, () {
      if (tile.docked && tile.strays) _back(tile);
    });
  }

  /// [tile] is wrong where it is, and the word it makes gets its reason.
  void _judge(_Tile tile) {
    setState(() {
      _missed = tile.missed = true;
      _why = widget.explains ? ask.whyNot(tile.part, _on) : null;
    });
    if (!_zones.scrolls) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final why = PageReason.heightOf(
        why: _why,
        help: widget.help,
        text: context.text,
        scaler: MediaQuery.textScalerOf(context),
        width: _flow.width,
      );
      final top = _zones.paper.bottom, verdict = _laidFor!.$1.verdict;
      _bring(top, top + PageZones.said(verdict, why));
    });
  }

  /// On a paper that is longer than its window: what is on it [from] here [to]
  /// there comes into sight, a little room around it.
  void _bring(double from, double to) {
    if (!_zones.scrolls) return;
    final high = math.max(0.0, from - Space.sm);
    final low = math.min(high, to + Space.sm - _zones.openEnd);
    if (_offset > high) ExercisePage.bring(context, _scroll, high);
    if (_offset < low) ExercisePage.bring(context, _scroll, low);
  }

  /// [tile] was wrong and goes home; on its way there it dims, if there is
  /// nowhere else it could go.
  void _back(_Tile tile) {
    _home(tile);
    after(context.motion(WordPartsView.dims), _dim);
  }

  void _dim() => setState(() {
    for (final tile in _tiles) {
      tile.dims =
          !tile.used &&
          tile.at == null &&
          !identical(tile, _held) &&
          _placesOf(tile).isEmpty;
    }
  });

  /// [tile] is right, and becomes letters of the word.
  void _fits(_Tile tile) {
    final place = tile.at!, dots = tile.part.text == PartTile.dots;
    setState(() {
      _on = {..._on, place: tile.part.text};
      _bodies = {..._bodies, place: tile.body};
      tile
        ..used = true
        ..at = null;
    });
    _dim();
    _slide();
    if (dots) _run(_falls);
    final whole = _whole;
    if (whole && _answer == null) {
      setState(() => _answer = _missed ? Recall.notYet : Recall.knew);
      widget.onAnswer(_answer!);
    }
    if (!_helped) {
      // (Two dots are felt as they land.)
      final lands = whole && !_missed ? InHand.right : InHand.docked;
      dots && !context.reduceMotion
          ? after(WordPartsView.fall * 0.5, lands)
          : lands();
    }
    if (whole) _finish(dots: dots);
  }

  /// "Weiß nicht": what is missing comes, one part after the other.
  void _help() {
    if (_answer != null) return;
    if (_held case final held?) _home(held);
    // (Whatever is wrong, also what is still on its way there: it may belong elsewhere,
    // and is fetched for that.)
    for (final tile in _tiles) {
      if (!tile.used && tile.strays) _back(tile);
    }
    setState(() {
      _helped = true;
      _picked = null;
      _answer = Recall.notYet;
    });
    widget.onAnswer(Recall.notYet);
    final missing = [
      for (final part in ask.tiles)
        for (final tile in _tiles)
          if (identical(tile.part, part) &&
              part.home != null &&
              !tile.used &&
              tile.at == null)
            tile,
    ];
    for (final (i, tile) in missing.indexed) {
      void comes() => _give(tile, tile.part.home!);
      i == 0 ? comes() : after(WordPartsView.next * i, comes);
    }
  }

  // ---- The word goes into its sentence -----------------------------------------

  void _finish({required bool dots}) {
    if (_held case final held?) _home(held);
    if (context.reduceMotion) {
      _lights.value = 1;
      return after(WordPartsView.stands, _land);
    }
    final lights = dots
        ? WordPartsView.lightsAfterDots
        : WordPartsView.lightsAfter;
    final leaves = lights + WordPartsView.light + WordPartsView.rests;
    after(lights, () => unawaited(_lights.forward()));
    after(leaves, () {
      setState(() => _leaves = true);
      unawaited(_flies.forward());
    });
    after(leaves + WordPartsView.flight, _land);
  }

  /// It is in its gap, and the rule shows itself in the sentence.
  void _land() {
    setState(() => _leaves = _landed = true);
    _run(_sign);
    if (_answer != Recall.knew) return;
    if (!context.reduceMotion) unawaited(_ring.forward(from: 0));
    goOnAfter(
      TopicTiming.readingOf(ask.show, help: widget.help),
      widget.cues.onNext,
    );
  }

  /// Where it goes, seen from the site.
  SiteGoal _goal() {
    final StageMeasure(:width, :height, :baseline) = _flow.bold;
    final wide = width(ask.word);
    final scale = wide / _site.measure.width(ask.word);
    final pill = _gap.shift(_wordsAt - Offset(0, _offset) - _siteAt);
    return (
      pill: pill,
      at:
          pill.center +
          Offset(-wide / 2, baseline - height / 2 - scale * _site.baseline),
      scale: scale,
    );
  }

  /// How the word looks on its pill.
  CardLook get _pill =>
      _answer == Recall.knew ? CardLook.right : CardLook.reveal;

  // ---- The page ------------------------------------------------------------------

  @override
  Widget build(BuildContext context) => ExercisePage(
    task: ask.asks,
    taskEn: ask.asksEn,
    help: widget.help,
    // (Till the word leaves its site, nothing else is to be there.)
    answered: _leaves,
    zones: _lay,
    scroll: _scroll,
    carrying: _held != null,
    onStay: stay,
    shows: GestureShow(
      Gesture.parts,
      ready: widget.cues.active && _answer == null,
      steps: [_rises],
      ends: _settles,
    ),
    paper: _paper,
    over: _over,
    verdict: _missed || _leaves && _answer == Recall.notYet
        ? Verdict.missed
        : _landed
        ? Verdict.right
        : null,
    tells: _missed,
    reason: PageReason.says(ask.show, _why)
        ? AnimatedSwitcher(
            duration: context.motion(ExerciseTiming.words),
            layoutBuilder: (now, before) => Stack(
              alignment: Alignment.topLeft,
              children: [...before, ?now],
            ),
            child: PageReason(
              key: ValueKey(_why?.de),
              shown: _landed,
              told: _why != null,
              help: widget.help,
              show: ask.show,
              why: _why,
            ),
          )
        : null,
    foot: PageFoot(
      step: _answer == null ? FootStep.unsure : FootStep.next,
      onUnsure: _help,
      onNext: widget.cues.onNext,
    ),
  );

  Widget _paper(BuildContext context, PageZones zones) {
    final fills = [ask.word];
    final signed = switch (ask.show) {
      final show? when _landed => AnsweredSentence.maybe(
        show: show,
        flow: _flow,
        fills: fills,
      ),
      _ => null,
    };
    return SentencePaper(
      flow: _flow,
      fills: fills,
      empty: [!_landed],
      move: context.motion(ExerciseTiming.way),
      meaning: _meaning,
      sign: signed == null
          ? null
          : AnimatedBuilder(
              animation: _sign,
              builder: (context, _) => CustomPaint(
                painter: StagePainter(
                  pose: signed.poseAt(_sign.value),
                  measure: _flow.plain,
                  colors: StageColors.of(context),
                  tag: context.text.labelMedium!.copyWith(height: 1.2),
                  words: false,
                ),
              ),
            ),
      pill: _landed
          ? AnswerPill(
              text: ask.word,
              style: ExerciseMetrics.answerStyle(context.text, _flow.size),
              look: _pill,
              ring: _pill == CardLook.right ? _ring : null,
              onTap: null,
            )
          : null,
      over: signed == null || signed.underlined.isEmpty
          ? null
          : CustomPaint(
              painter: CardUnderlinePainter(
                sentence: signed,
                t: _sign,
                color: context.colors.primary,
              ),
            ),
    );
  }

  /// The word on its site, its places while a tile is to be put at one of them,
  /// and the tiles.
  List<Widget> _over(BuildContext context, PageZones zones) {
    int height(_Tile tile) => identical(tile, _held)
        ? 3
        : tile.at != null
        ? 2
        : identical(tile, _last)
        ? 1
        : 0;
    return [
      // (A tile that is in goes under the letters that were on it.)
      for (final tile in _tiles)
        if (tile.used) _tile(context, tile),
      if (!_landed) _word(context),
      if (_picked case final tile? when _answer == null)
        for (final place in _placesOf(tile)) _place(tile, place),
      for (var h = 0; h < 4; h++)
        for (final tile in _tiles)
          if (!tile.used && height(tile) == h) _tile(context, tile),
    ];
  }

  Widget _word(BuildContext context) => Positioned.fromRect(
    key: const ValueKey('word'),
    rect: _siteAt & Size(_site.width, _site.height),
    child: RiseIn(
      progress: _dealt,
      index: 0,
      count: _tiles.length + 1,
      child: IgnorePointer(
        child: Semantics(
          container: true,
          liveRegion: true,
          attributedLabel: german(ask.made(_on)),
          child: RepaintBoundary(
            child: CustomPaint(
              painter: SitePainter(
                site: _site,
                on: _on,
                row: _row,
                bodies: _bodies,
                origin: _siteAt,
                small:
                    MediaQuery.textScalerOf(context).scale(_rows.size) /
                    _site.size,
                falls: _falls,
                lights: _lights,
                flies: _flies,
                goal: _goal,
                colors: StageColors.of(context),
                tile: _lookOf(context, CardLook.chosen).ink,
                look: _lookOf(context, _pill),
                gaps: LookEdge.broken(_pill) ? 1 : 0,
              ),
            ),
          ),
        ),
      ),
    ),
  );

  static ExerciseLook _lookOf(BuildContext context, CardLook look) =>
      exerciseLook(look, scheme: context.colors, tutor: context.tutorColors);

  /// A place that [tile] can be tapped to, with the room a finger needs.
  Widget _place(_Tile tile, PartPlace place) {
    final slot = _site
        .slotOf(WordSite.at(_site.rest(_state), place))
        .outerRect
        .shift(_siteAt);
    return Positioned.fromRect(
      key: ValueKey('place-${place.name}'),
      rect: Rect.fromCenter(
        center: slot.center,
        width: math.max(slot.width, ExerciseMetrics.touch),
        height: math.max(slot.height, ExerciseMetrics.touch),
      ),
      child: Semantics(
        container: true,
        button: true,
        attributedLabel: german(ask.made({..._on, place: tile.part.text})),
        onTap: () => _give(tile, place),
        excludeSemantics: true,
        child: Pressable(
          onTap: () => _give(tile, place),
          child: const SizedBox.expand(),
        ),
      ),
    );
  }

  Widget _tile(BuildContext context, _Tile tile) {
    final gone = tile.used || _whole;
    final can = identical(tile, _held) || _can(tile);
    final picked = identical(tile, _picked);
    final text = tile.part.text, dots = text == PartTile.dots;
    final makes = switch (ask.vowel) {
      final at? when dots => WordParts.changed(ask.stem[at], text),
      _ => text,
    };
    return CarriedTile(
      key: ValueKey('tile-${tile.index}'),
      body: tile.body,
      child: RiseIn(
        progress: _dealt,
        index: tile.index + 1,
        count: _tiles.length + 1,
        child: IgnorePointer(
          ignoring: !can,
          child: ExcludeSemantics(
            excluding: gone,
            child: AnimatedOpacity(
              opacity: gone ? 0 : 1,
              duration: context.motion(ExerciseTiming.leaves),
              child: RepaintBoundary(
                child: MergeSemantics(
                  child: Semantics(
                    selected: picked,
                    child: AnswerPill(
                      text: makes,
                      style: ExerciseMetrics.answerStyle(
                        context.text,
                        _rows.size,
                      ),
                      look: tile.dims
                          ? CardLook.dimmed
                          : picked || tile.at != null
                          ? CardLook.chosen
                          : CardLook.offered,
                      onTap: can ? () => _tap(tile) : null,
                      hand: InFinger(
                        onTake: () => _take(tile),
                        onMove: (way) => _carry(tile, way),
                        onLet: (speed) => _let(tile, speed),
                      ),
                      held: identical(tile, _held) || _shown && can,
                      // (Once it is in, its letters are the word's.)
                      drawn: tile.used
                          ? (_) => const SizedBox.shrink()
                          : dots
                          ? (ink) => SizedBox.fromSize(
                              size: Dots.size * _site.size,
                              child: CustomPaint(
                                painter: DotsPainter(_site, makes, ink),
                              ),
                            )
                          : null,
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
