import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../continue_button.dart';
import '../exercise/exercise_metrics.dart';
import '../notebook/notebook_parts.dart';
import '../progress_dot.dart';
import '../spoken_language.dart';

/// A topic's steps follow the finger (2026-12-27): on to the next part, or back
/// to the one before, from anywhere on the page.
///
/// (They did once before, from 2026-12-16 to 12-18, with the page view's own
/// rules, and steps were skipped by accident: there the slightest push turned
/// the page. Here a page turns only once it was drawn over by a good fifth of
/// its width ([share]), or thrown ([flick]) after a little way; a finger that
/// goes more down than across scrolls. Until the finger lets go nothing
/// counts: a step that is only looked at isn't left, and the next one doesn't
/// begin to talk.)
class StepSwipe extends StatefulWidget {
  const StepSwipe({
    super.key,
    required this.pages,
    required this.page,
    required this.last,
    required this.locked,
    required this.onTurn,
    required this.child,
  });

  /// The pages it moves, somewhere in [child]; they have [StepSwipePhysics].
  final PageController pages;

  /// The page that counts now, and the last one there is.
  final int page, last;

  /// Nothing follows the finger (a word's plate is open over the step).
  final bool locked;

  /// The finger has let go, and this page counts from now on; it is still on
  /// its way.
  final ValueChanged<int> onTurn;
  final Widget child;

  /// So much of its width a page is drawn over, and it turns.
  static const share = 0.22;

  /// Or it is thrown, this fast (px a second), after at least [least] px.
  static const flick = 320.0, least = 24.0;

  /// Which page lands as the finger lets go: [from], the one that counts, or its
  /// neighbour. [at]: where the pages stand then; [drawn]: how far of that the
  /// finger drew them (in pages: a page that was still on its way as it was
  /// caught began somewhere between); [speed]: how fast it went (px a second),
  /// above 0 on to the next page.
  static int landsOn({
    required int from,
    required double at,
    required double drawn,
    required double speed,
    required double width,
    required int last,
  }) {
    final thrown = speed.abs() < flick ? 0 : speed.sign.toInt();
    final way = at - from, over = way.sign.toInt();
    final to = thrown != 0 && drawn * thrown * width >= least
        ? from + thrown
        : way.abs() >= share && thrown != -over
        ? from + over
        : from;
    return to.clamp(0, last);
  }

  @override
  State<StepSwipe> createState() => _StepSwipeState();
}

class _StepSwipeState extends State<StepSwipe> {
  Drag? _drag;
  ScrollHoldController? _hold;

  /// Where the pages stood as the finger began to draw them.
  double _began = 0;

  bool get _free => !widget.locked && widget.pages.hasClients;

  /// A page that is still on its way is caught. (At rest there is nothing to
  /// catch: the finger may only want to tap.)
  void _down(DragDownDetails details) {
    if (!_free) return;
    final position = widget.pages.position;
    if (position.isScrollingNotifier.value) {
      _hold = position.hold(() => _hold = null);
    }
  }

  void _start(DragStartDetails details) {
    if (!_free) return;
    _began = widget.pages.page!;
    _drag = widget.pages.position.drag(details, () => _drag = null);
  }

  void _end(DragEndDetails details) {
    final drag = _drag;
    if (drag == null) return;
    final at = widget.pages.page!;
    final lands = StepSwipe.landsOn(
      from: widget.page,
      at: at,
      drawn: at - _began,
      speed: -(details.primaryVelocity ?? 0),
      width: widget.pages.position.viewportDimension,
      last: widget.last,
    );
    // (First what counts: the page then settles there.)
    if (lands != widget.page) widget.onTurn(lands);
    drag.end(details);
  }

  void _cancel() {
    _hold?.cancel();
    _drag?.cancel();
  }

  @override
  Widget build(BuildContext context) => RawGestureDetector(
    behavior: HitTestBehavior.translucent,
    // (A screen reader has the dots, and "Weiter".)
    excludeFromSemantics: true,
    gestures: {
      SwipeRecognizer: SwipeRecognizer.factory(
        context,
        (recognizer) => recognizer
          ..goes = ((_) => _free)
          ..onDown = _down
          ..onStart = _start
          ..onUpdate = ((details) => _drag?.update(details))
          ..onEnd = _end
          ..onCancel = _cancel,
      ),
    },
    child: widget.child,
  );
}

