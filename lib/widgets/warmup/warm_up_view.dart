import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../../warmup/warm_up_items.dart';
import '../loose_columns.dart';
import '../notebook/notebook_parts.dart';
import '../rise.dart';
import '../topics/topic_parts.dart';
import 'warm_up_tile.dart';

/// The warm-up before a call (2026-12-16), under the tutor: a heading,
/// "Heute vielleicht nützlich" (with its English for A0–A1), then the plan's
/// tiles ([WarmUpTile]). (Its "×" and "Direkt starten" are the page's, along
/// the top.)
///
/// **Full** ([WarmUpShape.full]): the tiles fill the room, one under the
/// other, every other a little in (never a rigid grid), two small ones (a
/// word, a phrase, a pattern) side by side; more room at A0
/// ([WarmUpPlan.roomy]). The room under the tutor is low, so they scroll,
/// the heading with them: they fade out under him and above the orb, and
/// if the learner hasn't moved them a moment after they came, they lean up
/// once and settle back, to show there is more. **Compact**: one slim row
/// to glance at, just above the orb, which is the obvious next step. With
/// large text both are one column that scrolls.
///
/// It comes in by itself: the heading, then the tiles one after another
/// (`RiseIn`), each kind's line mark drawing itself as its tile lands. When
/// every tile is seen (turned or answered), one ring of light passes over
/// them, in the orb's green, and [onAllSeen] says so. [WarmUpViewState.close]
/// lets it sink away again; [WarmUpViewState.intoOrb] folds the tiles down
/// and sends them into the orb, as they go with the learner into the
/// conversation. With reduce motion nothing rises, draws, shines, leans or
/// travels: everything is there, or gone, at once.
///
/// Fill the room from under the tutor down to the bottom of the page with
/// it: [bottomInset] is the orb's room, which the tiles keep clear of until
/// they go into it.
class WarmUpView extends StatefulWidget {
  const WarmUpView({
    super.key,
    required this.plan,
    required this.tutorName,
    required this.bottomInset,
    this.orb,
    this.onTile,
    this.onAllSeen,
    this.onPicked,
    this.onDismiss,
  });

  final WarmUpPlan plan;
  final String tutorName;

  /// The orb's room at the bottom.
  final double bottomInset;

  /// The orb: where the tiles go ([WarmUpViewState.intoOrb]).
  final GlobalKey? orb;

  /// A tile was touched: the tutor may glance at it.
  final void Function(GlobalKey tile)? onTile;

  /// Every tile has been seen, for the first time.
  final VoidCallback? onAllSeen;

  /// The learner picked their first sentence.
  final ValueChanged<int>? onPicked;

  /// The tiles were pulled down past their top: like "×".
  final VoidCallback? onDismiss;

  static const heading = 'Heute vielleicht nützlich';
  static const headingEn = 'Might be useful today';
  static const start = 'Direkt starten';
  static const startEn = 'Start right away';

  /// How long the tiles take to sink away, and to fold into the orb (the
  /// last sets off [foldStep] after the first, per tile).
  static const sink = Duration(milliseconds: 300);
  static const fold = Duration(milliseconds: 520);
  static const foldStep = Duration(milliseconds: 45);

  /// A mark draws itself over this long, once its tile is most of the way
  /// in.
  static const draw = Duration(milliseconds: 450);

  /// The ring passes from one tile to the next this far apart.
  static const ringStep = Duration(milliseconds: 70);

  /// A pull of this much past the top, let go, dismisses it.
  static const dismissPull = 44.0;

  /// The tiles fade out over this much under the tutor, and above the orb.
  static const fadeTop = 18.0;
  static const fadeBottom = 20.0;

  /// If the tiles go on past the room and the learner hasn't moved them
  /// [nudgeAfter] after they came in, they lean up by [nudge] once and
  /// settle back: there is more below.
  static const nudgeAfter = Duration(milliseconds: 900);
  static const nudge = 30.0;
  static const nudgeUp = Duration(milliseconds: 460);
  static const nudgeBack = Duration(milliseconds: 620);

