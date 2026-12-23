import 'dart:async';

import 'package:flutter/material.dart';

import '../../../grammar/scene.dart';
import '../../../theme/app_tokens.dart';
import '../../../theme/theme_context.dart';
import '../../answer_chip.dart';
import '../../notebook/notebook_parts.dart';
import '../../speech_bubble.dart';
import '../../spoken_language.dart';
import '../rule_words.dart';
import 'stage_change.dart';
import 'stage_layout.dart';
import 'stage_painter.dart';
import 'stage_timing.dart';
import 'word_flight.dart';

/// A grammar rule as a sentence to play with (2026-12-21): the sentence on
/// its paper, and under it a chip for each of its states.
///
/// It plays through once by itself as the page opens, each chip taking its
/// tint as its state shows; from then on (or before, whenever a chip is
/// tapped) it is the learner's: the words travel to where they stand in the
/// state picked, letters that change roll over, and a thin sign shows what
/// the rule does there, with a few words on why.
///
/// Its paper has the room of its largest state from the start, so nothing
/// under it ever moves. With reduce motion it doesn't play; a chip shows its
/// state at once.
class RuleSceneView extends StatefulWidget {
  const RuleSceneView({
    super.key,
    required this.scene,
    required this.help,
    this.play = true,
    this.delay = Duration.zero,
  });

  final RuleScene scene;

  /// English under the German (A0–A1).
  final bool help;

  /// Whether it may begin (its page is shown).
  final bool play;

  /// How long after [play] it begins.
  final Duration delay;

  /// How long a state stands before the next one comes, as it plays by
  /// itself: time to read it; less where there are many (six persons).
  static Duration dwellOf(RuleScene scene) =>
      Duration(milliseconds: scene.frames.length > 3 ? 900 : 1900);

  /// The sentence's style: the biggest words on the page.
  static TextStyle styleOf(TextTheme text) =>
      text.titleMedium!.copyWith(fontSize: 21, height: 1.35);

  @override
  State<RuleSceneView> createState() => _RuleSceneViewState();
}

