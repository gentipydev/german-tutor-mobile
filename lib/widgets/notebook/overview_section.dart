import 'package:flutter/material.dart';

import '../../notebook/german_dates.dart';
import '../../notebook/notebook_models.dart';
import '../../notebook/notebook_store.dart';
import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../../tutors/tutor.dart';
import '../../tutors/tutor_texts.dart';
import '../../tutors/tutors.dart';
import '../spoken_language.dart';
import 'notebook_parts.dart';

/// Überblick (NOTEBOOK_HANDOFF.md §1.3): the last conversation's recap, a
/// few numbers, what was just mastered, and what's next.
class OverviewSection extends StatelessWidget {
  const OverviewSection({
    super.key,
    required this.tutor,
    required this.store,
    required this.actions,
    this.now,
  });

  /// Who teaches now.
  final Tutor tutor;
  final NotebookStore store;
  final NotebookActions actions;

  /// Today, for "gestern"; the clock's when null.
  final DateTime? now;

  /// As Nico's notebook puts it ([TutorTexts] for every tutor's).
  static final firstRun = Tutors.nico.notesHere;
  static final talk = Tutors.nico.talk;
  static final writing = Tutors.nico.stillWriting;

  @override
  Widget build(BuildContext context) {
    final part = store.overview;
    final overview = part.data;
    if (overview == null) {
      return part.error != null
          ? NotebookErrorLine(onRetry: store.retry)
          : const NotebookPlaceholders();
    }
    final help = overview.help;
    if (overview.isEmpty) {
      return NotebookEmpty(
        tutor.notesHere,
        help: help ? tutor.notesHereEn : null,
        action: FilledButton.tonal(
          onPressed: actions.talk,
          child: Semantics(
            attributedLabel: german(tutor.talk),
            excludeSemantics: true,
            child: Text(tutor.talk),
          ),
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.lg),
      children: [
        if (part.error != null)
          NotebookErrorLine(onRetry: store.retry, help: help, quiet: true),
        if (overview.latest case final latest?)
          _RecapCard(latest: latest, help: help, now: now),
        const SizedBox(height: Space.sm),
        _Numbers(stats: overview.stats, help: help),
        for (final done in overview.justMastered) ...[
          const SizedBox(height: Space.sm),
          _Mastered(label: done.labelDe, help: help),
        ],
        if (overview.upNext case final next?) ...[
          const SizedBox(height: Space.sm),
          _UpNext(
            next: next,
            help: help,
            onTap: () => actions.practise(next.key),
          ),
        ],
      ],
    );
  }
}

class _RecapCard extends StatelessWidget {
  const _RecapCard({required this.latest, required this.help, this.now});

  final LatestConversation latest;
  final bool help;
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final day = germanDay(latest.startedAt, now: now);
    final recap = latest.recapDe;
    final tutor = Tutors.whoTaught(latest.tutor);
    final Widget body = switch (latest.status) {
      ReviewStatus.reviewing => Column(
        key: const ValueKey('writing'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GermanText(
            tutor.stillWriting,
            style: context.text.bodyMedium?.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
          if (help) HelpLine(tutor.stillWritingEn),
        ],
      ),
      _ when recap != null => Column(
        key: ValueKey(recap),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GermanText(recap, style: context.text.bodyMedium),
          if (help && latest.recapEn != null) ...[
            const SizedBox(height: Space.xs),
            HelpLine(latest.recapEn!),
          ],
        ],
      ),
      _ => GermanText(
        lengthOf(latest.minutes, written: latest.written).de,
        key: const ValueKey('minutes'),
        style: context.text.bodyMedium?.copyWith(
          color: context.colors.onSurfaceVariant,
        ),
      ),
    };
    return NotebookCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GermanText(
            'Letztes Gespräch · $day',
            style: context.text.labelMedium?.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
          if (help)
            HelpLine(
              'Last conversation · ${englishDay(latest.startedAt, now: now)}',
            ),
          const SizedBox(height: Space.xs),
          // The recap fades in when the review is done.
          AnimatedSwitcher(
            duration: context.motion(AppMotion.standard),
            layoutBuilder: (current, previous) => Stack(
              alignment: Alignment.topLeft,
              children: [...previous, ?current],
            ),
            child: body,
          ),
        ],
      ),
    );
  }
}

/// Four small tiles: two to a row when the text is large.
class _Numbers extends StatelessWidget {
  const _Numbers({required this.stats, required this.help});

  final NotebookStats stats;
  final bool help;

  @override
  Widget build(BuildContext context) {
    final tiles = [
      (stats.conversations, 'Gespräche', 'Conversations'),
      (stats.minutes, 'Minuten', 'Minutes'),
      (stats.words, 'Wörter', 'Words'),
      (stats.mastered, 'Geschafft', 'Mastered'),
    ];
    final scale = MediaQuery.textScalerOf(context).scale(1);
    return LayoutBuilder(
      builder: (context, constraints) {
        final perRow = constraints.maxWidth / 4 >= 76 * scale ? 4 : 2;
        final width = (constraints.maxWidth - Space.sm * (perRow - 1)) / perRow;
        return Wrap(
          spacing: Space.sm,
          runSpacing: Space.sm,
          children: [
            for (final (value, label, en) in tiles)
              SizedBox(
                width: width,
                child: NotebookCard(
                  padding: const EdgeInsets.symmetric(
                    horizontal: Space.sm,
                    vertical: Space.sm,
                  ),
                  child: Column(
                    children: [
                      Text('$value', style: context.text.titleMedium),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: GermanText(
                          label,
                          style: context.text.bodySmall?.copyWith(
                            color: context.colors.onSurfaceVariant,
                          ),
                        ),
                      ),
                      if (help)
                        FittedBox(fit: BoxFit.scaleDown, child: HelpLine(en)),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _Mastered extends StatelessWidget {
  const _Mastered({required this.label, required this.help});

  final String label;
  final bool help;

  @override
  Widget build(BuildContext context) {
    final c = context.tutorColors;
    return NotebookCard(
      color: c.successContainer,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GermanText(
            'Geschafft: $label',
            style: context.text.titleMedium?.copyWith(
              color: c.onSuccessContainer,
            ),
          ),
          if (help)
            Semantics(
              attributedLabel: english('Mastered: $label'),
              excludeSemantics: true,
              child: Text(
                'Mastered: $label',
                style: context.text.bodySmall?.copyWith(
                  color: c.onSuccessContainer,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _UpNext extends StatelessWidget {
  const _UpNext({required this.next, required this.help, required this.onTap});

  final PatternRef next;
  final bool help;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return NotebookCard(
      onTap: onTap,
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                GermanText(
                  'Als Nächstes',
                  style: context.text.labelMedium?.copyWith(
                    color: context.colors.onSurfaceVariant,
                  ),
                ),
                if (help) const HelpLine('Up next'),
                GermanText(next.labelDe, style: context.text.titleMedium),
              ],
            ),
          ),
          Icon(
            Icons.chevron_right_rounded,
            color: context.colors.onSurfaceVariant,
          ),
        ],
      ),
    );
  }
}
