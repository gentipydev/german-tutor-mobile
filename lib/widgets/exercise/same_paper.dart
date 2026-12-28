import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../speech_bubble.dart';
import 'exercise_metrics.dart';
import 'page_turn.dart';

/// The paper of a page: as large as its [child], with corners of [radius]. Where
/// the page changes for another one that has a paper, too, it stays ([SamePaper]).
class PaperHere extends StatelessWidget {
  const PaperHere({super.key, required this.radius, required this.child});

  final double radius;
  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}

/// From a rule to its exercises, and back (2026-12-28). Both have a paper, nearly in
/// the same place, and it stays: what stood on it goes out, it goes to where the
/// next page has it, and then that page's words come in on it. Their [title] stays
/// as well. So there is always a page to look at, and the words of the two never
/// mix. A page without a paper comes and goes as a whole.
///
/// The page that comes takes no touch at first ([ExerciseTiming.touch]): its "Weiß
/// nicht" stands where "Üben" was. With reduce motion it is there at once.
class SamePaper extends StatefulWidget {
  const SamePaper({super.key, required this.title, required this.child});

  /// What both pages say at their head, in one line.
  final String title;

  /// The page that shows, by its key.
  final Widget child;

  @override
  State<SamePaper> createState() => _SamePaperState();
}

typedef _Paper = ({Rect at, double radius});
typedef _Title = ({Rect at, TextStyle style, TextScaler scaler});

class _SamePaperState extends State<SamePaper>
    with SingleTickerProviderStateMixin {
  late final _way = AnimationController(
    vsync: this,
    duration: AppMotion.enter,
    value: 1,
  );

  /// What stood on the paper is gone after this much of the way; then what the next
  /// page has on it comes.
  static const _empty = 0.36;
  late final _comes = _way.drive(
    CurveTween(curve: const Interval(_empty, 1, curve: Curves.easeOut)),
  );
  Animation<double> _goes = kAlwaysDismissedAnimation;

  late _Page _now = _Page(widget.child);
  _Page? _gone;

  /// What both pages have, on the one that goes and on the one that comes; null:
  /// one of them hasn't.
  (_Paper, _Paper)? _paper;
  (_Title, _Title)? _title;

  /// Until then no touch reaches the page that comes.
  Timer? _untouched;

  @override
  void didUpdateWidget(SamePaper old) {
    super.didUpdateWidget(old);
    if (widget.child.key == _now.child.key) {
      _now.child = widget.child;
      return;
    }
    final before = _now, next = _now = _Page(widget.child);
    _untouched?.cancel();
    _untouched = Timer(
      ExerciseTiming.touch,
      () => setState(() => _untouched = null),
    );
    _end();
    if (context.reduceMotion) {
      _way.value = 1;
      return;
    }
    _gone = before;
    // (From as much of it as there is: it may have been on its way itself.)
    _goes = _way.drive(
      Tween(begin: _comes.value, end: 0.0).chain(
        CurveTween(curve: const Interval(0, _empty, curve: Curves.easeOut)),
      ),
    );
    _way.value = 0;
    // (Once the next page is there: building it takes longer than a frame.)
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _now != next) return;
      setState(() {
        final from = _on(before), to = _on(next);
        if ((from.paper, to.paper) case (final a?, final b?)) _paper = (a, b);
        if ((from.title, to.title) case (final a?, final b?)) _title = (a, b);
      });
      unawaited(_way.forward().then((_) => setState(_end)));
    });
  }

  /// Only the page that came is left.
  void _end() {
    _gone = null;
    _paper = null;
    _title = null;
  }

  /// What shows of a page's paper, and its title if it stands in one line.
  ({_Paper? paper, _Title? title}) _on(_Page page) {
    final own = context.findRenderObject()! as RenderBox;
    ({Rect at, double radius})? paper;
    ({Rect at, TextStyle style, TextScaler scaler})? title;
    void look(Element e) {
      switch (e.widget) {
        case PaperHere(:final radius) when paper == null:
          final at = showsOf(e.findRenderObject(), own);
          if (at != null) paper = (at: at, radius: radius);
        case RichText(:final text, :final textScaler)
            when title == null && text.toPlainText() == widget.title:
          final box = e.renderObject! as RenderBox, style = _styleOf(text);
          final line = _lineOf(widget.title, style, textScaler);
          if (line.width <= box.size.width + 0.5) {
            final at = box.localToGlobal(Offset.zero, ancestor: own);
            title = (at: at & box.size, style: style, scaler: textScaler);
          }
          line.dispose();
        case _:
      }
      if (paper == null || title == null) e.visitChildren(look);
    }

    page.at.currentContext?.visitChildElements(look);
    return (paper: paper, title: title);
  }

  /// (A `Text` has its words in a span under one with the style around it.)
  static TextStyle _styleOf(InlineSpan text) {
    var style = text.style ?? const TextStyle();
    text.visitDirectChildren((span) {
      style = style.merge(span.style);
      return false;
    });
    return style;
  }

  @override
  void dispose() {
    _untouched?.cancel();
    _way.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      if (_gone != null)
        CustomPaint(
          painter: _Stays(
            paper: _paper,
            title: _title,
            words: widget.title,
            way: _way,
            goes: _goes,
            comes: _comes,
            fill: SpeechBubble.fillFor(context.colors),
            shadows: SpeechBubble.shadowsFor(context.colors),
          ),
        ),
      for (final page in [?_gone, _now])
        KeyedSubtree(
          key: page.at,
          child: IgnorePointer(
            ignoring: page == _gone || _untouched != null,
            child: ExcludeSemantics(
              excluding: page == _gone,
              child: ClipPath(
                clipBehavior: _title == null ? Clip.none : Clip.hardEdge,
                clipper: switch (_title) {
                  (final from, final to) => _AllBut(
                    (page == _gone ? from : to).at,
                  ),
                  null => null,
                },
                child: FadeTransition(
                  opacity: page == _gone ? _goes : _comes,
                  child: page.child,
                ),
              ),
            ),
          ),
        ),
    ],
  );
}

