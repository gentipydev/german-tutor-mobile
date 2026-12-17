import 'package:flutter/material.dart';

import '../../notebook/notebook_models.dart';
import '../../notebook/notebook_store.dart';
import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../../tutors/tutor.dart';
import '../../tutors/tutor_texts.dart';
import '../spoken_language.dart';
import 'notebook_parts.dart';

/// Üben (NOTEBOOK_HANDOFF.md §1.5): the patterns that keep coming up, as
/// gentle cards in three groups, each hidden when empty. Never red, never
/// struck through: what was said in plain text, the correct form on the
/// correction colour.
class PracticeSection extends StatefulWidget {
  const PracticeSection({
    super.key,
    required this.tutor,
    required this.store,
    required this.actions,
    required this.help,
    this.focus,
  });

  /// Who teaches now.
  final Tutor tutor;
  final NotebookStore store;
  final NotebookActions actions;
  final bool help;

  /// A pattern to open and scroll to ("Als Nächstes" on the overview).
  final String? focus;

  static const emptyA0 = 'Für den Anfang sammeln wir Wörter.';
  static const emptyA0En = 'For a start, we collect words.';

  @override
  State<PracticeSection> createState() => _PracticeSectionState();
}

class _PracticeSectionState extends State<PracticeSection> {
  @override
  Widget build(BuildContext context) {
    final part = widget.store.practice;
    final practice = part.data;
    final help = widget.help;
    if (practice == null) {
      return part.error != null
          ? NotebookErrorLine(onRetry: widget.store.retry, help: help)
          : const NotebookPlaceholders();
    }
    if (practice.isEmpty) {
      final a0 = widget.store.overview.data?.level == 'A0';
      return a0
          ? NotebookEmpty(
              PracticeSection.emptyA0,
              help: help ? PracticeSection.emptyA0En : null,
            )
          : NotebookEmpty(
              widget.tutor.nothingToPractise,
              help: help ? widget.tutor.nothingToPractiseEn : null,
            );
    }
    final groups = [
      ('Üben wir gerade', "We're practising this", practice.practising),
      ('Wird besser', 'Getting better', practice.improving),
      ('Geschafft', 'Mastered', practice.mastered),
    ];
    return ListView(
      padding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.lg),
      children: [
        if (part.error != null)
          NotebookErrorLine(
            onRetry: widget.store.retry,
            help: help,
            quiet: true,
          ),
        for (final (title, en, patterns) in groups)
          if (patterns.isNotEmpty) ...[
            SectionHeading(title, help: help ? en : null),
            for (final p in patterns)
              Padding(
                padding: const EdgeInsets.only(bottom: Space.sm),
                child: PracticeCard(
                  key: ValueKey(p.key),
                  pattern: p,
                  help: help,
                  open: p.key == widget.focus,
                  onOpened: widget.actions.cardOpened,
                ),
              ),
          ],
      ],
    );
  }
}

/// One pattern: its German name, the newest example; for one getting
/// better, how far to mastered. A tap opens what it is about, more examples
/// and how often it came up.
class PracticeCard extends StatefulWidget {
  const PracticeCard({
    super.key,
    required this.pattern,
    required this.help,
    required this.onOpened,
    this.open = false,
  });

  final PracticePattern pattern;
  final bool help;
  final void Function(PracticePattern pattern, GlobalKey key) onOpened;

  /// Opened from elsewhere ("Als Nächstes"): open, and scrolled to.
  final bool open;

  @override
  State<PracticeCard> createState() => _PracticeCardState();
}

class _PracticeCardState extends State<PracticeCard> {
  final _key = GlobalKey(debugLabel: 'practice card');
  late bool _open = widget.open;

