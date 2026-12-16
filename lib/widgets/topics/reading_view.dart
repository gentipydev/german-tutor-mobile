import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../../topics/topic_models.dart';
import '../continue_button.dart';
import '../notebook/notebook_parts.dart';
import '../placement/answer_card.dart';
import '../placement/placement_metrics.dart';
import '../speech_bubble.dart';
import '../spoken_language.dart';
import 'reply_card.dart';
import 'step_cues.dart';
import 'topic_parts.dart';

/// Lesen (B1–C2): a short text on its paper, then its questions, one after
/// the other under it: three answers each (and "Weiß nicht"). A right pick
/// turns sage and sends one ring of light; a wrong one fades where it is
/// and the right one lights up. Each counts at its first pick ([onAnswer]);
/// "Weiter" once they're answered (the learner may swipe on before).
class ReadingStepView extends StatefulWidget {
  const ReadingStepView({
    super.key,
    required this.step,
    required this.seed,
    required this.cues,
    required this.onAnswer,
  });

  final ReadingStep step;

  /// The order the answers are shown in.
  final int seed;
  final StepCues cues;

  /// Question [q] answered: right at the first pick or not.
  final void Function(int q, bool right) onAnswer;

  static const heading = 'Lesen';
  static const questionsHeading = 'Fragen zum Text';

  @override
  State<ReadingStepView> createState() => _ReadingStepViewState();
}

