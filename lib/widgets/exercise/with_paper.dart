import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Something that lies above the paper's window but belongs on the paper: it
/// goes along as the paper scrolls, and shows only as far as the window does.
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

  void put(ScrollController? scroll, double from, Rect? window) {
    if (!identical(scroll, _scroll)) {
      if (attached) {
        _scroll?.removeListener(_scrolled);
        scroll?.addListener(_scrolled);
      }
      _scroll = scroll;
    }
    _from = from;
    _window = window;
    _scrolled();
  }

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
    _clip.layer = null;
    super.dispose();
  }

  Offset get _by => switch (_scroll) {
    final scroll? when scroll.hasClients => Offset(0, _from - scroll.offset),
    _ => Offset.zero,
  };

  @override
  void paint(PaintingContext context, Offset offset) {
    final window = _window;
    if (window == null) {
      _clip.layer = null;
      return super.paint(context, offset + _by);
    }
    _clip.layer = context.pushClipRect(
      needsCompositing,
      offset,
      window,
      (context, offset) => super.paint(context, offset + _by),
      oldLayer: _clip.layer,
    );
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
