import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../../topics/topic_models.dart';
import '../continue_button.dart';
import '../notebook/notebook_parts.dart';
import '../spoken_language.dart';
import 'score_ring.dart';
import 'step_cues.dart';
import 'topic_parts.dart';

/// Fertig: the score on one fine ring that fills to it and lands with a
/// light tap and a ring of light; how it stands against the learner's best;
/// the topic's words (a preparation's expressions), each to keep in the
/// notebook ("Merken"); "Nochmal" and "Fertig".
///
/// Round 2 (2026-12-16): Fertig comes after the last step, and the learner
/// may have skipped some ([open]): a quiet line says how many, with a way
/// back to the first. The ring fills the first time Fertig is shown; coming
/// back with more answered, it fills on from where it was. A preparation
/// (B1–C2) adds "Diskutier es live mit {tutor}" ([onDiscuss]).
class FinishView extends StatefulWidget {
  const FinishView({
    super.key,
    required this.detail,
    required this.correct,
    required this.total,
    required this.help,
    required this.kept,
    required this.onKeep,
    required this.onAgain,
    required this.onClose,
    this.cues,
    this.before,
    this.open = const [],
    this.onJump,
    this.onDiscuss,
    this.tutorName,
  });

  final TopicDetail detail;
  final int correct, total;
  final bool help;

  /// The learner's results before this go; null: the first time.
  final TopicProgress? before;

  /// The steps not done (skipped), by index.
  final List<int> open;

  /// Back to step [step] (the first skipped one).
  final ValueChanged<int>? onJump;

  /// Whether a word or expression (its `de`) is kept in the notebook.
  final bool Function(String lemma) kept;

  /// "Merken": keep a word or expression.
  final void Function(String lemma) onKeep;
  final VoidCallback onAgain, onClose;

  /// "Diskutier es live mit {tutor}" (a preparation's); null: none.
  final VoidCallback? onDiscuss;
  final String? tutorName;

  /// Where it is in the training; null: shown on its own (at once).
  final StepCues? cues;

  /// The ring fills over this long and a little per answer right.
  static Duration fillTime(int correct) =>
      Duration(milliseconds: (600 + 70 * correct).clamp(700, 1600));

  /// "2 Schritte übersprungen".
  static String skippedLine(int n) =>
      n == 1 ? '1 Schritt übersprungen' : '$n Schritte übersprungen';

  static String discussLabel(String? tutor) =>
      'Diskutier es live mit ${tutor ?? 'deinem Tutor'}';

  @override
  State<FinishView> createState() => _FinishViewState();
}

class _FinishViewState extends State<FinishView> with TickerProviderStateMixin {
  late final _filled = AnimationController.unbounded(vsync: this);
  late final _ring = AnimationController(vsync: this, duration: AppMotion.ring);
  bool _begun = false, _landed = false;

  /// The score the ring last filled to.
  int? _shown;
  Timer? _beat;

