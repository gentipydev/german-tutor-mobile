import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../grammar/place.dart';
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
import '../light.dart';
import '../placement/answer_card.dart';
import '../spoken_language.dart';
import '../topics/exercise_view.dart';
import '../topics/step_cues.dart';
import '../topics/topic_parts.dart';
import 'answer_parts.dart';
import 'place/place_picture.dart';
import 'place/place_scene.dart';
import 'stage/stage_change.dart';
import 'stage/stage_layout.dart';
import 'stage/stage_painter.dart';
import 'stage/word_flight.dart';

/// The sentences of a [PlaceStep] on the stage: every word has the same id in
/// each of them, so that from one to another only the article changes.
class PlaceLines {
  const PlaceLines._(this.measure, this.layout);

  final StageMeasure measure;
  final StageLayout layout;

  /// The sentence of [way] as [rule] shows it; null: as it stands while the
  /// thing is outside, with three dots for the article.
  static SceneFrame frameOf(PlaceStep step, PlaceWay? way, {String? rule}) {
    final gap = step.gap;
    final outside = gap.outside(step.relation);
    final here = way == null ? outside : gap.wordsOf(way);
    final sentence = way == null ? null : step.sentenceOf(way);
    return SceneFrame(
      words: [
        for (final (i, word) in gap.before.indexed) SceneWord('a$i', word),
        // (One word of two is the article; one alone is the article too, or
        // holds it: "im" is "in" with it.)
        for (final (i, word) in here.indexed)
          SceneWord(
            here.length == 2
                ? const ['preposition', 'article'][i]
                : outside.length == 2
                ? 'preposition'
                : 'article',
            word,
          ),
        for (final (i, word) in gap.after.indexed) SceneWord('z$i', word),
      ],
      en: sentence?.en ?? '',
      show: sentence?.show?.under(rule),
    );
  }

  /// [frames] on a paper with lines [width] long: as large as they can be at
  /// two lines.
  factory PlaceLines.of(
    List<SceneFrame> frames, {
    required TextTheme text,
    required TextScaler scaler,
    required double width,
  }) {
    late StageMeasure measure;
    late StageLayout layout;
    for (final size in [...ExerciseMetrics.sentence, 18.0, 16.0, 14.0, 12.0]) {
      measure = StageMeasure(
        style: ExerciseMetrics.givenStyle(text, size),
        scaler: scaler,
      );
      layout = FlightPlan.layOut(
        frames,
        measure: measure,
        maxWidth: width,
        head: SentencePaper.top,
      );
      if (layout.size.width > width + 0.5) continue;
      if (size <= ExerciseMetrics.sentence.last) break;
      final lines = layout.frames
          .map((f) => f.words.last.line + 1)
          .reduce(math.max);
      if (lines <= ExerciseMetrics.lines) break;
    }
    return PlaceLines._(measure, layout);
  }
}

/// Wohin oder wo? (2026-12-23): one verb and two pictures. A thing goes over
/// the edge of a place, or moves there all the time, and the case follows the
/// edge.
///
/// It asks one of two things. **Which picture fits the sentence:** the sentence
/// stands on the paper, and under it two small pictures take turns moving.
/// **Which word fits the picture:** one picture plays over a sentence with a
/// gap, and two words are there for it; that page is a gap's own
/// ([ExerciseStepView]), with the picture on its paper.
///
/// Once it is answered each picture says what happened in it: an arrow over the
/// edge, a point inside. The sentence shows the same sign from its preposition
/// to its article, and a few words under it say why. With reduce motion the
/// pictures stand still with their signs from the start.
class PlaceStepView extends StatelessWidget {
  const PlaceStepView({
    super.key,
    required this.step,
    required this.help,
    required this.seed,
    required this.cues,
    required this.onAnswer,
    this.rule,
    this.explains = true,
  });

  final PlaceStep step;
  final bool help;

  /// The order its pictures or its words are in.
  final int seed;
  final StepCues cues;

  /// The grammar rule it tests: how the line in the answered sentence ends.
  final String? rule;

  /// The learner is told why a wrong word is wrong (A0 to A2).
  final bool explains;

  /// The learner answered: right at the first try or not.
  final ValueChanged<bool> onAnswer;

  static const picture = 'Welches Bild passt?';
  static const pictureEn = 'Which picture fits?';

  /// What a picture says to a screen reader.
  static String says(PlaceWay way) => switch (way) {
    PlaceWay.into => 'Wohin? Von außen hinein.',
    PlaceWay.inside => 'Wo? Die ganze Zeit dort.',
  };

