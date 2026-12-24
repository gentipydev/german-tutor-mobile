import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../grammar/scene.dart';
import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../../topics/topic_models.dart';
import '../exercise/answer_pill.dart';
import '../exercise/exercise_metrics.dart';
import '../exercise/exercise_page.dart';
import '../exercise/exercise_parts.dart';
import '../exercise/in_hand.dart';
import '../exercise/said_sentence.dart';
import '../placement/answer_card.dart';
import '../spoken_language.dart';
import '../topics/step_cues.dart';
import '../topics/topic_parts.dart';
import 'stage/stage_change.dart';
import 'stage/stage_layout.dart';
import 'stage/stage_painter.dart';
import 'stage/word_flight.dart';

/// Satz umbauen (2026-12-21): a sentence on its paper, what to make of it
/// above, and its words where the thumb is. The learner taps the word that
/// moves; the words on the paper travel to where they stand in the new
/// sentence (the stage's motion), the rule's sign comes in, and a few words
/// under it say why.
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
    this.rule,
  });

  final ChangeStep step;
  final bool help;
  final StepCues cues;

  /// The grammar rule it tests: how the line in the new sentence ends.
  final String? rule;

  /// The learner answered: right at the first tap or not.
  final ValueChanged<bool> onAnswer;

  /// How its sentence is set, [size] big.
  static TextStyle styleOf(TextTheme text, [double size = 24]) =>
      ExerciseMetrics.givenStyle(text, size);

  /// How long a pick is seen before the sentence moves, which takes [change]:
  /// from the tap to the sign it is at most 1.6 s.
  static Duration holdFor(Duration change) =>
      Duration(milliseconds: (1600 - change.inMilliseconds).clamp(60, 300));

  /// Both its sentences on a paper with lines [width] long: as large as they
  /// can be at two lines.
  static ({StageMeasure measure, StageLayout layout}) layOut(
    ChangeStep step, {
    required TextTheme text,
    required TextScaler scaler,
    required double width,
    String? rule,
  }) {
    final ChangeStep(:from, :to, :tap) = step;
    late StageMeasure measure;
    late StageLayout layout;
    for (final size in [...ExerciseMetrics.sentence, 18.0, 16.0, 14.0, 12.0]) {
      measure = StageMeasure(style: styleOf(text, size), scaler: scaler);
      layout = FlightPlan.layOut(
        [from.under(rule), to.under(rule)],
        measure: measure,
        maxWidth: width,
        head: SentencePaper.top,
        // (The verb that stays second doesn't move: the others do.)
        pin: from.indexOf(tap) == to.indexOf(tap) ? tap : null,
      );
      if (layout.size.width > width + 0.5) continue;
      if (size <= ExerciseMetrics.sentence.last) break;
      final lines = layout.frames
          .map((f) => f.words.last.line + 1)
          .reduce(math.max);
      if (lines <= ExerciseMetrics.lines) break;
    }
    return (measure: measure, layout: layout);
  }

  @override
  State<ChangeStepView> createState() => _ChangeStepViewState();
}

