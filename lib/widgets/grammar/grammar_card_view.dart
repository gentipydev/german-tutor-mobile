import 'dart:async';

import 'package:flutter/material.dart';

import '../../grammar/grammar.dart';
import '../../grammar/grammar_learner.dart';
import '../../grammar/practice.dart';
import '../../grammar/rule_ask.dart';
import '../../grammar/rule_practice.dart';
import '../../grammar/rule_task.dart';
import '../../grammar/scene.dart';
import '../../pieces/piece_views.dart';
import '../../review/review_scheduler.dart' show Recall;
import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../../topics/topic_models.dart';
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
import 'answer_parts.dart';
import 'grammar_example_view.dart';
import 'practice_ring.dart';
import 'showcase_foot.dart';
import 'stage/rule_scene_view.dart' show ShowcaseController;
import 'task_views.dart';

enum _Phase { rule, exercises, done }

/// One exercise of a round: a step to pick or build, or a task to write or say;
/// what the learner's marks know it by (null: one of the card's own, from a set
/// without practice).
class _Asked {
  const _Asked(this.stage, {this.step, this.task, this.mark});

  final RuleStage stage;
  final TopicStep? step;
  final RuleTask? task;
  final String? mark;
}

/// A grammar card (the course, phase 4; the stage and the rounds since
/// 2026-12-21): the rule as a sentence to press, one key for each of its
/// states (`RuleSceneView`). The rule in words is one tap away ("Regel
/// lesen"), with something from the learner's own conversations when they have
/// it ("Aus deinen Gesprächen").
///
/// Then "Üben": a round of six exercises at their level, drawn anew each time
/// ([PracticeRound]), one at a time in the training's own views, each showing
/// its rule once it's answered. It works from the start, and fills with the
/// accent once every key was pressed. At the end a quiet "Geübt" in the ring
/// of how much of the rule is practised. No score: the exercises count for the
/// card alone.
///
/// At A0 to A2 a rule that goes well is asked in harder and harder ways
/// ([RuleStage]): picked, built, written, said aloud; the end of a round says
/// what comes next time.
///
/// A card from a set without scene or practice (an older backend's) shows the
/// rule in words and its two examples, and asks its three or four exercises.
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
    this.level,
    this.learner,
    this.seed = 1,
    this.doneText = 'Weiter',
  });

  final GrammarCard card;

  /// English under the German (A0–A1).
  final bool help;

  /// The level its rounds are drawn at; null: A1 with [help], else A2.
  final TopicLevel? level;
  final StepCues cues;

  /// The learner has answered its exercises (each time they finish).
  final VoidCallback onDone;

  /// The learner's own examples and marks; null: none known.
  final GrammarLearner? learner;
  final int seed;

  /// What the button at its end says.
  final String doneText;

  static const practise = 'Üben';
  static const read = 'Regel lesen';
  static const readEn = 'Read the rule';
  static const practised = 'Geübt';
  static const own = 'Aus deinen Gesprächen';
  static const ownEn = 'From your conversations';
  static const again = 'Noch einmal';
  static const anotherRound = 'Noch eine Runde';

  /// After a round in which something was missed.
  static const comesBack = 'Was noch schwer war, kommt bald wieder.';
  static const comesBackEn = 'What was hard comes back soon.';

  /// After a round that went well: how the rule is asked from now on.
  static const nextTime = {
    RuleStage.build: (
      'Nächstes Mal: Sätze bauen.',
      'Next time: building sentences.',
    ),
    RuleStage.write: (
      'Nächstes Mal: selbst schreiben.',
      'Next time: writing it yourself.',
    ),
    RuleStage.say: ('Nächstes Mal: laut sagen.', 'Next time: saying it aloud.'),
  };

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

  /// The round being asked, and how many of it were missed.
  var _round = const <_Asked>[];
  int _missed = 0;

  /// How the rule is asked from now on, once a round has moved it on.
  RuleStage? _movedTo;

  /// What the learner has done of the card, this visit's answers with it (the
  /// learner's own may be a moment behind, or there is none).
  late PracticeMarks _marks =
      widget.learner?.marksOf(widget.card.key) ?? PracticeMarks.none;

  TopicLevel get _level =>
      widget.level ?? (widget.help ? TopicLevel.a1 : TopicLevel.a2);

  double get _share =>
      PracticeRound.share(widget.card.practice, level: _level, marks: _marks);

  /// How much was practised as the card was opened, and before the round
  /// being asked: the ring never grows under the learner's eyes before the
  /// end says it.
  late final double _opened = _share;
  double _before = 0;

  /// What the showcase has shown.
  final _showcase = ShowcaseController();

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
    _showcase.dispose();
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

  void _practise() {
    _showcase.leave();
    setState(_draw);
  }

  /// A new round.
  void _draw() {
    _phase = _Phase.exercises;
    _at = 0;
    _go++;
    _entered.clear();
    _check.value = 0;
    _missed = 0;
    _before = _share;
    _movedTo = null;
    final asks = RuleAsk.round(
      widget.card.practice,
      rule: widget.card.key,
      level: _level,
      stage: _beginner ? _stage : RuleStage.choose,
      marks: _marks,
      seed: widget.seed + 7 * _go + 101 * _marks.times,
    );
    _round = asks.isEmpty
        ? [
            for (final step in widget.card.exercises)
              _Asked(RuleStage.choose, step: step),
          ]
        : [
            for (final ask in asks)
              _Asked(
                ask.stage,
                step: ask.step,
                task: ask.task,
                mark: ask.item.mark,
              ),
          ];
  }

  /// How the rule is asked now.
  RuleStage get _stage =>
      widget.learner?.practiceOf(widget.card.key).stage ?? RuleStage.choose;

  void _answered(_Asked asked, bool right) {
    if (!right) _missed++;
    if (asked.mark case final mark?) {
      _marks = _marks.answered(mark, right: right);
      widget.learner?.answered(widget.card.key, mark, right: right);
    }
  }

  void _next() {
    if (!mounted || _phase != _Phase.exercises) return;
    if (_at + 1 < _round.length) {
      setState(() => _at++);
      return;
    }
    setState(() {
      _phase = _Phase.done;
      _marks = _marks.finished();
    });
    final was = _stage;
    widget.learner?.practisedNow(widget.card.key, how: _outcome);
    if (_stage.index > was.index) setState(() => _movedTo = _stage);
    widget.onDone();
    if (context.reduceMotion) {
      _check.value = 1;
    } else {
      unawaited(_check.forward(from: 0));
    }
  }

  /// Whether the learner is at A0 to A2, where rules come back in the review and
  /// a wrong answer is told why.
  bool get _beginner => _level.index <= TopicLevel.a2.index;

  /// How the round went, for the review; null: not one of the card's practice.
  Recall? get _outcome => widget.card.practice.isEmpty || !_beginner
      ? null
      : PracticeRound.outcome(
          right: _round.length - _missed,
          of: _round.length,
        );

  @override
  Widget build(BuildContext context) => OneThenNext(
    child: switch (_phase) {
      _Phase.rule => KeyedSubtree(
        key: const ValueKey('rule'),
        child: _rule(context),
      ),
      _Phase.exercises => KeyedSubtree(
        key: ValueKey('round $_go'),
        child: _exercises(context),
      ),
      _Phase.done => KeyedSubtree(
        key: const ValueKey('done'),
        child: _done(context),
      ),
    },
  );

  // ---- The rule --------------------------------------------------------------------

  Widget _rule(BuildContext context) => switch (widget.card.scene) {
    final scene? => _showcasePage(context, scene),
    null => _plainRule(context),
  };

  Widget _rise(int i, Widget child) =>
      RiseIn(progress: _in, index: i, count: 5, child: child);

  /// Its title, and the ring of what is practised. (No English under it: that
  /// is behind the page's "EN".)
  Widget _heading(BuildContext context, {required bool help}) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(
        child: StepHeading(widget.card.titleDe, english: 'Grammar', help: help),
      ),
      if (_opened > 0)
        Padding(
          padding: const EdgeInsets.only(right: Space.lg),
          child: widget.card.practice.isEmpty
              ? PractisedMark(help: widget.help)
              : PracticeRing(share: _opened),
        ),
    ],
  );

  /// The rule to press: the sentence and its keys have the page, and its foot
  /// stands under the thumb.
  Widget _showcasePage(BuildContext context, RuleScene scene) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _heading(context, help: false),
      Expanded(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: Space.lg),
          child: _rise(
            0,
            PieceViews.part(
              'grammar.scene',
              scene,
              PartScene(
                rule: widget.card.key,
                help: widget.help,
                play: _begun,
                delay: RiseIn.total(1),
                // (Back from a round, too: it has been pressed.)
                filled: _opened > 0 || _go > 0,
                showcase: _showcase,
              ),
            ),
          ),
        ),
      ),
      _rise(
        1,
        ListenableBuilder(
          listenable: _showcase,
          builder: (context, _) => ShowcaseFoot(
            filled: _opened > 0 || _go > 0 || _showcase.allSeen,
            help: widget.help,
            onPractise: _practise,
            onRead: () => _read(context),
          ),
        ),
      ),
    ],
  );

  /// The rule in words, on a card from below.
  void _read(BuildContext context) {
    final own = widget.learner?.ownExample(widget.card.key);
    unawaited(
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (context) => SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              Space.lg,
              Space.xs,
              Space.lg,
              Space.lg,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _words(context),
                if (own != null)
                  Padding(
                    padding: const EdgeInsets.only(top: Space.md),
                    child: _own(context, own),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Something the learner said themselves, and how it is right.
  Widget _own(BuildContext context, OwnExample own) => Column(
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
  );

  /// A card without a scene: the rule in words, and its examples.
  Widget _plainRule(BuildContext context) {
    final own = widget.learner?.ownExample(widget.card.key);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _heading(context, help: widget.help),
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
                _rise(0, _words(context)),
                const SizedBox(height: Space.md),
                ..._examples(_rise),
                if (own != null)
                  _rise(
                    3,
                    Padding(
                      padding: const EdgeInsets.only(top: Space.xs),
                      child: _own(context, own),
                    ),
                  ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: Space.md, top: Space.xs),
          child: Center(
            child: _rise(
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

  /// The rule in words.
  Widget _words(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      GermanText(
        widget.card.ruleDe,
        style: context.text.bodyLarge?.copyWith(
          color: context.colors.onSurface,
          height: 1.4,
        ),
      ),
      if (widget.help && widget.card.ruleEn.isNotEmpty) ...[
        const SizedBox(height: Space.xs),
        HelpLine(widget.card.ruleEn),
      ],
    ],
  );

  /// A card without a scene: its two examples, each once the one before it
  /// is through.
  List<Widget> _examples(Widget Function(int, Widget) rise) {
    final examples = widget.card.examples;
    return [
      for (final (i, e) in examples.indexed)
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
                delay:
                    RiseIn.total(3) +
                    [
                      for (final before in examples.take(i))
                        GrammarExampleView.lengthOf(before),
                    ].fold(Duration.zero, (a, b) => a + b),
              ),
            ),
          ),
        ),
    ];
  }

  // ---- The exercises ---------------------------------------------------------------

  Widget _exercises(BuildContext context) {
    final at = _at;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // (It stays as the exercises change under it: the pill moves on.)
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
                attributedLabel: german('Übung ${at + 1} von ${_round.length}'),
                child: ProgressDots(
                  marks: [
                    for (var i = 0; i < _round.length; i++)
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
          child: OneThenNext(
            child: KeyedSubtree(
              key: ValueKey('exercise $_go $at'),
              child: _exercise(at),
            ),
          ),
        ),
      ],
    );
  }

  Widget _exercise(int at) {
    final asked = _round[at];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [Expanded(child: _page(asked, at))],
    );
  }

  /// The page of one exercise, by the way it is asked.
  Widget _page(_Asked asked, int at) {
    final seed = widget.seed + 31 * at + 7 * _go;
    final rule = widget.card.key;
    final cues = StepCues(
      active: widget.cues.active && _phase == _Phase.exercises,
      entered: _entered.contains(at),
      onEntered: () => _entered.add(at),
      onNext: () {
        if (at == _at) _next();
      },
    );
    return switch (asked) {
      _Asked(:final task?, stage: RuleStage.say) => SayTaskView(
        task: task,
        help: widget.help,
        seed: seed,
        cues: cues,
        onRecall: (recall) => _answered(asked, recall == Recall.knew),
      ),
      _Asked(:final task?) => WriteTaskView(
        task: task,
        rule: rule,
        help: widget.help,
        seed: seed,
        cues: cues,
        onAnswer: (recall) => _answered(asked, recall == Recall.knew),
      ),
      _ => SingleStepView(
        step: asked.step!,
        help: widget.help,
        seed: seed,
        cues: cues,
        rule: rule,
        explains: _beginner,
        onAnswer: (right) => _answered(asked, right),
      ),
    };
  }

  // ---- Geübt -------------------------------------------------------------------------

  Widget _done(BuildContext context) {
    final rounds = widget.card.practice.isNotEmpty;
    final after = _share;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(Space.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // The ring goes on from where it stood; closed, light leaves it.
            LightRing(
              progress: after >= 1 ? _check : kAlwaysDismissedAnimation,
              color: context.tutorColors.success,
              reach: 26,
              child: AnimatedBuilder(
                animation: _check,
                builder: (context, child) => rounds
                    ? PracticeRing(
                        share:
                            _before +
                            (after - _before) *
                                AppMotion.settle.transform(_check.value),
                        size: 84,
                        stroke: 3,
                        child: child,
                      )
                    : SizedBox.square(dimension: 84, child: child),
                child: Center(child: TopicCheck(progress: _check, size: 40)),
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
            if (rounds && _missed > 0) ...[
              const SizedBox(height: Space.md),
              GermanText(
                GrammarCardView.comesBack,
                textAlign: TextAlign.center,
                style: context.text.bodyMedium?.copyWith(
                  color: context.colors.onSurface,
                ),
              ),
              if (widget.help)
                const HelpLine(
                  GrammarCardView.comesBackEn,
                  textAlign: TextAlign.center,
                ),
            ] else if (GrammarCardView.nextTime[_movedTo]
                case (final de, final en)?) ...[
              const SizedBox(height: Space.md),
              GermanText(
                de,
                textAlign: TextAlign.center,
                style: context.text.bodyMedium?.copyWith(
                  color: context.colors.onSurface,
                ),
              ),
              if (widget.help) HelpLine(en, textAlign: TextAlign.center),
            ],
            const SizedBox(height: Space.lg),
            ContinueButton(
              onPressed: widget.cues.onNext,
              text: widget.doneText,
            ),
            TextButton(
              onPressed: _practise,
              child: Semantics(
                attributedLabel: german(_againText),
                excludeSemantics: true,
                child: Text(_againText),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String get _againText => widget.card.practice.isEmpty
      ? GrammarCardView.again
      : GrammarCardView.anotherRound;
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
