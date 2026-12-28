import 'dart:async';

import 'package:flutter/material.dart';

import '../../grammar/grammar.dart';
import '../../grammar/grammar_learner.dart';
import '../../grammar/practice.dart';
import '../../grammar/round_line.dart';
import '../../grammar/rule_ask.dart';
import '../../grammar/rule_practice.dart';
import '../../grammar/scene.dart';
import '../../pieces/piece_views.dart';
import '../../review/review_scheduler.dart' show Recall;
import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../../topics/topic_models.dart';
import '../continue_button.dart';
import '../exercise/page_turn.dart';
import '../notebook/notebook_parts.dart';
import '../progress_dot.dart';
import '../spoken_language.dart';
import '../topics/step_cues.dart';
import '../topics/step_swipe.dart';
import '../topics/topic_card.dart';
import '../topics/topic_parts.dart';
import 'answer_parts.dart';
import 'grammar_example_view.dart';
import 'place_play_view.dart';
import 'practice_ring.dart';
import 'read_aloud_switch.dart';
import 'round_end.dart';
import 'rule_ask_view.dart';
import 'showcase_foot.dart';
import 'stage/rule_scene_view.dart' show ShowcaseController;

enum _Phase { rule, play, exercises, done }

/// One round: what it asks, each in its way ([RuleAsk]), and how it has gone so
/// far.
class _Round {
  _Round(this.asked, {required this.go, required this.before});

  final List<RuleAsk> asked;

  /// Which one it is of this visit.
  final int go;

  /// How much of the rule was practised before it.
  final double before;

  /// The exercise that is asked; as many as there are: it is over.
  int at = 0;

  /// How many of its dots are full: an exercise's once its sentence has folded
  /// into it.
  int full = 0;

  /// Which exercises were missed.
  final missed = <int>{};

  /// The row of its dots.
  final dots = GlobalKey();

  /// What is left of it in the end: its sentences, and where its dots were.
  List<RoundLine> lines = const [];
  List<({Rect place, double full})> lastDots = const [];

  bool get over => at == asked.length;

  /// What its dots show.
  List<StepMark> get marks => [
    for (var i = 0; i < asked.length; i++)
      i < full
          ? StepMark.done
          : i == full
          ? StepMark.current
          : StepMark.waiting,
  ];

