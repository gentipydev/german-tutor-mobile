import 'package:flutter/material.dart';

import '../../../grammar/case_board.dart';
import '../../../grammar/scene.dart' show LineEnd;
import '../../../theme/theme_context.dart';
import '../../spoken_language.dart';
import '../cases/case_board.dart';
import '../cases/who_sees_whom.dart';
import '../stage/stage_painter.dart';
import 'cases_layout.dart';

/// What the page of the rules says of the board in its group "Fälle".
@immutable
class CasesPage {
  const CasesPage({
    required this.who,
    required this.shows,
    required this.onShown,
  });

  /// "Wer sieht wen?" stands under the rules (A2).
  final bool who;

  /// The board hasn't shown its idea yet in this visit; and it has begun to.
  final bool shows;
  final VoidCallback onShown;
}

/// The group "Fälle", open ([CasesLayout]): the board of the cases, under it
/// the rules by the case they ask for, and at A2 "Wer sieht wen?".
class CasesView extends StatelessWidget {
  const CasesView({
    super.key,
    required this.layout,
    required this.help,
    required this.shows,
    required this.onShown,
    required this.tiles,
  });

  final CasesLayout layout;
  final bool help, shows;
  final VoidCallback onShown;

  /// The rules' tiles, each where [layout] has it.
  final Widget tiles;

  @override
  Widget build(BuildContext context) => SizedBox.fromSize(
    size: layout.size,
    child: Stack(
      children: [
        tiles,
        Positioned(
          left: 0,
          top: 0,
          width: layout.board.size.width,
          height: layout.board.size.height,
          child: CaseBoard(help: help, shows: shows, onShown: onShown),
        ),
        for (final (:column, :box) in layout.heads)
          Positioned.fromRect(rect: box, child: _Head(column)),
        if (layout.who case final who?)
          Positioned(
            left: layout.whoAt.dx,
            top: layout.whoAt.dy,
            child: WhoSeesWhomView(layout: who, help: help),
          ),
      ],
    ),
  );
}

/// "Akkusativ" with a small line that ends in an arrow, "Dativ" with one that
/// ends in a point: the sign it has in every sentence.
class _Head extends StatelessWidget {
  const _Head(this.column);

  final CaseColumn column;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    attributedLabel: german(column.de),
    excludeSemantics: true,
    child: Row(
      children: [
        Flexible(
          child: Text(
            column.de,
            style: CasesLayout.headStyle(context.text)
                .copyWith(color: context.colors.onSurface),
          ),
        ),
        if (column.end != LineEnd.none) ...[
          const SizedBox(width: 8),
          CustomPaint(
            size: const Size(CasesLayout.signWidth, 12),
            painter: _SignPainter(column.end, context.colors.primary),
          ),
        ],
      ],
    ),
  );
}

class _SignPainter extends CustomPainter {
  const _SignPainter(this.end, this.color);

  final LineEnd end;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) => StagePainter.paintLine(canvas, (
    path: Path()
      ..moveTo(1, size.height / 2)
      ..lineTo(size.width - 4, size.height / 2),
    drawn: 1,
    opacity: 1,
    end: end,
    back: false,
  ), color);

  @override
  bool shouldRepaint(_SignPainter old) => old.end != end || old.color != color;
}