class _ChangeStepViewState extends State<ChangeStepView>
    with TickerProviderStateMixin, StepTimers {
  late final _words = widget.step.from.words;
  late final _in = AnimationController(
    vsync: this,
    duration: RiseIn.total(_words.length + 1),
  );
  late final _ring = AnimationController(vsync: this, duration: AppMotion.ring);
  late final _t = AnimationController(vsync: this);
  final _scroll = ScrollController();
  bool _begun = false;

  /// The sentence is on its way into the new one; and that can be read.
  bool _moved = false, _stands = false;

  /// The word tapped; '' for "Weiß nicht"; null while open.
  String? _picked;
  bool get _right => _picked == widget.step.tap;

  /// What can be heard of it once it is answered; null: nothing.
  late final String? _says = SaidSentence.of(widget.step.to.text);
  SpeakerRoom _speaker = SentenceSpeaker.none;

  // The layout, made for one size and text scale.
  (PageRoom, TextScaler)? _laidFor;
  late StageMeasure _measure;
  late StageLayout _layout;
  late StageChange _from, _change;
  late PillRows _rows;
  late PageZones _zones;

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
    if (context.reduceMotion || widget.cues.stands) {
      _in.value = 1;
    } else {
      unawaited(_in.forward());
    }
    widget.cues.onEntered();
  }

  @override
  void dispose() {
    for (final c in [_in, _ring, _t]) {
      c.dispose();
    }
    _scroll.dispose();
    super.dispose();
  }

  void _pick(String id) {
    if (_picked != null) return;
    setState(() => _picked = id);
    widget.onAnswer(_right);
    final reduce = context.reduceMotion;
    if (_right) {
      InHand.right();
      if (!reduce) unawaited(_ring.forward(from: 0));
    }
    final long = _change.duration;
    if (reduce) {
      _t.value = 1;
      setState(() => _moved = _stands = true);
      return _goesOn(Duration.zero);
    }
    final hold = ChangeStepView.holdFor(long);
    after(hold, () {
      setState(() => _moved = true);
      _t.duration = long;
      unawaited(_t.forward(from: 0));
    });
    after(hold + long * 0.6, () => setState(() => _stands = true));
    _goesOn(hold + long);
  }

  /// After a right answer the page goes on by itself, once what is said from
  /// [at] on can have been read, unless a finger stays on the paper ([stay]).
  void _goesOn(Duration at) {
    if (!_right) return;
    final to = widget.step.to;
    goOnAfter(
      at +
          TopicTiming.reading(
            to.show?.de ?? '',
            widget.help ? '${to.show?.en ?? ''}${to.en}' : '',
          ),
      widget.cues.onNext,
    );
  }

  String get _meaning => widget.help ? widget.step.to.en : '';

  PageZones _lay(BuildContext context, PageRoom room) {
    final scaler = MediaQuery.textScalerOf(context);
    if (_laidFor == (room, scaler)) return _zones;
    _laidFor = (room, scaler);
    final text = context.text;
    final to = widget.step.to;
    final width = room.width - 2 * ExerciseMetrics.side;
    final inner = width - 2 * ExerciseMetrics.inset;
    final (:measure, :layout) = ChangeStepView.layOut(
      widget.step,
      text: text,
      scaler: scaler,
      width: inner,
      rule: widget.rule,
    );
    _measure = measure;
    _layout = layout;
    final [first, last] = _layout.frames;
    _from = StageChange(null, first, _measure);
    _change = StageChange(first, last, _measure);
    _speaker = SentenceSpeaker.roomOn(
      speaks: _says != null,
      meaning: _meaning,
      last: last.words.last.rect.right,
      width: inner,
    );
    final paper =
        (SentencePaper.top +
                _layout.size.height +
                Meaning.heightOf(
                  _meaning,
                  text: text,
                  scaler: scaler,
                  width: inner,
                  beside: _speaker.beside,
                ) +
                _speaker.under +
                SentencePaper.bottom)
            .ceilToDouble();
    _rows = PillRows.of(
      [for (final word in _words) bareWord(word.text)],
      text: text,
      scaler: scaler,
      width: width,
      largest: _measure.style.fontSize!,
      most: math.max(
        room.height / 2,
        room.height - paper - ExerciseMetrics.between - ExerciseMetrics.last,
      ),
    );
    return _zones = PageZones.of(
      room,
      paper: paper,
      answers: _rows.height,
      reason: PageReason.heightOf(
        show: to.show,
        help: widget.help,
        text: text,
        scaler: scaler,
        width: inner,
      ),
    );
  }

  CardLook _lookOf(String id) {
    final picked = _picked;
    if (picked == null) return CardLook.offered;
    if (id == widget.step.tap) return _right ? CardLook.right : CardLook.reveal;
    return id == picked ? CardLook.dimmed : CardLook.offered;
  }

  @override
  Widget build(BuildContext context) {
    final show = widget.step.to.show;
    return ExercisePage(
      task: widget.step.prompt,
      taskEn: widget.step.promptEn,
      help: widget.help,
      answered: _moved,
      zones: _lay,
      scroll: _scroll,
      onStay: stay,
      paper: _paper,
      reason: PageReason.says(show, null)
          ? PageReason(shown: _stands, help: widget.help, show: show)
          : null,
      over: _over,
      said: SaidSentence.maybe(
        _says,
        stands: _stands,
        active: widget.cues.active,
      ),
      foot: PageFoot(
        step: _picked == null ? FootStep.unsure : FootStep.next,
        onUnsure: () => _pick(''),
        onNext: widget.cues.onNext,
      ),
    );
  }

  Widget _paper(BuildContext context, PageZones zones) {
    final way = _moved ? _change : _from;
    final colors = StageColors.of(context);
    final tag = context.text.labelMedium!.copyWith(height: 1.2);
    return RiseIn(
      progress: _in,
      index: 0,
      count: _words.length + 1,
      child: PagePaper(
        height: zones.paper.height,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            ExerciseMetrics.inset,
            SentencePaper.top,
            ExerciseMetrics.inset,
            SentencePaper.bottom,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                container: true,
                liveRegion: true,
                attributedLabel: german(
                  (_moved ? widget.step.to : widget.step.from).text,
                ),
                excludeSemantics: true,
                child: Heard(
                  _layout.frames.last,
                  says: _says,
                  show: widget.step.to.show,
                  child: AnimatedBuilder(
                    animation: _t,
                    builder: (context, _) => CustomPaint(
                      size: Size.fromHeight(_layout.size.height),
                      painter: StagePainter(
                        pose: way.poseAt(_moved ? _t.value : 1),
                        measure: _measure,
                        colors: colors,
                        tag: tag,
                      ),
                    ),
                  ),
                ),
              ),
              // (What the new sentence means; its room is kept for it.)
              if (_meaning.isNotEmpty)
                ExcludeSemantics(
                  excluding: !_stands,
                  child: AnimatedOpacity(
                    opacity: _stands ? 1 : 0,
                    duration: context.motion(ExerciseTiming.words),
                    child: Meaning(_meaning, beside: _speaker.beside),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _over(BuildContext context, PageZones zones) => [
    for (final (i, word) in _words.indexed)
      Positioned.fromRect(
        rect: _rows.pills[i].shift(zones.answers.topLeft),
        child: RiseIn(
          progress: _in,
          index: i + 1,
          count: _words.length + 1,
          child: IgnorePointer(
            ignoring: _picked != null,
            child: ExcludeSemantics(
              excluding: _picked != null,
              // (The word that moved stays until it stands in the sentence.)
              child: AnimatedOpacity(
                opacity: (word.id == widget.step.tap ? _stands : _moved)
                    ? 0
                    : 1,
                duration: context.motion(TopicTiming.away),
                child: AnswerPill(
                  key: ValueKey('change-${word.id}'),
                  text: bareWord(word.text),
                  style: ExerciseMetrics.answerStyle(context.text, _rows.size),
                  look: _lookOf(word.id),
                  ring: _right && word.id == widget.step.tap ? _ring : null,
                  onTap: _picked == null ? () => _pick(word.id) : null,
                ),
              ),
            ),
          ),
        ),
      ),
  ];
}
