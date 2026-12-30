import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';

import '../theme/app_tokens.dart';
import '../theme/theme_context.dart';

/// What a toast is about. It picks the toast's icon and colours.
enum ToastTone { info, error }

/// Shows a toast that drops in from the top of the screen, stays for
/// [duration], then slides back up. A tap or an upward swipe sends it away
/// sooner. It sits on the root [Overlay], above every screen, and only takes
/// touches on itself.
///
/// One toast at a time: a new one replaces the one showing.
///
/// [whole]: the [message] is never cut off. Else it has three lines at most
/// (one from a server can be of any length).
ToastHandle showToast(
  BuildContext context, {
  required String title,
  String? message,
  bool whole = false,
  ToastTone tone = ToastTone.info,
  Duration duration = const Duration(seconds: 4),
}) {
  final overlay = Overlay.of(context, rootOverlay: true);
  _showing[overlay]?.dismiss();
  final handle = ToastHandle._(overlay);
  handle._entry = OverlayEntry(
    builder: (_) => _Toast(
      handle: handle,
      title: title,
      message: message,
      whole: whole,
      tone: tone,
      duration: duration,
    ),
  );
  _showing[overlay] = handle;
  overlay.insert(handle._entry);
  return handle;
}

/// The toast showing on each overlay.
final _showing = Expando<ToastHandle>('toast');

/// A toast from [showToast].
class ToastHandle {
  ToastHandle._(this._overlay);

  final OverlayState _overlay;
  late final OverlayEntry _entry;
  _ToastState? _state;
  bool _removed = false;

  /// Slides the toast away now. Does nothing once it has gone. Safe to call
  /// from `dispose` or `build`: then it waits for the frame to end.
  void dismiss() {
    if (_removed) return;
    final scheduler = SchedulerBinding.instance;
    if (scheduler.schedulerPhase == SchedulerPhase.persistentCallbacks) {
      scheduler.addPostFrameCallback((_) => dismiss());
      return;
    }
    final state = _state;
    if (state != null) {
      state._leave();
    } else {
      _remove();
    }
  }

  void _remove() {
    if (_removed) return;
    _removed = true;
    if (identical(_showing[_overlay], this)) _showing[_overlay] = null;
    _entry
      ..remove()
      ..dispose();
  }
}

class _Toast extends StatefulWidget {
  const _Toast({
    required this.handle,
    required this.title,
    required this.message,
    required this.whole,
    required this.tone,
    required this.duration,
  });

  final ToastHandle handle;
  final String title;
  final String? message;
  final bool whole;
  final ToastTone tone;
  final Duration duration;

  @override
  State<_Toast> createState() => _ToastState();
}

class _ToastState extends State<_Toast> with TickerProviderStateMixin {
  static const _inTime = Duration(milliseconds: 560);
  static const _outTime = Duration(milliseconds: 280);
  static const _backTime = Duration(milliseconds: 360);

  /// A swipe up past this many px, or faster than this (px/s), sends it away.
  static const _swipeDistance = 24.0;
  static const _swipeSpeed = 300.0;

  /// Pulled down, it gives at most this many px, like a rubber band.
  static const _give = 10.0;

  /// Off screen it waits this far above the top edge, so its shadow is
  /// hidden too.
  static const _hiddenGap = 48.0;

  /// Drops in and settles with a small overshoot (about 5 %).
  static const _drop = Cubic(0.2, 1.4, 0.4, 1);

  late final _show = AnimationController(vsync: this);
  late final _slide = CurvedAnimation(
    parent: _show,
    curve: _drop,
    reverseCurve: Curves.easeInCubic,
  );

  /// Springs the toast back into place after a swipe that let go too soon.
  late final _back = AnimationController(vsync: this);

  Timer? _timer;
  bool _started = false;
  bool _leaving = false;

  /// How far the finger has pulled it, in px (up is negative).
  double _pull = 0;
  double _pullFrom = 0;

  /// [_pull] as the toast moves: freely up, a little way down.
  double get _offset =>
      _pull <= 0 ? _pull : _give * _pull / (_pull + _give * 3);

  String get _spoken => [widget.title, ?widget.message].join(' ');

