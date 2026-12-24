import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

import '../../../grammar/rule_groups.dart';
import '../../../theme/app_tokens.dart';
import '../../../theme/theme_context.dart';
import '../../speech_bubble.dart';
import '../../spoken_language.dart';
import 'glimpse_line.dart';
import 'rules_layout.dart';

/// The four marks of a rule (2026-12-24), one for each way it is asked: full,
/// half strong (the way it is at now), or pale; all four in sage once it
/// sits. Thin, at a tile's lower edge. What they say is said in words on the
/// tile's label.
class RuleMarks extends StatelessWidget {
  const RuleMarks(this.standing, {super.key});

  final RuleStanding standing;

  static const gap = 4.0;

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _MarksPainter(
      standing,
      pale: context.colors.onSurface.withValues(alpha: 0.13),
      ink: context.colors.primary,
      sits: context.tutorColors.success,
    ),
  );
}

class _MarksPainter extends CustomPainter {
  const _MarksPainter(
    this.standing, {
    required this.pale,
    required this.ink,
    required this.sits,
  });

  final RuleStanding standing;
  final Color pale, ink, sits;

  @override
  void paint(Canvas canvas, Size size) {
    final width = (size.width - 3 * RuleMarks.gap) / 4;
    for (var i = 0; i < 4; i++) {
      final color = standing.sits
          ? sits
          : switch (standing.markAt(i)) {
              1 => ink,
              0.5 => ink.withValues(alpha: 0.42),
              _ => pale,
            };
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(i * (width + RuleMarks.gap), 0, width, size.height),
          Radius.circular(size.height / 2),
        ),
        Paint()..color = color,
      );
    }
  }

  @override
  bool shouldRepaint(_MarksPainter old) =>
      old.standing != standing ||
      old.pale != pale ||
      old.ink != ink ||
      old.sits != sits;
}

/// The dots of a group, one for each of its rules: pale (not met), half
/// strong (on its way), sage (it sits).
class RuleDots extends StatelessWidget {
  const RuleDots(this.rules, {super.key});

  final List<RuleStanding> rules;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size(GroupLayout.dotsWidth(rules.length), GroupLayout.dot),
    painter: _DotsPainter(
      rules,
      pale: context.colors.onSurface.withValues(alpha: 0.14),
      some: context.colors.primary.withValues(alpha: 0.55),
      sits: context.tutorColors.success,
    ),
  );
}

class _DotsPainter extends CustomPainter {
  const _DotsPainter(
    this.rules, {
    required this.pale,
    required this.some,
    required this.sits,
  });

  final List<RuleStanding> rules;
  final Color pale, some, sits;

  @override
  void paint(Canvas canvas, Size size) {
    const d = GroupLayout.dot;
    for (final (i, rule) in rules.indexed) {
      canvas.drawCircle(
        Offset(i * (d + GroupLayout.dotGap) + d / 2, size.height / 2),
        d / 2,
        Paint()
          ..color = rule.sits
              ? sits
              : rule.unmet
              ? pale
              : some,
      );
    }
  }

  @override
  bool shouldRepaint(_DotsPainter old) =>
      old.pale != pale ||
      old.some != some ||
      old.sits != sits ||
      old.rules.length != rules.length ||
      [for (final (i, r) in rules.indexed) r != old.rules[i]].contains(true);
}

/// A rule as a tile (2026-12-24): its words large, its title, its four marks.
/// A tap opens the rule.
///
/// It has the look of everything that can be tapped, with a softer edge, since
/// there are many of them. [words] false: its words are drawn by whoever
/// brings them there (they fly in from the group's line).
class RuleTile extends StatelessWidget {
  const RuleTile({
    super.key,
    required this.rule,
    required this.layout,
    required this.help,
    required this.onTap,
    this.words = true,
  });

  final RuleEntry rule;
  final RuleTileLayout layout;

  /// English for a screen reader too (A0–A1).
  final bool help;
  final VoidCallback onTap;
  final bool words;

  /// How much of the accent its edge has, and its fill.
  static const edge = 0.45, tint = 0.03;

  /// What a screen reader says of it: its title, its words, how far it is.
  static AttributedString labelOf(RuleEntry rule, {required bool help}) {
    final de = german(
      [rule.card.titleDe, ?rule.glimpse?.spoken, rule.standing.de].join(', '),
    );
    return help ? de + english(', ${rule.standing.en}') : de;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    final shape = RoundedRectangleBorder(
      borderRadius: const BorderRadius.all(
        Radius.circular(RuleTileLayout.radius),
      ),
      side: BorderSide(
        color: scheme.primary.withValues(alpha: edge),
        width: Hairline.state,
      ),
    );
    return Semantics(
      container: true,
      button: true,
      attributedLabel: labelOf(rule, help: help),
      onTap: onTap,
      excludeSemantics: true,
      child: SizedBox.fromSize(
        size: layout.size,
        child: Material(
          color: Color.alphaBlend(
            scheme.primary.withValues(alpha: tint),
            SpeechBubble.fillFor(scheme),
          ),
          shape: shape,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Stack(
              children: [
                if (layout.words case final line? when words)
                  Positioned(
                    left: layout.wordsAt.dx,
                    top: layout.wordsAt.dy,
                    child: CustomPaint(
                      size: Size(line.width, line.height),
                      painter: GlimpsePainter(line, GlimpseInk.of(context)),
                    ),
                  ),
                Positioned(
                  left: layout.titleAt.dx,
                  top: layout.titleAt.dy,
                  width: layout.titleWidth,
                  child: Text(
                    rule.card.titleDe,
                    maxLines: RuleTileLayout.titleLines,
                    overflow: TextOverflow.ellipsis,
                    style: layout.titleStyle.copyWith(color: scheme.onSurface),
                  ),
                ),
                Positioned.fromRect(
                  rect: layout.marks,
                  child: RuleMarks(rule.standing),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A rule's words where they stand.
class GlimpsePainter extends CustomPainter {
  const GlimpsePainter(this.line, this.ink);

  final GlimpseLine line;
  final GlimpseInk ink;

  @override
  void paint(Canvas canvas, Size size) {
    for (final piece in line.pieces) {
      ink.paint(canvas, line, piece, piece.at);
    }
  }

  @override
  bool shouldRepaint(GlimpsePainter old) =>
      !identical(old.line, line) || old.ink != ink;
}
