import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../progress_dot.dart';
import '../speech_bubble.dart';
import 'exercise_metrics.dart';
import 'exercise_parts.dart';

/// What a page of a round knows of how it comes and goes ([TurningPages]).
class PageTurn extends InheritedWidget {
  const PageTurn({
    super.key,
    required this.leaf,
    required this.comes,
    required super.child,
  });

  /// On what folds into the page's dot: the paper with the finished sentence.
  final GlobalKey leaf;

  /// The page comes up as this runs 0 → 1; complete: it came in another way.
  final Animation<double> comes;

  static PageTurn? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PageTurn>();

  @override
  bool updateShouldNotify(PageTurn old) =>
      old.leaf != leaf || old.comes != comes;
}

/// The pages of a round (2026-12-23), a thread that runs up through them:
/// going on folds the finished paper into its dot in the round's header, and
/// the next exercise comes up behind it from where the answers are. From the
/// tap or the swipe until it stands it takes [ExerciseTiming.turn].
///
/// The page that goes is a still of itself meanwhile, so nothing is laid out
/// or faded as a whole. With reduce motion the next page is there at once.
class TurningPages extends StatefulWidget {
  const TurningPages({
    super.key,
    required this.at,
    required this.dotOf,
    required this.builder,
    this.onFolded,
  });

  /// The page that shows.
  final int at;

  /// The dot of a page, as the screen has it; null: there is none.
  final Rect? Function(int page) dotOf;

  /// (Also for the page that goes, as long as it can be seen.)
  final Widget Function(BuildContext context, int page) builder;

  /// The paper of the page before is in its dot.
  final VoidCallback? onFolded;

  @override
  State<TurningPages> createState() => _TurningPagesState();
}

