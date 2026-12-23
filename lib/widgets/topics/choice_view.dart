import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../grammar/round_line.dart';
import '../../grammar/scene.dart' show RuleShow;
import '../../grammar/why_wrong.dart';
import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../../topics/topic_models.dart';
import '../exercise/answer_pill.dart';
import '../exercise/exercise_metrics.dart';
import '../exercise/exercise_page.dart';
import '../exercise/exercise_parts.dart';
import '../exercise/in_hand.dart';
import '../exercise/said_sentence.dart';
import '../exercise/set_sentence.dart';
import '../grammar/answer_parts.dart';
import '../grammar/stage/stage_change.dart';
import '../grammar/stage/stage_timing.dart';
import '../notebook/notebook_parts.dart';
import '../placement/answer_card.dart';
import '../speech_bubble.dart';
import '../spoken_language.dart';
import 'step_cues.dart';
import 'topic_parts.dart';

/// The right sentence of three: on a grammar card the one in the right order,
/// at B1 to C2 the formal one, the fitting opinion phrase, the near-synonym,
/// the idiom, the style.
///
/// The three sentences are cards where the thumb is. On the paper is the place
/// for the one that is right, and what it means; or the sentence the question
/// is about ([ChoiceStep.sentence]). The one that is picked moves up and
/// becomes the paper, the others leave. Right: it turns sage, one ring of
/// light leaves it, and the page goes on by itself.
///
/// Wrong (2026-12-23): it stands there with the reason under it, then it
/// becomes right in front of the learner. The word that stands wrong is
/// lifted, carried and set down, one that is wrong turns into the right one
/// ([SetSentence.into]). Another sentence altogether steps down under the
/// paper, struck through, and the right one comes in. Then why
/// ([ChoiceStep.note]); "Weiter" is there all along.
///
/// On a grammar card (2026-12-21) the rule then shows itself in the right
/// sentence ([ChoiceStep.show]): the verb is marked and "2" stands under it,
/// and a few words under the paper say why.
class ChoiceStepView extends StatefulWidget {
  const ChoiceStepView({
    super.key,
    required this.step,
    required this.seed,
    required this.cues,
    required this.onAnswer,
    this.help = false,
    this.rule,
    this.explains = true,
  });

  final ChoiceStep step;
  final int seed;
  final StepCues cues;

  /// The learner answered: right at the first pick or not.
  final ValueChanged<bool> onAnswer;

  /// English under the German (A0–A1).
  final bool help;

  /// The grammar rule it tests; null: it tests none.
  final String? rule;

  /// The learner is told why a wrong sentence is wrong (A0 to A2).
  final bool explains;

  static const whichEn = 'Which one is right?';

  @override
  State<ChoiceStepView> createState() => _ChoiceStepViewState();
}