  bool get _active => widget.cues?.active ?? true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _begin();
  }

  @override
  void didUpdateWidget(FinishView old) {
    super.didUpdateWidget(old);
    if (_active && !(old.cues?.active ?? true)) {
      if (!_begun) {
        _begin();
      } else if (_shown != widget.correct) {
        _fillOn();
      }
    }
  }

  /// The first time Fertig is shown: a beat for the page, then the ring
  /// fills.
  void _begin() {
    if (_begun || !_active) return;
    _begun = true;
    widget.cues?.onEntered();
    _shown = widget.correct;
    if (context.reduceMotion || (widget.cues?.entered ?? false)) {
      _filled.value = widget.correct.toDouble();
      _landed = true;
      return;
    }
    _beat = Timer(const Duration(milliseconds: 350), () {
      if (!mounted) return;
      _filled
          .animateTo(
            widget.correct.toDouble(),
            duration: FinishView.fillTime(widget.correct),
            curve: Curves.easeInOutSine,
          )
          .whenComplete(_land);
    });
  }

  /// Back with more answered: the ring fills on from where it was.
  void _fillOn() {
    _shown = widget.correct;
    if (context.reduceMotion) {
      _filled.value = widget.correct.toDouble();
      return;
    }
    unawaited(
      _filled.animateTo(
        widget.correct.toDouble(),
        duration: const Duration(milliseconds: 700),
        curve: AppMotion.settle,
      ),
    );
  }

  void _land() {
    if (!mounted || _landed) return;
    setState(() => _landed = true);
    unawaited(HapticFeedback.lightImpact());
    unawaited(_ring.forward(from: 0));
  }

  @override
  void dispose() {
    _beat?.cancel();
    _filled.dispose();
    _ring.dispose();
    super.dispose();
  }

  /// How this go stands against the learner's best: nothing the first time.
  (String, String)? get _against {
    final before = widget.before;
    if (before == null) return null;
    if (TopicProgress.better(
      widget.correct,
      widget.total,
      before.bestCorrect,
      before.bestTotal,
    )) {
      return ('Neues bestes Ergebnis', 'A new best');
    }
    return (
      'Bestes Ergebnis: ${before.bestCorrect} von ${before.bestTotal}',
      'Your best: ${before.bestCorrect} of ${before.bestTotal}',
    );
  }

  @override
  Widget build(BuildContext context) {
    final against = _against;
    final prepare = widget.detail.topic.format == TopicFormat.prepare;
    final keepable = [
      for (final w in widget.detail.words)
        (lemma: w.de, article: w.article, meaning: w.en, full: w.full),
      for (final e in widget.detail.expressions)
        (lemma: e.de, article: null, meaning: e.en, full: e.de),
    ];
    final open = widget.open;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StepHeading('Fertig!', english: 'Done!', help: widget.help),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              Space.lg,
              Space.md,
              Space.lg,
              Space.lg,
            ),
            children: [
              Center(
                child: ScoreRing(
                  correct: widget.correct,
                  total: widget.total,
                  filled: _filled,
                  landed: _landed,
                  ring: _ring,
                ),
              ),
              const SizedBox(height: Space.sm),
              AnimatedOpacity(
                opacity: _landed ? 1 : 0,
                duration: context.motion(AppMotion.enter),
                curve: AppMotion.settle,
                child: Column(
                  children: [
                    if (widget.help)
                      HelpLine(
                        '${widget.correct} of ${widget.total} right',
                        textAlign: TextAlign.center,
                      ),
                    if (against case (final de, final en)) ...[
                      const SizedBox(height: Space.xs),
                      GermanText(
                        de,
                        textAlign: TextAlign.center,
                        style: context.text.bodyMedium?.copyWith(
                          color: context.colors.onSurfaceVariant,
                        ),
                      ),
                      if (widget.help)
                        HelpLine(en, textAlign: TextAlign.center),
                    ],
                    if (open.isNotEmpty) ...[
                      const SizedBox(height: Space.xs),
                      _Skipped(
                        count: open.length,
                        help: widget.help,
                        onBack: widget.onJump == null
                            ? null
                            : () => widget.onJump!(open.first),
                      ),
                    ],
                  ],
                ),
              ),
              if (widget.onDiscuss case final discuss?) ...[
                const SizedBox(height: Space.lg),
                Center(
                  child: ContinueButton(
                    text: FinishView.discussLabel(widget.tutorName),
                    onPressed: discuss,
                  ),
                ),
              ],
              const SizedBox(height: Space.lg),
              SectionHeading(
                prepare
                    ? 'Ausdrücke aus diesem Thema'
                    : 'Wörter aus diesem Thema',
                help: widget.help
                    ? (prepare
                          ? 'Expressions from this topic'
                          : 'Words from this topic')
                    : null,
              ),
              for (final item in keepable)
                Padding(
                  padding: const EdgeInsets.only(bottom: Space.sm),
                  child: _WordRow(
                    lemma: item.lemma,
                    article: item.article,
                    meaning: item.meaning,
                    full: item.full,
                    kept: widget.kept(item.lemma),
                    onKeep: () => widget.onKeep(item.lemma),
                  ),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            Space.lg,
            Space.xs,
            Space.lg,
            Space.md,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              TextButton.icon(
                onPressed: widget.onAgain,
                icon: const Icon(Icons.replay_rounded, size: 20),
                label: Semantics(
                  attributedLabel: german('Nochmal'),
                  excludeSemantics: true,
                  child: const Text('Nochmal'),
                ),
              ),
              ContinueButton(text: 'Fertig', onPressed: widget.onClose),
            ],
          ),
        ),
      ],
    );
  }
}

