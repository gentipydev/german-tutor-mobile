import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../grammar/case_board.dart';
import '../cases/case_board_layout.dart';
import '../cases/who_sees_whom.dart';
import 'rules_layout.dart';

/// What the group "Fälle" shows once it is open (2026-12-24), from its top
/// left corner: the board of the cases; under it the rules, each under the
/// case it asks for, side by side; across both, those that ask for either;
/// and at A2 "Wer sieht wen?".
@immutable
class CasesLayout {
  const CasesLayout._({
    required this.board,
    required this.heads,
    required this.tiles,
    required this.who,
    required this.whoAt,
    required this.size,
  });

  factory CasesLayout.of(
    List<RuleEntry> rules, {
    required double width,
    required TextTheme text,
    required TextScaler scaler,
    required bool help,
    required bool who,
  }) {
    const gap = TilesLayout.gap;
    final board = CaseBoardLayout.of(
      width: width,
      text: text,
      scaler: scaler,
      help: help,
    );
    final by = <CaseColumn?, List<int>>{};
    for (final (i, rule) in rules.indexed) {
      (by[CaseColumn.of(rule.card.key)] ??= []).add(i);
    }
    final boxes = List.filled(rules.length, Rect.zero);
    final tiles = List<RuleTileLayout?>.filled(rules.length, null);
    final heads = <({CaseColumn column, Rect box})>[];
    var top = board.size.height + gap;

    RuleTileLayout lay(int i, double width) =>
        RuleTileLayout.of(rules[i], width: width, text: text, scaler: scaler);
    final style = headStyle(text);
    Size headOf(CaseColumn column) {
      final painter = TextPainter(
        text: TextSpan(text: column.de, style: style),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
      )..layout(maxWidth: width);
      final size = painter.size;
      painter.dispose();
      return Size(size.width + 8 + signWidth, size.height + 4);
    }

    // Side by side, a column for each case.
    final sides = [
      for (final column in const [CaseColumn.accusative, CaseColumn.dative])
        if (by[column] case final its?) (column, its),
    ];
    final half = (width - gap) / 2;
    final two =
        sides.length == 2 &&
        sides.every((s) => headOf(s.$1).width <= half) &&
        sides.every((s) => s.$2.every((i) => lay(i, half).fits));
    if (two) {
      final high = sides.map((s) => headOf(s.$1).height).reduce(math.max);
      for (final (n, (column, _)) in sides.indexed) {
        heads.add((
          column: column,
          box: Rect.fromLTWH(n * (half + gap), top, half, high),
        ));
      }
      top += high + 4;
      final rows = sides.map((s) => s.$2.length).reduce(math.max);
      for (var r = 0; r < rows; r++) {
        final row = [
          for (final (n, (_, its)) in sides.indexed)
            if (r < its.length) (n, its[r], lay(its[r], half)),
        ];
        final high = row.map((t) => t.$3.size.height).reduce(math.max);
        for (final (n, i, tile) in row) {
          tiles[i] = tile.high(high);
          boxes[i] = Rect.fromLTWH(n * (half + gap), top, half, high);
        }
        top += high + gap;
      }
    }

    // Across: one after the other, as in any other group.
    void across(CaseColumn? column, List<int> its) {
      if (column != null) {
        final high = headOf(column).height;
        heads.add((column: column, box: Rect.fromLTWH(0, top, width, high)));
        top += high + 4;
      }
      final own = TilesLayout.of(
        [for (final i in its) rules[i]],
        width: width,
        text: text,
        scaler: scaler,
      );
      for (final (n, i) in its.indexed) {
        tiles[i] = own.tiles[n];
        boxes[i] = own.boxes[n].translate(0, top);
      }
      top += own.size.height + gap;
    }

    if (!two) {
      for (final (column, its) in sides) {
        across(column, its);
      }
    }
    if (by[CaseColumn.both] case final its?) across(CaseColumn.both, its);
    if (by[null] case final its?) across(null, its);

    final whom = who
        ? WhoLayout.of(width: width, text: text, scaler: scaler, help: help)
        : null;
    final whoAt = Offset(0, top);
    if (whom != null) top += whom.size.height + gap;
    final size = Size(width, top - gap);
    return CasesLayout._(
      board: board,
      heads: List.unmodifiable(heads),
      tiles: TilesLayout(
        boxes: List.unmodifiable(boxes),
        tiles: List.unmodifiable([for (final tile in tiles) tile!]),
        size: size,
        columns: two ? 2 : 1,
      ),
      who: whom,
      whoAt: whoAt,
      size: size,
    );
  }

  final CaseBoardLayout board;

  /// "Akkusativ" with its arrow, "Dativ" with its point, "Akkusativ oder
  /// Dativ?".
  final List<({CaseColumn column, Rect box})> heads;

  /// The tiles, each where it stands here.
  final TilesLayout tiles;

  /// Null: not at this level.
  final WhoLayout? who;
  final Offset whoAt;
  final Size size;

  /// The small line beside a column's name.
  static const signWidth = 22.0;

  static TextStyle headStyle(TextTheme text) =>
      text.labelMedium!.copyWith(height: 1.3);
}