/// How a topic's pages move under [StepSwipe]: with the finger, and once it has
/// let go to the page that counts ([home]), without swinging over. Before the
/// first page and after the last there is a little give.
class StepSwipePhysics extends ScrollPhysics {
  const StepSwipePhysics({required this.home, super.parent});

  final ValueGetter<int> home;

  /// How far a page gives way where there is no other.
  static const give = 56.0;

  @override
  StepSwipePhysics applyTo(ScrollPhysics? ancestor) =>
      StepSwipePhysics(home: home, parent: buildParent(ancestor));

  /// ([StepSwipe] has the finger, not the page view.)
  @override
  bool shouldAcceptUserOffset(ScrollMetrics position) => false;

  @override
  bool get allowImplicitScrolling => false;

  @override
  double? get dragStartDistanceMotionThreshold => null;

  @override
  double carriedMomentum(double existingVelocity) => 0;

  @override
  double applyBoundaryConditions(ScrollMetrics position, double value) => 0;

  @override
  double applyPhysicsToUserOffset(ScrollMetrics position, double offset) {
    final over = offset > 0
        ? position.minScrollExtent - position.pixels
        : position.pixels - position.maxScrollExtent;
    if (over < 0) return offset;
    final left = 1 - math.min(1.0, over / give);
    return offset * 0.5 * left * left;
  }

  @override
  Simulation? createBallisticSimulation(
    ScrollMetrics position,
    double velocity,
  ) {
    final to = (home() * position.viewportDimension).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    final way = to - position.pixels;
    if (way == 0) return null;
    // (As fast as the finger, but never so fast that it would swing over.)
    final fastest = way.abs() * 18;
    return ScrollSpringSimulation(
      spring,
      position.pixels,
      to,
      velocity.clamp(-fastest, fastest),
      tolerance: toleranceFor(position),
    );
  }
}

/// A finger that goes across the page, more than up or down.
class SwipeRecognizer extends HorizontalDragGestureRecognizer {
  SwipeRecognizer({super.debugOwner, super.supportedDevices}) {
    onlyAcceptDragOnThreshold = true;
  }

  static GestureRecognizerFactoryWithHandlers<SwipeRecognizer> factory(
    BuildContext context,
    void Function(SwipeRecognizer recognizer) handlers,
  ) {
    final devices = ScrollConfiguration.of(context).dragDevices;
    final settings = MediaQuery.maybeGestureSettingsOf(context);
    return GestureRecognizerFactoryWithHandlers<SwipeRecognizer>(
      () => SwipeRecognizer(supportedDevices: devices),
      (recognizer) => handlers(recognizer..gestureSettings = settings),
    );
  }

  /// So much more across than up or down.
  static const across = 1.2;

  /// Whether a finger that goes this way (-1: to the left, on; 1: back) moves
  /// anything here. Asked as it sets off.
  bool Function(int way) goes = (_) => true;

  final _fingers = <int>{};
  Offset _moved = Offset.zero;

  @override
  void addAllowedPointer(PointerDownEvent event) {
    if (_fingers.isEmpty) _moved = Offset.zero;
    _fingers.add(event.pointer);
    super.addAllowedPointer(event);
  }

  @override
  void didStopTrackingLastPointer(int pointer) {
    _fingers.clear();
    super.didStopTrackingLastPointer(pointer);
  }

  @override
  void handleEvent(PointerEvent event) {
    if (event is PointerMoveEvent) _moved += event.delta;
    super.handleEvent(event);
  }

  @override
  bool hasSufficientGlobalDistanceToAccept(
    PointerDeviceKind pointerDeviceKind,
    double? deviceTouchSlop,
  ) =>
      super.hasSufficientGlobalDistanceToAccept(
        pointerDeviceKind,
        deviceTouchSlop,
      ) &&
      _moved.dx.abs() > _moved.dy.abs() * across &&
      goes(_moved.dx < 0 ? -1 : 1);

  @override
  String get debugDescription => 'swipe';
}

/// Over the steps of a topic: they are left by a swipe, so where one offers its
/// way on it shows that ([StepOn]).
class SwipesOn extends InheritedWidget {
  const SwipesOn({
    super.key,
    required this.learned,
    required this.help,
    required this.onSwiped,
    required super.child,
  });

