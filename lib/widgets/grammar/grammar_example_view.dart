import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../grammar/grammar.dart';
import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../../theme/tutor_colors.dart';
import '../notebook/notebook_parts.dart';
import '../speech_bubble.dart';
import '../spoken_language.dart';

/// An example of a grammar card on its paper, its rule shown by motion in
/// the placement check's style: the word that moves travels in an arc from
/// where it would stand to its place, endings and words light up one after
/// another, words take their article's colour.
///
/// It plays once when [play] turns true; a tap plays it again. With reduce
/// motion it simply stands as it ends. What it ends as says the rule too:
/// the moved word, the endings and the articles stay marked.
class GrammarExampleView extends StatefulWidget {
  const GrammarExampleView({
    super.key,
    required this.example,
    required this.help,
    this.play = true,
    this.delay = Duration.zero,
  });

  final GrammarExample example;

  /// Its English under it (A0–A1).
  final bool help;
  final bool play;

  /// How long after [play] it starts (the second example waits for the
  /// first).
  final Duration delay;

  /// How long an example takes to show its rule.
  static const move = Duration(milliseconds: 1500);
  static const each = Duration(milliseconds: 420);

  static Duration lengthOf(GrammarExample e) =>
      e.motion == GrammarMotion.move ? move : each * (e.focus.length + 1);

  /// How high above the sentence a word starts its way.
  static const lift = 26.0;

  @override
  State<GrammarExampleView> createState() => _GrammarExampleViewState();
}