  /// Where its dots are on the screen, one for each exercise.
  List<Rect> placesOfDots() {
    final row = dots.currentContext!.findRenderObject()! as RenderBox;
    final corner = row.localToGlobal(Offset.zero);
    return [for (final at in ProgressDots.placesOf(marks)) at.shift(corner)];
  }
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
/// accent once every key was pressed. The way on folds the finished sentence
/// into its dot in the header, and the next exercise comes up behind it
/// ([TurningPages]); in a topic that is a swipe to the left, which moves the
/// topic's steps as long as an exercise is still open ([RoundSwipe]). At the end
/// a quiet "Geübt" in the ring of how much of the
/// rule is practised, and the dots open into the round's sentences
/// ([RoundEnd]). No score: the exercises count for the card alone.
///
/// At A0 to A2 a rule that goes well is asked in harder and harder ways
/// ([RuleStage]): picked, built, written, said aloud; the end of a round says
/// what comes next time.
///
/// Since 2026-12-23 a round has the new ways among its six, wherever its rule
/// has an exercise for them: a line to the word that decides (Warum?), a word
/// put in its place (Satzbahn), a word built out of its parts (Wortbau).
/// [RuleAsk] says which, `RuleAskView` draws it; the review asks the same way.
///
/// Where the learner's practice has a Wohin oder wo? ([PlaceStep]), its picture
/// is there to play with before the first round of a visit ([PlacePlayView]):
/// a page of its own, none of the round's six.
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
    this.showcase,
    this.openAt = 0,
    this.held = false,
  });

  final GrammarCard card;

  /// What the page of the rules knows of the card's showcase, and does with
  /// it (its example flies into its sentence); null: the card's own.
  final ShowcaseController? showcase;

  /// The state its showcase opens at: the one the page of the rules showed.
  final int openAt;

  /// Something is still on its way to the card (it grows out of its row):
  /// the showcase doesn't begin by itself yet.
  final bool held;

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
  static const practised = RoundEnd.practised;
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
  var _phase = _Phase.rule;
  bool _begun = false;

  /// Its page counts, or has once: its showcase may play.
  bool _plays = false;
  int _go = 0;
  final _entered = <int>{};

  /// The round being asked; null: none yet.
  _Round? _round;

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

  /// How much was practised as the card was opened: the ring never grows under
  /// the learner's eyes before the end says it.
  late final double _opened = _share;

  /// What the showcase has shown.
  late final _showcase = widget.showcase ?? ShowcaseController();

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
    if (widget.showcase == null) _showcase.dispose();
    _in.dispose();
    super.dispose();
  }

  void _begin() {
    if (widget.cues.active) _plays = true;
    if (_begun || !widget.cues.comes) return;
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
    if (!const {_Phase.exercises, _Phase.play}.contains(_phase) ||
        !widget.cues.active) {
      return false;
    }
    setState(() => _phase = _Phase.rule);
    return true;
  }

  /// The picture to play with: the first Wohin oder wo? of the learner's
  /// practice; null: it has none.
  late final PlaceStep? _toPlay = PracticeRound.poolOf(
    widget.card.practice,
    _level,
  ).map((item) => item.step).whereType<PlaceStep>().firstOrNull;

  /// It was there in this visit.
  bool _played = false, _playEntered = false;

  void _practise() {
    _showcase.leave();
    setState(() {
      if (_go == 0 && !_played && _toPlay != null) {
        _played = true;
        _phase = _Phase.play;
      } else {
        _draw();
      }
    });
  }

  /// A new round.
  void _draw() {
    _phase = _Phase.exercises;
    _go++;
    _entered.clear();
    _movedTo = null;
    final asks = RuleAsk.round(
      widget.card.practice,
      rule: widget.card.key,
      level: _level,
      stage: _beginner ? _stage : RuleStage.choose,
      marks: _marks,
      seed: widget.seed + 7 * _go + 101 * _marks.times,
    );
    _round = _Round(
      // (A card from a set without practice asks its own, as they are.)
      asks.isEmpty
          ? [for (final step in widget.card.exercises) RuleAsk.plain(step)]
          : asks,
      go: _go,
      before: _share,
    );
  }

  /// How the rule is asked now.
  RuleStage get _stage =>
      widget.learner?.practiceOf(widget.card.key).stage ?? RuleStage.choose;

  void _answered(_Round round, int at, bool right) {
    if (!right) round.missed.add(at);
    if (round.asked[at].mark case final mark?) {
      _marks = _marks.answered(mark, right: right);
      widget.learner?.answered(widget.card.key, mark, right: right);
    }
  }

  void _next(_Round round) {
    if (!mounted || _phase != _Phase.exercises || round != _round) return;
    if (round.at + 1 < round.asked.length) {
      setState(() => round.at++);
      return;
    }
    round
      ..lines = [
        for (final asked in round.asked)
          RoundLine.of(
            step: asked.step,
            task: asked.task,
            rule: widget.card.key,
          ),
      ]
      ..lastDots = [
        for (final (i, place) in round.placesOfDots().indexed)
          (place: place, full: ProgressDot.fullness(round.marks[i])),
      ];
    setState(() {
      _phase = _Phase.done;
      round.at++;
      _marks = _marks.finished();
    });
    final was = _stage;
    widget.learner?.practisedNow(widget.card.key, how: _outcomeOf(round));
    if (_stage.index > was.index) setState(() => _movedTo = _stage);
    widget.onDone();
  }

  /// Whether the learner is at A0 to A2, where rules come back in the review and
  /// a wrong answer is told why.
  bool get _beginner => _level.index <= TopicLevel.a2.index;

  /// How a round went, for the review; null: not one of the card's practice.
  Recall? _outcomeOf(_Round round) => widget.card.practice.isEmpty || !_beginner
      ? null
      : PracticeRound.outcome(
          right: round.asked.length - round.missed.length,
          of: round.asked.length,
        );

  @override
  Widget build(BuildContext context) => OneThenNext(
    child: switch (_phase) {
      _Phase.rule => KeyedSubtree(
        key: const ValueKey('rule'),
        child: _rule(context),
      ),
      _Phase.play => KeyedSubtree(
        key: const ValueKey('play'),
        child: _play(context, _toPlay!),
      ),
      _Phase.exercises || _Phase.done => KeyedSubtree(
        key: ValueKey('round $_go'),
        child: _pages(context, _round!),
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
                play: _plays && !widget.held,
                at: widget.openAt,
                // (Out of its tile it is there already: nothing rises.)
                delay: widget.cues.entered ? Duration.zero : RiseIn.total(1),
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
                play: _plays,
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

  // ---- The picture to play with ------------------------------------------------------

  /// Under the rule's title, as a round's pages are; its way on begins the
  /// round.
  Widget _play(BuildContext context, PlaceStep step) =>
      RoundSwipe(child: RoundLeaf(child: _playPage(context, step)));

  Widget _playPage(BuildContext context, PlaceStep step) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.sm),
        child: GermanText(
          widget.card.titleDe,
          maxLines: 1,
          style: context.text.labelMedium!.copyWith(
            color: context.colors.onSurfaceVariant,
          ),
        ),
      ),
      Expanded(
        child: PlacePlayView(
          step: step,
          help: widget.help,
          rule: widget.card.key,
          cues: StepCues(
            active: widget.cues.active && _phase == _Phase.play,
            entered: _playEntered,
            onEntered: () => _playEntered = true,
            onNext: () {
              if (_phase == _Phase.play) setState(_draw);
            },
          ),
        ),
      ),
    ],
  );

  // ---- The exercises ---------------------------------------------------------------

  /// The round: its title and its dots, and under them its exercises one after
  /// the other, then its end.
  Widget _pages(BuildContext context, _Round round) {
    final title = context.text.labelMedium!.copyWith(
      color: context.colors.onSurfaceVariant,
    );
    final speaks = ReadAloudSwitch.stands;
    final pages = Column(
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
                  style: title,
                ),
              ),
              // (In the end they have opened into their sentences.)
              if (round.full < round.asked.length)
                Semantics(
                  attributedLabel: round.over
                      ? null
                      : german(
                          'Übung ${round.at + 1} von ${round.asked.length}',
                        ),
                  child: ProgressDots(key: round.dots, marks: round.marks),
                ),
              if (speaks) const SizedBox(width: ReadAloudSwitch.room),
            ],
          ),
        ),
        Expanded(
          child: TurningPages(
            at: round.at,
            dotOf: (page) => round.placesOfDots()[page],
            onFolded: () => setState(() => round.full = round.at),
            builder: (context, page) => page < round.asked.length
                ? RoundLeaf(child: _page(round, page))
                : _end(round),
          ),
        ),
      ],
    );
    if (!speaks) return RoundSwipe(child: pages);
    return Stack(
      fit: StackFit.expand,
      children: [
        RoundSwipe(child: pages),
        ReadAloudSwitch(
          line:
              MediaQuery.textScalerOf(context).scale(title.fontSize!) *
              title.height!,
          help: widget.help,
          shown: !round.over,
        ),
      ],
    );
  }

  /// The page of one exercise: whichever its way says ([RuleAskView]). In a
  /// round only what was known counts as right, as for a written sentence.
  Widget _page(_Round round, int at) => RuleAskView(
    ask: round.asked[at],
    rule: widget.card.key,
    help: widget.help,
    seed: widget.seed + 31 * at + 7 * round.go,
    explains: _beginner,
    cues: StepCues(
      active:
          widget.cues.active && _phase == _Phase.exercises && at == round.at,
      entered: _entered.contains(at),
      brought: at > 0,
      onEntered: () => _entered.add(at),
      onNext: () {
        if (at == round.at) _next(round);
      },
    ),
    onRecall: (recall) => _answered(round, at, recall == Recall.knew),
  );

  // ---- Geübt -------------------------------------------------------------------------

  Widget _end(_Round round) {
    final counts = widget.card.practice.isNotEmpty;
    return RoundEnd(
      lines: round.lines,
      // (Without practice to count nothing comes back.)
      missed: counts ? round.missed : const {},
      help: widget.help,
      opens: round.full == round.asked.length,
      dots: round.lastDots,
      shares: counts ? (before: round.before, now: _share) : null,
      says: counts && round.missed.isNotEmpty
          ? (GrammarCardView.comesBack, GrammarCardView.comesBackEn)
          : GrammarCardView.nextTime[_movedTo],
      doneText: widget.doneText,
      onDone: widget.cues.onNext,
      againText: _againText,
      onAgain: _practise,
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
