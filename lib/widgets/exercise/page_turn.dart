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

/// What shows of a [part] of a page, from the top left corner of its [page]; null:
/// there is no such part, or nothing of it shows.
Rect? showsOf(RenderObject? part, RenderBox page) {
  if (part is! RenderBox || !part.hasSize) return null;
  Rect placeOf(RenderBox box) =>
      box.localToGlobal(Offset.zero, ancestor: page) & box.size;
  var shows = placeOf(part).intersect(Offset.zero & page.size);
  // (Not what is scrolled out of its window.)
  var window = RenderAbstractViewport.maybeOf(part);
  while (window is RenderBox) {
    shows = shows.intersect(placeOf(window! as RenderBox));
    window = RenderAbstractViewport.maybeOf(window.parent);
  }
  return shows.width > 0 && shows.height > 0 ? shows : null;
}

/// What stands at the head of a page, over all that moves on it: what is asked, how
/// large, and how much room it has there.
typedef PageHead = ({String task, bool small, double height});

/// What a page of a round knows of how it comes and goes ([TurningPages]).
class PageTurn extends InheritedWidget {
  const PageTurn({
    super.key,
    required this.leaf,
    required this.table,
    required this.comes,
    required this.behind,
    required this.heads,
    this.before,
    required super.child,
  });

  /// On what folds into the page's dot: the sheet with the finished sentence, and
  /// a table that stands under it.
  final GlobalKey leaf, table;

  /// The page comes up as this runs 0 → 1; complete: it came in another way.
  final Animation<double> comes;

  /// So far down reaches what goes as this page comes: it comes right behind that.
  final double behind;

  /// The page tells what stands at its head (null: nothing does); and what stood
  /// there on the page [before] it. The same one stays as the pages change under it.
  final ValueChanged<PageHead?> heads;
  final PageHead? before;

  static PageTurn? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PageTurn>();

  @override
  bool updateShouldNotify(PageTurn old) =>
      old.leaf != leaf ||
      old.table != table ||
      old.comes != comes ||
      old.behind != behind ||
      old.before != before;
}

/// The pages of a round (2026-12-23), a thread that runs up through them:
/// going on folds the finished paper into its dot in the round's header, and
/// the next exercise comes up right behind it.
///
/// Both are one movement (2026-12-28): they set off together, from the tap or the
/// swipe on, the next page where the one before it ends, and come to rest together,
/// on the app's one spring ([ExerciseTiming.turn]). So there is always a page to
/// look at, and it always goes the same way.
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

  /// The paper of the page before is in its dot ([folds] after the page began to go).
  final VoidCallback? onFolded;
  static const folds = Duration(milliseconds: 310);

  @override
  State<TurningPages> createState() => _TurningPagesState();
}

