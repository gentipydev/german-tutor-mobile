import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../grammar/case_board.dart';
import '../../../grammar/forms.dart';
import '../stage/stage_layout.dart';

/// Where everything stands on the board of the cases (2026-12-24), from its
/// top left corner: on top the sentence, under it why its article is so; then
/// the table: a column for each case, a row for each noun.
///
/// The sentence and its reason have the room that the largest of the nine
/// needs from the start, so nothing under them ever moves. Where the words of
/// the table don't fit beside the nouns (large text on a small phone), each
/// noun stands over its row.
@immutable
class CaseBoardLayout {
  const CaseBoardLayout._({
    required this.size,
    required this.measure,
    required this.stage,
    required this.sentence,
    required this.reason,
    required this.styles,
    required this.asks,
    required this.nouns,
    required this.cells,
    required this.above,
  });

  factory CaseBoardLayout.of({
    required double width,
    required TextTheme text,
    required TextScaler scaler,
    required bool help,
  }) {
    final inner = width - 2 * pad;
    double wide(String word, TextStyle style) =>
        _size(word, style, scaler).width;

    // The sentence, all nine alike.
    final (measure, stage) = sentenceOf(
      sizes,
      text: text,
      scaler: scaler,
      lay: (measure) => StageLayout.of(
        [for (final cell in CaseCell.all) cell.frame],
        measure: measure,
        maxWidth: inner,
      ),
    );

    // Why, and what it means: the room of the longest.
    var styles = CaseBoardStyles.of(text);
    var tall = 0.0;
    for (final cell in CaseCell.all) {
      tall = math.max(
        tall,
        _size(cell.reason, styles.reason, scaler, width: inner).height +
            (help
                ? _size(cell.en, styles.english, scaler, width: inner).height
                : 0),
      );
    }
    final sentence = Rect.fromLTWH(pad, pad, inner, stage.size.height);
    final reason = Rect.fromLTWH(pad, sentence.bottom + 2, inner, tall);

    // The table.
    final names = [
      for (final noun in BoardNoun.values) wide(noun.de, styles.noun),
    ].reduce(math.max).ceilToDouble();
    final heads = [for (final kase in Case.values) wide(kase.de, styles.kase)]
        .reduce(math.max);
    double column(double left) => (inner - left - 2 * gap) / 3;
    final above = column(names + 8) < heads;
    final left = above ? 0.0 : names + 8;
    final cell = column(left);
    if (heads > cell) styles = styles.fitting(cell / heads);
    final asks = <Rect>[], nouns = <Rect>[], cells = <Rect>[];
    double lineOf(TextStyle style) => _size('Ag', style, scaler).height;
    final head = lineOf(styles.ask) + lineOf(styles.kase);
    double x(int c) => pad + left + c * (cell + gap);
    var top = reason.bottom + 10;
    for (var c = 0; c < 3; c++) {
      asks.add(Rect.fromLTWH(x(c), top, cell, head));
    }
    top += head + gap;
    final high = math.max(least, lineOf(styles.form) + 12).ceilToDouble();
    final name = lineOf(styles.noun);
    for (var r = 0; r < BoardNoun.values.length; r++) {
      if (above) {
        nouns.add(Rect.fromLTWH(pad, top, inner, name));
        top += name + 2;
      } else {
        nouns.add(Rect.fromLTWH(pad, top + (high - name) / 2, left, name));
      }
      for (var c = 0; c < 3; c++) {
        cells.add(Rect.fromLTWH(x(c), top, cell, high));
      }
      top += high + (above ? gap + 2 : gap);
    }
    return CaseBoardLayout._(
      size: Size(width, (cells.last.bottom + pad).ceilToDouble()),
      measure: measure,
      stage: stage,
      sentence: sentence,
      reason: reason,
      styles: styles,
      asks: List.unmodifiable(asks),
      nouns: List.unmodifiable(nouns),
      cells: List.unmodifiable(cells),
      above: above,
    );
  }

  final Size size;

  /// The sentences' own style, laid out; and all nine, as [CaseCell.all] has
  /// them.
  final StageMeasure measure;
  final StageLayout stage;
  final Rect sentence, reason;
  final CaseBoardStyles styles;

  /// The heads of the columns, the nouns, and the nine cells row by row.
  final List<Rect> asks, nouns, cells;

  /// Each noun stands over its row, not beside it.
  final bool above;

  PlacedFrame frameOf(CaseCell cell) =>
      stage.frames[CaseCell.all.indexOf(cell)];
  Rect rectOf(CaseCell cell) => cells[CaseCell.all.indexOf(cell)];

  static const pad = 12.0, gap = 6.0, radius = 16.0, least = 44.0;
  static const sizes = [23.0, 21.0, 19.0, 17.0, 15.0, 14.0];

  /// Sentences laid out ([lay]) as large as they can be on one line; where not
  /// even the smallest of [sizes] is, as large as it can be on two.
  static (StageMeasure, StageLayout) sentenceOf(
    Iterable<double> sizes, {
    required TextTheme text,
    required TextScaler scaler,
    required StageLayout Function(StageMeasure measure) lay,
  }) {
    final tries = [
      for (final size in sizes)
        StageMeasure(
          style: text.titleMedium!.copyWith(fontSize: size, height: 1.4),
          scaler: scaler,
        ),
    ];
    for (final lines in const [1, 2]) {
      for (final measure in tries) {
        final stage = lay(measure);
        if (stage.frames.every((f) => f.words.last.line < lines)) {
          return (measure, stage);
        }
      }
    }
    return (tries.last, lay(tries.last));
  }

  static Size _size(
    String words,
    TextStyle style,
    TextScaler scaler, {
    double width = double.infinity,
  }) {
    final painter = TextPainter(
      text: TextSpan(text: words, style: style),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
    )..layout(maxWidth: width);
    final size = painter.size;
    painter.dispose();
    return size;
  }
}

/// How the words of the board are set.
@immutable
class CaseBoardStyles {
  const CaseBoardStyles({
    required this.reason,
    required this.english,
    required this.ask,
    required this.kase,
    required this.noun,
    required this.form,
  });

  factory CaseBoardStyles.of(TextTheme text) => CaseBoardStyles(
    reason: text.labelMedium!.copyWith(height: 1.35),
    english: text.bodySmall!.copyWith(height: 1.35),
    ask: text.labelLarge!.copyWith(fontSize: 15, height: 1.3),
    kase: text.bodySmall!.copyWith(fontSize: 12, height: 1.3),
    noun: text.bodySmall!.copyWith(height: 1.3),
    form: text.titleMedium!.copyWith(fontSize: 18, height: 1.3),
  );

  /// Why; what it means; "Wen?"; "Akkusativ"; "Hund"; "den".
  final TextStyle reason, english, ask, kase, noun, form;

  /// The heads of the columns [k] times as large: "Akkusativ" is the widest.
  CaseBoardStyles fitting(double k) => CaseBoardStyles(
    reason: reason,
    english: english,
    ask: ask,
    kase: kase.copyWith(fontSize: kase.fontSize! * k),
    noun: noun,
    form: form,
  );
}
