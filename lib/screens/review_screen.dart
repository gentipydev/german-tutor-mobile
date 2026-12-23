import 'dart:async';

import 'package:flutter/material.dart';

import '../data/course_state_repository.dart';
import '../grammar/grammar.dart';
import '../grammar/grammar_learner.dart';
import '../grammar/rule_ask.dart';
import '../grammar/rule_practice.dart';
import '../learner/learner_profile.dart';
import '../review/review_cards.dart';
import '../review/review_scheduler.dart';
import '../review/review_session.dart';
import '../theme/app_tokens.dart';
import '../theme/theme_context.dart';
import '../topics/topic_models.dart';
import '../widgets/continue_button.dart';
import '../widgets/course/course_page.dart';
import '../widgets/grammar/grammar_card_view.dart';
import '../widgets/grammar/task_views.dart';
import '../widgets/light.dart';
import '../widgets/notebook/notebook_parts.dart';
import '../widgets/review/recall_card_view.dart';
import '../widgets/spoken_language.dart';
import '../widgets/topics/single_step.dart';
import '../widgets/topics/step_cues.dart';
import '../widgets/topics/topic_card.dart';
import '../widgets/topics/topic_parts.dart';

/// Wiederholen (the course, phase 4): today's cards one by one, two or three
/// minutes of them, in the training's own exercise views and the recall
/// card. Each answer is kept as it is given ([onAnswered]), so leaving half
/// way loses nothing; at the end a quiet "Für heute wiederholt". No score.
class ReviewScreen extends StatefulWidget {
  const ReviewScreen({
    super.key,
    required this.plan,
    required this.cards,
    required this.help,
    required this.onAnswered,
    required this.onClose,
    this.onFinished,
    this.grammar,
    this.learner,
    this.level,
    this.tutor,
    this.fromCard = false,
    this.seed = 1,
    this.clock,
  });

  /// Today's session, as it was when the page opened.
  final ReviewPlan plan;
  final Map<String, KeptCard> cards;

  /// English under the German (A0–A1).
  final bool help;

  /// A card's new schedule, to keep at once.
  final void Function(String key, Map<String, dynamic> state) onAnswered;

  /// The last card was answered.
  final VoidCallback? onFinished;

  /// The grammar cards: a card from the learner's own patterns leads to its
  /// rule, once answered; it opens over the session, which waits. Null, or
  /// no card for a pattern: no such way.
  final GrammarSet? grammar;
  final GrammarLearner? learner;

  /// The learner's level: a rule practised from here asks at it.
  final CefrLevel? level;
  final VoidCallback onClose;

  /// Whose voice comes first where both tutors recorded something.
  final String? tutor;
  final bool fromCard;
  final int seed;
  final DateTime Function()? clock;

  static const finished = 'Für heute wiederholt';
  static const finishedEn = 'Reviewed for today';
  static const nothing = 'Gerade gibt es nichts zu wiederholen.';
  static const nothingEn = 'Nothing to review right now.';
  static const rule = 'Die Regel ansehen';
  static const ruleEn = 'See the rule';