class _ChoiceStepViewState extends State<ChoiceStepView>
    with TickerProviderStateMixin, StepTimers {
  late final List<int> _order = [
    for (var i = 0; i < widget.step.options.length; i++) i,
  ]..shuffle(math.Random(widget.seed));
  late final _in = AnimationController(
    vsync: this,
    duration: RiseIn.total(_order.length),
  );
  late final _ring = AnimationController(vsync: this, duration: AppMotion.ring);

  /// What the rule shows in the right sentence, and how far it is.
  late final RuleShow? _show = widget.step.show?.under(widget.rule);
  late final _sign = AnimationController(
    vsync: this,
    duration: StageTiming.sign,
  );

  /// The card on its way up, to become the paper.
  late final _up = AnimationController(
    vsync: this,
    duration: ExerciseTiming.way,
  );
  final _scroll = ScrollController();

  /// The pick (-1 "Weiß nicht"); null while open.
  int? _picked;
  bool _begun = false, _judged = false, _landed = false, _ruled = false;

  /// The sentence on the paper once a card has become it: the pick; then,
  /// where that was wrong, the right one.
  int _shown = 0;

  /// Why the pick is wrong, where that can be said.
  RuleReason? _why;

  /// How the pick becomes the right sentence, its sign too; null: it doesn't.
  StageChange? _change;
  late final _becomes = AnimationController(vsync: this);

  // The layout, made for one size and text scale.
  (PageRoom, TextScaler)? _laidFor;
  late List<SetSentence> _onPaper, _onCard;
  SetSentence? _about;
  late List<Rect> _homes;
  late PageZones _zones;
  double _paperHeight = 0;
  bool _bare = false;

  /// What can be heard of it once it is answered; null: nothing.
  late final String? _says = SaidSentence.of(RoundLine.sentenceOf(widget.step));
  SpeakerRoom _speaker = SentenceSpeaker.none;

  bool get _wrong => _picked != null && _picked! > 0;
  String get _meaning => widget.help ? widget.step.en : '';

  @override
  bool get stepActive => widget.cues.active;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _begin();
  }

  @override
  void didUpdateWidget(ChoiceStepView old) {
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
    for (final c in [_in, _ring, _sign, _up, _becomes]) {
      c.dispose();
    }
    _scroll.dispose();
    super.dispose();
  }

  // ---- The answer -------------------------------------------------------------

  RuleReason? _whyOf(int option) => switch (widget.rule) {
    final rule? when option > 0 && widget.explains => WhyWrong.sentence(
      rule: rule,
      right: widget.step.options.first,
      chosen: widget.step.options[option],
      show: _show,
    ),
    _ => null,
  };

  /// [option] is picked; -1: "Weiß nicht".
  void _pick(int option) {
    if (_picked != null) return;
    final right = option == 0, reduce = context.reduceMotion;
    setState(() {
      _picked = option;
      _why = _whyOf(option);
      _shown = math.max(0, option);
      _change = _changeOf(option);
    });
    widget.onAnswer(right);
    if (right) InHand.right();
    if (reduce) {
      setState(() => _judged = _landed = true);
      _up.value = 1;
    } else {
      unawaited(_up.forward());
      // (The way on is there as soon as it is judged.)
      after(ExerciseTiming.takeIn * 0.7, () => setState(() => _judged = true));
      after(ExerciseTiming.way, () {
        setState(() => _landed = true);
        if (right) unawaited(_ring.forward(from: 0));
      });
    }
    final lands = _motion(ExerciseTiming.way);
    if (_wrong) {
      after(
        lands +
            (_why == null ? ExerciseTiming.seesWrong : ExerciseTiming.readsWhy),
        _mend,
      );
      return;
    }
    final at = lands + _motion(const Duration(milliseconds: 60));
    _rule(at);
    _goesOn(at);
  }

  Duration _motion(Duration d) => context.motion(d);

  /// In a while the rule shows itself in the right sentence.
  void _rule(Duration at) => after(at, () {
    setState(() => _ruled = true);
    if (context.reduceMotion) {
      _sign.value = 1;
    } else {
      unawaited(_sign.forward());
    }
  });

  /// How [option] becomes the right one; null: it doesn't.
  StageChange? _changeOf(int option) => option > 0 && _onPaper[option].mends
      ? _onPaper[option].into(_onPaper.first)
      : null;

  /// The wrong sentence becomes right where it stands; or it steps down, and
  /// the right one comes in.
  void _mend() {
    final change = _change;
    if (change == null || context.reduceMotion) {
      _becomes.value = 1;
      setState(() => _shown = 0);
      return _rule(_motion(const Duration(milliseconds: 110)));
    }
    _becomes.duration = change.duration;
    unawaited(_becomes.forward());
    after(
      StageTiming.change * change.stands,
      () => setState(() {
        _shown = 0;
        _ruled = true;
      }),
    );
  }

  /// After a right answer the page goes on by itself, once what the rule says
  /// ([at] this moment) can have been read, unless a finger stays on the paper
  /// ([stay]). A note is there to be read: then
  /// "Weiter" waits for the learner.
  void _goesOn(Duration at) {
    if (_picked != 0 || widget.step.note != null) return;
    final show = _show;
    goOnAfter(
      show == null
          ? at + TopicTiming.onAfterRight
          : at + TopicTiming.reading(show.de, widget.help ? show.en : ''),
      widget.cues.onNext,
    );
  }

  // ---- The layout ---------------------------------------------------------------

  /// Over and under a card's words; less where they are set smaller.
  static double _padOf(SetSentence s) => s.size < 16 ? 8 : 12;

  PageZones _lay(BuildContext context, PageRoom room) {
    final scaler = MediaQuery.textScalerOf(context);
    if (_laidFor == (room, scaler)) return _zones;
    _laidFor = (room, scaler);
    final text = context.text, step = widget.step;
    final width = room.width - 2 * ExerciseMetrics.side;
    final inner = width - 2 * ExerciseMetrics.inset;
    TextStyle given(double size) => ExerciseMetrics.givenStyle(text, size);
    _onPaper = SetSentence.all(
      step.options,
      show: _show,
      style: given,
      scaler: scaler,
      width: inner,
      mends: true,
      head: SentencePaper.top,
    );
    _change = _changeOf(_picked ?? 0);
    _about = switch (step.sentence) {
      final about? => SetSentence.one(
        '„$about“',
        style: given,
        scaler: scaler,
        width: inner,
      ),
      null => null,
    };
    double paperOf(double sentence) =>
        SentencePaper.top + sentence + SentencePaper.bottom;
    _speaker = SentenceSpeaker.roomOn(
      speaks: _says != null,
      meaning: _meaning,
      last: _onPaper.first.frame.words.last.rect.right,
      width: inner,
    );
    final meaning = Meaning.heightOf(
      _meaning,
      text: text,
      scaler: scaler,
      width: inner,
      beside: _speaker.beside,
    );
    _paperHeight =
        (paperOf(math.max(_block, _onPaper.first.height + _speaker.under)) +
                meaning)
            .ceilToDouble();
    final about = switch (_about) {
      final about? => paperOf(about.height).ceilToDouble(),
      null => null,
    };

    // The cards: smaller only where they would take the paper's room.
    const gap = ExerciseMetrics.between;
    double cardOf(SetSentence s) => math
        .max(ExerciseMetrics.pill, s.letters + 2 * _padOf(s))
        .ceilToDouble();
    double tall(List<SetSentence> set) =>
        set.fold(0.0, (sum, s) => sum + cardOf(s)) + gap * (set.length - 1);
    _onCard = SetSentence.all(
      step.options,
      show: _show,
      hangs: false,
      style: (size) => ExerciseMetrics.cardStyle(text, size),
      scaler: scaler,
      width: inner,
      sizes: ExerciseMetrics.withLarge(ExerciseMetrics.cardText, scaler),
      tall: tall,
      most: math.max(
        room.height * 0.55,
        room.height - (about ?? _paperHeight) - gap - ExerciseMetrics.last,
      ),
    );
    // (With no room for the place of a sentence, its meaning stands alone.)
    _bare =
        about == null &&
        tall(_onCard) + gap + ExerciseMetrics.last + _paperHeight > room.height;
    final open =
        about ??
        (!_bare
            ? _paperHeight
            : _meaning.isEmpty
            ? 0
            : paperOf(meaning).ceilToDouble());
    double reasonOf(int option) =>
        PageReason.heightOf(
          show: _show,
          why: _whyOf(option),
          note: step.note,
          help: widget.help,
          text: text,
          scaler: scaler,
          width: inner,
        ) +
        (_onPaper[option].mends || option == 0
            ? 0
            : ExerciseMetrics.heightOf(
                    step.options[option],
                    _struckStyle(text),
                    scaler: scaler,
                    width: inner,
                  ) +
                  Space.sm);
    _zones = PageZones.of(
      room,
      over: about == null ? _onPaper.first.over : 0,
      paper: open,
      answered: about == null ? _paperHeight : about + gap + _paperHeight,
      answers: tall(_onCard),
      reason: [for (var o = 0; o < step.options.length; o++) reasonOf(o)]
          .reduce(math.max),
    );
    var top = _zones.answers.top;
    _homes = List.filled(step.options.length, Rect.zero);
    for (final o in _order) {
      final height = cardOf(_onCard[o]);
      _homes[o] = Rect.fromLTWH(_zones.answers.left, top, width, height);
      top += height + gap;
    }
    return _zones;
  }

  static TextStyle _struckStyle(TextTheme text) =>
      ExerciseMetrics.reasonStyle(text);

  /// Where the picked card goes: it becomes the paper, or a second one under
  /// the sentence the question is about.
  Rect get _place => Rect.fromLTWH(
    _zones.paper.left,
    _zones.paper.top +
        (_about == null ? 0 : _zones.paper.height + ExerciseMetrics.between),
    _zones.paper.width,
    _paperHeight,
  );

  // ---- The page -----------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final step = widget.step;
    final says = PageReason.says(_show, _why, step.note);
    final parks = _wrong && _change == null;
    return ExercisePage(
      task: step.prompt,
      taskEn: ChoiceStepView.whichEn,
      help: widget.help,
      answered: _picked != null,
      zones: _lay,
      scroll: _scroll,
      onStay: stay,
      paper: _paper,
      reason: !parks && !says
          ? null
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (parks) _stepped(context, step.options[_picked!]),
                if (says)
                  PageReason(
                    shown: _ruled,
                    told: _landed,
                    help: widget.help,
                    show: _show,
                    why: _why,
                    note: step.note,
                  ),
              ],
            ),
      over: _over,
      said: SaidSentence.maybe(
        _says,
        stands: _ruled,
        active: widget.cues.active,
      ),
      foot: PageFoot(
        step: _judged
            ? FootStep.next
            : _picked != null
            ? FootStep.none
            : FootStep.unsure,
        onUnsure: () => _pick(-1),
        onNext: widget.cues.onNext,
      ),
    );
  }

  /// The wrong sentence under the paper, struck through.
  Widget _stepped(BuildContext context, String sentence) {
    final ink = context.colors.onSurfaceVariant;
    final down = _landed && _shown == 0;
    return AnimatedSlide(
      offset: down ? Offset.zero : const Offset(0, -0.8),
      duration: context.motion(AppMotion.enter),
      curve: AppMotion.settle,
      child: AnimatedOpacity(
        opacity: down ? 1 : 0,
        duration: context.motion(AppMotion.enter),
        curve: Curves.easeOut,
        child: Padding(
          padding: const EdgeInsets.only(bottom: Space.sm),
          child: GermanText(
            sentence,
            style: _struckStyle(context.text).copyWith(
              color: ink,
              decoration: TextDecoration.lineThrough,
              decorationColor: ink,
            ),
          ),
        ),
      ),
    );
  }

  Widget _paper(BuildContext context, PageZones zones) {
    final about = _about;
    final place = _landed ? _become(context) : _waiting(context);
    if (about == null) return place;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PagePaper(
          height: zones.paper.height,
          child: _inset(SentenceWords(about, sign: kAlwaysDismissedAnimation)),
        ),
        if (_picked != null) ...[
          const SizedBox(height: ExerciseMetrics.between),
          if (_landed) place else SizedBox(height: _paperHeight),
        ],
      ],
    );
  }

  static Widget _inset(Widget child) => Padding(
    padding: const EdgeInsets.fromLTRB(
      ExerciseMetrics.inset,
      SentencePaper.top,
      ExerciseMetrics.inset,
      SentencePaper.bottom,
    ),
    child: child,
  );

  double get _block => _onPaper.map((s) => s.height).reduce(math.max);

  /// The paper before a sentence is picked: its place, and what it means.
  Widget _waiting(BuildContext context) => _bare && _meaning.isEmpty
      ? const SizedBox.shrink()
      : PagePaper(
          height: _bare ? _zones.paper.height : _paperHeight,
          child: _inset(
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!_bare)
                  SizedBox(
                    height: _block,
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: Space.sm),
                      child: Semantics(
                        attributedLabel: german('…'),
                        child: const EmptyPlace(radius: 14),
                      ),
                    ),
                  ),
                if (_meaning.isNotEmpty)
                  Meaning(_meaning, beside: _speaker.beside),
              ],
            ),
          ),
        );

  /// The paper once a sentence has become it.
  Widget _become(BuildContext context) {
    final right = _shown == 0;
    return PagePaper(
      height: _paperHeight,
      sage: right,
      ring: _picked == 0 ? _ring : null,
      child: _inset(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: _block,
              child: Heard(
                _change?.to ?? _onPaper.first.frame,
                show: _show,
                // (Where the question is what a sentence means, that one is said:
                // it stands over the paper.)
                says: _says == SaidSentence.of(widget.step.options.first)
                    ? _says
                    : null,
                child: switch (_change) {
                  final change? => MendingSentence(
                    change,
                    progress: _becomes,
                    says: widget.step.options[_shown],
                  ),
                  null => AnimatedSwitcher(
                    duration: context.motion(AppMotion.enter),
                    reverseDuration: context.motion(AppMotion.quick),
                    switchInCurve: AppMotion.settle,
                    layoutBuilder: (current, before) => Stack(
                      alignment: Alignment.topLeft,
                      children: [...before, ?current],
                    ),
                    child: Semantics(
                      key: ValueKey(_shown),
                      liveRegion: right,
                      child: SentenceWords(
                        _onPaper[_shown],
                        sign: right ? _sign : kAlwaysDismissedAnimation,
                      ),
                    ),
                  ),
                },
              ),
            ),
            if (_meaning.isNotEmpty) Meaning(_meaning, beside: _speaker.beside),
          ],
        ),
      ),
    );
  }

  List<Widget> _over(BuildContext context, PageZones zones) {
    final goes = _picked == null ? null : math.max(0, _picked!);
    return [
      for (final (n, o) in _order.indexed)
        if (o != goes)
          Positioned.fromRect(
            key: ValueKey('option-$o'),
            rect: _homes[o],
            child: RiseIn(
              progress: _in,
              index: n,
              count: _order.length,
              child: IgnorePointer(
                ignoring: _picked != null,
                child: ExcludeSemantics(
                  excluding: _picked != null,
                  child: AnimatedOpacity(
                    opacity: _picked == null ? 1 : 0,
                    duration: context.motion(TopicTiming.away),
                    child: OptionCard(
                      sentence: _onCard[o],
                      onTap: _picked == null ? () => _pick(o) : null,
                    ),
                  ),
                ),
              ),
            ),
          ),
      if (goes != null && !_landed)
        _Rising(
          up: _up,
          from: _homes[goes],
          to: _place,
          card: _onCard[goes],
          paper: _onPaper[goes],
          meaning: _meaning,
          beside: _speaker.beside,
          sage: goes == 0,
        ),
    ];
  }
}

