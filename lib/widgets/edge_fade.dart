import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../theme/app_tokens.dart';

/// Around something that scrolls up and down: it fades out at the edges it goes
/// on behind, and only there.
class EdgeFade extends StatefulWidget {
  const EdgeFade({
    super.key,
    this.below = true,
    this.opens = kAlwaysCompleteAnimation,
    this.from = 0,
    this.behind = 0,
    required this.child,
  });

  /// Whether there can be something behind the lower edge. (What is only on its way
  /// back to its upper end has nothing there but room.)
  final bool below;

  /// The window has another lower edge now: it was so tall before ([from]), with so
  /// much of the paper [behind] its edge. As this runs, for [opening], the window opens:
  /// first the edge where it was begins to fade, then what is between the two comes in.
  /// Or it closes, where it has become less tall: that goes at once. (What scrolls in it
  /// isn't clipped to it as long as that takes; this does it then.)
  final Animation<double> opens;
  final double from, behind;
  final Widget child;

  /// How long that takes: what stood behind the edge has left first.
  static const opening = Duration(milliseconds: 450);
  static const _first = Interval(0, 1 / 3),
      _then = Interval(1 / 3, 1, curve: AppMotion.settle);

  /// Over how much of an edge.
  static const reach = 24.0;

  /// Where it ends in the end, in a window that is so [tall]. (Where nothing can be behind
  /// the lower edge, that cuts nothing: the light around a sheet goes past it.)
  double _to(double tall) => below ? tall : tall + 2 * reach;

  /// Where it ends by now, in a window that is so [tall].
  double edge(double tall) {
    final to = _to(tall), t = opens.value;
    if (t == 1) return to;
    final way = from > to
        ? Curves.easeOut.transform(_first.transform(t))
        : _then.transform(t);
    return lerpDouble(from, to, way)!;
  }

  /// How much shows of what is in a window of this [size], with so much beyond
  /// its upper edge ([before]) and its lower one ([after]). For
  /// [BlendMode.dstIn].
  static Shader shader(
    Size size, {
    required double before,
    required double after,
  }) {
    final part = math.min(0.5, reach / size.height);
    Color edge(double beyond) =>
        Color.fromRGBO(0, 0, 0, 1 - (beyond / reach).clamp(0.0, 1.0));
    return LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        edge(before),
        const Color(0xFF000000),
        const Color(0xFF000000),
        edge(after),
      ],
      stops: [0, part, 1 - part, 1],
    ).createShader(Offset.zero & size);
  }

  @override
  State<EdgeFade> createState() => _EdgeFadeState();
}

class _EdgeFadeState extends State<EdgeFade> {
  /// How much there is beyond the upper and the lower edge.
  final _hidden = ValueNotifier<(double, double)>((0, 0));

  @override
  void dispose() {
    _hidden.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => NotificationListener<Notification>(
    onNotification: (now) {
      final metrics = switch (now) {
        // (Not those of something that scrolls in it.)
        ScrollMetricsNotification(:final metrics, depth: 0) ||
        ScrollUpdateNotification(:final metrics, depth: 0) => metrics,
        _ => null,
      };
      if (metrics != null) {
        _hidden.value = (
          metrics.extentBefore,
          widget.below ? metrics.extentAfter : 0,
        );
      }
      return false;
    },
    child: _Fade(hidden: _hidden, its: widget, child: widget.child),
  );
}

/// (Where nothing is hidden, the child is painted as it is: no layer of its own.)
class _Fade extends SingleChildRenderObjectWidget {
  const _Fade({required this.hidden, required this.its, required super.child});

  final ValueListenable<(double, double)> hidden;
  final EdgeFade its;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderFade(hidden, its);

  @override
  void updateRenderObject(BuildContext context, _RenderFade renderObject) =>
      renderObject.its = its;
}

class _RenderFade extends RenderProxyBox {
  _RenderFade(this._hidden, this._its);

  final ValueListenable<(double, double)> _hidden;

  EdgeFade _its;
  set its(EdgeFade its) {
    final old = _its;
    if (attached) _leaves();
    _its = its;
    if (attached) _listens();
    if ((old.opens, old.from, old.behind, old.below) !=
        (its.opens, its.from, its.behind, its.below)) {
      _changed();
    }
  }

  void _listens() {
    _hidden.addListener(_changed);
    _its.opens.addListener(_changed);
  }

  void _leaves() {
    _hidden.removeListener(_changed);
    _its.opens.removeListener(_changed);
  }

  late bool _fades = _hides;
  bool get _hides {
    final (before, after) = _hidden.value;
    return before > 0 || after > 0 || _its.opens.value < 1;
  }

  void _changed() {
    final fades = _hides;
    if (fades != _fades) {
      _fades = fades;
      markNeedsCompositingBitsUpdate();
    }
    markNeedsPaint();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _listens();
  }

  @override
  void detach() {
    _leaves();
    super.detach();
  }

  @override
  bool get alwaysNeedsCompositing => _fades;

  @override
  void paint(PaintingContext context, Offset offset) {
    if (!_fades || child == null) {
      layer = null;
      return super.paint(context, offset);
    }
    final (before, after) = _hidden.value;
    final t = _its.opens.value, end = _its.edge(size.height);
    final seen = Size(size.width, end);
    final mask = layer is ShaderMaskLayer
        ? layer! as ShaderMaskLayer
        : ShaderMaskLayer();
    mask
      ..shader = EdgeFade.shader(
        seen,
        before: before,
        after: lerpDouble(
          _its.behind,
          after + _its._to(size.height) - end,
          EdgeFade._first.transform(t),
        )!,
      )
      ..maskRect = offset & seen
      ..blendMode = BlendMode.dstIn;
    layer = mask;
    context.pushLayer(mask, (context, offset) {
      if (t == 1 && _its.from <= size.height) {
        _clip.layer = null;
        return super.paint(context, offset);
      }
      // (While the edge only begins to fade, nothing shows past it.)
      _clip.layer = context.pushClipRect(
        needsCompositing,
        offset,
        Offset.zero & seen,
        super.paint,
        oldLayer: _clip.layer,
      );
    }, offset);
  }

  final _clip = LayerHandle<ClipRectLayer>();

  @override
  void dispose() {
    _clip.layer = null;
    super.dispose();
  }
}