  @override
  State<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends State<ReviewScreen>
    with SingleTickerProviderStateMixin {
  late final _run = ReviewRun(widget.plan, cards: widget.cards);
  late final _check = AnimationController(
    vsync: this,
    duration: TopicCheck.draw,
  );
  final _entered = <int>{};
  bool _told = false;

  /// The card answered, whose rule may be looked at; the rule open now.
  int? _answeredAt;
  GrammarCard? _rule;
  bool _ruleEntered = false;

  DateTime get _now => (widget.clock ?? DateTime.now)();

  /// Whether the learner is at A0 to A2, where a wrong answer is told why.
  bool get _beginner => switch (widget.level) {
    final level? => level.index <= CefrLevel.a2.index,
    null => false,
  };

  @override
  void dispose() {
    _check.dispose();
    super.dispose();
  }

  /// What the card at [at] is asked with (its other options, a rule's
  /// exercise).
  int _seedOf(int at) => widget.seed + 53 * at;

  void _answered(Recall recall) {
    final turn = _run.now, item = turn?.item;
    // (Once: not when the card comes again at the end.)
    if (_run.answer(recall, _now) case (:final key, :final state)?) {
      if (item is RuleCard) {
        // (All of a rule is kept in one card: its practice, its next time.)
        final asked = item.askedWith(turn!.kind, _seedOf(_run.index));
        widget.learner?.recalled(item.pattern, asked.item.mark, recall);
      } else {
        widget.onAnswered(key, state);
        if (item?.pattern case final rule?) {
          widget.learner?.practisedRule(rule, right: recall == Recall.knew);
        }
      }
    }
    setState(() => _answeredAt = _run.index);
  }

  bool _back() {
    if (_rule == null) return false;
    setState(() => _rule = null);
    return true;
  }

  void _next(int from) {
    if (!mounted || _run.index != from) return;
    setState(_run.next);
    if (!_run.finished || _told) return;
    _told = true;
    widget.onFinished?.call();
    if (context.reduceMotion) {
      _check.value = 1;
    } else {
      unawaited(_check.forward());
    }
  }

  @override
  Widget build(BuildContext context) {
    final turn = _run.now;
    return CoursePageFrame(
      onClose: widget.onClose,
      onBack: _back,
      fromCard: widget.fromCard,
      closeLabel: 'Beenden',
      middle: widget.plan.isEmpty
          ? null
          : SessionLine(at: _run.index, of: _run.length),
      child: Stack(
        fit: StackFit.expand,
        children: [
          _switching(
            turn == null
                ? KeyedSubtree(key: const ValueKey('end'), child: _end(context))
                : KeyedSubtree(
                    key: ValueKey('card-${_run.index}'),
                    child: _card(turn, _run.index),
                  ),
          ),
          _switching(switch (_rule) {
            null => const IgnorePointer(
              key: ValueKey('no rule'),
              child: SizedBox.expand(),
            ),
            final rule => ColoredBox(
              key: ValueKey('rule-${rule.key}'),
              color: solidGlass(context),
              child: GrammarCardView(
                card: rule,
                help: widget.help,
                level: switch (widget.level) {
                  final level? => TopicLevel.ofLearner(level),
                  null => null,
                },
                learner: widget.learner,
                doneText: 'Zurück',
                cues: StepCues(
                  active: true,
                  entered: _ruleEntered,
                  onEntered: () => _ruleEntered = true,
                  onNext: _back,
                ),
                onDone: () {},
              ),
            ),
          }),
        ],
      ),
    );
  }

  Widget _switching(Widget child) => AnimatedSwitcher(
    duration: context.motion(AppMotion.standard),
    switchInCurve: AppMotion.curveEnter,
    switchOutCurve: Curves.easeOut,
    layoutBuilder: (current, before) =>
        Stack(fit: StackFit.expand, children: [...before, ?current]),
    child: child,
  );

  Widget _card(ReviewTurn turn, int at) {
    final seed = _seedOf(at);
    final cues = StepCues(
      active: at == _run.index && _rule == null,
      entered: _entered.contains(at),
      onEntered: () => _entered.add(at),
      onNext: () => _next(at),
    );
    final rule = widget.grammar?[turn.item.pattern];
    final view = switch (turn.item.stepFor(turn.kind, seed)) {
      final RecallPrompt prompt => RecallCardView(
        prompt: prompt,
        help: widget.help,
        cues: cues,
        tutor: widget.tutor,
        onRecall: _answered,
      ),
      RuleAsk(:final task?, stage: RuleStage.say) => SayTaskView(
        task: task,
        help: widget.help,
        seed: seed,
        cues: cues,
        onRecall: _answered,
      ),
      RuleAsk(:final task?) => WriteTaskView(
        task: task,
        rule: turn.item.pattern!,
        help: widget.help,
        seed: seed,
        cues: cues,
        onAnswer: _answered,
      ),
      RuleAsk(:final step?) || final TopicStep step => SingleStepView(
        step: step,
        help: widget.help,
        seed: seed,
        cues: cues,
        tutor: widget.tutor,
        rule: turn.item.pattern,
        explains: _beginner,
        onAnswer: (right) => _answered(right ? Recall.knew : Recall.notYet),
      ),
      final other => throw StateError('no view for $other'),
    };
    if (rule == null) return view;
    final shown = _answeredAt == at;
    return Column(
      children: [
        // (Which rule its own card is about, as on the grammar card.)
        if (turn.item case RuleCard(:final card))
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.sm),
            child: Align(
              alignment: Alignment.centerLeft,
              child: GermanText(
                card.titleDe,
                maxLines: 1,
                style: context.text.labelMedium?.copyWith(
                  color: context.colors.onSurfaceVariant,
                ),
              ),
            ),
          ),
        Expanded(child: view),
        // (Its room is kept; not there for anyone before the answer.)
        Visibility(
          visible: shown,
          maintainSize: true,
          maintainAnimation: true,
          maintainState: true,
          child: AnimatedOpacity(
            opacity: shown ? 1 : 0,
            duration: context.motion(AppMotion.standard),
            child: TextButton(
              onPressed: () => setState(() {
                _rule = rule;
                _ruleEntered = false;
              }),
              child: Semantics(
                attributedLabel: german(ReviewScreen.rule),
                excludeSemantics: true,
                child: Column(
                  children: [
                    const Text(ReviewScreen.rule),
                    if (widget.help) const HelpLine(ReviewScreen.ruleEn),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: Space.sm),
      ],
    );
  }

  Widget _end(BuildContext context) {
    final empty = widget.plan.isEmpty;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(Space.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!empty) ...[
              LightRing(
                progress: _check,
                color: context.tutorColors.success,
                reach: 26,
                child: SizedBox.square(
                  dimension: 72,
                  child: Center(child: TopicCheck(progress: _check, size: 44)),
                ),
              ),
              const SizedBox(height: Space.md),
            ],
            Semantics(
              liveRegion: true,
              child: GermanText(
                empty ? ReviewScreen.nothing : ReviewScreen.finished,
                textAlign: TextAlign.center,
                style: context.text.titleLarge?.copyWith(
                  color: context.colors.onSurface,
                ),
              ),
            ),
            if (widget.help)
              HelpLine(
                empty ? ReviewScreen.nothingEn : ReviewScreen.finishedEn,
              ),
            const SizedBox(height: Space.lg),
            ContinueButton(onPressed: widget.onClose, text: 'Fertig'),
          ],
        ),
      ),
    );
  }
}

/// How far a session is: a short fine line that fills, calmly.
class SessionLine extends StatelessWidget {
  const SessionLine({super.key, required this.at, required this.of});

  final int at, of;

  static const size = Size(150, 4);

  @override
  Widget build(BuildContext context) {
    final share = of == 0 ? 1.0 : (at / of).clamp(0.0, 1.0);
    final ink = context.colors.primary;
    return Semantics(
      attributedLabel: german(at >= of ? 'Fertig' : 'Karte ${at + 1} von $of'),
      child: Container(
        width: size.width,
        height: size.height,
        alignment: Alignment.centerLeft,
        decoration: BoxDecoration(
          color: ink.withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(size.height / 2),
        ),
        child: AnimatedContainer(
          duration: context.motion(AppMotion.enter),
          curve: AppMotion.settle,
          width: size.width * share,
          height: size.height,
          decoration: BoxDecoration(
            color: ink.withValues(alpha: 0.75),
            borderRadius: BorderRadius.circular(size.height / 2),
          ),
        ),
      ),
    );
  }
}
