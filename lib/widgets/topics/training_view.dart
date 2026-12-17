import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../course/sprechzeit.dart';
import '../../course/station.dart';
import '../../grammar/grammar_learner.dart';
import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../../topics/topic_models.dart';
import '../../topics/topic_run.dart';
import '../../topics/topic_store.dart';
import '../grammar/grammar_card_view.dart';
import '../notebook/notebook_parts.dart';
import '../progress_dot.dart';
import '../spoken_language.dart';
import 'argue_view.dart';
import 'choice_view.dart';
import 'dialogue_view.dart';
import 'exercise_view.dart';
import 'finish_view.dart';
import 'hear_views.dart';
import 'listen_view.dart';
import 'match_view.dart';
import 'reading_view.dart';
import 'step_cues.dart';
import 'topic_drawing.dart';
import 'topic_parts.dart';
import 'word_cards.dart';

/// One training: a topic's steps side by side, then Fertig, under the
/// progress pill (the placement check's dots), its drawing and title at the
/// top.
///
/// Round 2 (2026-12-16): the learner swipes between the steps freely (the
/// one settling curve, no bounce) or taps a dot of the pill to go there.
/// Each step keeps its state for the visit: one left halfway shows as it was
/// left, a dialogue resumes where it stopped, and its entrance plays once.
/// Skipping is fine (practice, not a test): a skipped step's dot stays open
/// and its questions count as not answered ([TopicRun]).
///
/// The go's result is sent to the store once ([TopicStore.finished]): at
/// once when Fertig shows a go with every step done; else when the go ends
/// after Fertig was reached (leaving, "Nochmal", "Diskutier es live", the
/// app going to the background), so steps done through Fertig's way back
/// still count. A go that never reached Fertig isn't sent. "×" leaves.
///
/// **Stations** (the course, 2026-12-17): as the go goes on, each station of
/// the topic whose steps are all done is reported ([TopicStore.stationDone]):
/// its exercises once all are answered; its words (a step that asks
/// nothing) once the learner has moved on from them.
///
/// **As a unit of the course** ([course]) the go is the unit's, over as
/// many visits as it takes: it is kept on the phone ([TopicStore.runs]) and
/// taken up where it was left, at the first step still to do; steps of a
/// station done before show as done. Its result is sent once every step is
/// done, never for half a unit: leaving from Fertig with steps open keeps
/// the go, to be finished another time. "Nochmal" starts the unit afresh.
///
/// The first step (the words, the expressions) has no "Weiter"
/// (2026-12-17): the learner swipes on, or taps a dot. On the first topic
/// a learner ever opens ([peek]) the next step peeks in from the right
/// edge once, a few points, and settles back, to show there is more: never
/// again ([onPeeked]), and never with reduce motion.
class TrainingView extends StatefulWidget {
  const TrainingView({
    super.key,
    required this.detail,
    required this.store,
    required this.onClose,
    this.random,
    this.drawingKey,
    this.showDrawing = true,
    this.shown,
    this.firstStep = 0,
    this.course = false,
    this.peek = false,
    this.onPeeked,
    this.tutorName,
    this.tutorId,
    this.onDiscuss,
    this.speaking,
    this.grammar,
    this.back,
  });

  final TopicDetail detail;
  final TopicStore store;

  /// Back to the topics ("×", "Fertig", back).
  final VoidCallback onClose;

  /// The order things are shown in; null: a fresh draw.
  final math.Random? random;

  /// Where the header's drawing is (the opening card lands its own there).
  final GlobalKey? drawingKey;

  /// The header's drawing shows (not while the opening card's still moves).
  final bool showDrawing;

  /// Whether the training is on the page yet (the opening card has grown
  /// far enough to show it): its first step's entrance waits for it. Null:
  /// at once.
  final ValueListenable<bool>? shown;

  /// Tests only: the step it starts at (the ones before count as not
  /// answered).
  @visibleForTesting
  final int firstStep;

  /// The topic is a unit of the course, for a learner who gets the course:
  /// its go is kept between visits and opens at the next step to do.
  final bool course;

  /// The next step peeks in once, a moment after the first is on the page.
  final bool peek;