class _TurningPagesState extends State<TurningPages>
    with SingleTickerProviderStateMixin {
  late final _turn = AnimationController(
    vsync: this,
    duration: ExerciseTiming.turn,
  )..addListener(_onTurn);

  late final _comes = CurvedAnimation(
    parent: _turn,
    curve: Interval(
      ExerciseTiming.comesAfter.inMilliseconds /
          ExerciseTiming.turn.inMilliseconds,
      1,
    ),
  );

  late _Page _now = _Page(widget.at, kAlwaysCompleteAnimation);

  /// The page that goes.
  _Page? _gone;
  bool _folded = true;

  /// Until then no touch reaches the page that comes.
  Timer? _untouched;

  /// The paper is as good as there after this much of its way.
  static const _there = 0.62;

  @override
  void didUpdateWidget(TurningPages old) {
    super.didUpdateWidget(old);
    if (widget.at == old.at) return;
    _end();
    _untouched?.cancel();
    _untouched = Timer(
      ExerciseTiming.touch,
      () => setState(() => _untouched = null),
    );
    if (context.reduceMotion) {
      _drop(_now);
      _now = _Page(widget.at, kAlwaysCompleteAnimation);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.onFolded?.call();
      });
      return;
    }
    _gone = _now..fold(_foldOf(_now));
    _now = _Page(widget.at, _comes);
    _folded = false;
    unawaited(_turn.forward(from: 0).then((_) => setState(_end)));
  }

  /// The page before is no longer seen. (If another turn begins before this one
  /// has ended, it goes at once.)
  void _end() {
    if (!_folded) {
      _folded = true;
      final onFolded = widget.onFolded;
      scheduleMicrotask(() {
        if (mounted) onFolded?.call();
      });
    }
    if (_gone case final gone?) _drop(gone);
    _gone = null;
  }

  /// (Once it is no longer in the tree.)
  void _drop(_Page page) =>
      WidgetsBinding.instance.addPostFrameCallback((_) => page.dispose());

  void _onTurn() {
    if (_folded ||
        _turn.value * ExerciseTiming.turn.inMilliseconds <
            ExerciseTiming.fold.inMilliseconds * _there) {
      return;
    }
    _folded = true;
    widget.onFolded?.call();
  }

  /// Where the paper of [page] is, and where it goes.
  _Fold _foldOf(_Page page) {
    final own = context.findRenderObject()! as RenderBox;
    final dot = widget.dotOf(page.at), leaf = _leafOf(page, own);
    final scheme = context.colors;
    return _Fold(
      turn: _turn,
      leaf: dot == null ? null : leaf,
      dot: dot == null ? Rect.zero : own.globalToLocal(dot.topLeft) & dot.size,
      paper: SpeechBubble.fillFor(scheme),
      shadows: SpeechBubble.shadowsFor(scheme),
      ink: scheme.primary.withValues(
        alpha: ProgressDot.fullness(StepMark.current),
      ),
    );
  }

  /// What shows of the page's paper, from the page's top left corner; null: it
  /// has none.
  static Rect? _leafOf(_Page page, RenderBox own) {
    final leaf = page.leaf.currentContext?.findRenderObject();
    if (leaf is! RenderBox || !leaf.hasSize) return null;
    Rect placeOf(RenderBox box) =>
        box.localToGlobal(Offset.zero, ancestor: own) & box.size;
    var shows = placeOf(leaf).intersect(Offset.zero & own.size);
    // (What is scrolled out of its window isn't in the still.)
    var window = RenderAbstractViewport.maybeOf(leaf);
    while (window is RenderBox) {
      shows = shows.intersect(placeOf(window! as RenderBox));
      window = RenderAbstractViewport.maybeOf(window.parent);
    }
    return shows.width > 0 && shows.height > 0 ? shows : null;
  }

  @override
  void dispose() {
    _untouched?.cancel();
    _gone?.dispose();
    _now.dispose();
    _comes.dispose();
    _turn.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    clipBehavior: Clip.none,
    children: [
      for (final page in [_now, ?_gone])
        KeyedSubtree(
          key: ObjectKey(page),
          child: IgnorePointer(
            ignoring: page == _gone || _untouched != null,
            child: ExcludeSemantics(
              excluding: page == _gone,
              child: RepaintBoundary(
                child: SnapshotWidget(
                  controller: page.still,
                  painter: page.painter,
                  mode: SnapshotMode.permissive,
                  child: PageTurn(
                    leaf: page.leaf,
                    comes: page.comes,
                    child: widget.builder(context, page.at),
                  ),
                ),
              ),
            ),
          ),
        ),
    ],
  );
}

class _Page {
  _Page(this.at, this.comes);

  final int at;
  Animation<double> comes;
  final leaf = GlobalKey();
  final still = SnapshotController();
  final painter = _LeavingPainter();

  void fold(_Fold fold) {
    // (The time it came by is the next page's now: its still shows all of it.)
    comes = kAlwaysCompleteAnimation;
    painter.goes(fold);
    still.allowSnapshotting = true;
  }

  void dispose() {
    still.dispose();
    painter.dispose();
  }
}

/// How a page goes: its [leaf] into the [dot], what else is on it where it is.
class _Fold {
  const _Fold({
    required this.turn,
    required this.leaf,
    required this.dot,
    required this.paper,
    required this.shadows,
    required this.ink,
  });

  /// Runs over [ExerciseTiming.turn].
  final Animation<double> turn;
  final Rect? leaf;
  final Rect dot;
  final Color paper, ink;
  final List<BoxShadow> shadows;

  double _after(Duration d) => math.min(
    1,
    turn.value * ExerciseTiming.turn.inMicroseconds / d.inMicroseconds,
  );

  /// The paper's way, and how much is left of what stood around it.
  double get way => AppMotion.settle.transform(_after(ExerciseTiming.fold));
  double get rest =>
      1 - Curves.easeOut.transform(_after(ExerciseTiming.leaves));

  /// The paper is in its dot, which has begun to shrink.
  double get gone =>
      ((_after(ExerciseTiming.fold) - 0.72) / 0.28).clamp(0.0, 1.0);
}

class _LeavingPainter extends SnapshotPainter {
  _Fold? _fold;

