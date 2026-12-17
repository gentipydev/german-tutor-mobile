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
import '../speech_bubble.dart';
import '../spoken_language.dart';
import 'reading_view.dart';
import 'step_cues.dart';
import 'topic_parts.dart';

/// The right sentence of three (B1–C2): the formal one, the fitting opinion
/// phrase, the near-synonym, the idiom, the style. What it practises above
/// it ([TopicSkill.heading]); the prompt; the sentence it's about, on its
/// paper; three sentences (words wrapping) and "Weiß nicht". Right: sage
/// and one ring of light, and the page goes on by itself; wrong: it fades
/// where it is and the right one lights up; then why ([ChoiceStep.note])
/// and "Weiter".
class ChoiceStepView extends StatefulWidget {
  const ChoiceStepView({
    super.key,
    required this.step,
    required this.seed,
    required this.cues,
    required this.onAnswer,
    this.help = false,
    this.promptAsHeading = false,
  });

  final ChoiceStep step;
  final int seed;
  final StepCues cues;

  /// The learner answered: right at the first pick or not.
  final ValueChanged<bool> onAnswer;

  /// What the right answer means, in English, under the heading (A0–A1).
  final bool help;

  /// The prompt is the heading ("Was ist richtig?": a grammar card, the
  /// review); else it stands under "Was passt?" or what the step practises.
  final bool promptAsHeading;

  /// Its English where the step brings none.
  static const whichEn = 'Which one is right?';

  @override
  State<ChoiceStepView> createState() => _ChoiceStepViewState();
}

class _ChoiceStepViewState extends State<ChoiceStepView>
    with TickerProviderStateMixin, StepTimers {
  late final List<int> _order = [
    for (var i = 0; i < widget.step.options.length; i++) i,
  ]..shuffle(math.Random(widget.seed));
  late final _in = AnimationController(
    vsync: this,
    duration: RiseIn.total(_order.length + 2),
  );
  late final _ring = AnimationController(vsync: this, duration: AppMotion.ring);

  /// The pick (-1 "Weiß nicht"); null while open.
  int? _picked;
  bool _begun = false, _waiting = false;

  @override
  bool get stepActive => widget.cues.active;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _begin();
  }

  @override
  void didUpdateWidget(ChoiceStepView old) {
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
    super.dispose();
  }

  void _pick(int option) {
    if (_picked != null) return;
    final right = option == 0;
    setState(() => _picked = option);
    widget.onAnswer(right);
    if (right) {
      unawaited(HapticFeedback.lightImpact());
      if (!context.reduceMotion) {
        after(TopicTiming.ringAfter, () => unawaited(_ring.forward(from: 0)));
      }
      // With a note to read, "Weiter" waits for the learner.
      if (widget.step.note == null) {
        afterIfStill(TopicTiming.onAfterRight, widget.cues.onNext);
      }
      after(
        widget.step.note == null ? TopicTiming.onAfterRight : Duration.zero,
        () => setState(() => _waiting = true),
      );
    } else {
      setState(() => _waiting = true);
    }
  }

  CardLook _lookOf(int option) {
    final picked = _picked;
    if (picked == null) return CardLook.idle;
    if (option == 0) return picked == 0 ? CardLook.right : CardLook.reveal;
    return option == picked ? CardLook.dimmed : CardLook.idle;
  }

  @override
  Widget build(BuildContext context) {
    final step = widget.step;
    final scheme = context.colors;
    final count = _order.length + 2;
    final note = step.note;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.promptAsHeading)
          StepHeading(
            step.prompt,
            english: step.en.isEmpty ? ChoiceStepView.whichEn : '“${step.en}”',
            help: widget.help,
          )
        else
          StepHeading(
            step.skill?.heading ?? 'Was passt?',
            english: '',
            help: false,
          ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              Space.lg,
              Space.xs,
              Space.lg,
              Space.lg,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!widget.promptAsHeading)
                  RiseIn(
                    progress: _in,
                    index: 0,
                    count: count,
                    child: GermanText(
                      step.prompt,
                      style: context.text.titleMedium?.copyWith(
                        color: scheme.onSurface,
                      ),
                    ),
                  ),
                if (step.sentence case final sentence?) ...[
                  const SizedBox(height: Space.sm + 2),
                  RiseIn(
                    progress: _in,
                    index: 1,
                    count: count,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: SpeechBubble.fillFor(scheme),
                        borderRadius: BorderRadius.circular(
                          SpeechBubble.radius,
                        ),
                        boxShadow: SpeechBubble.shadowsFor(scheme),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: Space.md + 2,
                          vertical: Space.md - 2,
                        ),
                        child: GermanText(
                          '„$sentence“',
                          style: context.text.bodyLarge?.copyWith(
                            color: scheme.onSurface,
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: Space.md),
                for (final (n, o) in _order.indexed)
                  RiseIn(
                    progress: _in,
                    index: n + 2,
                    count: count,
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: Space.sm),
                      child: WideReplyCard(
                        text: step.options[o],
                        look: _lookOf(o),
                        ring: o == 0 && _picked == 0 ? _ring : null,
                        onTap: _picked == null ? () => _pick(o) : null,
                      ),
                    ),
                  ),
                if (_picked == null)
                  Center(
                    child: TextButton(
                      onPressed: () => _pick(-1),
                      // (On a page of its own, quiet as on the others.)
                      style: widget.promptAsHeading
                          ? TextButton.styleFrom(
                              foregroundColor: scheme.onSurfaceVariant,
                            )
                          : null,
                      child: Semantics(
                        attributedLabel: german('Weiß nicht'),
                        excludeSemantics: true,
                        child: const Text('Weiß nicht'),
                      ),
                    ),
                  ),
                if (note != null)
                  AnimatedOpacity(
                    opacity: _picked != null ? 1 : 0,
                    duration: context.motion(AppMotion.enter),
                    curve: AppMotion.settle,
                    child: ExcludeSemantics(
                      excluding: _picked == null,
                      child: Padding(
                        padding: const EdgeInsets.only(top: Space.sm),
                        child: GermanText(
                          note,
                          textAlign: TextAlign.center,
                          style: context.text.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                            height: 1.35,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: Space.md, top: Space.xs),
          child: Center(
            child: AnimatedOpacity(
              opacity: _waiting ? 1 : 0,
              duration: context.motion(AppMotion.standard),
              child: IgnorePointer(
                ignoring: !_waiting,
                child: ExcludeSemantics(
                  excluding: !_waiting,
                  child: ContinueButton(onPressed: widget.cues.onNext),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