class _ReadingStepViewState extends State<ReadingStepView>
    with TickerProviderStateMixin, StepTimers {
  late final _in = AnimationController(vsync: this, duration: RiseIn.total(3));
  late final _ring = AnimationController(vsync: this, duration: AppMotion.ring);
  final _scroll = ScrollController();
  final _questionKeys = <int, GlobalKey>{};

  /// Each question's answers in the order shown: indexes into its options
  /// (0 is the right one).
  late final List<List<int>> _orders = [
    for (final (i, q) in widget.step.asked.indexed)
      [for (var o = 0; o < q.options.length; o++) o]
        ..shuffle(math.Random(widget.seed + 13 * i)),
  ];

  /// The pick on each question asked so far (-1: "Weiß nicht").
  final _picks = <int, int>{};
  int _shownQuestions = 1;
  int? _shining;
  bool _begun = false;

  @override
  bool get stepActive => widget.cues.active;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _begin();
  }

  @override
  void didUpdateWidget(ReadingStepView old) {
    super.didUpdateWidget(old);
    if (widget.cues.active && !old.cues.active) {
      _begin();
      resumeTimers();
    }
  }

  void _begin() {
    if (_begun || !widget.cues.active) return;
    _begun = true;
    if (context.reduceMotion || widget.cues.entered) {
      _in.value = 1;
    } else {
      unawaited(_in.forward());
    }
    widget.cues.onEntered();
  }

  @override
  void dispose() {
    _in.dispose();
    _ring.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _pick(int q, int option) {
    if (_picks.containsKey(q)) return;
    final right = option == 0;
    setState(() {
      _picks[q] = option;
      _shining = right ? q : null;
    });
    widget.onAnswer(q, right);
    if (right) {
      unawaited(HapticFeedback.lightImpact());
      if (!context.reduceMotion) {
        after(TopicTiming.ringAfter, () => unawaited(_ring.forward(from: 0)));
      }
    }
    if (q + 1 < widget.step.asked.length) {
      after(
        right
            ? const Duration(milliseconds: 700)
            : const Duration(milliseconds: 1300),
        () {
          setState(() => _shownQuestions = math.max(_shownQuestions, q + 2));
          WidgetsBinding.instance.addPostFrameCallback((_) {
            final next = _questionKeys[q + 1]?.currentContext;
            if (next != null && next.mounted) {
              unawaited(
                Scrollable.ensureVisible(
                  next,
                  duration: context.motion(AppMotion.enter),
                  curve: AppMotion.settle,
                  alignment: 0.1,
                ),
              );
            }
          });
        },
      );
    }
  }

  bool get _done => _picks.length == widget.step.asked.length;

  @override
  Widget build(BuildContext context) {
    final step = widget.step;
    final scheme = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const StepHeading(
          ReadingStepView.heading,
          english: 'Reading',
          help: false,
        ),
        Expanded(
          child: SingleChildScrollView(
            controller: _scroll,
            padding: const EdgeInsets.fromLTRB(
              Space.lg,
              Space.xs,
              Space.lg,
              Space.lg,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                RiseIn(
                  progress: _in,
                  index: 0,
                  count: 3,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: SpeechBubble.fillFor(scheme),
                      borderRadius: BorderRadius.circular(SpeechBubble.radius),
                      boxShadow: SpeechBubble.shadowsFor(scheme),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(
                        Space.md + 2,
                        Space.md,
                        Space.md + 2,
                        Space.md,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          GermanText(
                            step.title,
                            style: context.text.titleMedium?.copyWith(
                              color: scheme.onSurface,
                            ),
                          ),
                          const SizedBox(height: Space.sm),
                          for (final (i, p) in step.paragraphs.indexed) ...[
                            if (i > 0) const SizedBox(height: Space.sm + 2),
                            GermanText(
                              p,
                              style: context.text.bodyLarge?.copyWith(
                                color: scheme.onSurface,
                                height: 1.5,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: Space.lg),
                RiseIn(
                  progress: _in,
                  index: 1,
                  count: 3,
                  child: SectionHeading(ReadingStepView.questionsHeading),
                ),
                for (
                  var q = 0;
                  q < _shownQuestions && q < step.asked.length;
                  q++
                )
                  RiseIn(
                    key: _questionKeys.putIfAbsent(q, GlobalKey.new),
                    progress: q == 0 ? _in : kAlwaysCompleteAnimation,
                    index: q == 0 ? 2 : 0,
                    count: 3,
                    child: _Question(
                      question: step.asked[q],
                      order: _orders[q],
                      picked: _picks[q],
                      ring: _shining == q ? _ring : null,
                      onPick: (o) => _pick(q, o),
                    ),
                  ),
                AnimatedOpacity(
                  opacity: _done ? 1 : 0,
                  duration: context.motion(AppMotion.standard),
                  child: IgnorePointer(
                    ignoring: !_done,
                    child: ExcludeSemantics(
                      excluding: !_done,
                      child: Padding(
                        padding: const EdgeInsets.only(top: Space.md),
                        child: Center(
                          child: ContinueButton(onPressed: widget.cues.onNext),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// A question on the text and its answers, full width, words wrapping.
class _Question extends StatelessWidget {
  const _Question({
    required this.question,
    required this.order,
    required this.picked,
    required this.onPick,
    this.ring,
  });

  final ReadingQuestion question;
  final List<int> order;

  /// The pick (-1 "Weiß nicht"); null while open.
  final int? picked;
  final ValueChanged<int> onPick;
  final Animation<double>? ring;

  @override
  Widget build(BuildContext context) {
    final picked = this.picked;
    CardLook lookOf(int option) {
      if (picked == null) return CardLook.idle;
      if (option == 0) return picked == 0 ? CardLook.right : CardLook.reveal;
      return option == picked ? CardLook.dimmed : CardLook.idle;
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: Space.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GermanText(
            question.question,
            style: context.text.titleSmall?.copyWith(
              color: context.colors.onSurface,
            ),
          ),
          const SizedBox(height: Space.sm),
          for (final o in order)
            Padding(
              padding: const EdgeInsets.only(bottom: Space.sm),
              child: WideReplyCard(
                text: question.options[o],
                look: lookOf(o),
                ring: o == 0 ? ring : null,
                onTap: picked == null ? () => onPick(o) : null,
              ),
            ),
          if (picked == null)
            Center(
              child: TextButton(
                onPressed: () => onPick(-1),
                child: Semantics(
                  attributedLabel: german('Weiß nicht'),
                  excludeSemantics: true,
                  child: const Text('Weiß nicht'),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// A [ReplyCard] as wide as its place, its words wrapping: an answer in a
/// list.
class WideReplyCard extends StatelessWidget {
  const WideReplyCard({
    super.key,
    required this.text,
    this.look = CardLook.idle,
    this.onTap,
    this.ring,
  });

  final String text;
  final CardLook look;
  final VoidCallback? onTap;
  final Animation<double>? ring;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth;
      final size = ReplyCard.measure(
        text,
        maxWidth: width,
        theme: context.text,
        scaler: MediaQuery.textScalerOf(context),
      );
      return Align(
        alignment: Alignment.centerLeft,
        child: ReplyCard(
          text: text,
          size: Size(width, math.max(size.height, PlacementMetrics.tapHeight)),
          look: look,
          ring: ring,
          onTap: onTap,
        ),
      );
    },
  );
}