  /// The peek is over, played or not needed (the learner moved on by
  /// themselves): it isn't offered again.
  final VoidCallback? onPeeked;

  /// How long after the first step is shown, how far, and how long each way.
  static const peekAfter = Duration(milliseconds: 1600);
  static const peekBy = 28.0;
  static const peekOut = Duration(milliseconds: 380);
  static const peekBack = Duration(milliseconds: 520);

  /// Who "Diskutier es live mit …" names, on a preparation's Fertig.
  final String? tutorName;

  /// The learner's tutor's id: where both tutors recorded a word or a line,
  /// whose voice comes first (`UnitClips`).
  final String? tutorId;

  /// "Diskutier es live mit {tutor}": the topic goes to a call. Null: no
  /// such button.
  final ValueChanged<Topic>? onDiscuss;

  /// A unit's bridge to the tutor on Fertig (the course): Probe and the
  /// Sprechzeit. Null: none.
  final SpeakingBridge? speaking;

  /// What the unit's grammar card knows of the learner: their own example
  /// for it, and its "geübt". Null: nothing.
  final GrammarLearner? grammar;

  /// Back closes what's open on a step (a word's plate) first.
  final InnerBack? back;

  /// The header's drawing's box.
  static const drawingSize = Size(60, 40);

  @override
  State<TrainingView> createState() => _TrainingViewState();
}

