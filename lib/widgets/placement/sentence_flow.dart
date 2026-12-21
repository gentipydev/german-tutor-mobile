import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../placement/placement_items.dart';
import 'placement_metrics.dart';

/// A gap or build item's sentence laid out piece by piece, so it can close
/// up around the words put into it (2026-12-10).
///
/// The sentence is cut into units that never break: a word, a slot, or a
/// slot with the punctuation written straight after it ("___." keeps its
/// full stop). A slot is [rest] wide while empty and as wide as the card in
/// it once filled; [layout] says where every word and slot is for a given
/// filling, and the page moves them there.
///
/// - A **gap** item's line breaks are fixed once, from its widest option, so
///   a word going in or being swapped never re-wraps the sentence.
/// - A **build** item wraps anew for each filling (its tiles differ too much
///   in width); [reserve] is the largest it can get in any order.
///
/// Pure: measured with the styles the sentence and its cards are drawn with.
class SentenceFlow {
  SentenceFlow._(
    this._units,
    this._space, {
    required this.kind,
    required this.scaler,
    required this.words,
    required this.slots,
    required this.cardWidths,
    required this.slotHeight,
    required this.textHeight,
    required this.maxWidth,
    required this.under,
  }) {
    final widest = cardWidths.reduce(math.max);
    if (kind == PlacementKind.gap) {
      _breaks = _wrap([for (var i = 0; i < slots; i++) widest]);
      reserve = _place([for (var i = 0; i < slots; i++) widest]).size;
    } else {
      var width = 0.0, height = 0.0;
      for (final fills in _reachable()) {
        final size = _place(fills).size;
        width = math.max(width, size.width);
        height = math.max(height, size.height);
      }
      reserve = Size(width, height);
    }
  }

