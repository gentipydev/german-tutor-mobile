import 'package:flutter/widgets.dart';

import '../theme/app_tokens.dart';

/// Cards loose in two columns, the right one lower, never a rigid grid; in
/// one column ([oneColumn], large text) every other card a little in. The
/// topics' cards and the menu's.
class LooseColumns extends StatelessWidget {
  const LooseColumns({
    super.key,
    required this.count,
    required this.itemBuilder,
    this.oneColumn = false,
  });

  final int count;
  final Widget Function(BuildContext context, int index) itemBuilder;
  final bool oneColumn;

  /// How much lower the right column starts.
  static const drop = Space.xxl;

  /// Between the two columns.
  static const gap = Space.sm + 4;

  /// Whether the learner's text is large enough for one column.
  static bool oneColumnFor(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(16) > 16 * 1.3;

  @override
  Widget build(BuildContext context) {
    Widget item(int i) => Padding(
      padding: EdgeInsets.only(
        bottom: Space.md,
        left: oneColumn && i.isOdd ? Space.lg : 0,
        right: oneColumn && i.isEven ? Space.lg : 0,
      ),
      child: itemBuilder(context, i),
    );

    if (oneColumn) {
      return Column(children: [for (var i = 0; i < count; i++) item(i)]);
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(children: [for (var i = 0; i < count; i += 2) item(i)]),
        ),
        const SizedBox(width: gap),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: drop),
            child: Column(
              children: [for (var i = 1; i < count; i += 2) item(i)],
            ),
          ),
        ),
      ],
    );
  }
}
