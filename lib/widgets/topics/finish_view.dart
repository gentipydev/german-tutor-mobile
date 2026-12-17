import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../course/sprechzeit.dart';
import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../../topics/topic_models.dart';
import '../continue_button.dart';
import '../notebook/notebook_parts.dart';
import '../spoken_language.dart';
import 'score_ring.dart';
import 'speaking_cards.dart';
import 'step_cues.dart';
import 'topic_parts.dart';

/// Fertig: the score on one fine ring that fills to it and lands with a
/// light tap and a ring of light; how it stands against the learner's best;
/// the topic's words (a preparation's expressions: article, word, meaning);
/// "Nochmal" and "Fertig". (No "Merken" any more, 2026-12-17: a finished
/// topic's words go into the notebook by themselves.)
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
    required this.onAgain,
    required this.onClose,
    this.cues,
    this.before,
    this.settled = false,
    this.open = const [],
    this.onJump,
    this.onDiscuss,
    this.tutorName,
    this.speaking,
    this.unit,
  });

  /// A unit of the course: its bridge to the tutor, Probe and the
  /// Sprechzeit ([SpeakingCards]), with [unit] as the store has it now
  /// (its stations). Null: none (a topic outside the course).
  final SpeakingBridge? speaking;
  final Topic? unit;

  final TopicDetail detail;
  final int correct, total;
  final bool help;

  /// The learner's results before this go; null: the first time.
  final TopicProgress? before;

  /// The score is of an earlier go: it is simply there, the ring filled.
  final bool settled;

  /// The steps not done (skipped), by index.
  final List<int> open;

  /// Back to step [step] (the first skipped one).
  final ValueChanged<int>? onJump;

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
    if (widget.settled ||
        context.reduceMotion ||
        (widget.cues?.entered ?? false)) {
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
              if ((widget.speaking, widget.unit)
                  case (final bridge?, final unit?)
                  when unit.course != null) ...[
                const SizedBox(height: Space.lg),
                SpeakingCards(topic: unit, bridge: bridge, help: widget.help),
              ],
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

/// A word or expression of the topic: its article chip, what it is and
/// what it means.
class _WordRow extends StatelessWidget {
  const _WordRow({
    required this.lemma,
    required this.article,
    required this.meaning,
    required this.full,
  });

  final String lemma, meaning, full;
  final String? article;

  @override
  Widget build(BuildContext context) {
    // One row for a screen reader: the word with its article in German
    // ("die Brezel"), then what it means, in its own language.
    return MergeSemantics(
      child: NotebookCard(
        padding: const EdgeInsets.symmetric(
          horizontal: Space.md,
          vertical: Space.sm,
        ),
        child: Row(
          children: [
            if (article case final article?) ...[
              ExcludeSemantics(child: ArticleChip(article)),
              const SizedBox(width: Space.sm),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    attributedLabel: german(full),
                    excludeSemantics: true,
                    child: GermanText(lemma, style: context.text.titleSmall),
                  ),
                  Text(
                    meaning,
                    style: context.text.bodySmall?.copyWith(
                      color: context.colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