  /// The learner has swiped before: the sign needs no words.
  final bool learned;

  /// English under the German (A0–A1).
  final bool help;

  /// They have just done it.
  final VoidCallback onSwiped;

  static SwipesOn? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SwipesOn>();

  @override
  bool updateShouldNotify(SwipesOn old) =>
      old.learned != learned || old.help != help;
}

/// Where a step offers its way on (2026-12-27).
///
/// In a topic, whose steps follow the finger ([SwipesOn]), that is the quiet
/// sign of a swipe ([SwipeSign]); it can be tapped, too. Everywhere else (the
/// review, the level check, the Grammatik page), and for whoever uses a screen
/// reader or a switch, it is "Weiter".
class StepOn extends StatefulWidget {
  const StepOn({
    super.key,
    required this.onNext,
    this.shown = true,
    this.text = 'Weiter',
  });

  final VoidCallback onNext;

  /// It is offered now; not yet: its room is kept, and nothing can be seen,
  /// heard or tapped there.
  final bool shown;

  /// What the button says.
  final String text;

  /// The room to keep for it.
  static const height = ContinueButton.height;

  /// How wide it is, saying [text]: as the button, or as the sign.
  static double widthOf(BuildContext context, String text) {
    final swipes = SwipesOn.maybeOf(context);
    if (swipes == null || MediaQuery.accessibleNavigationOf(context)) {
      return buttonOf(context, text);
    }
    final words = swipes.learned
        ? 0.0
        : SwipeSign.gap +
              ExerciseMetrics.widthOf(
                SwipeSign.text,
                context.text.bodySmall,
                scaler: MediaQuery.textScalerOf(context),
              );
    return SwipeSign.line + words + 2 * Space.md;
  }

  /// How wide a page's button is that says [text]: its arrow is behind that, and
  /// there is room round both.
  static double buttonOf(BuildContext context, String text) =>
      ExerciseMetrics.widthOf(
        text,
        context.text.labelLarge,
        scaler: MediaQuery.textScalerOf(context),
      ) +
      76;

  @override
  State<StepOn> createState() => _StepOnState();
}

class _StepOnState extends State<StepOn> {
  _RoundLeafState? _leaf;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final leaf = _RoundLeafScope.maybeOf(context);
    if (leaf != _leaf) _leaf?.offers(this, null);
    _leaf = leaf;
    _offer();
  }

  @override
  void didUpdateWidget(StepOn old) {
    super.didUpdateWidget(old);
    _offer();
  }

  /// (A page of a round: a swipe on takes this way.)
  void _offer() => _leaf?.offers(this, widget.shown ? _next : null);

  void _next() => widget.onNext();

  @override
  void dispose() {
    _leaf?.offers(this, null);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final swipes = SwipesOn.maybeOf(context);
    return AnimatedOpacity(
      opacity: widget.shown ? 1 : 0,
      duration: context.motion(AppMotion.standard),
      child: IgnorePointer(
        ignoring: !widget.shown,
        child: ExcludeSemantics(
          excluding: !widget.shown,
          child: swipes == null || MediaQuery.accessibleNavigationOf(context)
              ? ContinueButton(onPressed: _next, text: widget.text)
              : SwipeSign(
                  shown: widget.shown,
                  words: !swipes.learned,
                  help: swipes.help,
                  label: widget.text,
                  onTap: _next,
                ),
        ),
      ),
    );
  }
}

/// The sign that the page is left by a swipe: a dot, a fingertip's, glides to
/// the left and draws a fine line behind it, three times; then it rests there.
/// It is one of the progress dots over the page, and as quiet as they are. Until
/// the learner has swiped once it says so in [words].
class SwipeSign extends StatefulWidget {
  const SwipeSign({
    super.key,
    required this.shown,
    required this.words,
    required this.help,
    required this.label,
    required this.onTap,
  });

  final bool shown, words, help;

  /// What it is called for whoever has it read out.
  final String label;
  final VoidCallback onTap;

  static const text = 'Wische nach links.', textEn = 'Swipe left.';

  /// The line the dot draws, and how far its words are from it.
  static const line = 52.0, gap = 12.0;

  /// One way across, and how often.
  static const once = Duration(milliseconds: 1500);
  static const times = 3;

  /// It is there for a moment before the dot sets off.
  static const waits = Duration(milliseconds: 500);