  @override
  Widget build(BuildContext context) => step.picture
      ? _PlacePictures(
          step: step,
          help: help,
          seed: seed,
          cues: cues,
          rule: rule,
          onAnswer: onAnswer,
        )
      : _PlaceWord(
          step: step,
          help: help,
          seed: seed,
          cues: cues,
          rule: rule,
          explains: explains,
          onAnswer: onAnswer,
        );
}

/// One picture to pick, on its card.
class PlaceCard extends StatelessWidget {
  const PlaceCard({
    super.key,
    required this.scene,
    required this.thing,
    required this.way,
    required this.pose,
    required this.look,
    required this.onTap,
    this.ring,
  });

  final PlaceScene scene;
  final PlaceThing thing;
  final PlaceWay way;
  final ValueListenable<PlacePose> pose;
  final CardLook look;

  /// Null: it takes no taps.
  final VoidCallback? onTap;

  /// The light that leaves it once, for the learner's own right answer.
  final Animation<double>? ring;

  static const radius = 18.0, _pad = 6.0;

  /// How tall a card is that is [width] wide.
  static double heightOf(double width) =>
      ((width - 2 * _pad) / PlacePictureView.small + 2 * _pad).ceilToDouble();

  @override
  Widget build(BuildContext context) {
    final look = exerciseLook(
      this.look,
      scheme: context.colors,
      tutor: context.tutorColors,
    );
    final change = context.motion(AppMotion.standard);
    return Semantics(
      container: true,
      button: true,
      enabled: onTap != null,
      attributedLabel: german(PlaceStepView.says(way)),
      onTap: onTap,
      excludeSemantics: true,
      child: Pressable(
        onTap: onTap,
        child: AnimatedOpacity(
          opacity: this.look == CardLook.dimmed ? AnswerPill.dimmed : 1,
          duration: change,
          curve: AppMotion.settle,
          child: LightRing(
            progress: ring ?? kAlwaysDismissedAnimation,
            color: context.tutorColors.success,
            radius: radius,
            child: AnimatedContainer(
              duration: change,
              curve: AppMotion.settle,
              decoration: BoxDecoration(
                color: look.fill,
                borderRadius: BorderRadius.circular(radius),
              ),
              foregroundDecoration: BoxDecoration(
                borderRadius: BorderRadius.circular(radius),
                border: Border.all(color: look.edge, width: Hairline.state),
              ),
              padding: const EdgeInsets.all(_pad),
              child: PlacePictureView(scene: scene, thing: thing, pose: pose),
            ),
          ),
        ),
      ),
    );
  }
}

/// Which picture fits the sentence?
class _PlacePictures extends StatefulWidget {
  const _PlacePictures({
    required this.step,
    required this.help,
    required this.seed,
    required this.cues,
    required this.rule,
    required this.onAnswer,
  });

  final PlaceStep step;
  final bool help;
  final int seed;
  final StepCues cues;
  final String? rule;
  final ValueChanged<bool> onAnswer;

  @override
  State<_PlacePictures> createState() => _PlacePicturesState();
}