  @override
  void initState() {
    super.initState();
    if (widget.open) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final context = _key.currentContext;
        if (context == null || !mounted) return;
        Scrollable.ensureVisible(
          context,
          duration: this.context.motion(AppMotion.standard),
          curve: AppMotion.curve,
        );
        widget.onOpened(widget.pattern, _key);
      });
    }
  }

  void _tap() {
    setState(() => _open = !_open);
    if (_open) widget.onOpened(widget.pattern, _key);
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.pattern;
    final c = context.tutorColors;
    final (fill, ink) = switch (p.status) {
      PatternStatus.resolved => (c.successContainer, c.onSuccessContainer),
      PatternStatus.improving => (c.improvingContainer, c.onImprovingContainer),
      PatternStatus.active => (null, context.colors.onSurface),
    };
    final muted = ink.withValues(alpha: 0.78);
    final examples = p.examples.take(_open ? 3 : 1).toList();
    return KeyedSubtree(
      key: _key,
      child: NotebookCard(
        color: fill,
        onTap: _tap,
        child: AnimatedSize(
          duration: context.motion(AppMotion.standard),
          curve: AppMotion.curve,
          alignment: Alignment.topCenter,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              GermanText(
                p.labelDe,
                style: context.text.titleMedium?.copyWith(color: ink),
              ),
              for (final e in examples) ...[
                const SizedBox(height: Space.xs),
                SaidAndCorrect(said: e.said, correct: e.correct, ink: muted),
              ],
              if (p.status == PatternStatus.improving) ...[
                const SizedBox(height: Space.sm),
                _Progress(pattern: p, help: widget.help, ink: ink),
              ],
              if (_open) ...[
                const SizedBox(height: Space.sm),
                GermanText(
                  p.descriptionDe,
                  style: context.text.bodyMedium?.copyWith(color: ink),
                ),
                if (widget.help && p.descriptionEn.isNotEmpty)
                  Semantics(
                    attributedLabel: english(p.descriptionEn),
                    excludeSemantics: true,
                    child: Text(
                      p.descriptionEn,
                      style: context.text.bodySmall?.copyWith(color: muted),
                    ),
                  ),
                const SizedBox(height: Space.xs),
                GermanText(
                  '${p.occurrences}× in ${p.sessionsSeen} '
                  '${p.sessionsSeen == 1 ? 'Gespräch' : 'Gesprächen'}',
                  style: context.text.bodySmall?.copyWith(color: muted),
                ),
                if (widget.help)
                  Semantics(
                    attributedLabel: english(_timesEn(p)),
                    excludeSemantics: true,
                    child: Text(
                      _timesEn(p),
                      style: context.text.bodySmall?.copyWith(color: muted),
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  static String _timesEn(PracticePattern p) =>
      '${p.occurrences} ${p.occurrences == 1 ? 'time' : 'times'} in '
      '${p.sessionsSeen} ${p.sessionsSeen == 1 ? 'conversation' : 'conversations'}';
}

/// What was said, plain, then the correct form on the correction colour.
class SaidAndCorrect extends StatelessWidget {
  const SaidAndCorrect({
    super.key,
    required this.said,
    required this.correct,
    required this.ink,
  });

  final String said, correct;
  final Color ink;

  @override
  Widget build(BuildContext context) {
    final c = context.tutorColors;
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: Space.xs,
      runSpacing: 2,
      children: [
        GermanText(
          said,
          style: context.text.bodyMedium?.copyWith(color: ink),
        ),
        ExcludeSemantics(
          child: Icon(Icons.arrow_forward_rounded, size: 16, color: ink),
        ),
        Container(
          padding: const EdgeInsets.symmetric(
            horizontal: Space.xs + 2,
            vertical: 1,
          ),
          decoration: BoxDecoration(
            color: c.correctionContainer,
            borderRadius: const BorderRadius.all(Radii.sm),
          ),
          child: GermanText(
            correct,
            style: context.text.bodyMedium?.copyWith(
              color: c.onCorrectionContainer,
            ),
          ),
        ),
      ],
    );
  }
}

/// Three dots for clean conversations in a row, and how many are left.
class _Progress extends StatelessWidget {
  const _Progress({
    required this.pattern,
    required this.help,
    required this.ink,
  });

  final PracticePattern pattern;
  final bool help;
  final Color ink;

  @override
  Widget build(BuildContext context) {
    const all = PracticePattern.cleanToMaster;
    final done = pattern.cleanSessions.clamp(0, all);
    final left = all - done;
    final dot = context.tutorColors.improving;
    return Semantics(
      attributedLabel: german(
        'noch $left ${left == 1 ? 'Gespräch' : 'Gespräche'} bis Geschafft',
      ),
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              for (var i = 0; i < all; i++)
                Container(
                  width: 10,
                  height: 10,
                  margin: const EdgeInsets.only(right: Space.xs),
                  decoration: ShapeDecoration(
                    color: i < done ? dot : null,
                    shape: CircleBorder(
                      side: BorderSide(color: dot, width: 1.5),
                    ),
                  ),
                ),
              const SizedBox(width: Space.xs),
              Flexible(
                child: Text(
                  'noch $left ${left == 1 ? 'Gespräch' : 'Gespräche'} bis Geschafft',
                  style: context.text.bodySmall?.copyWith(color: ink),
                ),
              ),
            ],
          ),
          if (help)
            Text(
              '$left more ${left == 1 ? 'conversation' : 'conversations'} to Mastered',
              style: context.text.bodySmall?.copyWith(
                color: ink.withValues(alpha: 0.78),
              ),
            ),
        ],
      ),
    );
  }
}