class _TurningPagesState extends State<TurningPages>
    with SingleTickerProviderStateMixin {
  late final _turn = AnimationController(
    vsync: this,
    duration: ExerciseTiming.turn,
  )..addListener(_onTurn);

  late _Page _now = _Page(widget.at, kAlwaysCompleteAnimation);

  /// The page that goes.
  _Page? _gone;
  bool _folded = true;

  /// Until then no touch reaches the page that comes.
  Timer? _untouched;

  /// The paper is as good as in its dot after this much of its way.
  static const _there = 0.97;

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
    final fold = _foldOf(_now);
    _gone = _now..fold(fold);
    final next = _now = _Page(
      widget.at,
      _turn,
      behind: fold.paper?.bottom ?? context.size!.height / 2,
      before: _now.head,
    );
    _folded = false;
    _turn.value = 0;
    // (Once the next page is built: that takes longer than a frame, and the way
    // would begin with a leap.)
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _now != next) return;
      unawaited(_turn.forward().then((_) => setState(_end)));
    });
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
    if (_folded || _Fold.wayAt(_turn.value) < _there) return;
    _folded = true;
    widget.onFolded?.call();
  }

  /// Where the paper of [page] is, and where it goes.
  _Fold _foldOf(_Page page) {
    final own = context.findRenderObject()! as RenderBox;
    final dot = widget.dotOf(page.at), scheme = context.colors;
    return _Fold(
      turn: _turn,
      sheet: dot == null
          ? null
          : showsOf(page.leaf.currentContext?.findRenderObject(), own),
      table: dot == null
          ? null
          : showsOf(page.table.currentContext?.findRenderObject(), own),
      dot: dot == null ? Rect.zero : own.globalToLocal(dot.topLeft) & dot.size,
      shadows: SpeechBubble.shadowsFor(scheme),
      ink: scheme.primary.withValues(
        alpha: ProgressDot.fullness(StepMark.current),
      ),
      stays: () => _now.head == page.head ? page.head?.height ?? 0 : 0,
    );
  }

  @override
  void dispose() {
    _untouched?.cancel();
    _gone?.dispose();
    _now.dispose();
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
                    table: page.table,
                    comes: page.comes,
                    behind: page.behind,
                    heads: (head) => page.head = head,
                    before: page.before,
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
  _Page(this.at, this.comes, {this.behind = 0, this.before});

  final int at;
  Animation<double> comes;
  final double behind;

  /// What stands at its head, and stood there [before] it came.
  PageHead? head;
  final PageHead? before;
  final leaf = GlobalKey(), table = GlobalKey();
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

/// How a page goes: its [sheet] and the [table] under it into the [dot], as one;
/// what else is on it goes out where it is.
class _Fold {
  _Fold({
    required this.turn,
    required this.sheet,
    required this.table,
    required this.dot,
    required this.ink,
    required this.shadows,
    required this.stays,
  });

  /// Runs over [ExerciseTiming.turn].
  final Animation<double> turn;
  final Rect? sheet, table;
  final Rect dot;
  final Color ink;
  final List<BoxShadow> shadows;

  /// So much at the page's head is there on the next one, too, which has it now.
  final double Function() stays;

  /// Both of them; null: the page has nothing that folds.
  late final Rect? paper = switch ((sheet, table)) {
    (final sheet?, final table?) => sheet.expandToInclude(table),
    (final one, final other) => one ?? other,
  };

  /// All of the paper, where it is now; and a [part] of it there.
  Rect get at => Rect.lerp(paper, dot, way)!;
  Rect partAt(Rect part) {
    final from = paper!, to = at;
    final wide = to.width / from.width, tall = to.height / from.height;
    return Rect.fromLTWH(
      to.left + (part.left - from.left) * wide,
      to.top + (part.top - from.top) * tall,
      part.width * wide,
      part.height * tall,
    );
  }

  /// The paper's way at [turn]: that of the page behind it, but it goes into its dot
  /// as fast as it still is, where that comes to rest.
  static double wayAt(double turn) =>
      math.min(1, AppMotion.settle.transform(turn) / 0.95);
  double get way => wayAt(turn.value);

  /// How much is left of what stood around it. (Gone before the next page is where
  /// that was.)
  double get rest =>
      1 - Curves.easeOut.transform(math.min(1, turn.value / 0.16));

  /// It takes the colour of its dot once it is hardly larger than a word; and there it
  /// goes out.
  double get turns => ((way - 0.78) / 0.17).clamp(0.0, 1.0);
  double get gone => ((way - 0.93) / 0.07).clamp(0.0, 1.0);

  /// What stays behind has no edge of the paper and no shadow of it: so far around
  /// that it is left out.
  static const around = 8.0;
}

class _LeavingPainter extends SnapshotPainter {
  _Fold? _fold;

  /// Where its paper is now.
  Rect get at => _fold!.at;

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
    final fold = _fold!;
    final _Fold(:sheet, :table, :way, :rest, :gone) = fold;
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
      canvas
        ..save()
        ..clipRect(Rect.fromLTRB(0, fold.stays(), size.width, size.height));
      for (final part in [?sheet, ?table]) {
        canvas.clipPath(
          Path()
            ..fillType = PathFillType.evenOdd
            ..addRect(page)
            ..addRRect(_round(part, 0).inflate(_Fold.around)),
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
    if (gone < 1) {
      for (final part in [?sheet, ?table]) {
        final at = fold.partAt(part), shape = _round(at, way);
        // (A table is several cards: one shadow for all would show between them.)
        for (final shadow in part == sheet ? fold.shadows : const []) {
          canvas.drawRRect(
            shape.shift(shadow.offset * (1 - way)),
            shadow.toPaint()
              ..color = shadow.color.withValues(
                alpha: shadow.color.a * (1 - way),
              ),
          );
        }
        canvas
          ..save()
          ..clipRRect(shape)
          ..drawImageRect(
            image,
            inImage(part),
            at,
            still..color = Color.fromRGBO(0, 0, 0, 1 - gone),
          )
          ..drawRRect(
            shape,
            Paint()
              ..color = fold.ink.withValues(
                alpha: fold.ink.a * (1 - gone) * fold.turns,
              ),
          )
          ..restore();
      }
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
    this.end = 0.25,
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