  void goes(_Fold fold) {
    _fold = fold;
    fold.turn.addListener(notifyListeners);
  }

  @override
  void dispose() {
    _fold?.turn.removeListener(notifyListeners);
    super.dispose();
  }

  @override
  void paint(
    PaintingContext context,
    ui.Offset offset,
    Size size,
    PaintingContextCallback painter,
  ) => painter(context, offset);

  @override
  void paintSnapshot(
    PaintingContext context,
    ui.Offset offset,
    Size size,
    ui.Image image,
    Size sourceSize,
    double pixelRatio,
  ) {
    final _Fold(:leaf, :dot, :paper, :shadows, :ink, :way, :rest, :gone) =
        _fold!;
    final canvas = context.canvas
      ..save()
      ..translate(offset.dx, offset.dy);
    final still = Paint()..filterQuality = FilterQuality.medium;
    final page = Offset.zero & size;
    Rect inImage(Rect r) => Rect.fromLTRB(
      r.left * pixelRatio,
      r.top * pixelRatio,
      r.right * pixelRatio,
      r.bottom * pixelRatio,
    );
    if (rest > 0) {
      canvas.save();
      if (leaf != null) {
        canvas.clipPath(
          Path()
            ..fillType = PathFillType.evenOdd
            ..addRect(page)
            ..addRRect(_round(leaf, 0)),
        );
      }
      canvas
        ..drawImageRect(
          image,
          Offset.zero & sourceSize,
          page,
          still..color = Color.fromRGBO(0, 0, 0, rest),
        )
        ..restore();
    }
    if (leaf != null && gone < 1) {
      final rect = Rect.lerp(leaf, dot, way)!, shape = _round(rect, way);
      final shown = 1 - gone, solid = math.min(1, 1.2 * (1 - rest));
      for (final shadow in shadows) {
        canvas.drawRRect(
          shape.shift(shadow.offset * (1 - way)),
          shadow.toPaint()
            ..color = shadow.color.withValues(
              alpha: shadow.color.a * (1 - way) * solid,
            ),
        );
      }
      canvas
        ..save()
        ..clipRRect(shape)
        ..drawRRect(
          shape,
          Paint()..color = paper.withValues(alpha: solid * shown),
        )
        ..drawImageRect(
          image,
          inImage(leaf),
          rect,
          still..color = Color.fromRGBO(0, 0, 0, shown),
        )
        // (It turns into the dot it goes to.)
        ..drawRRect(
          shape,
          Paint()
            ..color = ink.withValues(
              alpha: ink.a * shown * ((way - 0.6) / 0.4).clamp(0.0, 1.0),
            ),
        )
        ..restore();
    }
    canvas.restore();
  }

  static RRect _round(Rect rect, double way) => RRect.fromRectAndRadius(
    rect,
    Radius.circular(
      ui.lerpDouble(PagePaper.radius, ProgressDot.size / 2, way)!,
    ),
  );

  @override
  bool shouldRepaint(_LeavingPainter old) => old != this;
}

/// What comes up with its page, [from] this far below its place.
class ComesUp extends StatelessWidget {
  const ComesUp({
    super.key,
    required this.turn,
    required this.from,
    required this.child,
  });

  final PageTurn turn;
  final double from;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: turn.comes,
    builder: (context, child) => Transform.translate(
      offset: Offset(
        0,
        from * (1 - AppMotion.settle.transform(turn.comes.value)),
      ),
      child: child,
    ),
    child: child,
  );
}

/// What comes into sight with its page ([PageTurn.comes]), between two moments
/// of its time.
class ComesInSight extends StatelessWidget {
  const ComesInSight({
    super.key,
    required this.turn,
    this.begin = 0,
    this.end = 0.4,
    required this.child,
  });

  final PageTurn turn;
  final double begin, end;
  final Widget child;

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: turn.comes.drive(
      CurveTween(curve: Interval(begin, end, curve: Curves.easeOut)),
    ),
    child: child,
  );
}
