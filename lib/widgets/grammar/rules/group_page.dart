import 'package:flutter/material.dart';

import '../../../grammar/case_board.dart';
import '../../../grammar/scene.dart' show LineEnd;
import '../../../theme/app_tokens.dart';
import '../../../theme/theme_context.dart';
import '../../spoken_language.dart';
import '../cases/case_board.dart';
import '../cases/who_sees_whom.dart';
import '../stage/stage_painter.dart';
import 'rule_rows.dart';

/// What the page "Fälle" has besides its rules.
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

/// A group's own page (2026-12-24): its rules under each other, each with its
/// example and what it says ([RuleRow], made by [rowOf]).
///
/// "Fälle" ([cases]) begins with the board of the cases; its rules stand under
/// the case they ask for, and at A2 "Wer sieht wen?" ends it.
class GroupPage extends StatefulWidget {
  const GroupPage({
    super.key,
    required this.rules,
    required this.rowOf,
    required this.help,
    this.cases,
  });

  final List<RuleEntry> rules;
  final Widget Function(RuleEntry rule) rowOf;
  final bool help;
  final CasesPage? cases;

  @override
  State<GroupPage> createState() => _GroupPageState();
}

class _GroupPageState extends State<GroupPage> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cases = widget.cases;
    return SingleChildScrollView(
      controller: _scroll,
      padding: EdgeInsets.fromLTRB(
        Space.lg,
        Space.xs,
        Space.lg,
        Space.lg + MediaQuery.paddingOf(context).bottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: Space.sm,
        children: [
          if (cases == null)
            for (final rule in widget.rules) widget.rowOf(rule)
          else ...[
            CaseBoard(
              help: widget.help,
              shows: cases.shows,
              onShown: cases.onShown,
            ),
            for (final column in [...CaseColumn.values, null])
              ..._under(column),
            if (cases.who)
              LayoutBuilder(
                builder: (context, constraints) => WhoSeesWhomView(
                  layout: WhoLayout.of(
                    width: constraints.maxWidth,
                    text: context.text,
                    scaler: MediaQuery.textScalerOf(context),
                    help: widget.help,
                  ),
                  help: widget.help,
                ),
              ),
          ],
        ],
      ),
    );
  }

  /// The rules that ask for [column], under its name (null: those the board
  /// doesn't know, by themselves).
  List<Widget> _under(CaseColumn? column) {
    final its = [
      for (final rule in widget.rules)
        if (CaseColumn.of(rule.card.key) == column) rule,
    ];
    return [
      if (its.isNotEmpty && column != null) _CaseHead(column),
      for (final rule in its) widget.rowOf(rule),
    ];
  }
}

/// "Akkusativ" with a small line that ends in an arrow, "Dativ" with one that
/// ends in a point: the sign it has in every sentence.
class _CaseHead extends StatelessWidget {
  const _CaseHead(this.column);

  final CaseColumn column;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    attributedLabel: german(column.de),
    excludeSemantics: true,
    child: Padding(
      padding: const EdgeInsets.only(top: Space.sm),
      child: Row(
        children: [
          Flexible(
            child: Text(
              column.de,
              style: context.text.labelMedium?.copyWith(
                color: context.colors.onSurfaceVariant,
              ),
            ),
          ),
          if (column.end != LineEnd.none) ...[
            const SizedBox(width: Space.sm),
            CustomPaint(
              size: const Size(22, 12),
              painter: _SignPainter(column.end, context.colors.primary),
            ),
          ],
        ],
      ),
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
