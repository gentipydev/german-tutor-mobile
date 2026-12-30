import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';

import '../theme/app_tokens.dart';
import '../theme/theme_context.dart';
import 'spoken_text.dart';

/// Words as they are said, in a place of [lines] lines that is always the same
/// size. They start at its top left and only ever grow, so a word that stands
/// there stays where it is. A line more than the place has rolls all of them
/// up by one ([roll]), the oldest out under a soft edge: the newest word can
/// always be read. Each new word lights up as it comes ([light]).
///
/// With reduce motion they are there, and one line higher, at once.
class RollingWords extends StatefulWidget {
  const RollingWords(
    this.text, {
    super.key,
    required this.style,
    required this.lines,
  });

  final String text;

  /// With its colour, size and height.
  final TextStyle style;
  final int lines;

  static const roll = AppMotion.standard;
  static const light = Duration(milliseconds: 160);

  /// How high a line in [style] is, at the learner's text size.
  static double lineOf(BuildContext context, TextStyle style) =>
      MediaQuery.textScalerOf(context).scale(style.fontSize!) * style.height!;

  @override
  State<RollingWords> createState() => _RollingWordsState();
}

class _RollingWordsState extends State<RollingWords>
    with TickerProviderStateMixin {
  /// The words still lighting up: from which letter on, and since when.
  final _fresh = <({int from, Duration since})>[];
  late final Ticker _clock = createTicker(_onFrame);
  Duration _now = Duration.zero;

  @override
  void didUpdateWidget(RollingWords oldWidget) {
    super.didUpdateWidget(oldWidget);
    final before = oldWidget.text;
    if (widget.text == before) return;
    if (context.reduceMotion || !widget.text.startsWith(before)) {
      _fresh.clear();
      return;
    }
    if (!_clock.isActive) {
      _now = Duration.zero;
      _clock.start();
    }
    _fresh.add((from: before.length, since: _now));
  }

  void _onFrame(Duration elapsed) {
    setState(() {
      _now = elapsed;
      _fresh.removeWhere((f) => elapsed - f.since >= RollingWords.light);
    });
    if (_fresh.isEmpty) _clock.stop();
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  TextSpan _span() {
    final text = widget.text;
    final ink = widget.style.color ?? context.colors.onSurface;
    return TextSpan(
      children: [
        TextSpan(text: text.substring(0, _fresh.firstOrNull?.from)),
        for (final (i, f) in _fresh.indexed)
          TextSpan(
            text: text.substring(
              f.from,
              i + 1 < _fresh.length ? _fresh[i + 1].from : null,
            ),
            style: TextStyle(color: ink.withValues(alpha: ink.a * _lit(f))),
          ),
      ],
    );
  }

  double _lit(({int from, Duration since}) f) {
    final share =
        (_now - f.since).inMicroseconds / RollingWords.light.inMicroseconds;
    return SpokenText.waiting +
        (1 - SpokenText.waiting) *
            AppMotion.curveEnter.transform(share.clamp(0.0, 1.0));
  }

  @override
  Widget build(BuildContext context) => _Roll(
    lines: widget.lines,
    line: RollingWords.lineOf(context, widget.style),
    duration: context.motion(RollingWords.roll),
    vsync: this,
    child: Text.rich(
      _span(),
      style: widget.style,
      // (Every line as high as the next, whatever letters are in it.)
      strutStyle: StrutStyle.fromTextStyle(
        widget.style,
        forceStrutHeight: true,
      ),
    ),
  );
}

/// Its child, a text, in a box of [lines] lines of [line]: the end of it, if
/// it has more. What the box can't show any longer rolls out at the top.
class _Roll extends SingleChildRenderObjectWidget {
  const _Roll({
    required this.lines,
    required this.line,
    required this.duration,
    required this.vsync,
    required super.child,
  });

  final int lines;
  final double line;
  final Duration duration;
  final TickerProvider vsync;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderRoll(lines: lines, line: line, duration: duration, vsync: vsync);

  @override
  void updateRenderObject(BuildContext context, _RenderRoll renderObject) {
    renderObject
      ..lines = lines
      ..line = line
      ..duration = duration;
  }
}

class _RenderRoll extends RenderProxyBox {
  _RenderRoll({
    required this._lines,
    required this._line,
    required Duration duration,
    required TickerProvider vsync,
  }) {
    _way = AnimationController(vsync: vsync, duration: duration)
      ..addListener(markNeedsPaint);
  }

  late final AnimationController _way;

  /// Where the text is on its way: from how far up, to how far up.
  double _from = 0, _to = 0;
  bool _placed = false;

  int get lines => _lines;
  int _lines;
  set lines(int value) {
    if (value == _lines) return;
    _lines = value;
    _placed = false;
    markNeedsLayout();
  }

  double get line => _line;
  double _line;
  set line(double value) {
    if (value == _line) return;
    _line = value;
    _placed = false;
    markNeedsLayout();
  }

  set duration(Duration value) => _way.duration = value;

  /// How far up the text is now.
  double get _up =>
      _from + (_to - _from) * AppMotion.curve.transform(_way.value);

  @override
  void performLayout() {
    final text = child!
      ..layout(
        BoxConstraints(maxWidth: constraints.maxWidth),
        parentUsesSize: true,
      );
    size = constraints.constrain(Size(constraints.maxWidth, _lines * _line));
    // (Laid out, a line is a fraction higher than its style says, now and
    // then: whole lines count.)
    final count = (text.size.height / _line).round();
    final up = count <= _lines
        ? 0.0
        : text.size.height * (count - _lines) / count;
    if (up == _to && _placed) return;
    if (_placed && up > _to && _way.duration != Duration.zero) {
      _from = _up;
      _to = up;
      _way.forward(from: 0);
    } else {
      _way.stop();
      _from = _to = up;
    }
    _placed = true;
  }

  /// The soft edge at the top, once a line has gone there: it ends above the
  /// letters of the line that stands under it.
  double get _edge => _line * 0.3;

  @override
  void paint(PaintingContext context, Offset offset) {
    final text = child!;
    final up = _up;
    if (up == 0 && _to == 0) return context.paintChild(text, offset);
    final canvas = context.canvas;
    // (Some letters reach a little over the side.)
    final box = Rect.fromLTRB(
      offset.dx - Space.xs,
      offset.dy,
      offset.dx + size.width + Space.xs,
      offset.dy + size.height,
    );
    final edge = Rect.fromLTWH(box.left, box.top, box.width, _edge);
    canvas
      ..save()
      ..clipRect(box)
      ..saveLayer(box, Paint());
    context.paintChild(text, offset.translate(0, -up));
    canvas
      ..drawRect(
        edge,
        Paint()
          ..blendMode = BlendMode.dstIn
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color.fromRGBO(0, 0, 0, 1 - math.min(1, up / _line)),
              const Color(0xFF000000),
            ],
          ).createShader(edge),
      )
      ..restore()
      ..restore();
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) =>
      transform.translateByDouble(0, -_up, 0, 1);

  @override
  Rect describeApproximatePaintClip(RenderObject child) => Offset.zero & size;

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      false;

  @override
  void dispose() {
    _way.dispose();
    super.dispose();
  }
}