/// A sentence to pick, on its card.
class OptionCard extends StatelessWidget {
  const OptionCard({super.key, required this.sentence, required this.onTap});

  final SetSentence sentence;
  final VoidCallback? onTap;

  String get text => sentence.text;

  static const radius = 18.0;

  @override
  Widget build(BuildContext context) {
    final look = exerciseLook(
      CardLook.offered,
      scheme: context.colors,
      tutor: context.tutorColors,
    );
    return Semantics(
      container: true,
      button: true,
      enabled: onTap != null,
      attributedLabel: german(text),
      onTap: onTap,
      excludeSemantics: true,
      child: Pressable(
        onTap: onTap,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: look.fill,
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(color: look.edge, width: Hairline.state),
          ),
          child: LayoutBuilder(
            builder: (context, constraints) => CustomPaint(
              painter: GrowingWords(
                from: sentence,
                to: sentence,
                p: 0,
                fromAt: wordsAt(sentence, constraints.maxHeight),
                toAt: Offset.zero,
                ink: look.ink,
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Where its words begin on a card of [height].
  static Offset wordsAt(SetSentence sentence, double height) =>
      Offset(ExerciseMetrics.inset, (height - sentence.letters) / 2);
}

/// The picked card on its way up: it becomes the paper, its sentence growing
/// with it.
class _Rising extends StatelessWidget {
  const _Rising({
    required this.up,
    required this.from,
    required this.to,
    required this.card,
    required this.paper,
    required this.meaning,
    required this.beside,
    required this.sage,
  });

  final Animation<double> up;
  final Rect from, to;
  final SetSentence card, paper;

  /// What it means, which stands on the paper all along; and what stays free
  /// there for the speaker.
  final String meaning;
  final double beside;

  /// It is the right one: it comes in sage.
  final bool sage;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors, right = context.tutorColors.success;
    final fill = SpeechBubble.fillFor(scheme);
    final end = sage
        ? Color.alphaBlend(right.withValues(alpha: 0.10), fill)
        : fill;
    return AnimatedBuilder(
      animation: up,
      builder: (context, _) {
        final p = AppMotion.settle.transform(up.value);
        // (It is taken in first, then it shows how it was.)
        final told = const Interval(0.35, 0.9).transform(up.value);
        return Positioned.fromRect(
          rect: Rect.lerp(from, to, p)!,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Color.lerp(fill, end, told),
                borderRadius: BorderRadius.circular(
                  OptionCard.radius +
                      (PagePaper.radius - OptionCard.radius) * p,
                ),
                border: Border.all(
                  color: Color.lerp(
                    scheme.primary.withValues(alpha: 0.8),
                    right.withValues(alpha: sage ? 0.8 : 0),
                    told,
                  )!,
                  width: Hairline.state,
                ),
                boxShadow: BoxShadow.lerpList(
                  null,
                  SpeechBubble.shadowsFor(scheme),
                  p,
                ),
              ),
              child: CustomPaint(
                painter: GrowingWords(
                  from: card,
                  to: paper,
                  p: p,
                  fromAt: OptionCard.wordsAt(card, from.height),
                  toAt: const Offset(ExerciseMetrics.inset, SentencePaper.top),
                  ink: scheme.onSurface,
                ),
                child: meaning.isEmpty
                    ? null
                    : Align(
                        alignment: Alignment.bottomLeft,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(
                            ExerciseMetrics.inset,
                            0,
                            ExerciseMetrics.inset,
                            SentencePaper.bottom,
                          ),
                          child: Opacity(
                            opacity: const Interval(
                              0.4,
                              0.8,
                            ).transform(up.value),
                            child: Meaning(meaning, beside: beside),
                          ),
                        ),
                      ),
              ),
            ),
          ),
        );
      },
    );
  }
}
