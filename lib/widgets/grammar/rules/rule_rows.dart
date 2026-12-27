import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

import '../../../grammar/grammar.dart';
import '../../../grammar/rule_groups.dart';
import '../../../grammar/rule_history.dart';
import '../../../theme/app_tokens.dart';
import '../../../theme/theme_context.dart';
import '../../notebook/notebook_parts.dart';
import '../../spoken_language.dart';
import '../practice_ring.dart';
import 'example_line.dart';

/// A rule on the pages of the rules: its card, its example (null: it has no
/// scene to read one from), how far the learner has come with it, and what
/// they have done of it.
typedef RuleEntry = ({
  GrammarCard card,
  RuleExample? example,
  RuleStanding standing,
  RuleHistory history,
});

/// What a row says under the rest, in the accent, where the rule came up in
/// the learner's own conversations.
abstract final class CameUp {
  static const de = 'Kam in deinen Gesprächen vor';
  static const en = 'Came up in your conversations';
}

/// A group of rules in the list of Grammatik: its name, what is inside in a
/// few words, whether the learner has been there and what they did
/// ([RuleHistory], since 2026-12-25), and a fine ring of how far its rules are
/// together. The rules themselves stand on the group's own page, a tap away.
///
/// It says neither how many rules there are nor which comes next (the user's
/// word, 2026-12-25): what counts here is what was done.
class GroupRow extends StatelessWidget {
  const GroupRow({
    super.key,
    required this.group,
    required this.rules,
    required this.help,
    required this.onTap,
    this.cameUp = false,
    this.now,
  });

  final RuleGroup group;
  final List<RuleEntry> rules;

  /// English under the German (A0–A1).
  final bool help;
  final VoidCallback onTap;

  /// Something of it came up in the learner's own conversations.
  final bool cameUp;

  /// Today, for "gestern"; the clock's when null.
  final DateTime? now;

  Iterable<(String, String)> get _names =>
      rules.map((r) => (r.card.key, r.card.titleDe));

  /// What is inside, as it stands on the row.
  String get inside =>
      help ? group.insideEn(_names) : RuleGroup.insideDe(_names);

  /// What the learner has done of its rules together.
  RuleHistory get history =>
      RuleHistory.together(rules.map((rule) => rule.history));

  /// What a screen reader says of it: how many of its rules sit, too.
  AttributedString get label {
    final sit = rules.where((r) => r.standing.sits).length;
    final came = cameUp ? ', ${CameUp.de}' : '';
    final sits = '$sit von ${rules.length} sitzen';
    return help
        ? german('${group.de}, $sits$came') +
              english(
                ', $inside, $sit of ${rules.length} mastered, '
                '${history.en(now: now)}',
              )
        : german('${group.de}, $inside, $sits, ${history.de(now: now)}$came');
  }

  @override
  Widget build(BuildContext context) => _Row(
    label: label,
    onTap: onTap,
    share: RuleStanding.shareOf(rules.map((r) => r.standing)),
    help: help,
    history: history,
    cameUp: cameUp,
    now: now,
    children: [
      _Title(group.de),
      const SizedBox(height: 2),
      if (help)
        HelpLine(inside)
      else
        GermanText(
          inside,
          style: context.text.bodySmall?.copyWith(
            color: context.colors.onSurfaceVariant,
          ),
        ),
    ],
  );
}

/// A rule on its group's page (2026-12-24): its name, its example, what it
/// says in a line or two (in English at A0 and A1), what the learner has done
/// of it, and a fine ring of how far it is. A tap opens it.
class RuleRow extends StatelessWidget {
  const RuleRow({
    super.key,
    required this.rule,
    required this.help,
    required this.onTap,
    this.exampleKey,
    this.away = false,
    this.cameUp = false,
    this.now,
  });

  final RuleEntry rule;
  final bool help;
  final VoidCallback onTap;

  /// The key of its [ExampleView], by which the page finds the words.
  final GlobalKey? exampleKey;

  /// Its words are on their way to its stage, or back.
  final bool away;

  /// It came up in the learner's own conversations.
  final bool cameUp;

  /// Today, for "gestern"; the clock's when null.
  final DateTime? now;

  /// What a screen reader says of it: its title, its example, how far it is
  /// and what was done of it.
  AttributedString get label {
    final (:card, :example, :standing, :history) = rule;
    // (Both say it where nothing was done.)
    final far = !standing.unmet;
    final de = german(
      [
        card.titleDe,
        example?.text ?? card.examples.first.de,
        if (far) standing.de,
        if (!help) history.de(now: now),
        if (cameUp) CameUp.de,
      ].join(', '),
    );
    return help
        ? de +
              english(
                ['', if (far) standing.en, history.en(now: now)].join(', '),
              )
        : de;
  }

  @override
  Widget build(BuildContext context) {
    final text = context.text, muted = context.colors.onSurfaceVariant;
    final card = rule.card;
    return _Row(
      label: label,
      onTap: onTap,
      share: rule.standing.share,
      help: help,
      history: rule.history,
      cameUp: cameUp,
      now: now,
      children: [
        _Title(card.titleDe),
        const SizedBox(height: 2),
        switch (rule.example) {
          final example? => LayoutBuilder(
            builder: (context, constraints) => ExampleView(
              ExampleLine.of(
                example,
                room: constraints.maxWidth,
                text: text,
                scaler: MediaQuery.textScalerOf(context),
              ),
              key: exampleKey,
              shown: !away,
            ),
          ),
          null => GermanText(
            card.examples.first.de,
            style: ExampleLine.styleOf(text).copyWith(color: muted),
          ),
        },
        const SizedBox(height: 6),
        Text(
          help ? card.ruleEn : card.ruleDe,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: text.bodySmall?.copyWith(color: muted),
        ),
      ],
    );
  }
}

class _Title extends StatelessWidget {
  const _Title(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => GermanText(
    text,
    style: context.text.titleMedium?.copyWith(color: context.colors.onSurface),
  );
}

/// What both rows are: a quiet surface with words at the left, the ring at the
/// right, and under the words what the learner has done: in the text's own ink
/// where they have been, in the quiet one where they haven't. (In one
/// language, as a rule's explanation: English at A0 and A1.)
class _Row extends StatelessWidget {
  const _Row({
    required this.label,
    required this.onTap,
    required this.share,
    required this.help,
    required this.history,
    required this.cameUp,
    required this.now,
    required this.children,
  });

  final AttributedString label;
  final VoidCallback onTap;
  final double share;
  final bool help;
  final RuleHistory history;
  final bool cameUp;
  final DateTime? now;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    button: true,
    attributedLabel: label,
    onTap: onTap,
    excludeSemantics: true,
    child: NotebookCard(
      onTap: onTap,
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ...children,
                const SizedBox(height: 6),
                Text(
                  help ? history.en(now: now) : history.de(now: now),
                  style: context.text.bodySmall?.copyWith(
                    color: history.met
                        ? context.colors.onSurface
                        : context.colors.onSurfaceVariant,
                  ),
                ),
                if (cameUp) ...[
                  const SizedBox(height: Space.xs),
                  GermanText(
                    CameUp.de,
                    style: context.text.labelMedium?.copyWith(
                      color: context.colors.primary,
                    ),
                  ),
                  if (help) const HelpLine(CameUp.en),
                ],
              ],
            ),
          ),
          const SizedBox(width: Space.md),
          PracticeRing(share: share),
        ],
      ),
    ),
  );
}
