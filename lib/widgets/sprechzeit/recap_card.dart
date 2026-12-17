import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../course/allowance.dart';
import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../continue_button.dart';
import '../notebook/notebook_parts.dart';
import '../spoken_language.dart';

/// After a unit's Sprechzeit, on the tutor page (the course, phase 3): what
/// worked ("Das hat geklappt: Ich hätte gern …", the unit's phrases the
/// learner used, each with a fine check), the conversation's recap once the
/// review has written it, and the way back to Themen. Never a score, never
/// what didn't work: a learner who used none of the phrases hears that it
/// was good practice. The tutor page avoids du and Sie.
class RecapCard extends StatelessWidget {
  const RecapCard({
    super.key,
    required this.title,
    required this.record,
    required this.help,
    required this.onDone,
    required this.onClose,
  });

  /// The unit's title ("Beim Bäcker").
  final String title;

  /// How the call went, once the backend has said; null while it hasn't.
  final CallRecord? record;

  /// English help lines (A0–A1).
  final bool help;

  /// "Weiter": back to Themen, at the unit.
  final VoidCallback onDone;

  /// Stays on the tutor page.
  final VoidCallback onClose;

  static const worked = 'Das hat geklappt:';
  static const workedEn = 'That worked:';
  static const practised = 'Gut geübt!';
  static const practisedEn = 'Good practice!';
  static const back = 'Zurück zu Themen';

  @override
  Widget build(BuildContext context) {
    final used = record?.mission?.used ?? const <String>[];
    final recap = record?.recapDe;
    return Semantics(
      container: true,
      explicitChildNodes: true,
      child: Material(
        type: MaterialType.transparency,
        child: Container(
          decoration: ShapeDecoration(
            color: context.colors.surface.withValues(alpha: 0.94),
            shape: RoundedRectangleBorder(
              borderRadius: const BorderRadius.all(Radii.lg),
              side: BorderSide(
                color: context.colors.outlineVariant,
                width: 0.75,
              ),
            ),
          ),
          padding: const EdgeInsets.fromLTRB(
            Space.lg,
            Space.md,
            Space.sm,
            Space.md,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: GermanText(
                      'Sprechzeit · $title',
                      style: context.text.titleMedium,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Schließen',
                    onPressed: () {
                      unawaited(HapticFeedback.selectionClick());
                      onClose();
                    },
                    icon: const Icon(Icons.close_rounded, size: 20),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.only(right: Space.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (used.isNotEmpty) ...[
                      GermanText(
                        worked,
                        style: context.text.bodyMedium?.copyWith(
                          color: context.colors.onSurfaceVariant,
                        ),
                      ),
                      if (help) const HelpLine(workedEn),
                      const SizedBox(height: Space.xs),
                      for (final phrase in used)
                        Padding(
                          padding: const EdgeInsets.only(bottom: Space.xs),
                          child: Row(
                            children: [
                              Icon(
                                Icons.check_rounded,
                                size: 18,
                                color: context.tutorColors.success,
                              ),
                              const SizedBox(width: Space.sm),
                              Expanded(
                                child: GermanText(
                                  phrase,
                                  style: context.text.bodyLarge,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ] else if (record != null) ...[
                      GermanText(practised, style: context.text.bodyLarge),
                      if (help) const HelpLine(practisedEn),
                    ],
                    if (recap != null) ...[
                      const SizedBox(height: Space.sm),
                      GermanText(
                        recap,
                        style: context.text.bodyMedium?.copyWith(
                          color: context.colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                    const SizedBox(height: Space.md),
                    Align(
                      alignment: Alignment.centerRight,
                      child: Semantics(
                        attributedLabel: german(back),
                        excludeSemantics: true,
                        button: true,
                        child: ContinueButton(text: back, onPressed: onDone),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
