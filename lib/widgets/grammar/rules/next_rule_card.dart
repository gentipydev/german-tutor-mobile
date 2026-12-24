import 'package:flutter/material.dart';

import '../../../grammar/grammar.dart';
import '../../../theme/app_tokens.dart';
import '../../../theme/theme_context.dart';
import '../../continue_button.dart';
import '../../notebook/notebook_parts.dart';
import '../../speech_bubble.dart';
import 'scene_player.dart';

/// The next rule, on a card of its own at the top of the page of the rules
/// (2026-12-24): it plays its scene once and rests on its last state; a tap
/// plays it again. Under it the rule's title and "Üben", which starts a round
/// at once.
class NextRuleCard extends StatefulWidget {
  const NextRuleCard({
    super.key,
    required this.card,
    required this.help,
    required this.onPractise,
    this.anchor,
  });

  final GrammarCard card;

  /// English under the German (A0–A1).
  final bool help;
  final VoidCallback onPractise;

  /// By which the page finds where the card is.
  final GlobalKey? anchor;

  static const upNext = 'Als Nächstes';
  static const upNextEn = 'Next';
  static const practise = 'Üben';
  static const radius = 20.0;

  @override
  State<NextRuleCard> createState() => _NextRuleCardState();
}

class _NextRuleCardState extends State<NextRuleCard> {
  final _player = ScenePlayerController();

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors, card = widget.card;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      // (A screen reader has the sentence it rests on.)
      excludeFromSemantics: true,
      onTap: _player.again,
      child: DecoratedBox(
        key: widget.anchor,
        decoration: BoxDecoration(
          color: SpeechBubble.fillFor(scheme),
          borderRadius: const BorderRadius.all(
            Radius.circular(NextRuleCard.radius),
          ),
          boxShadow: SpeechBubble.shadowsFor(scheme),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              GermanText(
                NextRuleCard.upNext,
                style: context.text.labelMedium?.copyWith(
                  color: scheme.primary,
                ),
              ),
              if (widget.help) const HelpLine(NextRuleCard.upNextEn),
              const SizedBox(height: 10),
              switch (card.scene) {
                final scene? => ScenePlayer(
                  key: ValueKey('scene-${card.key}'),
                  scene: scene,
                  rule: card.key,
                  controller: _player,
                ),
                null => GermanText(
                  card.examples.first.de,
                  style: context.text.titleMedium?.copyWith(
                    color: scheme.onSurface,
                  ),
                ),
              },
              const SizedBox(height: 14),
              _Foot(
                title: card.titleDe,
                button: ContinueButton(
                  onPressed: widget.onPractise,
                  text: NextRuleCard.practise,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The rule's title with "Üben" at its right; where no word of the title has
/// room beside the button (large text on a small phone), the button under it.
class _Foot extends StatelessWidget {
  const _Foot({required this.title, required this.button});

  final String title;
  final Widget button;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final style = context.text.labelLarge!.copyWith(
        color: context.colors.onSurface,
        height: 1.3,
      );
      final scaler = MediaQuery.textScalerOf(context);
      double wide(String words, {bool least = false}) {
        final painter = TextPainter(
          text: TextSpan(text: words, style: style),
          textDirection: TextDirection.ltr,
          textScaler: scaler,
        )..layout();
        final width = least ? painter.minIntrinsicWidth : painter.width;
        painter.dispose();
        return width;
      }

      // (The button: its word, its arrow, and its own padding.)
      final beside =
          constraints.maxWidth -
          12 -
          (wide(NextRuleCard.practise) + Space.sm + 20 + 2 * Space.lg);
      final words = GermanText(title, style: style);
      return wide(title, least: true) <= beside
          ? Row(
              children: [
                Expanded(child: words),
                const SizedBox(width: 12),
                button,
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: Space.sm,
              children: [
                words,
                Align(alignment: Alignment.centerRight, child: button),
              ],
            );
    },
  );
}