  factory SentenceFlow.of(
    PlacementItem item, {
    required TextTheme text,
    required TextScaler scaler,
    required double screenWidth,
    double under = 0,
  }) {
    assert(item.sentence != null);
    final style = PlacementMetrics.sentenceStyle(text);
    double measure(String s) {
      final painter = TextPainter(
        text: TextSpan(text: s, style: style),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      final width = painter.width;
      painter.dispose();
      return width;
    }

    final line = TextPainter(
      text: TextSpan(text: 'Ag', style: style),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
      maxLines: 1,
    )..layout();
    final textHeight = line.height;
    line.dispose();

    // Only the plain space breaks: "aus Berlin" is written with a
    // non-breaking one and stays together.
    final units = <List<_Part>>[];
    final words = <String>[];
    var slots = 0;
    for (final chunk in item.sentence!.split(' ')) {
      if (chunk.isEmpty) continue;
      final parts = <_Part>[];
      final pieces = chunk.split(PlacementItem.slot);
      for (var i = 0; i < pieces.length; i++) {
        if (pieces[i].isNotEmpty) {
          parts.add(_Part.word(words.length, measure(pieces[i])));
          words.add(pieces[i]);
        }
        if (i < pieces.length - 1) parts.add(_Part.slot(slots++));
      }
      units.add(parts);
    }

    final cards = [
      for (final option in item.options)
        PlacementMetrics.card(
          option,
          item.kind,
          text: text,
          scaler: scaler,
          screenWidth: screenWidth,
        ),
    ];
    return SentenceFlow._(
      units,
      // A lone space can measure nothing: what it adds between two letters.
      math.max(2, measure('a b') - measure('a') - measure('b')),
      kind: item.kind,
      scaler: scaler,
      words: words,
      slots: slots,
      cardWidths: [for (final c in cards) c.width],
      slotHeight: cards.map((c) => c.height).reduce(math.max),
      textHeight: textHeight,
      maxWidth:
          PlacementMetrics.sentenceMaxWidth(screenWidth) -
          PlacementMetrics.sentencePadding.horizontal,
      under: under,
    );
  }

  /// An empty slot's width.
  static const rest = 64.0;

  /// More room beside a slot than a space gives, so two cards side by side
  /// don't touch.
  static const beside = 4.0;

  /// Between a slot and the punctuation written straight after it.
  static const glue = 1.0;

  final PlacementKind kind;
  final TextScaler scaler;
  final List<List<_Part>> _units;
  final double _space;

  /// The sentence's words, in order (punctuation with them).
  final List<String> words;
  final int slots;

  /// The item's cards' widths, as authored (unscaled).
  final List<double> cardWidths;

  /// A line with a slot is this tall (a card's height); one without, as tall
  /// as its text.
  final double slotHeight;
  final double textHeight;

  /// The widest a line may get.
  final double maxWidth;

  /// Room kept under each line, for what a rule's sign draws there once the
  /// sentence is answered (a grammar card's exercises, 2026-12-21); under the
  /// last one less, the paper's own edge being there.
  final double under;
  static const _underLast = 6.0;

  /// A gap item's lines: the unit each starts with.
  List<int>? _breaks;

  /// The largest the paper gets, whatever goes into the slots.
  late final Size reserve;

  /// The sentence with [fills] in its slots: a card's width each, null for
  /// an empty one.
  SentenceLayout layout(List<double?> fills) {
    assert(fills.length == slots);
    return _place([for (final f in fills) f ?? rest]);
  }

  double _width(_Part part, List<double> fills) =>
      part.slot == null ? part.width : fills[part.slot!];

  double _unitWidth(List<_Part> unit, List<double> fills) {
    var width = 0.0;
    for (final (i, part) in unit.indexed) {
      if (i > 0) width += glue;
      width += _width(part, fills);
    }
    return width;
  }

  double _gap(List<_Part> a, List<_Part> b) =>
      _space +
      (a.any((p) => p.slot != null) || b.any((p) => p.slot != null)
          ? beside
          : 0);

  /// The lines of the sentence with [fills]: the unit each starts with.
  List<int> _wrap(List<double> fills) {
    final starts = <int>[0];
    var width = 0.0;
    for (var i = 0; i < _units.length; i++) {
      final w = _unitWidth(_units[i], fills);
      if (i == starts.last) {
        width = w;
        continue;
      }
      final next = width + _gap(_units[i - 1], _units[i]) + w;
      if (next > maxWidth + 0.01) {
        starts.add(i);
        width = w;
      } else {
        width = next;
      }
    }
    return starts;
  }

  SentenceLayout _place(List<double> fills) {
    final starts = _breaks ?? _wrap(fills);
    final pad = PlacementMetrics.sentencePadding;
    final lineWidths = <double>[];
    final lineHeights = <double>[];
    for (var l = 0; l < starts.length; l++) {
      final end = l + 1 < starts.length ? starts[l + 1] : _units.length;
      var width = 0.0;
      var slotted = false;
      for (var i = starts[l]; i < end; i++) {
        if (i > starts[l]) width += _gap(_units[i - 1], _units[i]);
        width += _unitWidth(_units[i], fills);
        slotted = slotted || _units[i].any((p) => p.slot != null);
      }
      lineWidths.add(width);
      lineHeights.add(slotted ? math.max(slotHeight, textHeight) : textHeight);
    }
    final inner = lineWidths.reduce(math.max);
    final wordRects = List<Rect>.filled(words.length, Rect.zero);
    final slotRects = List<Rect>.filled(slots, Rect.zero);
    final lineOf = List<int>.filled(_units.length, 0);
    var top = pad.top;
    for (var l = 0; l < starts.length; l++) {
      final end = l + 1 < starts.length ? starts[l + 1] : _units.length;
      final height = lineHeights[l];
      var left = pad.left + (inner - lineWidths[l]) / 2;
      for (var i = starts[l]; i < end; i++) {
        lineOf[i] = l;
        if (i > starts[l]) left += _gap(_units[i - 1], _units[i]);
        for (final (n, part) in _units[i].indexed) {
          if (n > 0) left += glue;
          final width = _width(part, fills);
          if (part.slot case final slot?) {
            slotRects[slot] = Rect.fromLTWH(
              left,
              top + (height - slotHeight) / 2,
              width,
              slotHeight,
            );
          } else {
            wordRects[part.word!] = Rect.fromLTWH(
              left,
              top + (height - textHeight) / 2,
              width,
              textHeight,
            );
          }
          left += width;
        }
      }
      top += height;
      top += l + 1 < starts.length ? under : math.max(0, under - _underLast);
    }
    return SentenceLayout(
      size: Size(
        (inner + pad.horizontal).ceilToDouble(),
        (top + pad.bottom).ceilToDouble(),
      ),
      words: wordRects,
      slots: slotRects,
      lineOf: lineOf,
    );
  }

  /// The sentence's letters as they stand in [laid], from its first to its
  /// last: its own words, and in its slots the cards with [fills] on them.
  List<FlowRun> runs(SentenceLayout laid, List<String> fills) => [
    for (final (i, unit) in _units.indexed)
      for (final (n, part) in unit.indexed)
        if (part.slot case final slot?)
          FlowRun(
            fills[slot],
            laid.slots[slot],
            line: laid.lineOf[i],
            glued: n > 0,
            card: true,
          )
        else
          FlowRun(
            words[part.word!],
            laid.words[part.word!],
            line: laid.lineOf[i],
            glued: n > 0,
          ),
  ];

  /// Every filling a build item can be in: its tiles go into the slots from
  /// the first on, in any order.
  Iterable<List<double>> _reachable() sync* {
    final placed = <double>[];
    final used = List<bool>.filled(cardWidths.length, false);
    Iterable<List<double>> go() sync* {
      yield [...placed, for (var i = placed.length; i < slots; i++) rest];
      if (placed.length == slots) return;
      for (var i = 0; i < cardWidths.length; i++) {
        if (used[i]) continue;
        used[i] = true;
        placed.add(cardWidths[i]);
        yield* go();
        placed.removeLast();
        used[i] = false;
      }
    }

    yield* go();
  }
}

/// Where a sentence's pieces are, from its paper's top left corner.
class SentenceLayout {
  const SentenceLayout({
    required this.size,
    required this.words,
    required this.slots,
    required this.lineOf,
  });

  /// The paper, its padding included.
  final Size size;

  /// One per word of [SentenceFlow.words].
  final List<Rect> words;

  /// One per slot: a card's place (its box, [SentenceFlow.slotHeight] tall).
  final List<Rect> slots;

  /// The line each unit is on.
  final List<int> lineOf;
}

/// Letters of a sentence where they stand: a word of its own, or a [card] in
/// one of its slots.
class FlowRun {
  const FlowRun(
    this.text,
    this.rect, {
    required this.line,
    required this.glued,
    this.card = false,
  });

  final String text;
  final Rect rect;
  final int line;

  /// Written straight after the run before it, without a space.
  final bool glued;
  final bool card;
}

class _Part {
  const _Part.word(int this.word, this.width) : slot = null;
  const _Part.slot(int this.slot) : word = null, width = 0;

  final int? word;
  final int? slot;
  final double width;
}
