import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../grammar/rule_groups.dart';
import '../../../theme/theme_context.dart';
import '../stage/laid_text.dart';
import '../stage/stage_layout.dart';
import '../stage/stage_painter.dart' show StageColors;

/// How a rule's words are set on the page of the rules.
enum GlimpseLook {
  /// In its group's line: quiet, what lights only in the accent and bold.
  line,

  /// On its tile: large and bold, what lights on a soft mark, as in the
  /// sentence of its stage.
  tile,
}

/// A stretch of a word in one ink.
typedef GlimpseRun = ({String text, double left, double width, bool lit});

/// A word of a rule's smallest example where it stands, or what stands
/// between two of them ("…", "·").
@immutable
class GlimpsePiece {
  const GlimpsePiece({
    required this.text,
    required this.at,
    required this.width,
    required this.runs,
    this.word,
  });

  /// Null: it stands between two words.
  final GlimpseWord? word;
  final String text;

  /// From its line's top left corner.
  final Offset at;
  final double width;
  final List<GlimpseRun> runs;
}

/// A rule's words on one line, in one look and one size (2026-12-24): laid
/// out once, then drawn wherever they are, at rest or on their way.
@immutable
class GlimpseLine {
  const GlimpseLine._({
    required this.look,
    required this.plain,
    required this.bold,
    required this.pieces,
    required this.width,
  });

  /// The words of [glimpse], [size] big (before the learner's text scale).
  factory GlimpseLine.of(
    RuleGlimpse glimpse, {
    required GlimpseLook look,
    required TextTheme text,
    required TextScaler scaler,
    double? size,
  }) {
    final (plain, bold) = _measures(look, text, scaler, size);
    final pieces = <GlimpsePiece>[];
    var left = 0.0;
    void add(String word, GlimpseWord? of) {
      if (pieces.isNotEmpty) left += plain.space;
      final runs = _runs(word, of, look, plain, bold);
      final width = runs.isEmpty ? 0.0 : runs.last.left + runs.last.width;
      pieces.add(
        GlimpsePiece(
          text: word,
          word: of,
          at: Offset(left, 0),
          width: width,
          runs: runs,
        ),
      );
      left += width;
    }

    for (final (i, word) in glimpse.words.indexed) {
      if (glimpse.betweenAt(i) case final between?) add(between, null);
      add(word.text, word);
    }
    return GlimpseLine._(
      look: look,
      plain: plain,
      bold: bold,
      pieces: List.unmodifiable(pieces),
      width: left,
    );
  }

  /// A rule that has no words of its own: its [title], quietly.
  factory GlimpseLine.title(
    String title, {
    required TextTheme text,
    required TextScaler scaler,
  }) {
    final (plain, bold) = _measures(GlimpseLook.line, text, scaler, null);
    final width = plain.width(title);
    return GlimpseLine._(
      look: GlimpseLook.line,
      plain: plain,
      bold: bold,
      pieces: [
        GlimpsePiece(
          text: title,
          at: Offset.zero,
          width: width,
          runs: [(text: title, left: 0, width: width, lit: false)],
        ),
      ],
      width: width,
    );
  }

  final GlimpseLook look;

  /// What doesn't light is measured with [plain], what does with [bold]. (On
  /// a tile both are the same weight; only what stands between two words is
  /// lighter.)
  final StageMeasure plain, bold;
  final List<GlimpsePiece> pieces;
  final double width;

  double get height => bold.height;

  /// How big its letters are on the screen.
  double get size => bold.scaler.scale(bold.style.fontSize!);

  /// The size of the words in a group's line, and the largest and the
  /// smallest on a tile.
  static const lineSize = 16.0, tileSize = 21.0, tileLeast = 14.0;

  /// The words of [glimpse] on a tile [room] wide: 21 pt, smaller if they
  /// don't fit, never under 14.
  static GlimpseLine fitted(
    RuleGlimpse glimpse, {
    required double room,
    required TextTheme text,
    required TextScaler scaler,
  }) {
    GlimpseLine at(double size) => GlimpseLine.of(
      glimpse,
      look: GlimpseLook.tile,
      text: text,
      scaler: scaler,
      size: size,
    );
    var line = at(tileSize);
    if (line.width <= room + 0.01) return line;
    var size = math.max(
      tileLeast,
      (tileSize * room / line.width * 2).floorToDouble() / 2,
    );
    line = at(size);
    while (line.width > room + 0.01 && size > tileLeast) {
      size -= 0.5;
      line = at(size);
    }
    return line;
  }

  static final _kept = <(TextStyle, TextScaler), StageMeasure>{};

  static StageMeasure _measure(TextStyle style, TextScaler scaler) {
    if (_kept.length > 120) _kept.clear();
    return _kept[(style, scaler)] ??= StageMeasure(
      style: style,
      scaler: scaler,
    );
  }

