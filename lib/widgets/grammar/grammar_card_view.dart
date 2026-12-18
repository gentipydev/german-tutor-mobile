import 'dart:async';

import 'package:flutter/material.dart';

import '../../grammar/grammar.dart';
import '../../grammar/grammar_learner.dart';
import '../../pieces/piece_views.dart';
import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../continue_button.dart';
import '../light.dart';
import '../notebook/notebook_parts.dart';
import '../notebook/practice_section.dart';
import '../progress_dot.dart';
import '../spoken_language.dart';
import '../topics/single_step.dart';
import '../topics/step_cues.dart';
import '../topics/topic_card.dart';
import '../topics/topic_parts.dart';
import 'grammar_example_view.dart';

enum _Phase { rule, exercises, done }

/// A grammar card (the course, phase 4): its rule, two examples that show
/// it by motion, one from the learner's own conversations when they have
/// one ("Aus deinen Gesprächen"), then "Üben": its three or four exercises,
/// one at a time in the training's own views, and a quiet "Geübt" at the
/// end. No score: the exercises count for the card alone.
///
/// Fill the page with it: a unit's Grammatik station, or the Grammatik
/// page. [cues] says when it is shown and how to go on from it.
class GrammarCardView extends StatefulWidget {
  const GrammarCardView({
    super.key,
    required this.card,
    required this.help,
    required this.cues,
    required this.onDone,
    this.learner,
    this.seed = 1,
    this.doneText = 'Weiter',
  });

  final GrammarCard card;

  /// English under the German (A0–A1).
  final bool help;
  final StepCues cues;

  /// The learner has answered its exercises (each time they finish).
  final VoidCallback onDone;

  /// The learner's own examples and marks; null: none known.
  final GrammarLearner? learner;
  final int seed;

  /// What the button at its end says.
  final String doneText;

  static const practise = 'Üben';
  static const practised = 'Geübt';
  static const own = 'Aus deinen Gesprächen';
  static const ownEn = 'From your conversations';
  static const again = 'Noch einmal';

  @override
  State<GrammarCardView> createState() => _GrammarCardViewState();
}

