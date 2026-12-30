import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../grammar/rules/rule_flight.dart';
import '../../grammar/stage/laid_text.dart';
import '../../spoken_language.dart';

/// The name of a page of the notebook, in the row that opens it, at the top of
/// the page or small in its bar. Between them it flies ([TitleFlight]).
class BookTitle extends StatelessWidget {
  const BookTitle(
    this.text, {
    super.key,
    required this.words,
    required this.style,
    this.away = false,
    this.header = false,
    this.maxLines,
  });

  final String text;

  /// Finds its words on the screen.
  final GlobalKey words;
  final TextStyle? style;

  /// It is on its way: it keeps its place, and isn't seen.
  final bool away;

  /// The page's own name, for a screen reader.
  final bool header;
  final int? maxLines;

  @override
  Widget build(BuildContext context) => Semantics(
    header: header,
    namesRoute: header,
    attributedLabel: german(text),
    excludeSemantics: true,
    child: Opacity(
      opacity: away ? 0 : 1,
      child: LayoutBuilder(
        builder: (context, constraints) => Text(
          text,
          key: words,
          maxLines: maxLines,
          overflow: maxLines == null ? null : TextOverflow.ellipsis,
          style: _fitting(context, constraints.maxWidth),
        ),
      ),
    ),
  );

  /// Smaller where its longest word would be broken: beside the portrait there
  /// is little room for a large text.
  TextStyle? _fitting(BuildContext context, double room) {
    final style = this.style;
    if (style == null || maxLines != null) return style;
    final scaler = MediaQuery.textScalerOf(context);
    final longest = text
        .split(' ')
        .map((word) => _laid.of(word, style, scaler).width)
        .fold(0.0, math.max);
    return longest <= room
        ? style
        : style.copyWith(fontSize: style.fontSize! * (room / longest) * 0.99);
  }

  static final _laid = LaidText(most: 60);
}

/// A title as it stands on the screen: its words, each with its place.
@immutable
class PlacedTitle {
  const PlacedTitle._(this.style, this.scaler, this.words);

  final TextStyle style;
  final TextScaler scaler;

  /// Each word, and where it begins on its line ([Offset.dy]: what the letters
  /// stand on).
  final List<({String text, Offset at})> words;

  /// The title of [key] ([BookTitle.words]), from the top left corner of
  /// [area]'s box; null: it isn't there.
  static PlacedTitle? of(GlobalKey? key, GlobalKey area) {
    final title = key?.currentContext?.findRenderObject();
    final box = area.currentContext?.findRenderObject();
    if (title is! RenderParagraph || box is! RenderBox) return null;
    if (!title.attached || !title.hasSize || !box.attached) return null;
    final style = title.text.style;
    if (style == null) return null;
    final text = title.text.toPlainText();
    final corner = title.localToGlobal(Offset.zero, ancestor: box);
    return PlacedTitle._(style, title.textScaler, [
      for (final word in RegExp(r'\S+').allMatches(text))
        if (title.getBoxesForSelection(
              TextSelection(baseOffset: word.start, extentOffset: word.end),
            )
            case [final first, ...])
          (
            text: word[0]!,
            at:
                corner +
                Offset(
                  first.left,
                  first.top + _under(word[0]!, style, title.textScaler),
                ),
          ),
    ]);
  }

  double get size => scaler.scale(style.fontSize!);

  static final _laid = LaidText(most: 120);

  /// From the top of a word's letters' box to what they stand on: the same in
  /// the title as in the word alone.
  static double _under(String word, TextStyle style, TextScaler scaler) {
    final alone = _laid.of(word, style, scaler);
    final box = alone.getBoxesForSelection(
      TextSelection(baseOffset: 0, extentOffset: word.length),
    );
    return _line(alone) - (box.isEmpty ? 0 : box.first.top);
  }

  static double _line(TextPainter word) =>
      word.computeDistanceToActualBaseline(TextBaseline.alphabetic);

  /// The same letters, whatever their size.
  bool looksLike(PlacedTitle other) =>
      style.fontFamily == other.style.fontFamily &&
      style.fontWeight == other.style.fontWeight;

  /// How wide [word] stands here.
  double widthOf(int word) => _laid.of(words[word].text, style, scaler).width;

  /// [word] on its line at [at], [width] wide and as high as letters of [size]
  /// are.
  void paint(
    Canvas canvas,
    int word, {
    required Offset at,
    required double width,
    required double size,
    required double opacity,
  }) {
    final seen = LaidText.step(opacity);
    if (seen <= 0) return;
    final color = style.color!;
    canvas
      ..save()
      ..translate(at.dx, at.dy)
      ..scale(width / widthOf(word), size / this.size);
    final letters = _laid.of(
      words[word].text,
      style.copyWith(color: color.withValues(alpha: color.a * seen)),
      scaler,
    );
    letters.paint(canvas, Offset(0, -_line(letters)));
    canvas.restore();
  }
}

/// A title on its way from its row to the top of its page, or back: each word
/// goes from where it stands to where it will, and takes that look on the way.
/// (While the one look becomes the other a word has the same width in both, so
/// that it never shows double.) It goes aside sooner than up: past the portrait,
/// not behind it.
///
/// Everything is asked for as it is drawn: the lists may still move.
class TitleFlight extends CustomPainter {
  TitleFlight({
    required this.from,
    required this.to,
    required this.e,
    required Listenable repaint,
  }) : super(repaint: repaint);

  /// In the row, and on the page; null: it can't be found.
  final PlacedTitle? Function() from, to;

  /// How far the page has grown out of its row.
  final double Function() e;

  @override
  void paint(Canvas canvas, Size _) {
    final e = this.e(), from = this.from(), to = this.to();
    if (from == null || to == null) return;
    final turned = from.looksLike(to) ? 1.0 : RuleFlight.turned(e);
    final size = lerpDouble(from.size, to.size, e)!;
    for (var i = 0; i < math.min(from.words.length, to.words.length); i++) {
      final at = way(from.words[i].at, to.words[i].at, e);
      final width = lerpDouble(from.widthOf(i), to.widthOf(i), e)!;
      from.paint(
        canvas,
        i,
        at: at,
        width: width,
        size: size,
        opacity: 1 - turned,
      );
      to.paint(canvas, i, at: at, width: width, size: size, opacity: turned);
    }
  }

  /// Where something is, [e] of its way from [a], in a row, to [b], at the top.
  static Offset way(Offset a, Offset b, double e) => Offset(
    lerpDouble(a.dx, b.dx, 1 - (1 - e) * (1 - e))!,
    lerpDouble(a.dy, b.dy, e)!,
  );

  @override
  bool shouldRepaint(TitleFlight old) => true;
}