class _TrainingViewState extends State<TrainingView>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final math.Random _random = widget.random ?? math.Random();
  late TopicRun _run = _firstRun();
  late int _seed = _random.nextInt(1 << 30);
  late int _page = _firstPage();
  late PageController _pages = PageController(initialPage: _page);
  late final _fade = AnimationController(
    vsync: this,
    duration: TopicTiming.jumpFade,
    value: 1,
  );
  late final InnerBack _back = widget.back ?? InnerBack();

  /// Each go ("Nochmal" starts a new one) builds its steps afresh.
  int _go = 0;

  /// The steps whose entrance has played in this go.
  final _entered = <int>{};
  bool _modal = false, _jumping = false;
  bool _reachedEnd = false, _sent = false;

  /// The learner's results before this go reached Fertig.
  TopicProgress? _before;

  /// The one-time peek: armed once the first step is shown.
  Timer? _peekTimer;
  bool _peekArmed = false, _peekWaits = false;

  TopicDetail get _detail => widget.detail;
  List<TopicStep> get _steps => _detail.steps;
  String get _id => _detail.topic.id;

  /// The station of each step.
  late final List<Station> _stations = _detail.stationOfStep;

  /// The steps the learner has moved on from (a step that asks nothing
  /// counts for its station from then), and the stations reported in this
  /// visit.
  final _left = <int>{};
  final _told = <Station>{};

  /// The topic as the store has it now (its stations done), else as the
  /// visit opened with.
  Topic get _topic => _store.topicOf(_id) ?? _detail.topic;

  /// A unit's go as the phone kept it, if it isn't over; else a fresh one.
  TopicRun _firstRun() {
    if (_unit) {
      final kept = TopicRun.restore(_store.runs.runOf(_id), [
        for (final s in _steps) s.questions,
      ]);
      if (kept != null && !kept.complete) {
        // What was shown before was left then.
        for (var i = 0; i < _steps.length; i++) {
          if (kept.wasShown(i)) _left.add(i);
        }
        return kept;
      }
    }
    return TopicRun.of(_detail);
  }

  /// Where the training opens: a unit's go where it was left; a unit not
  /// begun in this go at its next station; anything else at the start.
  int _firstPage() {
    if (!_unit || widget.firstStep != 0) {
      return widget.firstStep.clamp(0, _end);
    }
    final open = _run.open.where((i) => !_elsewhere.contains(i));
    if (_run.begun && open.isNotEmpty) return open.first;
    final next = _topic.next;
    // Finished, its Sprechzeit still to do: at Fertig, where its card is.
    if (next == null) {
      return _topic.hasSprechzeit && !_topic.sprechzeitDone ? _end : 0;
    }
    // Probe (no step of its own): at Fertig, where its card is.
    return _detail.firstStepOf(next) ?? (next == Station.probe ? _end : 0);
  }

  /// The steps of a unit done before this go whose answers aren't here: its
  /// station is done, but the unit has no result yet (it was begun on
  /// another phone). The go doesn't wait for them.
  late Set<int> _elsewhere = {
    if (_unit && _topic.progress == null)
      for (var i = 0; i < _steps.length; i++)
        if (_topic.done.contains(_stations[i]) && !_run.done(i)) i,
  };

  /// The go is over: every step of it is done.
  bool get _whole => _run.completeWith(_elsewhere);
  int get _correct => _run.correctWith(_elsewhere);

  /// A step done before this go (its station is done) or in it.
  bool _done(int step) =>
      _run.done(step) || (_unit && _topic.done.contains(_stations[step]));

  /// The store and whether this is a unit's go, kept for what is told
  /// after this page is gone (leaving it tells the last of it).
  late final TopicStore _store = widget.store;
  late final bool _unit = widget.course;
  late final String _topicId = widget.detail.topic.id;

  /// After anything was shown, answered or left: the stations whose steps
  /// are all done are reported, and a unit's go is kept (forgotten once it
  /// is complete: its result goes instead).
  ///
  /// The store is told a moment later, never from within a build or while
  /// this page is being taken away (telling it notifies other pages).
  void _note() {
    if (_store.isDisposed) return;
    final reported = _topic.reported;
    final done = <Station>[];
    for (final station in {..._stations}) {
      if (_told.contains(station) || reported.contains(station)) continue;
      var all = true;
      for (var i = 0; i < _steps.length && all; i++) {
        if (_stations[i] != station) continue;
        all = _run.questionsIn(i) == 0 ? _left.contains(i) : _run.done(i);
      }
      if (!all) continue;
      _told.add(station);
      done.add(station);
    }
    final kept = _unit ? (_whole ? null : _run.toJson()) : null;
    if (done.isEmpty && !_unit) return;
    final id = _id;
    scheduleMicrotask(() {
      if (_store.isDisposed) return;
      for (final station in done) {
        unawaited(_store.stationDone(id, station));
      }
      if (_unit) unawaited(_store.runs.keepRun(id, kept));
    });
  }

  /// The Fertig page.
  int get _end => _steps.length;
  bool get _shown => widget.shown?.value ?? true;

  @override
  void initState() {
    super.initState();
    // Read now: they are used once more after this page is gone.
    _store;
    _unit;
    _topicId;
    _elsewhere;
    WidgetsBinding.instance.addObserver(this);
    widget.shown?.addListener(_shownChanged);
    if (_shown) _visit(_page);
  }

  @override
  void didUpdateWidget(TrainingView old) {
    super.didUpdateWidget(old);
    if (old.shown != widget.shown) {
      old.shown?.removeListener(_shownChanged);
      widget.shown?.addListener(_shownChanged);
      _shownChanged();
    }
  }

  void _shownChanged() {
    if (!mounted) return;
    setState(() {});
    if (_shown) _visit(_page);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      _sendIfReached();
    }
  }

  @override
  void dispose() {
    // Leaving the training leaves its step. What that means for the store
    // (a station done, the go's result) is told once the tree is done with
    // this page: telling it notifies other pages.
    if (_page < _end && _run.wasShown(_page)) _left.add(_page);
    _note();
    scheduleMicrotask(_sendIfReached);
    WidgetsBinding.instance.removeObserver(this);
    widget.shown?.removeListener(_shownChanged);
    _peekTimer?.cancel();
    _pages.dispose();
    _fade.dispose();
    super.dispose();
  }

  // ---- The go ------------------------------------------------------------------

  /// Step [i] (or Fertig) is the page shown.
  void _visit(int i) {
    if (i < _end) {
      // (Hören counts as shown, and done, once heard to its end, Grammatik
      // once its exercises are answered: [_heard].)
      if (!_run.wasShown(i) &&
          _steps[i] is! ListenStep &&
          _steps[i] is! GrammarStep) {
        setState(() => _run.show(i));
      }
      _note();
      if (i == 0) _armPeek();
      return;
    }
    _note();
    if (!_reachedEnd) {
      _reachedEnd = true;
      // (A unit's go sent before Fertig showed it isn't measured against
      // itself.)
      if (!_sent) _before = _store.topicOf(_id)?.progress;
    }
    if (_whole) _send();
  }

  /// Hören [step] was heard to its end, or the exercises of its grammar card
  /// answered: it's done, and so its station.
  void _heard(int step) {
    if (!mounted) return;
    setState(() => _run.show(step));
    _left.add(step);
    _note();
  }

  void _answer(int step, int q, bool right) {
    if (!_run.answer(step, q, right: right)) return;
    setState(() {});
    _note();
  }

  void _send() {
    if (_sent || _store.isDisposed) return;
    _sent = true;
    // (Before Fertig showed it: what stood before this go, for Fertig.)
    if (!_reachedEnd) _before = _store.topicOf(_topicId)?.progress;
    unawaited(_store.finished(_topicId, _correct, _run.total));
  }

  /// The go ends: what it reached is sent, once. A unit's go isn't over
  /// while steps are open: it is kept, and sent when it is complete, on
  /// Fertig or not (the phone forgets a complete go, so one left before
  /// Fertig came would be lost).
  void _sendIfReached() {
    if (_unit ? !_whole : !_reachedEnd) return;
    _send();
  }

  /// "Nochmal": from the start, shown in a new order.
  void _again() {
    _sendIfReached();
    final old = _pages;
    if (_unit && !_store.isDisposed) {
      unawaited(_store.runs.keepRun(_id, null));
    }
    setState(() {
      _run = TopicRun.of(_detail);
      _elsewhere = const {};
      _left.clear();
      _seed = _random.nextInt(1 << 30);
      _go++;
      _entered.clear();
      _reachedEnd = _sent = _modal = false;
      _before = null;
      _page = 0;
      _pages = PageController();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
    if (_shown) _visit(0);
  }

  void _close() {
    _sendIfReached();
    widget.onClose();
  }

  void _discuss() {
    _sendIfReached();
    widget.onDiscuss?.call(_detail.topic);
  }

  // ---- The one-time peek -----------------------------------------------------------

  void _armPeek() {
    if (!widget.peek || _peekArmed || _steps.length < 2) return;
    _peekArmed = true;
    // Looked up after this frame: the first visit can come from initState.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (context.reduceMotion) return;
      _peekTimer = Timer(TrainingView.peekAfter, _peekNow);
    });
  }

  /// The next step shows a few points of itself at the right edge, then
  /// settles back. Not over a word's plate (it waits for it to close); not
  /// needed once the learner has moved on by themselves.
  Future<void> _peekNow() async {
    if (!mounted) return;
    if (_modal) {
      _peekWaits = true;
      return;
    }
    widget.onPeeked?.call();
    if (_page != 0 || _jumping || !_pages.hasClients) return;
    final position = _pages.position;
    if (position.pixels != 0 || position.isScrollingNotifier.value) return;
    await _peekTo(TrainingView.peekBy, TrainingView.peekOut);
    if (!mounted || !_pages.hasClients || _page != 0 || _modal) return;
    // (A finger on the page by now has taken it over.)
    if (_pages.position.pixels != TrainingView.peekBy) return;
    await _peekTo(0, TrainingView.peekBack);
  }

  /// The pages slide to [to], and a tap on the step still reaches it (an
  /// ordinary scroll would let no tap through while it moves).
  Future<void> _peekTo(double to, Duration duration) async {
    final position = _pages.position;
    if (position is! ScrollPositionWithSingleContext) {
      await _pages.animateTo(to, duration: duration, curve: AppMotion.settle);
      return;
    }
    final peek = _PeekActivity(
      position,
      from: position.pixels,
      to: to,
      duration: duration,
      curve: AppMotion.settle,
      vsync: position.context.vsync,
    );
    position.beginActivity(peek);
    await peek.done;
  }

  // ---- Moving between the steps ---------------------------------------------------

  void _changed(int i) {
    if (_page < _end && _run.wasShown(_page)) _left.add(_page);
    setState(() => _page = i);
    if (_shown) _visit(i);
  }

  /// Step [from] says "Weiter": the next page, if it's still the one shown.
  void _next(int from) {
    if (from != _page || _modal) return;
    unawaited(_goTo(from + 1));
  }

  /// To page [target]: a neighbour slides in; one farther off is reached by
  /// a quiet cross-fade, so the steps between keep their entrance for later.
  Future<void> _goTo(int target) async {
    target = target.clamp(0, _end);
    if (target == _page || _jumping || !_pages.hasClients) return;
    if (context.reduceMotion) {
      _pages.jumpToPage(target);
      return;
    }
    if ((target - _page).abs() == 1) {
      await _pages.animateToPage(
        target,
        duration: TopicTiming.pageTurn,
        curve: AppMotion.settle,
      );
      return;
    }
    setState(() => _jumping = true);
    await _fade.animateTo(0, curve: AppMotion.curve);
    if (!mounted) return;
    _pages.jumpToPage(target);
    setState(() => _jumping = false);
    await _fade.animateTo(1, curve: AppMotion.settle);
  }

  // ---- The page -------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final help = _detail.helps;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: OrbSize.minTapTarget,
          child: Stack(
            children: [
              Center(
                child: ProgressDots(
                  marks: [
                    for (var i = 0; i < _steps.length; i++)
                      i == _page
                          ? StepMark.current
                          : _done(i)
                          ? StepMark.done
                          : StepMark.waiting,
                  ],
                  onTap: _modal ? null : (i) => unawaited(_goTo(i)),
                  labelOf: (i) => 'Schritt ${i + 1} von ${_steps.length}',
                ),
              ),
              Align(
                alignment: Alignment.centerRight,
                child: Padding(
                  padding: const EdgeInsets.only(right: Space.sm),
                  child: Semantics(
                    button: true,
                    attributedLabel: german('Beenden'),
                    onTap: _close,
                    excludeSemantics: true,
                    child: IconButton(
                      onPressed: _close,
                      color: context.colors.onSurfaceVariant,
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        _Header(
          topic: _detail.topic,
          help: help,
          drawingKey: widget.drawingKey,
          showDrawing: widget.showDrawing,
        ),
        const SizedBox(height: Space.sm),
        Expanded(
          child: FadeTransition(
            opacity: _fade,
            child: PageView.builder(
              key: ValueKey('go-$_go'),
              controller: _pages,
              physics: _modal
                  ? const NeverScrollableScrollPhysics()
                  : const PageScrollPhysics(parent: ClampingScrollPhysics()),
              onPageChanged: _changed,
              itemCount: _steps.length + 1,
              itemBuilder: (context, i) => _KeepAlive(
                key: ValueKey('page-$_go-$i'),
                child: TickerMode(enabled: i == _page, child: _pageAt(i)),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _pageAt(int i) {
    final cues = StepCues(
      active: i == _page && _shown && !_jumping,
      entered: _entered.contains(i),
      onEntered: () => _entered.add(i),
      onNext: () => _next(i),
      onModal: (open) {
        if (open != _modal && mounted) setState(() => _modal = open);
        // A word opened while the next step peeks in: the page settles.
        if (open &&
            _page == 0 &&
            _pages.hasClients &&
            _pages.position.pixels != 0) {
          _pages.jumpTo(0);
        }
        if (!open && _peekWaits) {
          _peekWaits = false;
          _peekTimer = Timer(const Duration(milliseconds: 500), _peekNow);
        }
      },
      back: _back,
    );
    final help = _detail.helps;
    if (i == _end) {
      // A unit finished before and opened again (back from Probe, for the
      // Sprechzeit, to listen once more): how it went then, until a new go
      // is complete; never "0 von 9" for a go that has only just begun.
      final earlier = _unit && !_whole ? _topic.progress : null;
      return FinishView(
        detail: _detail,
        correct: earlier?.lastCorrect ?? _correct,
        total: earlier?.lastTotal ?? _run.total,
        settled: earlier != null,
        help: help,
        before: earlier == null
            ? _before
            : earlier.lastIsBest
            ? null
            : earlier,
        // (A unit: what was done before this go isn't skipped.)
        open: [
          for (final i in _run.open)
            if (!_done(i)) i,
        ],
        onJump: (step) => unawaited(_goTo(step)),
        onAgain: _again,
        onClose: _close,
        onDiscuss:
            _detail.topic.format == TopicFormat.prepare &&
                widget.onDiscuss != null
            ? _discuss
            : null,
        tutorName: widget.tutorName,
        speaking: _unit ? widget.speaking : null,
        unit: _unit ? _topic : null,
        cues: cues,
      );
    }
    final seed = _seed + 97 * i;
    void answer(int q, bool right) => _answer(i, q, right);
    return switch (_steps[i]) {
      final WordsStep step => WordsStepView(
        step: step,
        help: help,
        cues: cues,
        topic: _id,
        tutor: widget.tutorId,
      ),
      final ListenStep step => ListenStepView(
        step: step,
        help: help,
        cues: cues,
        tutor: widget.tutorId,
        mission: _detail.topic.course?.mission,
        onHeard: () => _heard(i),
      ),
      final GrammarStep step when step.card != null => GrammarCardView(
        card: step.card!,
        help: help,
        cues: cues,
        seed: seed,
        learner: widget.grammar,
        onDone: () => _heard(i),
      ),
      final HearPickStep step => HearStepView(
        step: step,
        help: help,
        seed: seed,
        cues: cues,
        tutor: widget.tutorId,
        onAnswer: (right) => answer(0, right),
      ),
      final HearWordStep step => HearStepView(
        step: step,
        help: help,
        seed: seed,
        cues: cues,
        tutor: widget.tutorId,
        onAnswer: (right) => answer(0, right),
      ),
      final ExpressionsStep step => WordsStepView.expressions(
        step: step,
        cues: cues,
      ),
      final DialogueStep step => DialogueStepView(
        step: step,
        help: help,
        seed: seed,
        cues: cues,
        onAnswer: answer,
      ),
      final MatchStep step => MatchStepView(
        step: step,
        help: help,
        seed: seed,
        cues: cues,
        onAnswer: answer,
      ),
      final ReadingStep step => ReadingStepView(
        step: step,
        seed: seed,
        cues: cues,
        onAnswer: answer,
      ),
      final ChoiceStep step => ChoiceStepView(
        step: step,
        seed: seed,
        cues: cues,
        onAnswer: (right) => answer(0, right),
      ),
      final ArgueStep step => ArgueStepView(
        step: step,
        seed: seed,
        cues: cues,
        onAnswer: answer,
      ),
      final step => ExerciseStepView(
        step: step,
        help: help,
        seed: seed,
        cues: cues,
        tutor: widget.tutorId,
        onAnswer: (right) => answer(0, right),
      ),
    };
  }
}

/// A step's page, kept with its state while the learner is on others.
class _KeepAlive extends StatefulWidget {
  const _KeepAlive({super.key, required this.child});

  final Widget child;

  @override
  State<_KeepAlive> createState() => _KeepAliveState();
}

class _KeepAliveState extends State<_KeepAlive>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}

/// The topic's drawing and title, at the top of its training.
class _Header extends StatelessWidget {
  const _Header({
    required this.topic,
    required this.help,
    required this.showDrawing,
    this.drawingKey,
  });

  final Topic topic;
  final bool help, showDrawing;
  final GlobalKey? drawingKey;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: Space.lg),
    child: Row(
      children: [
        SizedBox.fromSize(
          key: drawingKey,
          size: TrainingView.drawingSize,
          child: Opacity(
            opacity: showDrawing ? 1 : 0,
            child: TopicDrawingView(drawing: topic.drawing, stroke: 1.2),
          ),
        ),
        const SizedBox(width: Space.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: GermanText(
                  topic.titleDe,
                  style: context.text.titleLarge?.copyWith(
                    color: context.colors.onSurface,
                  ),
                ),
              ),
              if (help && topic.titleEn.isNotEmpty) HelpLine(topic.titleEn),
            ],
          ),
        ),
      ],
    ),
  );
}

/// The one-time peek's slide: as an animated scroll, but a tap on the step
/// still reaches it.
class _PeekActivity extends DrivenScrollActivity {
  _PeekActivity(
    super.delegate, {
    required super.from,
    required super.to,
    required super.duration,
    required super.curve,
    required super.vsync,
  });

  @override
  bool get shouldIgnorePointer => false;
}