/// The title, laid out in one line.
TextPainter _lineOf(String words, TextStyle style, TextScaler scaler) =>
    TextPainter(
      text: TextSpan(text: words, style: style),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
      maxLines: 1,
    )..layout();

class _Page {
  _Page(this.child);

  Widget child;
  final at = GlobalKey();
}

/// All of a page but its title, which is on its way ([_Stays]).
class _AllBut extends CustomClipper<Path> {
  const _AllBut(this.title);

  final Rect title;

  @override
  Path getClip(Size size) => Path()
    ..fillType = PathFillType.evenOdd
    // (With the shadows at its edges.)
    ..addRect((Offset.zero & size).inflate(Space.xxl))
    ..addRect(title);

  @override
  bool shouldReclip(_AllBut old) => old.title != title;
}

/// The paper and the title on their way between two pages, under all that stands
/// there. The pages' own papers go out and come in over this one with the rest: so
/// its shadow is only as strong as theirs lack.
class _Stays extends CustomPainter {
  _Stays({
    required this.paper,
    required this.title,
    required this.words,
    required this.way,
    required this.goes,
    required this.comes,
    required this.fill,
    required this.shadows,
  }) : super(repaint: way);

  final (_Paper, _Paper)? paper;
  final (_Title, _Title)? title;
  final String words;
  final Animation<double> way, goes, comes;
  final Color fill;
  final List<BoxShadow> shadows;

  @override
  void paint(Canvas canvas, Size size) {
    final t = AppMotion.settle.transform(way.value);
    if (paper case (final from, final to)) {
      final lacks = 1 - goes.value - comes.value;
      final shape = RRect.fromRectAndRadius(
        Rect.lerp(from.at, to.at, t)!,
        Radius.circular(ui.lerpDouble(from.radius, to.radius, t)!),
      );
      for (final shadow in shadows) {
        canvas.drawRRect(
          shape.shift(shadow.offset).inflate(shadow.spreadRadius),
          shadow.toPaint()
            ..color = shadow.color.withValues(alpha: shadow.color.a * lacks),
        );
      }
      canvas.drawRRect(shape, Paint()..color = fill);
    }
    if (title case (final from, final to)) {
      _lineOf(words, TextStyle.lerp(from.style, to.style, t)!, to.scaler)
        ..paint(canvas, Offset.lerp(from.at.topLeft, to.at.topLeft, t)!)
        ..dispose();
    }
  }

  @override
  bool shouldRepaint(_Stays old) =>
      old.paper != paper || old.title != title || old.fill != fill;
}
