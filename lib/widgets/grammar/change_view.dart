import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../grammar/scene.dart';
import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../../topics/topic_models.dart';
import '../light.dart';
import '../placement/answer_card.dart';
import '../speech_bubble.dart';
import '../spoken_language.dart';
import '../topics/step_cues.dart';
import '../topics/topic_parts.dart';
import 'answer_parts.dart';
import 'stage/rule_scene_view.dart';
import 'stage/stage_change.dart';
import 'stage/stage_layout.dart';
import 'stage/stage_painter.dart';
import 'stage/word_flight.dart';

/// Satz umbauen (2026-12-21): a sentence on its paper, each of its words a
/// button, and what to make of it above. The learner taps the word that
/// moves; the words close up into their sentence, then travel to where they
/// stand in the new one (the stage's motion), the rule's sign comes in, and a
/// few words under it say why.
///
/// Right: the word turns sage, a ring of light leaves it, and the page goes
/// on by itself once the words can have been read. Wrong: the word fades, the
/// right one lights up, and the sentence changes all the same. With reduce
/// motion the new sentence stands there at once.
class ChangeStepView extends StatefulWidget {
  const ChangeStepView({
    super.key,
    required this.step,
    required this.help,
    required this.cues,
    required this.onAnswer,
  });

  final ChangeStep step;
  final bool help;
  final StepCues cues;

  /// The learner answered: right at the first tap or not.
  final ValueChanged<bool> onAnswer;

  /// A word to tap: its pill reaches this far past its letters, and a finger
  /// a little further.
  static const pad = Offset(7, 5);
  static const _reach = Offset(9, 11);

  /// A pick is taken in for this long before the sentence moves; a wrong one
  /// longer, so the right word can be seen.
  static const _takeIn = Duration(milliseconds: 520);
  static const _takeInWrong = Duration(milliseconds: 1100);

  /// The words close up over this long, before they travel.
  static const _closeUp = Duration(milliseconds: 420);

  /// A little smaller than on a rule's stage: whole sentences, set apart.
  static TextStyle styleOf(TextTheme text) =>
      RuleSceneView.styleOf(text).copyWith(fontSize: 19);

  @override
  State<ChangeStepView> createState() => _ChangeStepViewState();
}