  static (StageMeasure, StageMeasure) _measures(
    GlimpseLook look,
    TextTheme text,
    TextScaler scaler,
    double? size,
  ) {
    final base = switch (look) {
      GlimpseLook.line => text.bodyMedium!.copyWith(
        fontSize: size ?? lineSize,
        height: 26 / 16,
      ),
      // (The style of the sentences of the rules: the same letters stand in
      // the sentence of its stage.)
      GlimpseLook.tile => text.titleMedium!.copyWith(
        fontSize: size ?? tileSize,
        height: 1.35,
      ),
    };
    return (
      _measure(base.copyWith(fontWeight: FontWeight.w400), scaler),
      _measure(base.copyWith(fontWeight: FontWeight.w700), scaler),
    );
  }

  static List<GlimpseRun> _runs(
    String text,
    GlimpseWord? word,
    GlimpseLook look,
    StageMeasure plain,
    StageMeasure bold,
  ) {
    if (word == null) {
      return [(text: text, left: 0, width: plain.width(text), lit: false)];
    }
    final cuts = <int>{0, text.length};
    for (final range in word.lit) {
      cuts
        ..add(range.from.clamp(0, text.length))
        ..add(range.to.clamp(0, text.length));
    }
    final at = cuts.toList()..sort();
    bool litAt(int i) => word.lit.any((r) => i >= r.from && i < r.to);
    final runs = <GlimpseRun>[];
    var left = 0.0;
    for (var i = 0; i + 1 < at.length; i++) {
      final part = text.substring(at[i], at[i + 1]), lit = litAt(at[i]);
      switch (look) {
        // (Two weights in one word: each stretch as wide as it is by itself.)
        case GlimpseLook.line:
          final width = (lit ? bold : plain).width(part);
          runs.add((text: part, left: left, width: width, lit: lit));
          left += width;
        // (One weight: every letter where it stands in the whole word.)
        case GlimpseLook.tile:
          final from = bold.placeOf(text, at[i]);
          final to = bold.placeOf(text, at[i + 1]);
          runs.add((text: part, left: from, width: to - from, lit: lit));
      }
    }
    return runs;
  }

  /// The texts of this page, laid out once.
  static final texts = LaidText(most: 700);
}

/// The colours a rule's words are drawn in.
@immutable
class GlimpseInk {
  const GlimpseInk({
    required this.ink,
    required this.muted,
    required this.accent,
    required this.stage,
  });

  factory GlimpseInk.of(BuildContext context) => GlimpseInk(
    ink: context.colors.onSurface,
    muted: context.colors.onSurfaceVariant,
    accent: context.colors.primary,
    stage: StageColors.of(context),
  );

  final Color ink, muted, accent;

  /// The marks and their inks, as a rule's stage has them.
  final StageColors stage;

  @override
  bool operator ==(Object other) =>
      other is GlimpseInk &&
      other.ink == ink &&
      other.muted == muted &&
      other.accent == accent &&
      other.stage == stage;

  @override
  int get hashCode => Object.hash(ink, muted, accent, stage);

  /// A soft mark reaches this far past its letters, and its corners, as
  /// shares of the letters' size.
  static const reach = 0.075, radius = 0.25;

  /// Draws [piece] of [line] with its top left corner at [at], [scale] times
  /// as large from that corner, [opacity] of it.
  void paint(
    Canvas canvas,
    GlimpseLine line,
    GlimpsePiece piece,
    Offset at, {
    double scale = 1,
    double opacity = 1,
  }) {
    final seen = LaidText.step(opacity);
    if (seen <= 0) return;
    canvas
      ..save()
      ..translate(at.dx, at.dy);
    if (scale != 1) canvas.scale(scale);
    final word = piece.word;
    final size = line.size;
    Color faded(Color color) => color.withValues(alpha: color.a * seen);
    if (line.look == GlimpseLook.tile) {
      for (final run in piece.runs) {
        if (!run.lit) continue;
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTRB(
              run.left - reach * size,
              0,
              run.left + run.width + reach * size,
              line.height,
            ),
            Radius.circular(radius * size),
          ),
          Paint()..color = faded(stage.fillOf(word?.article)),
        );
      }
    }
    for (final run in piece.runs) {
      final measure = run.lit || (word != null && line.look == GlimpseLook.tile)
          ? line.bold
          : line.plain;
      final color = switch (line.look) {
        GlimpseLook.tile =>
          word == null ? muted : (run.lit ? stage.inkOf(word.article) : ink),
        GlimpseLook.line =>
          run.lit ? (word?.article == null ? accent : ink) : muted,
      };
      GlimpseLine.texts
          .of(
            run.text,
            measure.style.copyWith(color: faded(color)),
            measure.scaler,
          )
          .paint(canvas, Offset(run.left, 0));
      // (In the line an article's colour is a stroke under the word: the
      // word itself says which it is.)
      if (run.lit && line.look == GlimpseLook.line && word?.article != null) {
        final under = line.bold.baseline + 0.2 * size;
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(run.left, under, run.width, 0.16 * size),
            Radius.circular(0.08 * size),
          ),
          Paint()..color = faded(stage.edgeOf(word!.article)),
        );
      }
    }
    canvas.restore();
  }
}