/// "2 Schritte übersprungen", and the way back to the first of them.
class _Skipped extends StatelessWidget {
  const _Skipped({required this.count, required this.help, this.onBack});

  final int count;
  final bool help;
  final VoidCallback? onBack;

  static const back = 'Zurück zu den Schritten';

  @override
  Widget build(BuildContext context) => Column(
    children: [
      GermanText(
        FinishView.skippedLine(count),
        textAlign: TextAlign.center,
        style: context.text.bodyMedium?.copyWith(
          color: context.colors.onSurfaceVariant,
        ),
      ),
      if (help)
        HelpLine(
          count == 1 ? '1 step skipped' : '$count steps skipped',
          textAlign: TextAlign.center,
        ),
      if (onBack != null)
        TextButton(
          onPressed: onBack,
          child: Semantics(
            attributedLabel: german(back),
            excludeSemantics: true,
            child: const Text(back),
          ),
        ),
    ],
  );
}

/// A word or expression of the topic: its article chip, what it is, what it
/// means, and "Merken" (kept: "Gemerkt", for good: the notebook has no way
/// to let go).
class _WordRow extends StatelessWidget {
  const _WordRow({
    required this.lemma,
    required this.article,
    required this.meaning,
    required this.full,
    required this.kept,
    required this.onKeep,
  });

  final String lemma, meaning, full;
  final String? article;
  final bool kept;
  final VoidCallback onKeep;

  @override
  Widget build(BuildContext context) {
    return NotebookCard(
      padding: const EdgeInsets.fromLTRB(
        Space.md,
        Space.xs,
        Space.xs,
        Space.xs,
      ),
      child: Row(
        children: [
          if (article case final article?) ...[
            ArticleChip(article),
            const SizedBox(width: Space.sm),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                GermanText(lemma, style: context.text.titleSmall),
                Text(
                  meaning,
                  style: context.text.bodySmall?.copyWith(
                    color: context.colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          MerkenButton(kept: kept, label: full, onKeep: onKeep),
        ],
      ),
    );
  }
}

/// "Merken" / "Gemerkt": keeps a word in the learner's notebook, once and
/// for good (the notebook has no way to let go). Fertig's rows and a word's
/// plate share it.
class MerkenButton extends StatelessWidget {
  const MerkenButton({
    super.key,
    required this.kept,
    required this.label,
    required this.onKeep,
    this.iconOnly = false,
  });

  final bool kept;

  /// What is kept, as read out ("die Brezel").
  final String label;
  final VoidCallback onKeep;

  /// The bookmark alone (on a plate).
  final bool iconOnly;

  @override
  Widget build(BuildContext context) {
    final text = kept ? 'Gemerkt' : 'Merken';
    final icon = AnimatedSwitcher(
      duration: context.motion(AppMotion.standard),
      child: Icon(
        kept ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
        key: ValueKey(kept),
        size: 20,
      ),
    );
    void keep() {
      HapticFeedback.selectionClick();
      onKeep();
    }

    return Semantics(
      button: true,
      enabled: !kept,
      attributedLabel: german('$label: $text'),
      excludeSemantics: true,
      onTap: kept ? null : onKeep,
      child: iconOnly
          ? IconButton(
              onPressed: kept ? null : keep,
              color: context.colors.primary,
              disabledColor: context.colors.primary,
              icon: icon,
            )
          : TextButton.icon(
              onPressed: kept ? null : keep,
              style: TextButton.styleFrom(
                disabledForegroundColor: context.colors.primary,
              ),
              icon: icon,
              label: Text(text),
            ),
    );
  }
}