  @override
  void initState() {
    super.initState();
    widget.handle._state = this;
    _show.addStatusListener((status) {
      if (status == AnimationStatus.dismissed && _leaving) {
        widget.handle._remove();
      }
    });
    _back.addListener(
      () => setState(
        () =>
            _pull = _pullFrom * (1 - Curves.easeOutBack.transform(_back.value)),
      ),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _show
      ..duration = context.motion(_inTime)
      ..reverseDuration = context.motion(_outTime);
    _back.duration = context.motion(_backTime);
    if (_started) return;
    _started = true;
    _show.forward();
    _wait();
    if (widget.tone == ToastTone.error) HapticFeedback.mediumImpact();
    // iOS reads announcements out; Android reads the live region instead.
    if (MediaQuery.supportsAnnounceOf(context)) {
      unawaited(
        SemanticsService.sendAnnouncement(
          View.of(context),
          _spoken,
          Directionality.of(context),
          assertiveness: widget.tone == ToastTone.error
              ? Assertiveness.assertive
              : Assertiveness.polite,
        ),
      );
    }
  }

  void _wait() {
    _timer?.cancel();
    _timer = Timer(widget.duration, _leave);
  }

  void _leave() {
    if (_leaving) return;
    _leaving = true;
    _timer?.cancel();
    _back.stop();
    if (_show.isDismissed) {
      widget.handle._remove();
    } else {
      _show.reverse();
    }
  }

  void _onDragStart(DragStartDetails _) {
    if (_leaving) return;
    _timer?.cancel();
    _back.stop();
  }

  void _onDragUpdate(DragUpdateDetails details) {
    if (_leaving) return;
    setState(() => _pull += details.delta.dy);
  }

  void _onDragEnd(DragEndDetails details) {
    if (_leaving) return;
    if (_pull < -_swipeDistance ||
        details.velocity.pixelsPerSecond.dy < -_swipeSpeed) {
      _leave();
    } else {
      _pullFrom = _pull;
      _back.forward(from: 0);
      _wait();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    if (identical(widget.handle._state, this)) widget.handle._state = null;
    _slide.dispose();
    _show.dispose();
    _back.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hiddenBy = MediaQuery.paddingOf(context).top + Space.sm + _hiddenGap;
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Space.md, Space.sm, Space.md, 0),
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: AnimatedBuilder(
                animation: _slide,
                builder: (context, child) {
                  final left = 1 - _slide.value;
                  // Down from above the screen's top edge, by its own
                  // height plus the gap, with a slight overshoot, growing
                  // the last few percent.
                  return Transform.translate(
                    offset: Offset(0, _offset - hiddenBy * left),
                    child: FractionalTranslation(
                      translation: Offset(0, -left),
                      child: Transform.scale(
                        scale: 1 - 0.06 * left.clamp(0, 1),
                        alignment: Alignment.topCenter,
                        child: child,
                      ),
                    ),
                  );
                },
                child: Semantics(
                  container: true,
                  liveRegion: !MediaQuery.supportsAnnounceOf(context),
                  onDismiss: _leave,
                  child: GestureDetector(
                    onTap: _leave,
                    onVerticalDragStart: _onDragStart,
                    onVerticalDragUpdate: _onDragUpdate,
                    onVerticalDragEnd: _onDragEnd,
                    child: _ToastCard(
                      title: widget.title,
                      message: widget.message,
                      whole: widget.whole,
                      tone: widget.tone,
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

/// The toast itself: frosted glass with a soft shadow, a round icon badge
/// in the tone's colour, the title and the message.
class _ToastCard extends StatelessWidget {
  const _ToastCard({
    required this.title,
    required this.message,
    required this.whole,
    required this.tone,
  });

  final String title;
  final String? message;
  final bool whole;
  final ToastTone tone;

  static const _shape = BorderRadius.all(Radii.lg);
  static const _badge = 40.0;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final dark = context.theme.brightness == Brightness.dark;
    final (icon, badge, onBadge) = switch (tone) {
      ToastTone.error => (
        Icons.priority_high_rounded,
        colors.errorContainer,
        colors.onErrorContainer,
      ),
      ToastTone.info => (
        Icons.info_outline_rounded,
        colors.primaryContainer,
        colors.onPrimaryContainer,
      ),
    };
    final message = this.message;
    return Material(
      type: MaterialType.transparency,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: _shape,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: dark ? 0.45 : 0.12),
              blurRadius: 28,
              offset: const Offset(0, 10),
            ),
            BoxShadow(
              color: Colors.black.withValues(alpha: dark ? 0.3 : 0.06),
              blurRadius: 3,
              offset: const Offset(0, 1),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: _shape,
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
            child: DecoratedBox(
              decoration: BoxDecoration(
                // Near-white glass in light, a raised slate in dark.
                color: dark
                    ? colors.surfaceContainerHigh.withValues(alpha: 0.86)
                    : colors.surfaceContainerLowest.withValues(alpha: 0.9),
                borderRadius: _shape,
                border: Border.all(
                  color: colors.outlineVariant.withValues(alpha: 0.6),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  Space.sm + Space.xs,
                  Space.sm + Space.xs,
                  Space.lg,
                  Space.sm + Space.xs,
                ),
                child: Row(
                  children: [
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: badge,
                        shape: BoxShape.circle,
                      ),
                      child: SizedBox.square(
                        dimension: _badge,
                        child: Icon(icon, size: 22, color: onBadge),
                      ),
                    ),
                    const SizedBox(width: Space.sm + Space.xs),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: context.text.titleMedium?.copyWith(
                              color: colors.onSurface,
                              height: 1.3,
                            ),
                          ),
                          if (message != null)
                            Text(
                              message,
                              maxLines: whole ? null : 3,
                              overflow: whole ? null : TextOverflow.ellipsis,
                              style: context.text.bodySmall?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
