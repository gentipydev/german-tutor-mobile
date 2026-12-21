import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../grammar/scene.dart';
import '../../grammar/why_wrong.dart';
import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../../topics/topic_models.dart';
import '../continue_button.dart';
import '../grammar/answer_parts.dart';
import '../grammar/rule_words.dart';
import '../grammar/stage/stage_layout.dart';
import '../grammar/stage/stage_painter.dart';
import '../grammar/stage/stage_pose.dart';
import '../notebook/notebook_parts.dart';
import '../placement/answer_card.dart';
import '../placement/placement_metrics.dart';
import '../speech_bubble.dart';
import '../spoken_language.dart';
import 'reading_view.dart';
import 'reply_card.dart';
import 'step_cues.dart';
import 'topic_parts.dart';

/// The right sentence of three (B1–C2): the formal one, the fitting opinion
/// phrase, the near-synonym, the idiom, the style. What it practises above
/// it ([TopicSkill.heading]); the prompt; the sentence it's about, on its
/// paper; three sentences (words wrapping) and "Weiß nicht". Right: sage
/// and one ring of light, and the page goes on by itself; wrong: it fades
/// where it is and the right one lights up; then why ([ChoiceStep.note])
/// and "Weiter".
///
/// On a grammar card (2026-12-21) the rule then shows itself in the right
/// sentence ([ChoiceStep.show]): the verb is marked and "2" stands under it,
/// and a few words under the answers say why.
class ChoiceStepView extends StatefulWidget {
  const ChoiceStepView({
    super.key,
    required this.step,
    required this.seed,
    required this.cues,
    required this.onAnswer,
    this.help = false,
    this.promptAsHeading = false,
    this.rule,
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

  /// The grammar rule it tests, for a learner who is told why a wrong answer
  /// is wrong; null: nothing is said of it.
  final String? rule;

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

  /// The rule's sign in the right sentence.
  late final _sign = AnimationController(
    vsync: this,
    duration: StageTiming.sign,
  );

  /// The pick (-1 "Weiß nicht"); null while open.
  int? _picked;
  bool _begun = false, _waiting = false, _ruled = false;

  /// Why the pick is wrong, where that can be said.
  RuleReason? _why;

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
    _sign.dispose();
    super.dispose();
  }

  /// The rule shows itself; after a right answer the page then goes on by
  /// itself, once what it says can have been read.
  void _rule(RuleShow show, {required bool right}) {
    final reduce = context.reduceMotion;
    final at = reduce ? Duration.zero : TopicTiming.ruleAfter;
    after(at, () {
      setState(() => _waiting = _ruled = true);
      if (reduce) {
        _sign.value = 1;
      } else {
        unawaited(_sign.forward());
      }
    });
    if (right) {
      afterIfStill(
        at + TopicTiming.reading(show.de, widget.help ? show.en : ''),
        widget.cues.onNext,
      );
    }
  }

  void _pick(int option) {
    if (_picked != null) return;
    final right = option == 0;
    if (widget.rule case final rule? when option > 0) {
      final options = widget.step.options;
      _why = WhyWrong.sentence(
        rule: rule,
        right: options.first,
        chosen: options[option],
        show: widget.step.show,
      );
    }
    setState(() => _picked = option);
    widget.onAnswer(right);
    if (widget.step.show case final show?) {
      if (right) {
        unawaited(HapticFeedback.lightImpact());
        if (!context.reduceMotion) {
          after(TopicTiming.ringAfter, () => unawaited(_ring.forward(from: 0)));
        }
      }
      return _rule(show, right: right);
    }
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

  /// Whether [sign] draws something under its words.
  static bool _hangs(RuleSign sign) => switch (sign) {
    RuleSign.light || RuleSign.article => false,
    _ => true,
  };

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
                      child: step.show == null
                          ? WideReplyCard(
                              text: step.options[o],
                              look: _lookOf(o),
                              ring: o == 0 && _picked == 0 ? _ring : null,
                              onTap: _picked == null ? () => _pick(o) : null,
                            )
                          : _SignedReply(
                              text: step.options[o],
                              show: o == 0 ? step.show : null,
                              hangs: _hangs(step.show!.sign),
                              sign: _sign,
                              look: _lookOf(o),
                              ring: o == 0 && _picked == 0 ? _ring : null,
                              onTap: _picked == null ? () => _pick(o) : null,
                            ),
                    ),
                  ),
                if (step.show case final show?)
                  // (The words that say why stand where "Weiß nicht" was.)
                  Stack(
                    alignment: Alignment.topCenter,
                    children: [
                      UnsureButton(
                        shown: _picked == null,
                        onPressed: () => _pick(-1),
                      ),
                      Padding(
                        padding: const EdgeInsets.only(top: Space.sm),
                        child: AnswerWords(
                          shown: _ruled,
                          child: AnswerReason(
                            show: show,
                            why: _why,
                            help: widget.help,
                          ),
                        ),
                      ),
                    ],
                  )
                else if (_picked == null)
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
                  )
                else if (_why case final why?)
                  Padding(
                    padding: const EdgeInsets.only(top: Space.sm),
                    child: AnswerWords(
                      shown: true,
                      child: AnswerReason(
                        show: null,
                        why: why,
                        help: widget.help,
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

/// An answer in which a rule can show itself: a [ReplyCard] as wide as its
/// place, its sentence set by the stage, with room under its lines for a line
/// or a tag from the start ([hangs]; the same for every answer, so none gives
/// itself away).
class _SignedReply extends StatelessWidget {
  const _SignedReply({
    required this.text,
    required this.show,
    required this.hangs,
    required this.sign,
    required this.look,
    required this.ring,
    required this.onTap,
  });

  final String text;

  /// What the rule shows in it, as [sign] runs; null: nothing.
  final RuleShow? show;
  final bool hangs;
  final Animation<double> sign;
  final CardLook look;
  final Animation<double>? ring;
  final VoidCallback? onTap;

  /// Above and below its sentence, and between two lines of it (what hangs
  /// there grows with the text).
  static const _around = (hangs: 21.0, plain: 12.0);
  static const _between = (hangs: 15.0, plain: 2.0);

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth;
      final scaler = MediaQuery.textScalerOf(context);
      final measure = StageMeasure(
        style: PlacementMetrics.replyStyle(context.text),
        scaler: scaler,
      );
      final below = hangs ? _between.hangs : _between.plain;
      final layout = StageLayout.of(
        [SceneFrame.of(text, show: show)],
        measure: measure,
        maxWidth: width - PlacementMetrics.replyPadding.horizontal,
        below: below,
      );
      // (The last line's room is the card's own.)
      final height = layout.size.height - below * scaler.scale(1);
      final colors = StageColors.of(context);
      return ReplyCard(
        text: text,
        size: Size(
          width,
          math
              .max(
                PlacementMetrics.tapHeight,
                height +
                    2 *
                        (hangs
                            ? _around.hangs * scaler.scale(1)
                            : _around.plain),
              )
              .ceilToDouble(),
        ),
        look: look,
        ring: ring,
        onTap: onTap,
        words: (ink) => AnimatedBuilder(
          animation: sign,
          builder: (context, _) => CustomPaint(
            size: Size(layout.size.width, height),
            painter: StagePainter(
              pose: StagePose.between(
                null,
                layout.frames.single,
                sign.value,
                measure,
              ),
              measure: measure,
              colors: colors.withInk(ink),
              tag: context.text.labelMedium!.copyWith(height: 1.2),
            ),
          ),
        ),
      );
    },
  );
}
