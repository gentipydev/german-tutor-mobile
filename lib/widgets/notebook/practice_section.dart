import 'package:flutter/material.dart';

import '../../course/course_place.dart';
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
    this.course,
  });

  /// Who teaches now.
  final Tutor tutor;
  final NotebookStore store;
  final NotebookActions actions;
  final bool help;

  /// A pattern to open and scroll to ("Als Nächstes" on the overview).
  final String? focus;

  /// The course (A0–A2): the day's review above the patterns, and each
  /// pattern's link to its grammar card; null: neither.
  final NotebookCourse? course;

  static const review = 'Wiederholen';
  static const reviewEn = 'Review';
  static const reviewLine = 'Die Karten von heute.';
  static const reviewLineEn = "Today's cards.";
  static const emptyA0 = 'Für den Anfang sammeln wir Wörter.';
  static const emptyA0En = 'For a start, we collect words.';

  @override
  State<PracticeSection> createState() => _PracticeSectionState();
}

class _PracticeSectionState extends State<PracticeSection> {
  /// The course's place above the patterns: today's review, while there is
  /// one. (Until 2026-12-18 "Grammatik" stood here too; it has its own card
  /// in the menu now, beside Themen. Each pattern still links to its rule.)
  List<Widget> _course(BuildContext context) {
    final course = widget.course;
    if (course == null) return const [];
    return [
      if (!course.review().isEmpty)
        _Place(
          key: const ValueKey('review'),
          title: PracticeSection.review,
          titleEn: PracticeSection.reviewEn,
          line: PracticeSection.reviewLine,
          lineEn: PracticeSection.reviewLineEn,
          help: widget.help,
          onTap: () => course.openReview(context),
        ),
    ];
  }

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
    final course = _course(context);
    if (practice.isEmpty) {
      final a0 = widget.store.overview.data?.level == 'A0';
      final empty = a0
          ? NotebookEmpty(
              PracticeSection.emptyA0,
              help: help ? PracticeSection.emptyA0En : null,
            )
          : NotebookEmpty(
              widget.tutor.nothingToPractise,
              help: help ? widget.tutor.nothingToPractiseEn : null,
            );
      if (course.isEmpty) return empty;
      // (The empty part fills what is left, as it fills the section alone.)
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.lg),
            child: Column(children: course),
          ),
          Expanded(child: empty),
        ],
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
        ...course,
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
                  onRule: switch (widget.course) {
                    final course? when course.grammar.has(p.key) =>
                      () => course.openGrammar(context, p.key),
                    _ => null,
                  },
                ),
              ),
          ],
      ],
    );
  }
}

/// A place of the course in Üben: its name, what's there, an arrow.
class _Place extends StatelessWidget {
  const _Place({
    super.key,
    required this.title,
    required this.titleEn,
    required this.line,
    required this.lineEn,
    required this.help,
    required this.onTap,
  });

  final String title, titleEn, line, lineEn;
  final bool help;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: Space.sm),
    child: NotebookCard(
      onTap: onTap,
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                GermanText(
                  title,
                  style: context.text.titleMedium?.copyWith(
                    color: context.colors.onSurface,
                  ),
                ),
                if (help) HelpLine(titleEn),
                GermanText(
                  line,
                  style: context.text.bodySmall?.copyWith(
                    color: context.colors.onSurfaceVariant,
                  ),
                ),
                if (help) HelpLine(lineEn),
              ],
            ),
          ),
          const SizedBox(width: Space.sm),
          ExcludeSemantics(
            child: Icon(
              Icons.arrow_forward_rounded,
              size: 20,
              color: context.colors.primary,
            ),
          ),
        ],
      ),
    ),
  );
}

/// "Regel und Übungen": from a pattern to its grammar card.
class _RuleButton extends StatelessWidget {
  const _RuleButton({
    required this.onTap,
    required this.help,
    required this.ink,
  });

  final VoidCallback onTap;
  final bool help;
  final Color ink;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    attributedLabel: german(PracticeCard.rule),
    excludeSemantics: true,
    onTap: onTap,
    child: TextButton(
      onPressed: onTap,
      style: TextButton.styleFrom(
        foregroundColor: ink,
        padding: EdgeInsets.zero,
        alignment: Alignment.centerLeft,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(PracticeCard.rule),
              if (help) const HelpLine(PracticeCard.ruleEn),
            ],
          ),
          const SizedBox(width: Space.sm),
          const Icon(Icons.arrow_forward_rounded, size: 18),
        ],
      ),
    ),
  );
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
    this.onRule,
  });

  /// To the pattern's grammar card (the course); null: there is none.
  final VoidCallback? onRule;

  static const rule = 'Regel und Übungen';
  static const ruleEn = 'Rule and exercises';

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
                if (widget.onRule case final onRule?) ...[
                  const SizedBox(height: Space.xs),
                  _RuleButton(onTap: onRule, help: widget.help, ink: ink),
                ],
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
        GermanText(said, style: context.text.bodyMedium?.copyWith(color: ink)),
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

/// Three dots, and what is left: a dot for each day it was used right (A0 to
/// A2: [Mastery]), else for each clean conversation in a row.
class _Progress extends StatelessWidget {
  const _Progress({
    required this.pattern,
    required this.help,
    required this.ink,
  });

  final PracticePattern pattern;
  final bool help;
  final Color ink;

  /// How many dots, how many of them full, and what is left in words.
  ({int all, int done, String de, String en}) get _so {
    if (pattern.mastery case final mastery?) {
      final (:de, :en) = mastery.left;
      return (
        all: mastery.daysNeeded,
        done: mastery.days.clamp(0, mastery.daysNeeded),
        de: de,
        en: en,
      );
    }
    const all = PracticePattern.cleanToMaster;
    final done = pattern.cleanSessions.clamp(0, all);
    final left = all - done;
    return (
      all: all,
      done: done,
      de: 'noch $left ${left == 1 ? 'Gespräch' : 'Gespräche'} bis Geschafft',
      en: '$left more ${left == 1 ? 'conversation' : 'conversations'} to Mastered',
    );
  }

  @override
  Widget build(BuildContext context) {
    final (:all, :done, :de, :en) = _so;
    final dot = context.tutorColors.improving;
    return Semantics(
      attributedLabel: german(de),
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
                  de,
                  style: context.text.bodySmall?.copyWith(color: ink),
                ),
              ),
            ],
          ),
          if (help)
            Text(
              en,
              style: context.text.bodySmall?.copyWith(
                color: ink.withValues(alpha: 0.78),
              ),
            ),
        ],
      ),
    );
  }
}