class _GrammarExampleViewState extends State<GrammarExampleView>
    with SingleTickerProviderStateMixin {
  late final _t = AnimationController(
    vsync: this,
    duration: GrammarExampleView.lengthOf(widget.example),
  );
  late final _keys = [
    for (final _ in widget.example.tokens) GlobalKey(debugLabel: 'word'),
  ];
  Timer? _wait;
  bool _played = false;

  /// Where the moving word starts, from its place; null until measured.
  Offset? _from;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _begin();
  }

  @override
  void didUpdateWidget(GrammarExampleView old) {
    super.didUpdateWidget(old);
    _begin();
  }

  @override
  void dispose() {
    _wait?.cancel();
    _t.dispose();
    super.dispose();
  }

  void _begin() {
    if (_played || !widget.play) return;
    _played = true;
    if (context.reduceMotion) {
      _t.value = 1;
      return;
    }
    _wait = Timer(widget.delay, () {
      if (mounted) _run();
    });
  }

  void _run() {
    _measure();
    unawaited(_t.forward(from: 0));
  }

  void _measure() {
    final at = widget.example.moving, from = widget.example.from;
    if (at < 0 || from == null || from >= _keys.length) return;
    final place = _keys[at].currentContext?.findRenderObject();
    final start = _keys[from].currentContext?.findRenderObject();
    if (place is! RenderBox || start is! RenderBox) return;
    final shift =
        start.localToGlobal(Offset.zero) - place.localToGlobal(Offset.zero);
    _from = shift - const Offset(0, GrammarExampleView.lift);
  }

  @override
  Widget build(BuildContext context) {
    final e = widget.example;
    final scheme = context.colors;
    final moves = e.motion == GrammarMotion.move;
    return Semantics(
      container: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTap: context.reduceMotion ? null : _run,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: SpeechBubble.fillFor(scheme),
            borderRadius: BorderRadius.circular(SpeechBubble.radius),
            boxShadow: SpeechBubble.shadowsFor(scheme),
          ),
          child: Padding(
            // (Room above for the word on its way.)
            padding: EdgeInsets.fromLTRB(
              Space.md + 2,
              moves ? Space.lg : Space.md - 2,
              Space.md + 2,
              Space.md - 2,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  attributedLabel: german(e.de),
                  excludeSemantics: true,
                  child: AnimatedBuilder(
                    animation: _t,
                    builder: (context, _) => Wrap(
                      spacing: 5,
                      runSpacing: 6,
                      children: [
                        for (var i = 0; i < _keys.length; i++)
                          KeyedSubtree(key: _keys[i], child: _word(i)),
                      ],
                    ),
                  ),
                ),
                if (widget.help && e.en.isNotEmpty) ...[
                  const SizedBox(height: Space.xs),
                  HelpLine(e.en),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _word(int i) {
    final e = widget.example;
    final style = context.text.titleMedium!.copyWith(
      color: context.colors.onSurface,
      fontWeight: FontWeight.w600,
    );
    return switch (e.motion) {
      GrammarMotion.move =>
        i == e.moving ? _moving(i, style) : _plain(i, style),
      GrammarMotion.light => _lit(i, style),
      GrammarMotion.article => _coloured(i, style),
    };
  }

  Widget _plain(int i, TextStyle style) =>
      Text(widget.example.tokens[i], style: style);

  /// How far the [n]th of [count] marks has lit up.
  double _turn(int n, int count) => Interval(
    n / (count + 1),
    math.min(1, (n + 2) / (count + 1)),
    curve: AppMotion.settle,
  ).transform(_t.value).clamp(0.0, 1.0);

  // ---- A word travels ------------------------------------------------------------

  Widget _moving(int i, TextStyle style) {
    final t = _t.value;
    final scheme = context.colors;
    final way = const Interval(
      0.28,
      0.82,
      curve: AppMotion.settle,
    ).transform(t).clamp(0.0, 1.0);
    final seen = const Interval(0, 0.16).transform(t);
    final from = _from ?? Offset.zero;
    // In an arc: a little higher half way.
    final at =
        Offset.lerp(from, Offset.zero, way)! -
        Offset(0, math.sin(math.pi * way) * 10);
    final waiting = t == 0 && !_t.isAnimating && !_played;
    return CustomPaint(
      painter: _SlotPainter(
        color: scheme.onSurface.withValues(alpha: 0.35 * (1 - way)),
      ),
      child: Transform.translate(
        offset: waiting ? Offset.zero : at,
        child: Opacity(
          opacity: waiting ? 1 : seen,
          child: _Mark(
            fill: scheme.primaryContainer,
            lit: 1,
            child: Text(
              widget.example.tokens[i],
              style: style.copyWith(color: scheme.onPrimaryContainer),
            ),
          ),
        ),
      ),
    );
  }

  // ---- Words light up --------------------------------------------------------------

  Widget _lit(int i, TextStyle style) {
    final all = widget.example.parts;
    final parts = all[i];
    if (!parts.any((p) => p.lit)) return _plain(i, style);
    final scheme = context.colors;
    // Which of the lit words this is, in the sentence.
    final order = [
      for (var k = 0; k < all.length; k++)
        if (all[k].any((p) => p.lit)) k,
    ];
    final lit = _turn(order.indexOf(i), order.length);
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        for (final (n, p) in parts.indexed)
          p.lit
              ? _Mark(
                  fill: scheme.primaryContainer,
                  lit: lit,
                  // (Never over the letters beside it.)
                  before: n == 0,
                  after: n == parts.length - 1,
                  child: Text(
                    p.text,
                    style: style.copyWith(
                      color: Color.lerp(
                        style.color,
                        scheme.onPrimaryContainer,
                        lit,
                      ),
                    ),
                  ),
                )
              : Text(p.text, style: style),
      ],
    );
  }

  // ---- Words take their article's colour ------------------------------------------

  Widget _coloured(int i, TextStyle style) {
    final articles = widget.example.articles;
    final article = articles[i];
    if (article == null) return _plain(i, style);
    final (fill, ink) = articleColors(context.tutorColors, article);
    final lit = _turn(articles.keys.toList().indexOf(i), articles.length);
    return _Mark(
      fill: fill,
      lit: lit,
      child: Text(
        widget.example.tokens[i],
        style: style.copyWith(color: Color.lerp(style.color, ink, lit)),
      ),
    );
  }

  /// An article's colours: its chip's fill and ink.
  static (Color, Color) articleColors(TutorColors c, String article) =>
      switch (article) {
        'der' => (c.articleDer, c.onArticleDer),
        'die' => (c.articleDie, c.onArticleDie),
        _ => (c.articleDas, c.onArticleDas),
      };
}

/// Words with a soft colour behind them, as far in as [lit]; it reaches a
/// little past the letters without moving them.
class _Mark extends StatelessWidget {
  const _Mark({
    required this.fill,
    required this.lit,
    required this.child,
    this.before = true,
    this.after = true,
  });

  final Color fill;
  final double lit;
  final Widget child;

  /// Whether it may reach past the letters on that side.
  final bool before, after;

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _MarkPainter(
      fill.withValues(alpha: fill.a * lit),
      left: before ? 2 : 0,
      right: after ? 2 : 0,
    ),
    child: child,
  );
}

class _MarkPainter extends CustomPainter {
  const _MarkPainter(this.color, {required this.left, required this.right});

  final Color color;
  final double left, right;

  @override
  void paint(Canvas canvas, Size size) {
    if (color.a == 0) return;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Offset(-left, 0) & Size(size.width + left + right, size.height),
        const Radius.circular(5),
      ),
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(_MarkPainter old) =>
      old.color != color || old.left != left || old.right != right;
}

/// The place a word travels to: a thin line under it, gone as it lands.
class _SlotPainter extends CustomPainter {
  const _SlotPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (color.a == 0) return;
    canvas.drawLine(
      Offset(0, size.height - 1),
      Offset(size.width, size.height - 1),
      Paint()
        ..strokeWidth = 1.2
        ..strokeCap = StrokeCap.round
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(_SlotPainter old) => old.color != color;
}