  /// How wide a tile of the compact row is, in a room [width] wide: the
  /// next one shows at the edge.
  static double compactWidth(double width) => math.min(300, width * 0.76);

  @override
  State<WarmUpView> createState() => WarmUpViewState();
}

class WarmUpViewState extends State<WarmUpView> with TickerProviderStateMixin {
  List<WarmUpItem> get _items => widget.plan.items;

  /// The tiles, coming in one after another.
  late final _in = AnimationController(
    vsync: this,
    duration: RiseIn.total(_items.length),
  );

  /// The heading (it also leaves first).
  late final _head = AnimationController(
    vsync: this,
    duration: AppMotion.enter,
  );

  /// The marks, drawing themselves as their tiles land.
  late final _drawn = AnimationController(
    vsync: this,
    duration: RiseIn.total(_items.length) + WarmUpView.draw,
  );

  /// The ring of light over all of them, once.
  late final _ring = AnimationController(
    vsync: this,
    duration: AppMotion.ring + WarmUpView.ringStep * (_items.length - 1),
  );

  /// The tiles on their way into the orb.
  late final _fold = AnimationController(
    vsync: this,
    duration: WarmUpView.fold + WarmUpView.foldStep * (_items.length - 1),
  );

  final _keys = <String, GlobalKey>{};
  GlobalKey _key(WarmUpItem item) =>
      _keys.putIfAbsent(item.id, () => GlobalKey(debugLabel: item.id));

  final _listKey = GlobalKey(debugLabel: 'warm-up tiles');
  final _scroll = ScrollController();
  Timer? _nudgeTimer;

  final _seen = <String>{};
  bool _opened = false, _allSeen = false, _leaving = false, _touched = false;
  double _pulled = 0;

  /// Where each tile goes on its way into the orb (its own centre to the
  /// orb's); a tile out of sight has none and just isn't there.
  Map<String, Offset>? _ways;

  /// The ids of the tiles turned or answered so far.
  Set<String> get seen => {..._seen};

