import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../edge_fade.dart';

/// Something that lies above the paper's window but belongs on the paper: it
/// goes along as the paper scrolls, and shows only as far as the window does. At
/// an edge the paper goes on behind it fades out with that ([EdgeFade]).
/// A finger finds it where it is seen.
class WithPaper extends SingleChildRenderObjectWidget {
  const WithPaper({
    super.key,
    required this.scroll,
    required Widget super.child,
    this.from = 0,
    this.window,
  });

  /// Null: it isn't on the paper (yet).
  final ScrollController? scroll;

  /// How far the paper was scrolled where the child was put.
  final double from;

  /// The window, from the child's top left corner; null: all of it shows.
  final Rect? window;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderWithPaper(scroll, from, window);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) =>
      (renderObject as _RenderWithPaper).put(scroll, from, window);
}

/// How far the paper is scrolled is asked at the last moment: when its window
/// changes its height, it corrects that while it is laid out, and tells no one.
class _RenderWithPaper extends RenderProxyBox {
  _RenderWithPaper(this._scroll, this._from, this._window);

  ScrollController? _scroll;
  double _from;
  Rect? _window;
  final _clip = LayerHandle<ClipRectLayer>();
  final _fade = LayerHandle<ShaderMaskLayer>();

  void put(ScrollController? scroll, double from, Rect? window) {
    if (!identical(scroll, _scroll)) {
      if (attached) {
        _scroll?.removeListener(_scrolled);
        scroll?.addListener(_scrolled);
      }
      _scroll = scroll;
    }
    _from = from;
    if ((window == null) != (_window == null)) markNeedsCompositingBitsUpdate();
    _window = window;
    _scrolled();
  }

  @override
  bool get alwaysNeedsCompositing => _window != null;

  void _scrolled() {
    markNeedsPaint();
    markNeedsSemanticsUpdate();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _scroll?.addListener(_scrolled);
  }

  @override
  void detach() {
    _scroll?.removeListener(_scrolled);
    super.detach();
  }

  @override
  void dispose() {
    _clip.layer = _fade.layer = null;
    super.dispose();
  }

  Offset get _by => switch (_scroll) {
    final scroll? when scroll.hasClients => Offset(0, _from - scroll.offset),
    _ => Offset.zero,
  };

  /// How much of the paper is beyond the window's upper and its lower edge,
  /// where the child is that near to it; else nothing.
  (double, double) _beyond(Rect window) {
    final scroll = _scroll;
    if (scroll == null ||
        !scroll.hasClients ||
        !scroll.position.hasContentDimensions) {
      return (0, 0);
    }
    final Rect(:top, :bottom) = _by & size;
    return (
      top < window.top + EdgeFade.reach ? scroll.position.extentBefore : 0,
      bottom > window.bottom - EdgeFade.reach ? scroll.position.extentAfter : 0,
    );
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final window = _window;
    if (window == null) {
      _clip.layer = _fade.layer = null;
      return super.paint(context, offset + _by);
    }
    _clip.layer = context.pushClipRect(needsCompositing, offset, window, (
      context,
      offset,
    ) {
      final (before, after) = _beyond(window);
      if (before <= 0 && after <= 0) {
        _fade.layer = null;
        return super.paint(context, offset + _by);
      }
      final fade = _fade.layer ??= ShaderMaskLayer();
      fade
        ..shader = EdgeFade.shader(window.size, before: before, after: after)
        ..maskRect = window.shift(offset)
        ..blendMode = BlendMode.dstIn;
      context.pushLayer(fade, super.paint, offset + _by);
    }, oldLayer: _clip.layer);
  }

  // (It may be seen quite outside its own box.)
  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) =>
      hitTestChildren(result, position: position);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    if (!(_window?.contains(position) ?? true)) return false;
    return result.addWithPaintOffset(
      offset: _by,
      position: position,
      hitTest: (result, at) => super.hitTestChildren(result, position: at),
    );
  }

  @override
  void applyPaintTransform(RenderObject child, Matrix4 transform) {
    final Offset(:dx, :dy) = _by;
    transform.translateByDouble(dx, dy, 0, 1);
  }

  @override
  Rect? describeApproximatePaintClip(RenderObject child) => _window;
}
