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
import 'topic_parts.dart';

/// Fertig: the score on one fine ring that fills to it and lands with a
/// light tap and a ring of light; how it stands against the learner's best;
/// the topic's words, each to keep in the notebook ("Merken"); "Nochmal"
/// and "Fertig".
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
    this.before,
  });

  final TopicDetail detail;
  final int correct, total;
  final bool help;

  /// The learner's results before this go; null: the first time.
  final TopicProgress? before;

  /// Whether a word ([TopicWord.de]) is kept in the notebook.
  final bool Function(String lemma) kept;

  /// "Merken": keep a word.
  final void Function(String lemma) onKeep;
  final VoidCallback onAgain, onClose;

  /// The ring fills over this long and a little per answer right.
  static Duration fillTime(int correct) =>
      Duration(milliseconds: (600 + 70 * correct).clamp(700, 1600));

  @override
  State<FinishView> createState() => _FinishViewState();
}

class _FinishViewState extends State<FinishView> with TickerProviderStateMixin {
  late final _filled = AnimationController.unbounded(vsync: this);
  late final _ring = AnimationController(vsync: this, duration: AppMotion.ring);
  bool _begun = false, _landed = false;
  Timer? _beat;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_begun) return;
    _begun = true;
    if (context.reduceMotion) {
      _filled.value = widget.correct.toDouble();
      _landed = true;
      return;
    }
    // A beat for the page to come in, then the ring fills.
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
    final words = widget.detail.words;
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
                  ],
                ),
              ),
              const SizedBox(height: Space.lg),
              SectionHeading(
                'Wörter aus diesem Thema',
                help: widget.help ? 'Words from this topic' : null,
              ),
              for (final word in words)
                Padding(
                  padding: const EdgeInsets.only(bottom: Space.sm),
                  child: _WordRow(
                    word: word,
                    kept: widget.kept(word.de),
                    onKeep: () => widget.onKeep(word.de),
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

/// A word of the topic: its article chip, the word, what it means, and
/// "Merken" (kept: "Gemerkt", for good: the notebook has no way to let go).
class _WordRow extends StatelessWidget {
  const _WordRow({
    required this.word,
    required this.kept,
    required this.onKeep,
  });

  final TopicWord word;
  final bool kept;
  final VoidCallback onKeep;

  @override
  Widget build(BuildContext context) {
    final label = kept ? 'Gemerkt' : 'Merken';
    return NotebookCard(
      padding: const EdgeInsets.fromLTRB(
        Space.md,
        Space.xs,
        Space.xs,
        Space.xs,
      ),
      child: Row(
        children: [
          if (word.article case final article?) ...[
            ArticleChip(article),
            const SizedBox(width: Space.sm),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                GermanText(word.de, style: context.text.titleSmall),
                Text(
                  word.en,
                  style: context.text.bodySmall?.copyWith(
                    color: context.colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          Semantics(
            button: true,
            enabled: !kept,
            attributedLabel: german('${word.full}: $label'),
            excludeSemantics: true,
            onTap: kept ? null : onKeep,
            child: TextButton.icon(
              onPressed: kept
                  ? null
                  : () {
                      HapticFeedback.selectionClick();
                      onKeep();
                    },
              style: TextButton.styleFrom(
                disabledForegroundColor: context.colors.primary,
              ),
              icon: AnimatedSwitcher(
                duration: context.motion(AppMotion.standard),
                child: Icon(
                  kept ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
                  key: ValueKey(kept),
                  size: 20,
                ),
              ),
              label: Text(label),
            ),
          ),
        ],
      ),
    );
  }
}
