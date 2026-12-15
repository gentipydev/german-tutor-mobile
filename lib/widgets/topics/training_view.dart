import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../../topics/topic_models.dart';
import '../../topics/topic_run.dart';
import '../../topics/topic_store.dart';
import '../notebook/notebook_parts.dart';
import '../progress_dot.dart';
import '../spoken_language.dart';
import 'dialogue_view.dart';
import 'exercise_view.dart';
import 'finish_view.dart';
import 'match_view.dart';
import 'topic_drawing.dart';
import 'topic_parts.dart';
import 'word_cards.dart';

/// One training: a topic's steps one after the other under the progress
/// pill (the placement check's dots), its drawing and title at the top, then
/// Fertig. "×" leaves without keeping anything; a finished go is sent to the
/// store at once ([TopicStore.finished]).
class TrainingView extends StatefulWidget {
  const TrainingView({
    super.key,
    required this.detail,
    required this.store,
    required this.onClose,
    this.random,
    this.drawingKey,
    this.showDrawing = true,
    this.firstStep = 0,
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

  /// Tests only: the step it starts at (the ones before count as not
  /// answered).
  @visibleForTesting
  final int firstStep;

  /// The header's drawing's box.
  static const drawingSize = Size(60, 40);

  @override
  State<TrainingView> createState() => _TrainingViewState();
}

class _TrainingViewState extends State<TrainingView> {
  late final math.Random _random = widget.random ?? math.Random();
  late TopicRun _run = TopicRun(widget.detail.questions)
    ..skip(widget.detail.steps.take(widget.firstStep));
  late int _seed = _random.nextInt(1 << 30);
  late int _step = widget.firstStep, _go = 0;
  TopicProgress? _before;
  bool _sent = false;

  TopicDetail get _detail => widget.detail;
  List<TopicStep> get _steps => _detail.steps;
  bool get _finished => _step >= _steps.length;

  /// A step is done: its answers count, and the next one comes.
  void _next(List<bool> answers) {
    if (_finished) return;
    for (final right in answers) {
      _run.answer(right: right);
    }
    setState(() => _step++);
    if (_finished) _finish();
  }

  void _finish() {
    if (_sent) return;
    _sent = true;
    final id = _detail.topic.id;
    _before = widget.store.topicOf(id)?.progress;
    unawaited(widget.store.finished(id, _run.correct, _run.total));
  }

  /// "Nochmal": from the start, shown in a new order.
  void _again() {
    setState(() {
      _run = TopicRun(_detail.questions);
      _seed = _random.nextInt(1 << 30);
      _step = 0;
      _go++;
      _sent = false;
      _before = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final help = _detail.help;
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
                      i < _step
                          ? StepMark.done
                          : i == _step
                          ? StepMark.current
                          : StepMark.waiting,
                  ],
                ),
              ),
              Align(
                alignment: Alignment.centerRight,
                child: Padding(
                  padding: const EdgeInsets.only(right: Space.sm),
                  child: Semantics(
                    button: true,
                    attributedLabel: german('Beenden'),
                    onTap: widget.onClose,
                    excludeSemantics: true,
                    child: IconButton(
                      onPressed: widget.onClose,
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
          child: AnimatedSwitcher(
            duration: context.motion(TopicTiming.stepChange),
            switchInCurve: AppMotion.settle,
            switchOutCurve: AppMotion.curve,
            transitionBuilder: (child, animation) => FadeTransition(
              opacity: animation,
              child: AnimatedBuilder(
                animation: animation,
                child: child,
                builder: (context, child) => Transform.translate(
                  offset: Offset(
                    0,
                    AppMotion.enterRise * (1 - animation.value),
                  ),
                  child: child,
                ),
              ),
            ),
            layoutBuilder: (current, previous) =>
                Stack(children: [...previous, ?current]),
            child: KeyedSubtree(
              key: ValueKey('$_go-$_step'),
              child: _stepView(help),
            ),
          ),
        ),
      ],
    );
  }

  Widget _stepView(bool help) {
    if (_finished) {
      final id = _detail.topic.id;
      return ListenableBuilder(
        listenable: widget.store,
        builder: (context, _) => FinishView(
          detail: widget.store.detailOf(id) ?? _detail,
          correct: _run.correct,
          total: _run.total,
          help: help,
          before: _before,
          kept: (lemma) =>
              widget.store.kept(id, lemma) || _detail.saved.contains(lemma),
          onKeep: (lemma) => unawaited(widget.store.keep(id, lemma)),
          onAgain: _again,
          onClose: widget.onClose,
        ),
      );
    }
    final seed = _seed + 97 * _step;
    return switch (_steps[_step]) {
      final WordsStep step => WordsStepView(
        step: step,
        help: help,
        onDone: () => _next(const []),
      ),
      final DialogueStep step => DialogueStepView(
        step: step,
        help: help,
        seed: seed,
        onDone: _next,
      ),
      final MatchStep step => MatchStepView(
        step: step,
        help: help,
        seed: seed,
        onDone: _next,
      ),
      final step => ExerciseStepView(
        step: step,
        help: help,
        seed: seed,
        onDone: (right) => _next([right]),
      ),
    };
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