  @override
  State<SwipeSign> createState() => _SwipeSignState();
}

class _SwipeSignState extends State<SwipeSign>
    with SingleTickerProviderStateMixin {
  late final _glide = AnimationController(
    vsync: this,
    upperBound: SwipeSign.times.toDouble(),
    duration: SwipeSign.once * SwipeSign.times,
    value: SwipeSign.times.toDouble(),
  );
  bool _begun = false;
  Timer? _waits;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _begin();
  }

  @override
  void didUpdateWidget(SwipeSign old) {
    super.didUpdateWidget(old);
    _begin();
  }

  void _begin() {
    if (_begun || !widget.shown) return;
    _begun = true;
    if (context.reduceMotion) return;
    _waits = Timer(SwipeSign.waits, () {
      if (mounted) unawaited(_glide.forward(from: 0));
    });
  }

  @override
  void dispose() {
    _waits?.cancel();
    _glide.dispose();
    super.dispose();
  }

  void _tap() {
    HapticFeedback.lightImpact();
    widget.onTap();
  }

  @override
  Widget build(BuildContext context) {
    final muted = context.colors.onSurfaceVariant;
    // (Large text: the German alone, so that it stays on its line.)
    final large = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    return Semantics(
      container: true,
      button: true,
      attributedLabel: german(widget.label),
      onTap: _tap,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTap: _tap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: StepOn.height,
            minWidth: 2 * StepOn.height,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.md),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                RepaintBoundary(
                  child: CustomPaint(
                    size: const Size(SwipeSign.line, ProgressDot.size),
                    painter: _SignPainter(
                      glide: _glide,
                      color: context.colors.primary,
                    ),
                  ),
                ),
                if (widget.words) ...[
                  const SizedBox(width: SwipeSign.gap),
                  Flexible(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        GermanText(
                          SwipeSign.text,
                          style: context.text.bodySmall?.copyWith(color: muted),
                        ),
                        if (widget.help && !large)
                          const HelpLine(SwipeSign.textEn),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SignPainter extends CustomPainter {
  _SignPainter({required this.glide, required this.color})
    : super(repaint: glide);

  /// 0 → [SwipeSign.times]; there: at rest.
  final Animation<double> glide;
  final Color color;

  static double _part(double t, double from, double to) =>
      ((t - from) / (to - from)).clamp(0.0, 1.0);

  @override
  void paint(Canvas canvas, Size size) {
    const r = ProgressDot.size / 2;
    final rests = glide.value >= SwipeSign.times;
    final way = rests ? 1.0 : glide.value % 1;
    final last = glide.value >= SwipeSign.times - 1;
    // The dot comes at the right, glides to the left and rests a moment; the
    // line behind it runs in after it.
    final comes = Curves.easeOut.transform(_part(way, 0, 0.12));
    final goes = last ? 0.0 : Curves.easeIn.transform(_part(way, 0.86, 1));
    final x = AppMotion.settle.transform(_part(way, 0.08, 0.72));
    final shown = comes * (1 - goes);
    final dot = Offset(
      size.width - r - (size.width - 2 * r) * x,
      size.height / 2,
    );
    final end = size.width - r;
    if (end - dot.dx > 0.5) {
      canvas.drawLine(
        dot,
        Offset(end, dot.dy),
        Paint()
          ..strokeWidth = 1.5
          ..strokeCap = StrokeCap.round
          ..shader = LinearGradient(
            colors: [
              color.withValues(alpha: 0.5 * shown),
              color.withValues(alpha: 0),
            ],
          ).createShader(Rect.fromLTRB(dot.dx, 0, end, size.height)),
      );
    }
    canvas.drawCircle(
      dot,
      r,
      Paint()
        ..color = color.withValues(
          alpha: ProgressDot.fullness(StepMark.current) * shown,
        ),
    );
  }

  @override
  bool shouldRepaint(_SignPainter old) =>
      old.color != color || old.glide != glide;
}

/// Pages of a round within one step of a topic (its Grammatik): where the page
/// that shows offers its way on ([StepOn]), a swipe to the left goes there, to
/// the round's next page. Back, and as long as the page asks, the finger moves
/// the topic's steps ([StepSwipe]).
///
/// The page gives way a little under the finger; how it leaves is the round's.
/// Outside of a topic it does nothing.
class RoundSwipe extends StatefulWidget {
  const RoundSwipe({super.key, required this.child});

  final Widget child;

  /// How far a page gives way.
  static const give = 64.0;

  @override
  State<RoundSwipe> createState() => _RoundSwipeState();
}

class _RoundSwipeState extends State<RoundSwipe> {
  /// The pages that offer their way on: the one that shows (and the one before
  /// it, as long as it can be seen).
  final _offers = <_RoundLeafState>[];
  _RoundLeafState? _held;
  double _way = 0;

  void _start(DragStartDetails details) {
    _held = _offers.lastOrNull;
    _way = 0;
  }

  void _update(DragUpdateDetails details) {
    _way += details.primaryDelta ?? 0;
    _held?.leans(_way);
  }

  void _end(DragEndDetails details) {
    final leaf = _held, wide = context.size?.width ?? 0;
    _held = null;
    if (leaf == null) return;
    final at = wide == 0 ? 0.0 : -_way / wide;
    final goes =
        StepSwipe.landsOn(
          from: 0,
          at: at,
          drawn: at,
          speed: -(details.primaryVelocity ?? 0),
          width: wide,
          last: 1,
        ) ==
        1;
    if (goes && leaf.goes()) {
      SwipesOn.maybeOf(context)?.onSwiped();
    } else {
      leaf.straightens();
    }
  }

  void _cancel() {
    _held?.straightens();
    _held = null;
  }

  @override
  Widget build(BuildContext context) => SwipesOn.maybeOf(context) == null
      ? widget.child
      : RawGestureDetector(
          behavior: HitTestBehavior.translucent,
          excludeFromSemantics: true,
          gestures: {
            SwipeRecognizer: SwipeRecognizer.factory(
              context,
              (recognizer) => recognizer
                ..goes = ((way) => way < 0 && _offers.isNotEmpty)
                ..onStart = _start
                ..onUpdate = _update
                ..onEnd = _end
                ..onCancel = _cancel,
            ),
          },
          child: widget.child,
        );
}

/// One page of a round under [RoundSwipe].
class RoundLeaf extends StatefulWidget {
  const RoundLeaf({super.key, required this.child});

  final Widget child;

  @override
  State<RoundLeaf> createState() => _RoundLeafState();
}

class _RoundLeafState extends State<RoundLeaf>
    with SingleTickerProviderStateMixin {
  late final _lean = AnimationController.unbounded(vsync: this);
  _RoundSwipeState? _round;

  /// Its way on, and who offers it.
  Object? _by;
  VoidCallback? _way;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _round = context.findAncestorStateOfType<_RoundSwipeState>();
  }

  void offers(Object by, VoidCallback? way) {
    if (way == null && by != _by) return;
    _by = way == null ? null : by;
    _way = way;
    _round?._offers.remove(this);
    if (way != null) _round?._offers.add(this);
  }

  /// It gives way to a finger that has gone [way] px (to the left: below 0).
  void leans(double way) {
    final far = math.max(0.0, -way);
    _lean.value =
        -RoundSwipe.give * (1 - math.exp(-far / (RoundSwipe.give * 1.6)));
  }

  /// It goes, from where the finger has it. (What leaves is a still of it by
  /// then: a page that stays after all stands straight again.)
  bool goes() {
    final way = _way;
    if (way == null) return false;
    way();
    WidgetsBinding.instance.addPostFrameCallback((_) => straightens());
    return true;
  }

  void straightens() {
    if (!mounted) return;
    unawaited(
      _lean.animateTo(
        0,
        duration: context.motion(AppMotion.standard),
        curve: AppMotion.settle,
      ),
    );
  }

  @override
  void dispose() {
    _round?._offers.remove(this);
    _lean.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _RoundLeafScope(
    leaf: this,
    child: AnimatedBuilder(
      animation: _lean,
      builder: (context, child) =>
          Transform.translate(offset: Offset(_lean.value, 0), child: child),
      child: widget.child,
    ),
  );
}

class _RoundLeafScope extends InheritedWidget {
  const _RoundLeafScope({required this.leaf, required super.child});

  final _RoundLeafState leaf;

  static _RoundLeafState? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_RoundLeafScope>()?.leaf;

  @override
  bool updateShouldNotify(_RoundLeafScope old) => old.leaf != leaf;
}
