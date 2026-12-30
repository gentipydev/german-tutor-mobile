import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../above_keyboard.dart';
import '../spoken_language.dart';
import '../topics/topic_parts.dart';

/// The frame of the course's own pages beside Themen (phase 4): Grammatik,
/// Wiederholen, the Stufen-Check. No tutor there, as on the Themen pages.
///
/// A row at the top with what the page puts in its middle (the progress
/// dots) and × at the right, where a training has them; back (the system's,
/// or a swipe from the left edge on iOS) closes what is open on the page
/// first ([onBack]), then the page. × leaves the page, unless something stands
/// open over it that it closes first ([onCross]). Opened from the menu
/// ([fromCard]), it starts under that card's solid glass, which dissolves as it
/// comes in.
class CoursePageFrame extends StatefulWidget {
  const CoursePageFrame({
    super.key,
    required this.child,
    required this.onClose,
    this.middle,
    this.leading,
    this.onBack,
    this.onCross,
    this.fromCard = false,
    this.toEdge = false,
    this.closeLabel = 'Schließen',
  });

  final Widget child;

  /// The page leaves (called once).
  final VoidCallback onClose;
  final Widget? middle;

  /// What stands at the left of that row, beside × (a page's heading); the
  /// row is as high as it needs.
  final Widget? leading;

  /// Back inside the page; true if something closed.
  final bool Function()? onBack;

  /// × inside the page; true if something closed.
  final bool Function()? onCross;
  final bool fromCard;

  /// The child runs to the screen's lower edge and keeps its own room there
  /// (a list); else it ends above the safe area.
  final bool toEdge;

  /// What × is called for a screen reader.
  final String closeLabel;

  @override
  State<CoursePageFrame> createState() => _CoursePageFrameState();
}

class _CoursePageFrameState extends State<CoursePageFrame>
    with SingleTickerProviderStateMixin {
  static const _edge = 24.0, _edgeSwipe = 70.0;

  late final _cover = AnimationController(
    vsync: this,
    duration: AppMotion.enter,
    value: widget.fromCard ? 1 : 0,
  );
  bool _leaving = false;
  double _swipe = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_cover.value == 1 && !_cover.isAnimating) {
      if (context.reduceMotion) {
        _cover.value = 0;
      } else {
        unawaited(_cover.reverse());
      }
    }
  }

  @override
  void dispose() {
    _cover.dispose();
    super.dispose();
  }

  void _close() {
    if (_leaving) return;
    setState(() => _leaving = true);
    widget.onClose();
  }

  void _back() {
    if (widget.onBack?.call() ?? false) return;
    _close();
  }

  void _cross() {
    if (widget.onCross?.call() ?? false) return;
    _close();
  }

  @override
  Widget build(BuildContext context) {
    final closeButton = Semantics(
      button: true,
      attributedLabel: german(widget.closeLabel),
      onTap: _cross,
      excludeSemantics: true,
      child: IconButton(
        onPressed: _cross,
        color: context.colors.onSurfaceVariant,
        icon: const Icon(Icons.close_rounded),
      ),
    );
    return _frame(context, closeButton);
  }

  Widget _frame(BuildContext context, Widget closeButton) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _back();
    },
    child: IgnorePointer(
      ignoring: _leaving,
      child: Material(
        type: MaterialType.transparency,
        child: Stack(
          children: [
            AboveKeyboard(
              child: SafeArea(
                bottom: false,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (widget.leading case final leading?)
                      ConstrainedBox(
                        constraints: const BoxConstraints(
                          minHeight: OrbSize.minTapTarget,
                        ),
                        child: Row(
                          children: [
                            Expanded(child: leading),
                            Padding(
                              padding: const EdgeInsets.only(right: Space.sm),
                              child: closeButton,
                            ),
                          ],
                        ),
                      )
                    else
                      SizedBox(
                        height: OrbSize.minTapTarget,
                        child: Stack(
                          children: [
                            if (widget.middle case final middle?)
                              Center(child: middle),
                            Align(
                              alignment: Alignment.centerRight,
                              child: Padding(
                                padding: const EdgeInsets.only(right: Space.sm),
                                child: closeButton,
                              ),
                            ),
                          ],
                        ),
                      ),
                    const SizedBox(height: Space.sm),
                    Expanded(
                      child: SafeArea(
                        top: false,
                        bottom: !widget.toEdge,
                        child: widget.child,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Positioned.fill(
              child: IgnorePointer(
                child: FadeTransition(
                  opacity: _cover,
                  child: ColoredBox(color: solidGlass(context)),
                ),
              ),
            ),
            if (defaultTargetPlatform == TargetPlatform.iOS)
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                width: _edge,
                child: GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  excludeFromSemantics: true,
                  onHorizontalDragStart: (_) => _swipe = 0,
                  onHorizontalDragUpdate: (d) => _swipe += d.delta.dx,
                  onHorizontalDragEnd: (d) {
                    if (_swipe > _edgeSwipe || (d.primaryVelocity ?? 0) > 400) {
                      _back();
                    }
                  },
                ),
              ),
          ],
        ),
      ),
    ),
  );
}