  /// Whether every tile has been seen.
  bool get allSeen => _allSeen;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_opened) return;
    _opened = true;
    if (context.reduceMotion) {
      _in.value = _head.value = _drawn.value = 1;
    } else {
      unawaited(_head.forward());
      unawaited(_in.forward());
      unawaited(_drawn.forward());
      _nudgeTimer = Timer(_in.duration! + WarmUpView.nudgeAfter, _nudge);
    }
  }

  @override
  void dispose() {
    _nudgeTimer?.cancel();
    _scroll.dispose();
    _in.dispose();
    _head.dispose();
    _drawn.dispose();
    _ring.dispose();
    _fold.dispose();
    super.dispose();
  }

  /// The tiles lean up once and settle back, if there is more below and
  /// the learner hasn't touched them yet. (Not with a screen reader, which
  /// moves them itself; and if anything else moves them meanwhile, they
  /// are left where that put them.)
  Future<void> _nudge() async {
    if (!mounted || _leaving || _touched || !_scroll.hasClients) return;
    if (MediaQuery.accessibleNavigationOf(context)) return;
    final position = _scroll.position;
    if (position.pixels != 0 || position.maxScrollExtent < WarmUpView.nudge) {
      return;
    }
    await _scroll.animateTo(
      WarmUpView.nudge,
      duration: WarmUpView.nudgeUp,
      curve: AppMotion.settle,
    );
    if (!mounted || _leaving || _touched || !_scroll.hasClients) return;
    if ((_scroll.position.pixels - WarmUpView.nudge).abs() > 0.5) return;
    await _scroll.animateTo(
      0,
      duration: WarmUpView.nudgeBack,
      curve: AppMotion.settle,
    );
  }

  /// It sinks away and fades, the way it came. Done when it's gone.
  Future<void> close() async {
    if (_leaving) return;
    _nudgeTimer?.cancel();
    setState(() => _leaving = true);
    if (context.reduceMotion) {
      _in.value = _head.value = 0;
      return;
    }
    try {
      await Future.wait([
        _head.animateBack(0, duration: WarmUpView.sink).orCancel,
        _in
            .animateBack(0, duration: WarmUpView.sink, curve: AppMotion.curve)
            .orCancel,
      ]);
    } on TickerCanceled {
      // Gone meanwhile.
    }
  }

  /// The tiles fold down and travel into the orb; the heading fades. Done
  /// when the last has gone in.
  Future<void> intoOrb() async {
    if (_leaving) return;
    _nudgeTimer?.cancel();
    final ways = <String, Offset>{};
    final orb = _centreOf(widget.orb);
    final room = _rectOf(_listKey);
    if (orb != null && room != null && !context.reduceMotion) {
      for (final item in _items) {
        final rect = _rectOf(_key(item));
        // Only what the learner sees travels.
        if (rect == null || !rect.overlaps(room)) continue;
        ways[item.id] = orb - rect.center;
      }
    }
    setState(() {
      _leaving = true;
      _ways = ways;
    });
    if (context.reduceMotion || ways.isEmpty) {
      _head.value = 0;
      _fold.value = 1;
      return;
    }
    try {
      await Future.wait([
        _head.animateBack(0, duration: AppMotion.quick).orCancel,
        _fold.forward().orCancel,
      ]);
    } on TickerCanceled {
      // Gone meanwhile.
    }
  }

  Rect? _rectOf(GlobalKey key) {
    final box = key.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize || !box.attached) return null;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  Offset? _centreOf(GlobalKey? key) =>
      key == null ? null : _rectOf(key)?.center;

  void _sawTile(WarmUpItem item) {
    if (_leaving || !_seen.add(item.id)) return;
    setState(() {});
    if (_seen.length < _items.length || _allSeen) return;
    _allSeen = true;
    if (!context.reduceMotion) unawaited(_ring.forward(from: 0));
    widget.onAllSeen?.call();
  }

  /// A pull down past the top of the tiles, let go: like "×".
  bool _onScroll(ScrollNotification n) {
    if (_leaving || n.metrics.axis != Axis.vertical) return false;
    if (n is OverscrollNotification && n.dragDetails != null) {
      // Down on the page, past the tiles' top.
      if (n.overscroll < 0) _pulled -= n.overscroll;
    } else if (n is ScrollUpdateNotification && n.dragDetails != null) {
      // The tiles moved: not a pull past their top (yet).
      _pulled = 0;
    } else if (n is ScrollEndNotification) {
      final pulled = _pulled;
      _pulled = 0;
      if (pulled >= WarmUpView.dismissPull) widget.onDismiss?.call();
    }
    return false;
  }

  // ---- The tiles ----------------------------------------------------------------

  /// Tile [i]'s mark drawing itself: once it is most of the way in.
  Animation<double> _markOf(int i) {
    final all = _drawn.duration!.inMicroseconds;
    final from =
        (TopicTiming.cardStep * i + TopicTiming.cardIn * TopicTiming.ready)
            .inMicroseconds /
        all;
    final to = math.min(1.0, from + WarmUpView.draw.inMicroseconds / all);
    return _drawn.drive(CurveTween(curve: Interval(from, to)));
  }

  /// The ring leaving tile [i]: one after another.
  Animation<double> _ringOf(int i) {
    final all = _ring.duration!.inMicroseconds;
    final from = (WarmUpView.ringStep * i).inMicroseconds / all;
    final to = math.min(1.0, from + AppMotion.ring.inMicroseconds / all);
    return _ring.drive(CurveTween(curve: Interval(from, to)));
  }

  /// Tile [i] on its way into the orb.
  Animation<double> _foldOf(int i) {
    final all = _fold.duration!.inMicroseconds;
    final from = (WarmUpView.foldStep * i).inMicroseconds / all;
    final to = math.min(1.0, from + WarmUpView.fold.inMicroseconds / all);
    return _fold.drive(
      CurveTween(curve: Interval(from, to, curve: AppMotion.settle)),
    );
  }

  Widget _tile(int i, {double? width, bool slim = false}) {
    final item = _items[i];
    final key = _key(item);
    final ways = _ways;
    final way = ways?[item.id];
    return KeyedSubtree(
      key: key,
      child: SizedBox(
        width: width,
        // (The same wrappers whether it's leaving or not, so a tile keeps
        // the side it shows as it sets off. Out of sight as the others set
        // off, it just isn't there, and keeps its room.)
        child: Opacity(
          opacity: ways != null && way == null ? 0 : 1,
          child: _Folding(
            progress: ways == null ? kAlwaysDismissedAnimation : _foldOf(i),
            way: way ?? Offset.zero,
            child: RiseIn(
              progress: _in,
              index: i,
              count: _items.length,
              child: WarmUpTile(
                item: item,
                english: widget.plan.english,
                tutorName: widget.tutorName,
                roomy: widget.plan.roomy,
                slim: slim,
                seen: _seen.contains(item.id),
                drawn: _markOf(i),
                ring: _ringOf(i),
                onTouched: () => widget.onTile?.call(key),
                onSeen: () => _sawTile(item),
                onPicked: item is FirstLineItem ? widget.onPicked : null,
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// The heading, with its English for A0–A1.
  Widget _heading() => Rise(
    progress: _head,
    rise: AppMotion.enterRise,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          header: true,
          child: GermanText(
            WarmUpView.heading,
            style: context.text.titleMedium?.copyWith(
              color: context.colors.onSurface,
            ),
          ),
        ),
        if (widget.plan.help) const HelpLine(WarmUpView.headingEn),
      ],
    ),
  );

  /// Small tiles (a word, a phrase, a pattern) go two side by side.
  static bool _small(WarmUpItem item) =>
      item is WordItem || item is PhraseItem || item is PatternItem;

  /// The full shape: the heading, then the tiles one under the other, every
  /// other a little in; two small ones side by side, the right one a little
  /// lower. All of it scrolls.
  Widget _column({required bool pairs}) {
    final gap = widget.plan.roomy ? Space.md - 2 : Space.sm + 4;
    final rows = <Widget>[];
    var wide = 0;
    for (var i = 0; i < _items.length; i++) {
      final pair =
          pairs &&
          _small(_items[i]) &&
          i + 1 < _items.length &&
          _small(_items[i + 1]);
      if (pair) {
        rows.add(
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: _tile(i)),
              const SizedBox(width: LooseColumns.gap),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: Space.sm + 2),
                  child: _tile(i + 1),
                ),
              ),
            ],
          ),
        );
        i++;
      } else {
        rows.add(
          Padding(
            padding: EdgeInsets.only(
              left: wide.isOdd ? Space.sm + 2 : 0,
              right: wide.isEven ? Space.sm + 2 : 0,
            ),
            child: _tile(i),
          ),
        );
        wide++;
      }
    }
    return NotificationListener<ScrollNotification>(
      onNotification: _onScroll,
      child: SingleChildScrollView(
        key: _listKey,
        controller: _scroll,
        clipBehavior: _ways == null ? Clip.hardEdge : Clip.none,
        physics: const AlwaysScrollableScrollPhysics(
          parent: ClampingScrollPhysics(),
        ),
        padding: const EdgeInsets.fromLTRB(
          Space.lg,
          WarmUpView.fadeTop - 6,
          Space.lg,
          WarmUpView.fadeBottom + Space.xs,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _heading(),
            SizedBox(height: widget.plan.roomy ? Space.sm + 4 : Space.sm + 2),
            for (final (i, row) in rows.indexed) ...[
              if (i > 0) SizedBox(height: gap),
              row,
            ],
          ],
        ),
      ),
    );
  }

  /// The compact shape: the heading, and one slim row under it, resting
  /// just above the orb. Where the room is too low for its tallest tile (a
  /// small phone), the row scrolls up and down as well; the heading stays.
  Widget _row(double width) => Column(
    mainAxisAlignment: MainAxisAlignment.end,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(Space.lg, Space.xs, Space.lg, 2),
        child: _heading(),
      ),
      Flexible(
        child: NotificationListener<ScrollNotification>(
          onNotification: _onScroll,
          child: SingleChildScrollView(
            key: _listKey,
            clipBehavior: _ways == null ? Clip.hardEdge : Clip.none,
            physics: const ClampingScrollPhysics(),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              clipBehavior: _ways == null ? Clip.hardEdge : Clip.none,
              physics: const ClampingScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(
                Space.lg,
                Space.sm - 2,
                Space.lg,
                Space.sm,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var i = 0; i < _items.length; i++) ...[
                    if (i > 0) const SizedBox(width: LooseColumns.gap),
                    _tile(i, width: WarmUpView.compactWidth(width), slim: true),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final plan = widget.plan;
    final oneColumn = LooseColumns.oneColumnFor(context);
    final compact = plan.shape == WarmUpShape.compact && !oneColumn;
    final folding = _ways != null;
    return IgnorePointer(
      ignoring: _leaving,
      child: Listener(
        // Any touch: the learner has found them; no lean to show the way.
        onPointerDown: (_) => _touched = true,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final tiles = Padding(
              padding: EdgeInsets.only(bottom: widget.bottomInset),
              child: compact
                  ? _row(constraints.maxWidth)
                  : _column(pairs: !oneColumn),
            );
            if (compact) return tiles;
            // The tiles fade out under the tutor and above the orb as they
            // scroll; on the way into the orb the room below, down to the
            // page's end, is theirs.
            return ShaderMask(
              shaderCallback: (bounds) {
                final height = math.max(1.0, bounds.height);
                final end = math.max(0.0, height - widget.bottomInset);
                final stops = [
                  0.0,
                  math.min(1.0, WarmUpView.fadeTop / height),
                  math.max(0.0, (end - WarmUpView.fadeBottom) / height),
                  math.min(1.0, end / height),
                ]..sort();
                return LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    const Color(0x00000000),
                    const Color(0xFF000000),
                    const Color(0xFF000000),
                    folding ? const Color(0xFF000000) : const Color(0x00000000),
                  ],
                  stops: stops,
                ).createShader(bounds);
              },
              blendMode: BlendMode.dstIn,
              child: tiles,
            );
          },
        ),
      ),
    );
  }
}

/// A tile on its way into the orb: it folds forward about its lower edge,
/// shrinks and travels [way], fading as it gets there.
class _Folding extends StatelessWidget {
  const _Folding({
    required this.progress,
    required this.way,
    required this.child,
  });

  final Animation<double> progress;
  final Offset way;
  final Widget child;

  /// How small it is when it goes in, and how far it has folded (radians).
  static const _small = 0.14;
  static const _folded = 1.05;

  /// It starts to fade this far along.
  static const _fadeFrom = 0.55;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: progress,
    child: child,
    builder: (context, child) {
      final t = progress.value;
      if (t <= 0) return child!;
      final scale = 1 - (1 - _small) * t;
      final fade = t <= _fadeFrom ? 1.0 : 1 - (t - _fadeFrom) / (1 - _fadeFrom);
      return Transform.translate(
        offset: way * t,
        child: Opacity(
          opacity: fade.clamp(0.0, 1.0),
          child: Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()
              ..setEntry(3, 2, 0.0012)
              ..rotateX(-_folded * t)
              ..multiply(Matrix4.diagonal3Values(scale, scale, 1)),
            child: child,
          ),
        ),
      );
    },
  );
}
