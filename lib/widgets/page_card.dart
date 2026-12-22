import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../theme/app_tokens.dart';
import '../theme/theme_context.dart';
import 'topics/topic_parts.dart' show solidGlass;

/// A card that rises over the tutor page's orb: what a conversation was
/// about (`RecapCard`), the question before the first one
/// (`VoiceConsentCard`). Its [head] and its [actions] stay in view; a [body]
/// that would make it taller than [maxHeight] scrolls between them. With text
/// so large that this leaves the body no room, the card scrolls as a whole.
class PageCard extends StatelessWidget {
  const PageCard({
    super.key,
    required this.head,
    required this.body,
    required this.actions,
    this.maxHeight = double.infinity,
  });

  final Widget head, body, actions;
  final double maxHeight;

  @override
  Widget build(BuildContext context) {
    return _RiseIn(
      child: Semantics(
        container: true,
        explicitChildNodes: true,
        child: Material(
          type: MaterialType.transparency,
          child: Container(
            constraints: BoxConstraints(maxHeight: maxHeight),
            decoration: ShapeDecoration(
              color: solidGlass(context),
              shape: RoundedRectangleBorder(
                borderRadius: const BorderRadius.all(Radii.lg),
                side: BorderSide(
                  color: context.colors.outlineVariant,
                  width: 0.75,
                ),
              ),
            ),
            padding: const EdgeInsets.fromLTRB(
              Space.lg,
              Space.md,
              Space.sm,
              Space.md,
            ),
            child: LayoutBuilder(
              builder: (context, limits) => _Scrolls(
                child: _Parts(
                  most: limits.maxHeight,
                  children: [
                    head,
                    _Scrolls(
                      child: Padding(
                        padding: const EdgeInsets.only(right: Space.md),
                        child: body,
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(
                        top: Space.md,
                        right: Space.md,
                      ),
                      child: Align(
                        alignment: Alignment.centerRight,
                        heightFactor: 1,
                        child: actions,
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

/// A card's head, body and actions, under each other. The body gets the room
/// that the other two leave of [most]; if that is too little to read in
/// ([_RenderParts.least]), it gets what it needs, and it is all taller.
class _Parts extends MultiChildRenderObjectWidget {
  const _Parts({required this.most, required super.children});

  final double most;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderParts(most);

  @override
  void updateRenderObject(BuildContext context, _RenderParts renderObject) =>
      renderObject.most = most;
}

class _PartData extends ContainerBoxParentData<RenderBox> {}

class _RenderParts extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _PartData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _PartData> {
  _RenderParts(this._most);

  static const least = 80.0;

  double _most;
  set most(double value) {
    if (value == _most) return;
    _most = value;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _PartData) child.parentData = _PartData();
  }

  @override
  void performLayout() {
    final wide = BoxConstraints.tightFor(width: constraints.maxWidth);
    final head = firstChild!, body = childAfter(head)!, actions = lastChild!;
    head.layout(wide, parentUsesSize: true);
    actions.layout(wide, parentUsesSize: true);
    final room = _most - head.size.height - actions.size.height;
    body.layout(
      room < least ? wide : wide.copyWith(maxHeight: room),
      parentUsesSize: true,
    );
    var height = 0.0;
    for (final part in [head, body, actions]) {
      (part.parentData! as _PartData).offset = Offset(0, height);
      height += part.size.height;
    }
    size = constraints.constrain(Size(constraints.maxWidth, height));
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);
}

/// A long [child] scrolls; while it goes on below, it fades out at the edge.
class _Scrolls extends StatefulWidget {
  const _Scrolls({required this.child});

  final Widget child;

  @override
  State<_Scrolls> createState() => _ScrollsState();
}

class _ScrollsState extends State<_Scrolls> {
  static const _edge = 32.0;
  bool _more = false;

  bool _note(ScrollMetrics metrics) {
    final more = metrics.extentAfter > 1;
    if (more != _more) setState(() => _more = more);
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final card = solidGlass(context);
    return Stack(
      fit: StackFit.passthrough,
      children: [
        NotificationListener<ScrollMetricsNotification>(
          // (Its own: another one can scroll inside it.)
          onNotification: (n) => n.depth == 0 && _note(n.metrics),
          child: NotificationListener<ScrollUpdateNotification>(
            onNotification: (n) => n.depth == 0 && _note(n.metrics),
            child: SingleChildScrollView(child: widget.child),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          height: _edge,
          child: IgnorePointer(
            child: AnimatedOpacity(
              opacity: _more ? 1 : 0,
              duration: context.motion(AppMotion.standard),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [card.withValues(alpha: 0), card],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Comes up into its place, once, with the one settling curve.
class _RiseIn extends StatelessWidget {
  const _RiseIn({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: context.reduceMotion ? 1 : 0, end: 1),
    duration: context.motion(AppMotion.enter),
    curve: AppMotion.settle,
    builder: (context, t, child) => Opacity(
      opacity: t.clamp(0.0, 1.0),
      child: Transform.translate(offset: Offset(0, 16 * (1 - t)), child: child),
    ),
    child: child,
  );
}