class _RuleSceneViewState extends State<RuleSceneView>
    with SingleTickerProviderStateMixin {
  late final _t = AnimationController(vsync: this);
  Timer? _next;

  /// The state shown, or on its way.
  int _at = 0;

  /// How the stage got (or is getting) to that state, as [_t] runs.
  StageChange? _change;
  bool _begun = false;

  StageMeasure? _measure;
  StageLayout? _layout;
  double? _width;

  List<SceneFrame> get _frames => widget.scene.frames;

  /// The paper over the sentence.
  static const _head = Space.lg + 2;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _begin();
  }

  @override
  void didUpdateWidget(RuleSceneView old) {
    super.didUpdateWidget(old);
    if (!identical(old.scene, widget.scene)) {
      _next?.cancel();
      _layout = null;
      _change = null;
      _at = 0;
      _begun = false;
      _t.value = 0;
    }
    if (old.play && !widget.play) _next?.cancel();
    _begin();
  }

  @override
  void dispose() {
    _next?.cancel();
    _t.dispose();
    super.dispose();
  }

  void _begin() {
    if (_begun || !widget.play) return;
    _begun = true;
    if (context.reduceMotion) {
      _t.value = 1;
      return;
    }
    _next = Timer(widget.delay, () {
      if (!mounted) return;
      _t.duration = StageTiming.sign;
      unawaited(_t.forward(from: 0));
      _tour(StageTiming.sign);
    });
  }

  /// The next state after a while, until the last one has shown.
  void _tour(Duration showing) {
    _next = Timer(showing + RuleSceneView.dwellOf(widget.scene), () {
      if (!mounted || _at + 1 >= _frames.length) return;
      _go(_at + 1);
      _tour(_t.duration ?? StageTiming.change);
    });
  }

  /// A chip was tapped: from now on it is the learner's.
  void _pick(int i) {
    _next?.cancel();
    if (i == _at) {
      // Again: its sign comes in once more.
      if (context.reduceMotion || _t.isAnimating) return;
      setState(() => _change = null);
      _t.duration = StageTiming.sign;
      unawaited(_t.forward(from: 0));
      return;
    }
    _go(i);
  }

  void _go(int i) {
    final layout = _layout;
    if (context.reduceMotion || layout == null) {
      setState(() {
        _change = null;
        _at = i;
        _t.value = 1;
      });
      return;
    }
    // From where the words are now, if they are still on their way.
    final change = StageChange(
      _changeIn(layout).caughtAt(_t.value),
      layout.frames[i],
      _measure!,
    );
    setState(() {
      _change = change;
      _at = i;
    });
    _t.duration = change.duration;
    unawaited(_t.forward(from: 0));
  }

  /// The change that runs, or ran last; where none did, only the sign of the
  /// state that stands comes in.
  StageChange _changeIn(StageLayout layout) =>
      _change ??= StageChange(null, layout.frames[_at], _measure!);

  StageLayout _lay(BuildContext context, double width) {
    final style = RuleSceneView.styleOf(context.text);
    final scaler = MediaQuery.textScalerOf(context);
    final measure = _measure;
    if (measure == null || measure.style != style || measure.scaler != scaler) {
      _measure = StageMeasure(style: style, scaler: scaler);
      _layout = null;
    }
    if (_layout == null || _width != width) {
      _width = width;
      _change = null;
      _layout = FlightPlan.layOut(
        _frames,
        measure: _measure!,
        maxWidth: width,
        head: _head,
        pin: widget.scene.pin,
      );
    }
    return _layout!;
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _paper(context),
      const SizedBox(height: Space.sm + 2),
      Wrap(
        alignment: WrapAlignment.center,
        children: [
          for (final (i, frame) in _frames.indexed)
            AnswerChip(
              text: frame.chip,
              selected: i == _at,
              exclusive: true,
              onPressed: () => _pick(i),
            ),
        ],
      ),
    ],
  );

  Widget _paper(BuildContext context) {
    final scheme = context.colors;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: SpeechBubble.fillFor(scheme),
        borderRadius: BorderRadius.circular(20),
        boxShadow: SpeechBubble.shadowsFor(scheme),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          Space.md + 2,
          _head,
          Space.md + 2,
          Space.md,
        ),
        child: Column(
          children: [
            Semantics(
              container: true,
              liveRegion: true,
              attributedLabel: german(_frames[_at].text),
              child: ExcludeSemantics(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final layout = _lay(context, constraints.maxWidth);
                    final change = _changeIn(layout);
                    final colors = StageColors.of(context);
                    final tag = context.text.labelMedium!.copyWith(height: 1.2);
                    return Center(
                      heightFactor: 1,
                      child: RepaintBoundary(
                        child: AnimatedBuilder(
                          animation: _t,
                          builder: (context, _) => CustomPaint(
                            size: layout.size,
                            painter: StagePainter(
                              pose: change.poseAt(_t.value),
                              measure: _measure!,
                              colors: colors,
                              tag: tag,
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
            const SizedBox(height: Space.xs),
            _words(context),
          ],
        ),
      ),
    );
  }

  /// Under the sentence, why, and what it means: every state's words in the
  /// same room, only the shown one's to be seen.
  Widget _words(BuildContext context) => Stack(
    alignment: Alignment.topCenter,
    children: [
      for (final (i, frame) in _frames.indexed)
        ExcludeSemantics(
          excluding: i != _at,
          child: AnimatedOpacity(
            opacity: i == _at ? 1 : 0,
            duration: context.motion(
              i == _at ? AppMotion.enter : AppMotion.quick,
            ),
            curve: i == _at
                ? const Interval(0.35, 1, curve: Curves.easeOut)
                : Curves.easeOut,
            child: SceneWords(frame: frame, help: widget.help),
          ),
        ),
    ],
  );
}

/// A state's few words: why it is so, and for A0–A1 the same in English and
/// what the sentence means.
class SceneWords extends StatelessWidget {
  const SceneWords({
    super.key,
    required this.frame,
    required this.help,
    this.large = false,
  });

  final SceneFrame frame;
  final bool help, large;

  @override
  Widget build(BuildContext context) {
    final show = frame.show;
    return Column(
      children: [
        if (show != null)
          RuleWords(de: show.de, en: show.en, help: help, large: large),
        if (help && frame.en.isNotEmpty) ...[
          const SizedBox(height: Space.xs),
          HelpLine('“${frame.en}”', textAlign: TextAlign.center),
        ],
      ],
    );
  }
}
