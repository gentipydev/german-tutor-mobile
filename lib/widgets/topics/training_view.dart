import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../../topics/topic_models.dart';
import '../../topics/topic_run.dart';
import '../../topics/topic_store.dart';
import '../notebook/notebook_parts.dart';
import '../progress_dot.dart';
import '../spoken_language.dart';
import 'argue_view.dart';
import 'choice_view.dart';
import 'dialogue_view.dart';
import 'exercise_view.dart';
import 'finish_view.dart';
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
    this.tutorName,
    this.onDiscuss,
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

  /// Who "Diskutier es live mit …" names, on a preparation's Fertig.
  final String? tutorName;

  /// "Diskutier es live mit {tutor}": the topic goes to a call. Null: no
  /// such button.
  final ValueChanged<Topic>? onDiscuss;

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
  late TopicRun _run = TopicRun.of(_detail);
  late int _seed = _random.nextInt(1 << 30);
  late int _page = widget.firstStep.clamp(0, _end);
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

  TopicDetail get _detail => widget.detail;
  List<TopicStep> get _steps => _detail.steps;
  String get _id => _detail.topic.id;

  /// The Fertig page.
  int get _end => _steps.length;
  bool get _shown => widget.shown?.value ?? true;

  @override
  void initState() {
    super.initState();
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
    _sendIfReached();
    WidgetsBinding.instance.removeObserver(this);
    widget.shown?.removeListener(_shownChanged);
    _pages.dispose();
    _fade.dispose();
    super.dispose();
  }

  // ---- The go ------------------------------------------------------------------

  /// Step [i] (or Fertig) is the page shown.
  void _visit(int i) {
    if (i < _end) {
      if (!_run.wasShown(i)) setState(() => _run.show(i));
      return;
    }
    if (!_reachedEnd) {
      _reachedEnd = true;
      _before = widget.store.topicOf(_id)?.progress;
    }
    if (_run.complete) _send();
  }

  void _answer(int step, int q, bool right) {
    if (_run.answer(step, q, right: right)) setState(() {});
  }

  void _send() {
    if (_sent || widget.store.isDisposed) return;
    _sent = true;
    unawaited(widget.store.finished(_id, _run.correct, _run.total));
  }

  /// The go ends: what it reached is sent, once.
  void _sendIfReached() {
    if (_reachedEnd) _send();
  }

  /// "Nochmal": from the start, shown in a new order.
  void _again() {
    _sendIfReached();
    final old = _pages;
    setState(() {
      _run = TopicRun.of(_detail);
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

  // ---- Moving between the steps ---------------------------------------------------

  void _changed(int i) {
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
                          : _run.done(i)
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
      },
      back: _back,
    );
    final help = _detail.helps;
    if (i == _end) {
      return ListenableBuilder(
        listenable: widget.store,
        builder: (context, _) => FinishView(
          detail: _detail,
          correct: _run.correct,
          total: _run.total,
          help: help,
          before: _before,
          open: _run.open,
          onJump: (step) => unawaited(_goTo(step)),
          kept: (lemma) =>
              widget.store.kept(_id, lemma) || _detail.saved.contains(lemma),
          onKeep: (lemma) => unawaited(widget.store.keep(_id, lemma)),
          onAgain: _again,
          onClose: _close,
          onDiscuss:
              _detail.topic.format == TopicFormat.prepare &&
                  widget.onDiscuss != null
              ? _discuss
              : null,
          tutorName: widget.tutorName,
          cues: cues,
        ),
      );
    }
    final seed = _seed + 97 * i;
    void answer(int q, bool right) => _answer(i, q, right);
    return switch (_steps[i]) {
      final WordsStep step => ListenableBuilder(
        listenable: widget.store,
        builder: (context, _) => WordsStepView(
          step: step,
          help: help,
          cues: cues,
          kept: (lemma) =>
              widget.store.kept(_id, lemma) || _detail.saved.contains(lemma),
          onKeep: (lemma) => unawaited(widget.store.keep(_id, lemma)),
        ),
      ),
      final ExpressionsStep step => ListenableBuilder(
        listenable: widget.store,
        builder: (context, _) => WordsStepView.expressions(
          step: step,
          cues: cues,
          kept: (lemma) =>
              widget.store.kept(_id, lemma) || _detail.saved.contains(lemma),
          onKeep: (lemma) => unawaited(widget.store.keep(_id, lemma)),
        ),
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
