import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// Around something that scrolls up and down: it fades out at the edges it goes
/// on behind, and only there.
class EdgeFade extends StatefulWidget {
  const EdgeFade({super.key, this.below = true, required this.child});

  /// Whether there can be something behind the lower edge. (What is only on its way
  /// back to its upper end has nothing there but room.)
  final bool below;
  final Widget child;

  /// Over how much of an edge.
  static const reach = 24.0;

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
    child: _Fade(hidden: _hidden, child: widget.child),
  );
}

/// (Where nothing is hidden, the child is painted as it is: no layer of its own.)
class _Fade extends SingleChildRenderObjectWidget {
  const _Fade({required this.hidden, required super.child});

  final ValueListenable<(double, double)> hidden;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderFade(hidden);

  @override
  void updateRenderObject(BuildContext context, _RenderFade renderObject) =>
      renderObject.hidden = hidden;
}

class _RenderFade extends RenderProxyBox {
  _RenderFade(this._hidden);

  ValueListenable<(double, double)> _hidden;
  set hidden(ValueListenable<(double, double)> value) {
    if (value == _hidden) return;
    if (attached) _hidden.removeListener(_changed);
    _hidden = value;
    if (attached) _hidden.addListener(_changed);
    _changed();
  }

  bool _fades = false;

  void _changed() {
    final (before, after) = _hidden.value;
    final fades = before > 0 || after > 0;
    if (fades != _fades) {
      _fades = fades;
      markNeedsCompositingBitsUpdate();
    }
    markNeedsPaint();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _hidden.addListener(_changed);
  }

  @override
  void detach() {
    _hidden.removeListener(_changed);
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
    final mask = layer is ShaderMaskLayer
        ? layer! as ShaderMaskLayer
        : ShaderMaskLayer();
    mask
      ..shader = EdgeFade.shader(size, before: before, after: after)
      ..maskRect = offset & size
      ..blendMode = BlendMode.dstIn;
    layer = mask;
    context.pushLayer(mask, super.paint, offset);
  }
}