class _ChangeStepViewState extends State<ChangeStepView>
    with TickerProviderStateMixin, StepTimers {
  late final _in = AnimationController(vsync: this, duration: RiseIn.total(3));
  late final _ring = AnimationController(vsync: this, duration: AppMotion.ring);
  late final _t = AnimationController(vsync: this);
  bool _begun = false, _waiting = false;

  /// The state the words are in, or on their way to: 0 set apart, 1 closed
  /// up, 2 the new sentence; and the one they come from.
  int _state = 0, _from = 0;
  bool get _moving => _state > 0;

  /// The words' way from the one to the other.
  StageChange? _way;

  /// The paper over the sentence.
  static const _head = Space.lg + 2;

  /// A wrong word that had faded comes back before the sentence moves.
  bool _back = false;

  /// The word tapped; '' for "Weiß nicht"; null while open.
  String? _picked;
  bool get _right => _picked == widget.step.tap;

  StageMeasure? _measure;
  StageLayout? _layout;
  double? _width;

  @override
  bool get stepActive => widget.cues.active;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _begin();
  }

  @override
  void didUpdateWidget(ChangeStepView old) {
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
    _t.dispose();
    super.dispose();
  }

  void _pick(String id) {
    if (_picked != null) return;
    setState(() => _picked = id);
    widget.onAnswer(_right);
    final reduce = context.reduceMotion;
    if (_right) {
      unawaited(HapticFeedback.lightImpact());
      if (!reduce) unawaited(_ring.forward(from: 0));
    }
    if (reduce) {
      after(AppMotion.standard, () => _change(Duration.zero));
      return;
    }
    if (!_right) {
      after(
        ChangeStepView._takeInWrong - AppMotion.standard,
        () => setState(() => _back = true),
      );
    }
    after(_right ? ChangeStepView._takeIn : ChangeStepView._takeInWrong, () {
      _go(1, ChangeStepView._closeUp);
      after(ChangeStepView._closeUp, () {
        final [_, from, to] = _layout!.frames;
        _change(StageChange(from, to, _measure!).duration);
      });
    });
  }

  /// The words go to [state], in [long].
  void _go(int state, Duration long) {
    setState(() {
      _from = _state;
      _state = state;
      _way = null;
    });
    if (long == Duration.zero) {
      _t.value = 1;
    } else {
      _t.duration = long;
      unawaited(_t.forward(from: 0));
    }
  }

  /// The sentence becomes the new one, in [long].
  void _change(Duration long) {
    _go(2, long);
    after(long * 0.6, () => setState(() => _waiting = true));
    if (_right) {
      final to = widget.step.to;
      afterIfStill(
        long +
            TopicTiming.reading(
              to.show?.de ?? '',
              widget.help ? '${to.show?.en ?? ''}${to.en}' : '',
            ),
        widget.cues.onNext,
      );
    }
  }

  StageLayout _lay(BuildContext context, double width) {
    final style = ChangeStepView.styleOf(context.text);
    final scaler = MediaQuery.textScalerOf(context);
    final measure = _measure;
    if (measure == null || measure.style != style || measure.scaler != scaler) {
      _measure = StageMeasure(style: style, scaler: scaler);
      _layout = null;
    }
    if (_layout == null || _width != width) {
      _width = width;
      _way = null;
      final ChangeStep(:from, :to, :tap) = widget.step;
      _layout = FlightPlan.layOut(
        [from, from, to],
        measure: _measure!,
        maxWidth: width,
        head: _head,
        apart: 2 * ChangeStepView.pad.dx,
        // (The verb that stays second doesn't move: the others do.)
        pin: from.indexOf(tap) == to.indexOf(tap) ? tap : null,
      );
    }
    return _layout!;
  }

  CardLook _lookOf(String id) {
    final picked = _picked;
    if (picked == null) return CardLook.idle;
    if (id == widget.step.tap) return _right ? CardLook.right : CardLook.reveal;
    return id == picked ? CardLook.dimmed : CardLook.idle;
  }

  @override
  Widget build(BuildContext context) {
    final to = widget.step.to;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StepHeading(
          widget.step.prompt,
          english: widget.step.promptEn,
          help: widget.help,
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              Space.lg,
              Space.md,
              Space.lg,
              Space.lg,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                RiseIn(progress: _in, index: 0, count: 3, child: _paper()),
                const SizedBox(height: Space.md),
                // Its place under the paper is the words' that say why.
                Stack(
                  alignment: Alignment.topCenter,
                  children: [
                    RiseIn(
                      progress: _in,
                      index: 2,
                      count: 3,
                      child: UnsureButton(
                        shown: _picked == null,
                        onPressed: () => _pick(''),
                      ),
                    ),
                    AnswerWords(
                      shown: _waiting,
                      child: SceneWords(
                        frame: to,
                        help: widget.help,
                        large: true,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        WaitingButton(shown: _waiting, onPressed: widget.cues.onNext),
      ],
    );
  }

  Widget _paper() {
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
        child: LayoutBuilder(
          builder: (context, constraints) {
            final layout = _lay(context, constraints.maxWidth);
            final way = _way ??= StageChange(
              layout.frames[_from],
              layout.frames[_state],
              _measure!,
            );
            final colors = StageColors.of(context);
            final tag = context.text.labelMedium!.copyWith(height: 1.2);
            // The paper closes up with the words, so no empty line is left.
            final height = switch (_state) {
              0 => layout.heights[0],
              1 => math.max(layout.heights[1], layout.heights[2]),
              _ => layout.heights[2],
            };
            return Center(
              heightFactor: 1,
              child: AnimatedContainer(
                duration: _moving
                    ? _t.duration ?? Duration.zero
                    : Duration.zero,
                curve: AppMotion.settle,
                width: layout.size.width,
                height: height,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    for (final word in layout.frames.first.words)
                      _pill(context, word),
                    if (_moving)
                      Positioned(
                        left: 0,
                        top: 0,
                        width: layout.size.width,
                        height: layout.size.height,
                        child: IgnorePointer(
                          child: Semantics(
                            container: true,
                            liveRegion: true,
                            attributedLabel: german(widget.step.to.text),
                            child: ExcludeSemantics(
                              child: RepaintBoundary(
                                child: AnimatedBuilder(
                                  animation: _t,
                                  builder: (context, _) => CustomPaint(
                                    painter: StagePainter(
                                      pose: way.poseAt(_t.value),
                                      measure: _measure!,
                                      colors: colors,
                                      tag: tag,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  /// A word to tap, in its pill. As the sentence moves the pill goes, and
  /// the letters are the stage's.
  Widget _pill(BuildContext context, PlacedWord word) {
    final scheme = context.colors;
    final look = _lookOf(word.id);
    final colors = PlacementCard.colorsFor(
      look,
      scheme: scheme,
      tutor: context.tutorColors,
    );
    const pad = ChangeStepView.pad, reach = ChangeStepView._reach;
    final height = word.rect.height + 2 * pad.dy;
    final open = _picked == null;
    final tap = open ? () => _pick(word.id) : null;
    final change = context.motion(AppMotion.standard);
    return Positioned.fromRect(
      key: ValueKey('change-${word.id}'),
      rect: Rect.fromLTRB(
        word.rect.left - reach.dx,
        word.rect.top - reach.dy,
        word.rect.right + reach.dx,
        word.rect.bottom + reach.dy,
      ),
      child: IgnorePointer(
        ignoring: !open,
        child: ExcludeSemantics(
          excluding: _moving,
          child: Semantics(
            container: true,
            button: true,
            enabled: open,
            attributedLabel: german(bareWord(word.text)),
            onTap: tap,
            excludeSemantics: true,
            child: Pressable(
              onTap: tap,
              child: Stack(
                alignment: Alignment.center,
                clipBehavior: Clip.none,
                children: [
                  AnimatedOpacity(
                    opacity: _moving
                        ? 0
                        : look == CardLook.dimmed
                        ? 0.42
                        : 1,
                    duration: change,
                    child: LightRing(
                      progress: look == CardLook.right
                          ? _ring
                          : kAlwaysDismissedAnimation,
                      color: context.tutorColors.success,
                      radius: height / 2,
                      child: AnimatedContainer(
                        duration: change,
                        curve: AppMotion.settle,
                        width: word.rect.width + 2 * pad.dx,
                        height: height,
                        decoration: BoxDecoration(
                          color: colors.fill,
                          borderRadius: BorderRadius.circular(height / 2),
                        ),
                        foregroundDecoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(height / 2),
                          border: Border.all(
                            // (While it is open it reads as a button.)
                            color: open
                                ? scheme.primary.withValues(alpha: 0.45)
                                : colors.edge,
                            width: open ? Hairline.state : colors.edgeWidth,
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (!_moving)
                    AnimatedOpacity(
                      opacity: look == CardLook.dimmed && !_back ? 0.42 : 1,
                      duration: change,
                      child: OverflowBox(
                        maxWidth: double.infinity,
                        child: Text(
                          word.text,
                          maxLines: 1,
                          softWrap: false,
                          textScaler: _measure!.scaler,
                          style: _measure!.style.copyWith(
                            color: scheme.onSurface,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
