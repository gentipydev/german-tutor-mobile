import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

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
import '../exercise/set_sentence.dart';
import '../exercise/verdict.dart';
import '../exercise/with_paper.dart';
import '../grammar/answer_parts.dart';
import '../grammar/stage/stage_change.dart';
import '../grammar/stage/stage_timing.dart';
import '../placement/answer_card.dart';
import '../speech_bubble.dart';
import '../spoken_language.dart';
import 'step_cues.dart';
import 'topic_parts.dart';

/// The right sentence of three: on a grammar card the one in the right order,
/// at B1 to C2 the formal one, the fitting opinion phrase, the near-synonym,
/// the idiom, the style.
///
/// The three sentences are cards where the thumb is. Over them the sheet says
/// what the right one means (A0 and A1), or the sentence the question is about
/// ([ChoiceStep.sentence]); where there is neither, there is no sheet yet, and
/// the cards are as large as the page lets them be (2026-12-28: an empty box
/// used to wait there). The one that is picked moves up and opens into the
/// sheet, the others leave. Right: it turns sage, one ring of light leaves it,
/// and the page goes on by itself.
///
/// Wrong (2026-12-23): it stands there with the reason under it, then it
/// becomes right in front of the learner. The word that stands wrong is
/// lifted, carried and set down, one that is wrong turns into the right one
/// ([SetSentence.into]). Another sentence altogether steps down under the
/// paper, struck through, and the right one comes in. Then why
/// ([ChoiceStep.note]); the way on is there all along.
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

  /// The learner is told why a wrong sentence is wrong (in the course).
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

  /// How far the sheet reaches under the sentence, by which one was picked.
  late List<double> _saidHeights;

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
    _begin();
    if (widget.cues.active && !old.cues.active) {
      resumeTimers();
    }
  }

  void _begin() {
    if (_begun || !widget.cues.comes) return;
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
    if (_wrong) {
      // (It has been read already: once it stands, it is seen that it is wrong.)
      after(
        ExerciseTiming.beforeMending(
          context,
          ExerciseTiming.way + ExerciseTiming.seesWrong * 0.6,
        ),
        _mend,
      );
      return;
    }
    final at = _motion(ExerciseTiming.takeIn + ExerciseTiming.rule);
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
      ? _onPaper[option].into(
          _onPaper.first,
          room: _zones.over + SentencePaper.top,
        )
      : null;

  /// The wrong sentence becomes right where it stands; or it steps down, and
  /// the right one comes in.
  void _mend() {
    final change = _change;
    if (change == null || context.reduceMotion) {
      _becomes.value = 1;
      setState(() => _shown = 0);
      return _rule(_motion(ExerciseTiming.why));
    }
    _becomes.duration = change.duration;
    unawaited(_becomes.forward());
    after(
      change.standsAfter,
      () => setState(() {
        _shown = 0;
        _ruled = true;
      }),
    );
  }

  /// After a right answer the page goes on by itself, once what the rule says
  /// ([at] this moment) can have been read, unless a finger stays on the paper
  /// ([stay]). A note is there to be read: then the page waits for the learner.
  void _goesOn(Duration at) {
    if (_picked != 0 || widget.step.note != null) return;
    goOnAfter(
      at + TopicTiming.readingOf(_show, help: widget.help),
      widget.cues.onNext,
    );
  }

  // ---- The layout ---------------------------------------------------------------

  /// Over and under a card's words: less where they are set smaller; more, but
  /// not more than that, where nothing else is on the page.
  static const _pad = 12.0, _smallPad = 8.0, _mostPad = 32.0;

  /// What the right sentence means, while that is the question: as large as it
  /// can be with the cards under it.
  static const _askedSizes = [20.0, 18.0, 16.0, 14.0];
  double _askedSize = _askedSizes.first;
  static TextStyle _askedStyle(TextTheme text, double size) =>
      ExerciseMetrics.cardStyle(text, size);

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
      larger: ExerciseMetrics.larger(scaler, tall: room.tall),
      mends: true,
      head: SentencePaper.top,
    );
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
        (SentencePaper.top + sentence + SentencePaper.bottom).ceilToDouble();
    _paperHeight = paperOf(
      _block +
          Meaning.heightOf(_meaning, text: text, scaler: scaler, width: inner),
    );
    // The cards: smaller only where they would take the paper's room.
    const gap = ExerciseMetrics.between, last = ExerciseMetrics.last;
    final count = step.options.length;
    final alone = _about == null && _meaning.isEmpty;
    double cardOf(SetSentence s, [double? pad]) => math
        .max(
          ExerciseMetrics.pill,
          s.letters + 2 * (pad ?? (s.size < 16 ? _smallPad : _pad)),
        )
        .ceilToDouble();
    double tall(List<SetSentence> set) =>
        set.fold(0.0, (sum, s) => sum + cardOf(s)) + gap * (count - 1);
    final sizes = ExerciseMetrics.withLarge(ExerciseMetrics.cardText, scaler);
    // (Sentences are compared word under word: with large text each keeps to one
    // line, as long as that is still large.)
    final onOne = [
      for (final size in sizes)
        if (scaler.scale(size) >= 1.2 * sizes.first) size,
    ];
    // What the sheet says while the question is open.
    var open = 0.0;
    for (final size in alone ? _askedSizes.take(1) : _askedSizes) {
      _askedSize = size;
      open = switch (_about) {
        final about? => paperOf(about.height),
        null when alone => 0,
        null => paperOf(
          ExerciseMetrics.heightOf(
            '“$_meaning”',
            _askedStyle(text, size),
            scaler: scaler,
            width: inner,
          ),
        ),
      };
      List<SetSentence> set(
        List<double> sizes, {
        double Function(List<SetSentence> set)? tall,
      }) => SetSentence.all(
        step.options,
        show: _show,
        hangs: false,
        style: (size) => ExerciseMetrics.cardStyle(text, size),
        scaler: scaler,
        width: inner,
        sizes: sizes,
        larger: ExerciseMetrics.larger(
          scaler,
          tall: room.tall,
          sizes: alone ? const [26, 24, 22, 20] : const [20],
        ),
        lines: 1,
        tall: tall,
        most: math.max(
          room.free * 0.55,
          room.free - (alone ? _paperHeight : open) - gap - last,
        ),
      );
      final short = onOne.isEmpty ? null : set(onOne);
      _onCard = short != null && short.every((s) => s.lines == 1)
          ? short
          : set(sizes, tall: tall);
      if (_about != null || open + gap + tall(_onCard) + last <= room.free) {
        break;
      }
    }
    final pad = !alone || !room.tall
        ? null
        : ((room.free * _share - tall(_onCard)) / (2 * count) + _pad).clamp(
            _pad,
            _mostPad,
          );
    final heights = [for (final s in _onCard) cardOf(s, pad)];
    final cards = heights.fold(0.0, (sum, h) => sum + h) + gap * (count - 1);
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
                    StruckWords.styleOf(text),
                    scaler: scaler,
                    width: inner,
                  ) +
                  Space.sm);
    // (The sheet keeps the sentence's place from the start. Where the cards
    // leave no room for that, it is as large as what it says.)
    final keeps =
        _about == null && cards + gap + last + _paperHeight <= room.free;
    final reasons = [for (var o = 0; o < count; o++) reasonOf(o)];
    _saidHeights = [for (final r in reasons) PageZones.said(room.verdict, r)];
    _zones = PageZones.of(
      room,
      over: _about == null ? _onPaper.first.over : 0,
      paper: keeps ? _paperHeight : open,
      answered: _about == null ? _paperHeight : open + _paperHeight,
      answers: cards,
      reason: reasons.reduce(math.max),
    );
    var top = _zones.answers.top;
    _homes = List.filled(count, Rect.zero);
    for (final o in _order) {
      _homes[o] = Rect.fromLTWH(_zones.answers.left, top, width, heights[o]);
      top += heights[o] + gap;
    }
    _change = _changeOf(_picked ?? 0);
    return _zones;
  }

  /// So much of the page the cards take where nothing else is on it.
  static const _share = 0.66;

  /// Where the picked card goes: it opens into the sheet, with the room for what
  /// will be said on that; or it goes to its place there, under the sentence the
  /// question is about.
  Rect get _place {
    final PageZones(:paper, :sheet) = _zones;
    return _about == null
        ? Rect.fromLTRB(
            sheet.left,
            sheet.top,
            sheet.right,
            _zones.endWith(_saidHeights[math.max(0, _picked ?? 0)]),
          )
        : Rect.fromLTWH(paper.left, paper.bottom, paper.width, _paperHeight);
  }

  /// How far down there its words begin.
  double get _wordsIn =>
      SentencePaper.top +
      (_about == null ? _zones.paper.top - _zones.sheet.top : 0);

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
      verdict: !_landed
          ? null
          : _picked == 0
          ? Verdict.right
          : Verdict.missed,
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
          child: StruckWords(sentence),
        ),
      ),
    );
  }

  Widget _paper(BuildContext context, PageZones zones) {
    if (_about case final about?) {
      return PagePaper(
        height: zones.paper.height + (_picked == null ? 0 : _paperHeight),
        resize: ExerciseTiming.way,
        ring: _picked == 0 ? _ring : null,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: zones.paper.height,
              child: _inset(
                SentenceWords(about, sign: kAlwaysDismissedAnimation),
              ),
            ),
            if (_landed) _sentence(context),
          ],
        ),
      );
    }
    // (The card that has become the sheet looks as that does already: it is
    // another one than the sheet that asked.)
    return _landed
        ? PagePaper(
            key: const ValueKey('landed'),
            height: _paperHeight,
            ring: _picked == 0 ? _ring : null,
            child: _sentence(context),
          )
        : _meaning.isEmpty
        ? SizedBox(height: zones.paper.height)
        : PagePaper(
            height: zones.paper.height,
            child: SizedBox(height: zones.paper.height, child: _asked(context)),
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

  /// What the right sentence means, before one is picked: in the sheet's middle,
  /// from the edge on where the sentence will begin.
  Widget _asked(BuildContext context) => AnimatedOpacity(
    opacity: _picked == null ? 1 : 0,
    duration: context.motion(AppMotion.quick),
    child: OnSheet(
      child: Align(
        alignment: Alignment.centerLeft,
        child: Semantics(
          attributedLabel: english(_meaning),
          excludeSemantics: true,
          child: Text(
            '“$_meaning”',
            style: _askedStyle(
              context.text,
              _askedSize,
            ).copyWith(color: context.colors.onSurfaceVariant),
          ),
        ),
      ),
    ),
  );

  /// The sentence on the sheet, once a card has brought it there.
  Widget _sentence(BuildContext context) {
    final right = _shown == 0;
    return _inset(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: _block,
            child: switch (_change) {
              final change? => MendingSentence(
                change,
                progress: _becomes,
                says: widget.step.options[_shown],
              ),
              null => AnimatedSwitcher(
                duration: context.motion(ExerciseTiming.words),
                reverseDuration: context.motion(ExerciseTiming.leaves),
                switchInCurve: Appears.after,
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
          if (_meaning.isNotEmpty) Meaning(_meaning),
        ],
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
                    duration: context.motion(ExerciseTiming.leaves),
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
          pressed: _picked! < 0 ? 1 : Pressable.pressed,
          from: _homes[goes],
          to: _place,
          scroll: _scroll,
          window: !zones.scrolls
              ? null
              : Rect.fromLTRB(0, 0, zones.room.width, zones.answeredEnd),
          card: _onCard[goes],
          paper: _onPaper[goes],
          wordsIn: _wordsIn,
          meaning: _meaning,
          meaningIn: _wordsIn + _block,
          opens: _about == null,
          sage: _picked == 0,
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

/// The picked card on its way up: it opens into the sheet, or lies down on it,
/// and its sentence grows with it.
class _Rising extends StatelessWidget {
  const _Rising({
    required this.up,
    required this.pressed,
    required this.from,
    required this.to,
    required this.scroll,
    required this.window,
    required this.card,
    required this.paper,
    required this.wordsIn,
    required this.meaning,
    required this.meaningIn,
    required this.opens,
    required this.sage,
  });

  final Animation<double> up;

  /// How small it is where it sets off: a finger was on it.
  final double pressed;

  /// Its place under the paper, and the one on that.
  final Rect from, to;

  /// The paper goes on under it as the task leaves, so where it goes moves, too; and on
  /// its way it shows as far as it will there: the paper's window ([WithPaper]).
  /// (Until 2026-12-29 it came to rest where the paper had been, and the sentence was
  /// up to 100 pt higher in the next frame.)
  final ScrollController scroll;
  final Rect? window;
  final SetSentence card, paper;

  /// What it means, which stands under it there; and so far down there the two
  /// begin.
  final String meaning;
  final double wordsIn, meaningIn;

  /// It becomes the sheet; else there is one, and it only lies down on that.
  final bool opens;

  /// It is the right one: it comes in sage.
  final bool sage;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    final fill = SpeechBubble.fillFor(scheme);
    final end = sheetLook(
      sage && opens ? Verdict.right : null,
      scheme: scheme,
      tutor: context.tutorColors,
    );
    return AnimatedBuilder(
      animation: Listenable.merge([up, scroll]),
      builder: (context, _) {
        final p = AppMotion.settle.transform(up.value);
        // (It is taken in first, then it shows how it was.)
        final told = const Interval(0.35, 0.9).transform(up.value);
        // (On the paper the place it left moves, and the other one stands.)
        final down = Offset(0, scroll.hasClients ? scroll.offset : 0);
        return Positioned.fromRect(
          rect: Rect.lerp(from.shift(down), to, p)!,
          child: IgnorePointer(
            child: WithPaper(
              scroll: scroll,
              window: window?.shift(-to.topLeft),
              child: Transform.scale(
                scale: pressed + (1 - pressed) * p,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: Color.lerp(fill, end.fill, told),
                    borderRadius: BorderRadius.circular(
                      OptionCard.radius +
                          (PagePaper.radius - OptionCard.radius) * p,
                    ),
                    border: Border.all(
                      color: Color.lerp(
                        scheme.primary.withValues(alpha: 0.8),
                        end.edge,
                        told,
                      )!,
                      width: Hairline.state,
                    ),
                    boxShadow: !opens
                        ? null
                        : BoxShadow.lerpList(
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
                      toAt: Offset(ExerciseMetrics.inset, wordsIn),
                      ink: scheme.onSurface,
                    ),
                    child: meaning.isEmpty
                        ? null
                        // (It is laid out where it will stand, and the card opens
                        // over it.)
                        : ClipRect(
                            child: OverflowBox(
                              alignment: Alignment.topLeft,
                              minHeight: to.height,
                              maxHeight: to.height,
                              child: Padding(
                                padding: EdgeInsets.fromLTRB(
                                  ExerciseMetrics.inset,
                                  meaningIn,
                                  ExerciseMetrics.inset,
                                  0,
                                ),
                                child: Opacity(
                                  opacity: const Interval(
                                    0.4,
                                    0.8,
                                  ).transform(up.value),
                                  child: Meaning(meaning),
                                ),
                              ),
                            ),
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