class _GrammarCardViewState extends State<GrammarCardView>
    with TickerProviderStateMixin {
  late final _in = AnimationController(vsync: this, duration: RiseIn.total(5));
  late final _check = AnimationController(
    vsync: this,
    duration: TopicCheck.draw,
  );
  var _phase = _Phase.rule;
  bool _begun = false;
  int _at = 0, _go = 0;
  final _entered = <int>{};

  /// As the card was opened: the mark doesn't appear under the learner's
  /// eyes before the end says it.
  late final bool _wasPractised =
      widget.learner?.practised(widget.card.key) ?? false;

  @override
  void initState() {
    super.initState();
    widget.cues.back?.add(_back);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _begin();
  }

  @override
  void didUpdateWidget(GrammarCardView old) {
    super.didUpdateWidget(old);
    if (old.cues.back != widget.cues.back) {
      old.cues.back?.remove(_back);
      widget.cues.back?.add(_back);
    }
    _begin();
  }

  @override
  void dispose() {
    widget.cues.back?.remove(_back);
    _in.dispose();
    _check.dispose();
    super.dispose();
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

  /// Back from the exercises leads to the rule first.
  bool _back() {
    if (_phase != _Phase.exercises || !widget.cues.active) return false;
    setState(() => _phase = _Phase.rule);
    return true;
  }

  void _practise() => setState(() {
    _phase = _Phase.exercises;
    _at = 0;
    _go++;
    _entered.clear();
    _check.value = 0;
  });

  void _next() {
    if (!mounted || _phase != _Phase.exercises) return;
    if (_at + 1 < widget.card.exercises.length) {
      setState(() => _at++);
      return;
    }
    setState(() => _phase = _Phase.done);
    widget.learner?.practisedNow(widget.card.key);
    widget.onDone();
    if (context.reduceMotion) {
      _check.value = 1;
    } else {
      unawaited(_check.forward(from: 0));
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: context.motion(AppMotion.standard),
    switchInCurve: AppMotion.curveEnter,
    switchOutCurve: Curves.easeOut,
    layoutBuilder: (current, before) =>
        Stack(fit: StackFit.expand, children: [...before, ?current]),
    child: switch (_phase) {
      _Phase.rule => KeyedSubtree(
        key: const ValueKey('rule'),
        child: _rule(context),
      ),
      _Phase.exercises => KeyedSubtree(
        key: ValueKey('exercise $_go $_at'),
        child: _exercise(context),
      ),
      _Phase.done => KeyedSubtree(
        key: const ValueKey('done'),
        child: _done(context),
      ),
    },
  );

  // ---- The rule --------------------------------------------------------------------

  Widget _rule(BuildContext context) {
    final card = widget.card;
    final own = widget.learner?.ownExample(card.key);
    final firstIn = RiseIn.total(3);
    Widget rise(int i, Widget child) =>
        RiseIn(progress: _in, index: i, count: 5, child: child);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: StepHeading(
                card.titleDe,
                english: 'Grammar',
                help: widget.help,
              ),
            ),
            if (_wasPractised)
              Padding(
                padding: const EdgeInsets.only(right: Space.lg),
                child: PractisedMark(help: widget.help),
              ),
          ],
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
                rise(
                  0,
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      GermanText(
                        card.ruleDe,
                        style: context.text.bodyLarge?.copyWith(
                          color: context.colors.onSurface,
                          height: 1.4,
                        ),
                      ),
                      if (widget.help && card.ruleEn.isNotEmpty) ...[
                        const SizedBox(height: Space.xs),
                        HelpLine(card.ruleEn),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: Space.md),
                for (final (i, e) in card.examples.indexed)
                  rise(
                    i + 1,
                    Padding(
                      padding: const EdgeInsets.only(bottom: Space.sm + 2),
                      // (Drawn by its type's builder in the piece registry.)
                      child: PieceViews.part(
                        'grammar.example',
                        e,
                        PartScene(
                          help: widget.help,
                          play: _begun,
                          // Each once the one before it is through.
                          delay:
                              firstIn +
                              [
                                for (final before in card.examples.take(i))
                                  GrammarExampleView.lengthOf(before),
                              ].fold(Duration.zero, (a, b) => a + b),
                        ),
                      ),
                    ),
                  ),
                if (own != null)
                  rise(
                    3,
                    Padding(
                      padding: const EdgeInsets.only(top: Space.xs),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SectionHeading(
                            GrammarCardView.own,
                            help: widget.help ? GrammarCardView.ownEn : null,
                          ),
                          SaidAndCorrect(
                            said: own.said,
                            correct: own.correct,
                            ink: context.colors.onSurfaceVariant,
                          ),
                        ],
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
            child: rise(
              4,
              ContinueButton(
                onPressed: _practise,
                text: GrammarCardView.practise,
              ),
            ),
          ),
        ),
      ],
    );
  }

  // ---- The exercises ---------------------------------------------------------------

  Widget _exercise(BuildContext context) {
    final exercises = widget.card.exercises;
    final at = _at;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.sm),
          child: Row(
            children: [
              Expanded(
                child: GermanText(
                  widget.card.titleDe,
                  maxLines: 1,
                  style: context.text.labelMedium?.copyWith(
                    color: context.colors.onSurfaceVariant,
                  ),
                ),
              ),
              Semantics(
                attributedLabel: german(
                  'Übung ${at + 1} von ${exercises.length}',
                ),
                child: ProgressDots(
                  marks: [
                    for (var i = 0; i < exercises.length; i++)
                      i < at
                          ? StepMark.done
                          : i == at
                          ? StepMark.current
                          : StepMark.waiting,
                  ],
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: SingleStepView(
            step: exercises[at],
            help: widget.help,
            seed: widget.seed + 31 * at + 7 * _go,
            cues: StepCues(
              active: widget.cues.active && _phase == _Phase.exercises,
              entered: _entered.contains(at),
              onEntered: () => _entered.add(at),
              onNext: () {
                if (at == _at) _next();
              },
            ),
            onAnswer: (_) {},
          ),
        ),
      ],
    );
  }

  // ---- Geübt -------------------------------------------------------------------------

  Widget _done(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(Space.lg),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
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
          Semantics(
            liveRegion: true,
            child: GermanText(
              GrammarCardView.practised,
              style: context.text.titleLarge?.copyWith(
                color: context.colors.onSurface,
              ),
            ),
          ),
          if (widget.help) const HelpLine('Practised'),
          const SizedBox(height: Space.xs),
          GermanText(
            widget.card.titleDe,
            textAlign: TextAlign.center,
            style: context.text.bodyMedium?.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: Space.lg),
          ContinueButton(onPressed: widget.cues.onNext, text: widget.doneText),
          TextButton(
            onPressed: _practise,
            child: Semantics(
              attributedLabel: german(GrammarCardView.again),
              excludeSemantics: true,
              child: const Text(GrammarCardView.again),
            ),
          ),
        ],
      ),
    ),
  );
}

/// "geübt": the quiet mark of a grammar card the learner has practised.
class PractisedMark extends StatelessWidget {
  const PractisedMark({super.key, required this.help});

  final bool help;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      const ExcludeSemantics(
        child: TopicCheck(progress: kAlwaysCompleteAnimation, size: 14),
      ),
      const SizedBox(width: Space.xs),
      GermanText(
        'geübt',
        style: context.text.labelMedium?.copyWith(
          color: context.tutorColors.success,
        ),
      ),
    ],
  );
}