class _PlacePicturesState extends State<_PlacePictures>
    with TickerProviderStateMixin, StepTimers {
  late final _scene = PlaceScene.of(widget.step.place, widget.step.relation)!;
  late final _turns = PlaceTurns(
    vsync: this,
    scene: _scene,
    ways: PlaceWay.values,
  );

  /// The pictures, in the order they stand in.
  late final List<PlaceWay> _order = math.Random(widget.seed).nextBool()
      ? PlaceWay.values
      : PlaceWay.values.reversed.toList();

  late final _in = AnimationController(vsync: this, duration: RiseIn.total(3));
  late final _ring = AnimationController(vsync: this, duration: AppMotion.ring);
  late final _sign = AnimationController(vsync: this);
  final _scroll = ScrollController();
  bool _begun = false;

  /// What was picked ([_unsure]: "Weiß nicht"); it is judged; the right one
  /// shows after a wrong one; the sign draws itself; the sentence can be read.
  PlaceWay? _picked;
  bool _unsure = false,
      _judged = false,
      _revealed = false,
      _ruled = false,
      _stands = false;

  bool get _answered => _picked != null || _unsure;
  bool get _right => _picked == widget.step.answer;

  PlaceSentence get _asked => widget.step.asked;
  RuleShow? get _show => _asked.show?.under(widget.rule);

  /// What can be heard of it once it is answered; null: nothing.
  late final String? _says = SaidSentence.of(_asked.de);
  SpeakerRoom _speaker = SentenceSpeaker.none;

  /// What it means shows once it is answered: before, it would say which
  /// picture it is.
  String get _meaning => widget.help ? _asked.en : '';

  // The layout, made for one size and text scale.
  (PageRoom, TextScaler)? _laidFor;
  late PlaceLines _lines;
  late StageChange _change;
  late PageZones _zones;
  late double _card;

  @override
  bool get stepActive => widget.cues.active;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _begin();
  }

  @override
  void didUpdateWidget(_PlacePictures old) {
    super.didUpdateWidget(old);
    if (widget.cues.active && !old.cues.active) {
      _begin();
      resumeTimers();
    }
  }

  void _begin() {
    if (_begun || !widget.cues.active) return;
    _begun = true;
    final reduce = context.reduceMotion;
    if (reduce || widget.cues.stands) {
      _in.value = 1;
    } else {
      unawaited(_in.forward());
    }
    // (Where nothing moves, their lines tell them apart.)
    reduce ? _turns.still() : _turns.play();
    widget.cues.onEntered();
  }

  @override
  void dispose() {
    _turns.dispose();
    for (final c in [_in, _ring, _sign]) {
      c.dispose();
    }
    _scroll.dispose();
    super.dispose();
  }

  void _pick(PlaceWay? way) {
    if (_answered) return;
    setState(() {
      _picked = way;
      _unsure = way == null;
    });
    widget.onAnswer(_right);
    context.reduceMotion ? _judge() : after(ExerciseTiming.takeIn, _judge);
  }

  void _judge() {
    final reduce = context.reduceMotion;
    setState(() => _judged = true);
    _turns.tell(now: reduce);
    if (_right) {
      InHand.right();
      if (!reduce) unawaited(_ring.forward(from: 0));
    }
    if (reduce) {
      _sign.value = 1;
      setState(() => _revealed = _ruled = _stands = true);
      return _goesOn(Duration.zero);
    }
    final rule = _right ? ExerciseTiming.rule : ExerciseTiming.ruleAfterWrong;
    if (!_right) {
      after(ExerciseTiming.seesWrong, () => setState(() => _revealed = true));
    }
    after(rule, () {
      setState(() => _ruled = true);
      _sign.duration = _change.duration;
      unawaited(_sign.forward(from: 0));
    });
    after(rule + _change.duration * 0.6, () => setState(() => _stands = true));
    _goesOn(rule + _change.duration);
  }

  /// After a right answer the page goes on by itself, once what is said from
  /// [at] on can have been read, unless a finger stays on it ([stay]).
  void _goesOn(Duration at) {
    if (!_right) return;
    goOnAfter(
      at +
          TopicTiming.reading(
            _show?.de ?? '',
            widget.help ? '${_show?.en ?? ''}${_asked.en}' : '',
          ),
      widget.cues.onNext,
    );
  }

  PageZones _lay(BuildContext context, PageRoom room) {
    final scaler = MediaQuery.textScalerOf(context);
    if (_laidFor == (room, scaler)) return _zones;
    _laidFor = (room, scaler);
    final text = context.text;
    final width = room.width - 2 * ExerciseMetrics.side;
    final inner = width - 2 * ExerciseMetrics.inset;
    _lines = PlaceLines.of(
      [PlaceLines.frameOf(widget.step, widget.step.answer, rule: widget.rule)],
      text: text,
      scaler: scaler,
      width: inner,
    );
    final frame = _lines.layout.frames.single;
    _change = StageChange(null, frame, _lines.measure);
    _speaker = SentenceSpeaker.roomOn(
      speaks: _says != null,
      meaning: _meaning,
      last: frame.words.last.rect.right,
      width: inner,
    );
    final paper =
        (SentencePaper.top +
                _lines.layout.size.height +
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
    _card = (width - ExerciseMetrics.between) / 2;
    return _zones = PageZones.of(
      room,
      paper: paper,
      answers: PlaceCard.heightOf(_card),
      // (The pictures stay: they say what the sentence does.)
      stay: true,
      reason: PageReason.heightOf(
        show: _show,
        help: widget.help,
        text: text,
        scaler: scaler,
        width: inner,
      ),
    );
  }

  CardLook _lookOf(PlaceWay way) {
    if (!_answered) return CardLook.offered;
    final right = way == widget.step.answer;
    if (!_judged) return way == _picked ? CardLook.chosen : CardLook.offered;
    if (right) {
      return _right
          ? CardLook.right
          : _revealed
          ? CardLook.reveal
          : CardLook.offered;
    }
    return CardLook.dimmed;
  }

  @override
  Widget build(BuildContext context) => ExercisePage(
    task: PlaceStepView.picture,
    taskEn: PlaceStepView.pictureEn,
    help: widget.help,
    answered: _judged,
    zones: _lay,
    scroll: _scroll,
    onStay: stay,
    paper: _paper,
    reason: PageReason.says(_show, null)
        ? PageReason(shown: _ruled, help: widget.help, show: _show)
        : null,
    over: _over,
    said: SaidSentence.maybe(
      _says,
      stands: _stands,
      active: widget.cues.active,
    ),
    foot: PageFoot(
      step: _judged
          ? FootStep.next
          : _answered
          ? FootStep.none
          : FootStep.unsure,
      onUnsure: () => _pick(null),
      onNext: widget.cues.onNext,
    ),
  );

  Widget _paper(BuildContext context, PageZones zones) {
    final colors = StageColors.of(context);
    final tag = context.text.labelMedium!.copyWith(height: 1.2);
    final frame = _lines.layout.frames.single;
    return RiseIn(
      progress: _in,
      index: 0,
      count: 3,
      child: PagePaper(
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
                attributedLabel: german(_asked.de),
                excludeSemantics: true,
                child: Heard(
                  frame,
                  says: _says,
                  show: _show,
                  child: AnimatedBuilder(
                    animation: _sign,
                    builder: (context, _) => CustomPaint(
                      size: Size.fromHeight(_lines.layout.size.height),
                      painter: StagePainter(
                        pose: _change.poseAt(_ruled ? _sign.value : 0),
                        measure: _lines.measure,
                        colors: colors,
                        tag: tag,
                      ),
                    ),
                  ),
                ),
              ),
              // (Its room is kept for it from the start.)
              if (_meaning.isNotEmpty)
                ExcludeSemantics(
                  excluding: !_stands,
                  child: AnimatedOpacity(
                    opacity: _stands ? 1 : 0,
                    duration: context.motion(ExerciseTiming.words),
                    child: Meaning(_meaning, beside: _speaker.beside),
                  ),
                ),
              SizedBox(height: _speaker.under),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _over(BuildContext context, PageZones zones) => [
    for (final (i, way) in _order.indexed)
      Positioned.fromRect(
        rect: Rect.fromLTWH(
          zones.answers.left + i * (_card + ExerciseMetrics.between),
          zones.answers.top,
          _card,
          zones.answers.height,
        ),
        child: RiseIn(
          progress: _in,
          index: i + 1,
          count: 3,
          child: PlaceCard(
            key: ValueKey('place-${way.name}'),
            scene: _scene,
            thing: widget.step.thing,
            way: way,
            pose: _turns.poseOf(way),
            look: _lookOf(way),
            ring: _right && way == _picked ? _ring : null,
            onTap: _answered ? null : () => _pick(way),
          ),
        ),
      ),
  ];
}

/// Which word fits the picture? A gap's own page, with the picture playing on
/// its paper.
class _PlaceWord extends StatefulWidget {
  const _PlaceWord({
    required this.step,
    required this.help,
    required this.seed,
    required this.cues,
    required this.rule,
    required this.explains,
    required this.onAnswer,
  });

  final PlaceStep step;
  final bool help, explains;
  final int seed;
  final StepCues cues;
  final String? rule;
  final ValueChanged<bool> onAnswer;

  @override
  State<_PlaceWord> createState() => _PlaceWordState();
}

class _PlaceWordState extends State<_PlaceWord> with TickerProviderStateMixin {
  late final _scene = PlaceScene.of(widget.step.place, widget.step.relation)!;
  late final _way = widget.step.answer;
  late final _turns = PlaceTurns(vsync: this, scene: _scene, ways: [_way]);
  late final GapStep _gap = widget.step.asGap;
  bool _begun = false;
  Timer? _tells;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _begin();
  }

  @override
  void didUpdateWidget(_PlaceWord old) {
    super.didUpdateWidget(old);
    _begin();
  }

  void _begin() {
    if (_begun || !widget.cues.active) return;
    _begun = true;
    context.reduceMotion ? _turns.still() : _turns.play();
  }

  @override
  void dispose() {
    _tells?.cancel();
    _turns.dispose();
    super.dispose();
  }

  /// The picture says what happened in it as the word is judged.
  void _answered(bool right) {
    widget.onAnswer(right);
    final reduce = context.reduceMotion;
    _tells = Timer(reduce ? Duration.zero : ExerciseTiming.takeIn, () {
      if (mounted) _turns.tell(now: reduce);
    });
  }

  @override
  Widget build(BuildContext context) => ExerciseStepView(
    step: _gap,
    help: widget.help,
    seed: widget.seed,
    cues: widget.cues,
    rule: widget.rule,
    explains: widget.explains,
    onAnswer: _answered,
    head: (
      height: (room, width) => math.min(
        width / PlacePictureView.wide,
        math.max(64.0, room.height * 0.26),
      ),
      build: (context) => Semantics(
        container: true,
        image: true,
        attributedLabel: german(PlaceStepView.says(_way)),
        child: PlacePictureView(
          scene: _scene,
          thing: widget.step.thing,
          pose: _turns.poseOf(_way),
        ),
      ),
    ),
  );
}
