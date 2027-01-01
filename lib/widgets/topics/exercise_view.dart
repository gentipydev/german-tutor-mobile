import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../course/unit_clips.dart';
import '../../grammar/form_row.dart';
import '../../grammar/scene.dart';
import '../../grammar/why_wrong.dart';
import '../../placement/placement_items.dart';
import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../../topics/topic_models.dart';
import '../exercise/answer_pill.dart';
import '../exercise/exercise_flow.dart';
import '../exercise/exercise_metrics.dart';
import '../exercise/exercise_page.dart';
import '../exercise/exercise_parts.dart';
import '../exercise/form_strip.dart';
import '../exercise/in_hand.dart';
import '../exercise/turning_word.dart';
import '../exercise/verdict.dart';
import '../exercise/with_paper.dart';
import '../grammar/stage/answered_sentence.dart';
import '../grammar/stage/stage_layout.dart';
import '../grammar/stage/stage_timing.dart';
import '../grammar/stage/word_flight.dart';
import '../placement/answer_card.dart';
import 'hear_views.dart';
import 'step_cues.dart';
import 'topic_parts.dart';
import 'word_drawings.dart';

/// A gap, der/die/das, or a sentence to build, on the exercises' page
/// ([ExercisePage]).
///
/// The sentence stands on its paper ([SentencePaper], [ExerciseFlow]), the
/// words to pick from are where the thumb is. A word is carried into its gap,
/// which opens for it ([InHand]), or thrown there, or tapped: then it flies. A
/// build's tiles go in like that one by one, between two others, too; they can
/// be moved in the sentence, and go back out with another tap. Nothing of it
/// is judged before "Prüfen", which is there once every place is taken.
///
/// Right: the word turns sage and sends one ring of light (a built sentence
/// turns sage tile by tile), and the page goes on by itself, unless a finger
/// stays on the paper.
///
/// Wrong (2026-12-23): the sentence stands as the learner made it, and under
/// it why that is wrong. Then it becomes right in front of them. A word that
/// is another form of the right one stays in its place and its letters turn,
/// while in the row of its forms ([FormStrip]) the marker goes from the
/// learner's to the right one. Another word steps down out of the sentence,
/// struck through, and the right one takes its place. Of a built sentence the
/// tiles that stand wrong are lifted, carried and set down ([FlightPlan]).
/// The way on is there all along, and waits until the learner has read it.
///
/// With reduce motion every change is instant, and a word can still be
/// carried; the pauses stay.
///
/// der, die or das: the noun stands large on the paper, under its line drawing
/// where there is one, and the three pills have their articles' colours. Once
/// it is answered the drawing draws itself again, in the noun's colour.
///
/// Its cards come in the first time its step is shown; its answer counts as
/// it's given ([onAnswer]). A step of a preparation (B1–C2) says what it
/// practises above it and, once answered, why ([GapStep.note]).
///
/// On a grammar card (2026-12-21) the rule then shows itself in the answered
/// sentence ([showOf]): a thin line runs from "mit" to "dem", an ending
/// lights, and a few words under it say why. The page goes on by itself once
/// they can have been read; the way on is there from the moment the answer is
/// judged. For a learner with the course a wrong answer is told first why it is
/// wrong ([explains], [WhyWrong]).
///
/// Hör und bau ([HearBuildStep], the course, 2026-12-17) is a build whose
/// sentence is heard: its line plays by itself as the step is first shown,
/// and the speaker on the paper ([HearButton]) plays it again as often as
/// wanted, never at a cost.
/// What a view that asks a gap of its own puts over the sentence, on its paper
/// (Wohin oder wo?: the picture the word is for): how tall it is in a room,
/// `width` wide, and itself.
typedef ExerciseHead = ({
  double Function(PageRoom room, double width) height,
  WidgetBuilder build,
});

class ExerciseStepView extends StatefulWidget {
  const ExerciseStepView({
    super.key,
    required this.step,
    required this.help,
    required this.seed,
    required this.cues,
    required this.onAnswer,
    this.tutor,
    this.rule,
    this.explains = true,
    this.head,
  }) : assert(
         step is GapStep ||
             step is ArticleStep ||
             step is BuildStep ||
             step is HearBuildStep,
       );

  /// A [GapStep], [ArticleStep], [BuildStep] or [HearBuildStep].
  final TopicStep step;
  final bool help;

  /// The learner's tutor: whose voice comes first where both recorded a
  /// line (a [HearBuildStep]).
  final String? tutor;

  /// The order the words are shown in.
  final int seed;

  /// Where it is in the training, and how to go on.
  final StepCues cues;

  /// The learner answered: right at the first try or not.
  final ValueChanged<bool> onAnswer;

  /// The grammar rule it tests: how the line in the answered sentence ends, and
  /// which wrong word is another form of the right one; null: it tests none.
  final String? rule;

  /// The learner is told why a wrong answer is wrong, and shown the forms of
  /// its word (in the course).
  final bool explains;

  /// Over the sentence, on its paper; null: only what its step brings (a
  /// noun's drawing, a heard sentence's speaker).
  final ExerciseHead? head;

  /// The three articles, in the order German grammar lists them.
  static const articles = ['der', 'die', 'das'];

  /// The step's sentence with its gaps (`___`) and the words for them, the
  /// right ones first.
  static ({String sentence, List<String> words}) wordsOf(TopicStep step) =>
      switch (step) {
        GapStep(:final sentence, :final options) => (
          sentence: sentence,
          words: options,
        ),
        ArticleStep(:final noun, :final article) => (
          sentence: '${PlacementItem.slot} $noun',
          words: [
            article,
            for (final a in articles)
              if (a != article) a,
          ],
        ),
        BuildStep(:final sentence, :final tiles, :final others) => (
          sentence: sentence,
          words: [...tiles, ...others],
        ),
        HearBuildStep(:final sentence, :final tiles) => (
          sentence: sentence,
          words: tiles,
        ),
        _ => throw ArgumentError.value(
          step,
          'step',
          'not an exercise of words',
        ),
      };

  /// The line a [HearBuildStep] plays; null for any other.
  static UnitClip? clipOf(TopicStep step, {String? tutor}) => switch (step) {
    HearBuildStep(:final topic, :final line) when line.id != null =>
      UnitClips.current.line(
        topic,
        line.id!,
        partner: line.partner,
        tutor: tutor,
      ),
    _ => null,
  };

  /// What it asks, in German and English: what a preparation's exercise
  /// practises, else its kind's question.
  static (String, String) headingOf(TopicStep step) => switch (step) {
    GapStep(skill: final skill?) ||
    BuildStep(skill: final skill?) => (skill.heading, ''),
    ArticleStep() => ('der, die oder das?', 'Which article?'),
    HearBuildStep() => ('Hör zu und bau den Satz', 'Listen and build it.'),
    BuildStep() => ('Den Satz bauen', 'Build the sentence.'),
    _ => ('Welches Wort passt?', 'Which word fits?'),
  };

  /// Why the answer is the answer, shown once it's given (B1–C2).
  static String? noteOf(TopicStep step) => switch (step) {
    GapStep(:final note) || BuildStep(:final note) => note,
    _ => null,
  };

  /// What its rule shows in the answered sentence (a grammar card's
  /// exercises), or a noun in its article's colour; null: nothing.
  static RuleShow? showOf(TopicStep step) => switch (step) {
    GapStep(:final show) || BuildStep(:final show) => show,
    ArticleStep(:final noun, :final article) => RuleShow.ofNoun(article, noun),
    _ => null,
  };

  @override
  State<ExerciseStepView> createState() => _ExerciseStepViewState();
}

enum _Outcome { right, wrong, unsure }

/// One word on the page.
class _Card {
  _Card({
    required this.index,
    required this.text,
    required this.correct,
    required TickerProvider vsync,
    this.order,
  }) : body = TileBody(vsync);

  final int index;
  final String text;
  final bool correct;

  /// What it says: the right form of its word, once it has turned into that.
  late String says = text;

  /// A build tile's place in the right order; past the gaps: it has none.
  final int? order;

  /// Where it is.
  final TileBody body;

  /// Among the answers.
  Rect home = Rect.zero;

  /// Where it belongs now; null: home. On the paper as it was scrolled when
  /// it left ([from]).
  Rect? to;
  double from = 0;
  Duration move = Duration.zero;

  /// It was in the hand last; and it comes onto the paper from there, or from the foot.
  bool up = false, comes = false;
  double opacity = 1;
  CardLook look = CardLook.offered;
  bool gone = false;
}

class _ExerciseStepViewState extends State<ExerciseStepView>
    with TickerProviderStateMixin, StepTimers, HearsClips {
  /// What a Hör und bau plays.
  late final UnitClip? _clip = ExerciseStepView.clipOf(
    widget.step,
    tutor: widget.tutor,
  );

  @override
  List<UnitClip> get ownClips => [?_clip];

  void _hear() {
    if (_clip case final clip?) unawaited(toggle(clip));
  }

  /// Between the paper and a wrong word that stands under it.
  static const _parkGap = 6.0;

  late final _asked = ExerciseStepView.wordsOf(widget.step);
  late final bool _build = switch (widget.step) {
    BuildStep() || HearBuildStep() => true,
    _ => false,
  };
  bool get _article => widget.step is ArticleStep;
  late final int _slots = PlacementItem.slot.allMatches(_asked.sentence).length;

  late final List<_Card> _cards = _deal();
  late final _dealt = AnimationController(
    vsync: this,
    duration: RiseIn.total(_cards.length),
  );
  late final _ring = AnimationController(vsync: this, duration: AppMotion.ring);

  /// A word is in the learner's hand: the empty places brighten for it.
  final _wordUp = ValueNotifier<bool>(false);
  late final _scroll = ScrollController()..addListener(_steer);

  /// A noun's drawing: as it comes in, and in its article's colour.
  late final String? _drawing = switch (widget.step) {
    ArticleStep(:final noun) => WordDrawings.of(noun),
    _ => null,
  };
  late final _draws = AnimationController(
    vsync: this,
    duration: WordDrawings.drawTime(_drawing),
  );
  late final _drawsAgain = AnimationController(vsync: this, duration: _redraw);
  static const _redraw = Duration(milliseconds: 1100);

  // The layout, made for one size and text scale.
  PageRoom? _laidFor;
  TextScaler? _scaledFor;
  late ExerciseFlow _flow;
  late PillRows _rows;
  late PageZones _zones;
  double _head = 0;
  late final List<_Card?> _fill = List.filled(_slots, null);
  Duration _flowMove = Duration.zero;
  Curve _flowCurve = AppMotion.settle;

  /// The right word is still to come into its gap: the wrong one leaves it.
  bool _late = false;

  /// The word in the learner's hand, and where it was picked up; the place that
  /// opens for it now, and whether it has been carried at all.
  _Card? _held;
  Offset _heldAt = Offset.zero;
  int? _opens;
  bool _carried = false;

  /// Who else is in the sentence then, and the places it can go to.
  List<_Card?> _others = const [];
  late Magnet _magnet;

  /// The word that moved last lies over the others.
  _Card? _last;

  bool _open = false, _answered = false, _judged = false, _begun = false;
  _Outcome? _outcome;
  _Card? _chosen;

  /// Why the learner's answer is wrong, where that can be said, and whether it
  /// is by now; the forms of the word that is asked for, where there are some
  /// to show.
  RuleReason? _why;
  bool _told = false;
  FormRow? _forms;

  /// The learner's wrong word where it is another form of the right one, and
  /// turns into it; and that one's own card.
  ({_Card card, _Card instead})? _turns;

  /// The word that decides has begun to show itself, though what is wrong still stands
  /// there: what comes of it is seen after it.
  bool _leads = false;

  /// What was wrong is right now, or on its way there.
  bool _mended = false;

  /// How a built sentence's tiles get into the right order, on the paper as it
  /// was scrolled then; null: they stand.
  ({PlacedFrame from, PlacedFrame to, FlightPlan ways, double offset})? _plan;
  late final _ordering = AnimationController(
    vsync: this,
    duration: ExerciseTiming.mends * StageTiming.landed,
  )..addListener(_carryOn);

  /// What the rule shows in the answered sentence, and how far it is; null
  /// (or [_ruled] not yet): nothing.
  late final RuleShow? _show = ExerciseStepView.showOf(widget.step)
      ?.under(widget.rule);
  late final String? _note = ExerciseStepView.noteOf(widget.step);
  late final _sign = AnimationController(
    vsync: this,
    duration: StageTiming.sign,
  );
  bool _ruled = false;
  AnsweredSentence? _signed;

  /// What the sentence means, for A0 and A1.
  String get _meaning => !widget.help
      ? ''
      : switch (widget.step) {
          GapStep(:final en) ||
          BuildStep(:final en) ||
          HearBuildStep(:final en) ||
          ArticleStep(:final en) => en,
          _ => '',
        };

  List<_Card> _deal() {
    final random = math.Random(widget.seed), words = _asked.words;
    final order = [for (var i = 0; i < words.length; i++) i];
    if (_article) {
      // der, die, das: in their own order, wherever the right one is.
      int place(int i) => ExerciseStepView.articles.indexOf(words[i]);
      order.sort((a, b) => place(a).compareTo(place(b)));
    } else {
      // A build's tiles never already in order.
      do {
        order.shuffle(random);
      } while (_build && order.indexed.every((e) => e.$1 == e.$2));
    }
    return [
      for (final (n, i) in order.indexed)
        _Card(
          index: n,
          text: words[i],
          correct: i == 0,
          order: _build ? i : null,
          vsync: this,
        ),
    ];
  }

  @override
  bool get stepActive => widget.cues.active;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _begin();
  }

  @override
  void didUpdateWidget(ExerciseStepView old) {
    super.didUpdateWidget(old);
    _begin();
    if (widget.cues.active && !old.cues.active) {
      resumeTimers();
    } else if (!widget.cues.active && old.cues.active) {
      hush();
    }
  }

  /// The cards come in the first time the step is shown (complete at once if
  /// this visit has shown them before).
  void _begin() {
    if (_begun || !widget.cues.comes) return;
    _begun = true;
    if (context.reduceMotion || widget.cues.stands) {
      _dealt.value = 1;
      _open = true;
      // (A page that is brought in for the first time draws its noun.)
      if (context.reduceMotion || widget.cues.entered || _drawing == null) {
        _draws.value = 1;
      } else {
        unawaited(_draws.forward());
      }
    } else {
      unawaited(_dealt.forward());
      if (_drawing != null) unawaited(_draws.forward());
      after(
        TopicTiming.cardIn * TopicTiming.ready,
        () => setState(() => _open = true),
      );
    }
    widget.cues.onEntered();
    // A heard sentence plays by itself, once, as it's first shown.
    if (_clip != null) {
      after(
        (context.reduceMotion || widget.cues.entered
                ? Duration.zero
                : TopicTiming.cardIn) +
            HearStepView.firstPlay,
        () {
          if (!_answered) _hear();
        },
      );
    }
  }

  @override
  void dispose() {
    for (final c in [_dealt, _ring, _sign, _draws, _drawsAgain, _ordering]) {
      c.dispose();
    }
    for (final card in _cards) {
      card.body.dispose();
    }
    _wordUp.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Duration _motion(Duration d) => context.motion(d);

  // ---- Layout ---------------------------------------------------------------

  PageZones _lay(BuildContext context, PageRoom room) {
    final scaler = MediaQuery.textScalerOf(context);
    if (_laidFor == room && _scaledFor == scaler) return _zones;
    _laidFor = room;
    _scaledFor = scaler;
    final text = context.text;
    final width = room.width - 2 * ExerciseMetrics.side;
    final inner = width - 2 * ExerciseMetrics.inset;
    _flow = ExerciseFlow.of(
      _asked.sentence,
      _asked.words,
      plain: (size) => ExerciseMetrics.givenStyle(text, size),
      bold: (size) => ExerciseMetrics.answerStyle(text, size),
      scaler: scaler,
      width: inner,
      sizes: _article ? ExerciseMetrics.noun : ExerciseMetrics.sentence,
      larger: _article
          ? const []
          : ExerciseMetrics.larger(scaler, tall: room.tall),
      lines: _article ? 1 : ExerciseMetrics.lines,
      centred: _article,
      hangs: hangsUnder(_show),
    );
    _signed = null;
    _head = switch (widget.step) {
      ArticleStep() when _drawing != null => room.free < 400 ? 68 : 104,
      HearBuildStep() => 56,
      _ => widget.head?.height(room, inner).ceilToDouble() ?? 0,
    };
    final paper = SentencePaper.heightOf(
      _flow,
      meaning: _meaning,
      text: text,
      scaler: scaler,
      head: _head,
    );
    _rows = PillRows.of(
      [for (final card in _cards) card.text],
      text: text,
      scaler: scaler,
      width: width,
      largest: _flow.size,
      // (The paper has the first right to the room, up to a half of it.)
      most: math.max(
        room.free / 2,
        room.free - paper - ExerciseMetrics.between - ExerciseMetrics.last,
      ),
    );
    _zones = PageZones.of(
      room,
      paper: paper,
      answers: _rows.height,
      reason: _mostReason(text, scaler, inner),
    );
    for (final (i, card) in _cards.indexed) {
      card.home = _rows.pills[i].shift(_zones.answers.topLeft);
    }
    // Everyone follows the new measure at once. (What was in the hand is where
    // it belongs again.)
    if (_held != null) {
      _held = _opens = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _wordUp.value = _held != null;
      });
    }
    _plan = null;
    _reflow(Duration.zero);
    return _zones;
  }

  /// The room for the longest reason that can come under the paper, a struck
  /// word or the forms of the right one over it.
  double _mostReason(TextTheme text, TextScaler scaler, double width) {
    double tall(RuleReason? why) => PageReason.heightOf(
      show: _show,
      why: why,
      note: _note,
      help: widget.help,
      text: text,
      scaler: scaler,
      width: width,
    );
    double forms(FormRow? row) =>
        FormStrip.roomOf(row, text: text, scaler: scaler, width: width);
    if (!_build) {
      return [
        forms(_formsOf(null)) + tall(null),
        for (final card in _cards)
          if (!card.correct)
            forms(_formsOf(card.text)) +
                (_sameWord(card.text) ? 0 : _dropped) +
                tall(_whyWord(card.text)),
      ].reduce(math.max);
    }
    // (Of all the wrong orders, those with two neighbours changed over.)
    final tiles = _asked.words.take(_slots).toList();
    return [
      tall(null),
      for (var i = 0; i + 1 < tiles.length; i++)
        tall(
          _whySentence([
            ...tiles.take(i),
            tiles[i + 1],
            tiles[i],
            ...tiles.skip(i + 2),
          ]),
        ),
      // (And a tile that doesn't belong, in each one's place.)
      for (final other in _asked.words.skip(_slots))
        for (var i = 0; i < tiles.length; i++)
          forms(_formsOf(other, i)) +
              (_sameWord(other, i) ? 0 : _dropped) +
              tall(_whySentence([...tiles]..[i] = other)),
    ].reduce(math.max);
  }

  /// How much lower the reason stands for a struck word over it.
  double get _dropped =>
      _parkGap + _flow.slotHeight * AnswerPill.struck - Space.xs;

  double get _offset => _scroll.hasClients ? _scroll.offset : 0;

  /// Where gap [slot] is with [cards] in the sentence, on a paper that isn't
  /// scrolled: with the room to its neighbours, for a finger.
  Rect _placeOf(int slot, List<_Card?> cards) {
    final laid = _flow.layout([for (final card in cards) card?.says]);
    return _touchOf(laid.slots[slot].shift(_wordsAt));
  }

  /// Where the sentence's first line begins, on a paper that isn't scrolled.
  Offset get _wordsAt =>
      _zones.paper.topLeft +
      Offset(ExerciseMetrics.inset, SentencePaper.top + _head);

  /// A seated [pill], with what a finger finds of it.
  Rect _touchOf(Rect pill) => Rect.fromLTRB(
    pill.left,
    pill.top - _reach,
    pill.right,
    pill.bottom + _reach,
  );

  /// The same as the sentence stands now, in the room.
  Rect _slotRect(int slot) => _placeOf(slot, _now).shift(Offset(0, -_offset));

  /// How far a seated word's touch reaches past its pill.
  double get _reach => (_flow.pitch - _flow.slotHeight) / 2;

  /// Who is in the sentence: with a word in the hand, as it would be if it were
  /// let go now.
  List<_Card?> get _now => switch ((_held, _opens)) {
    (null, _) => _fill,
    (_, null) => _others,
    (final held?, final over?) => TileOrder.put(_others, held, over),
  };

  /// The sentence follows who is in it, over [move], and everyone goes to where
  /// they belong: [thrown] with the [speed] the finger let it go with.
  void _reflow(
    Duration move, {
    _Card? thrown,
    Offset? speed,
    VoidCallback? onDock,
  }) {
    _flowMove = move;
    _flowCurve = AppMotion.settle;
    final now = _now;
    for (final card in _cards) {
      if (identical(card, _held) || card.look == CardLook.struck) continue;
      final slot = now.indexOf(card);
      final flies = identical(card, thrown);
      if (_late && slot >= 0) continue;
      _send(
        card,
        slot < 0 ? null : _slotRect(slot),
        move,
        speed: flies ? speed : null,
        onDock: flies ? onDock : null,
      );
    }
  }

  /// [card] goes to [to] on the paper; null: home.
  void _send(
    _Card card,
    Rect? to,
    Duration move, {
    Offset? speed,
    VoidCallback? onDock,
  }) {
    _comesAlong(card);
    card
      ..comes =
          to != null &&
          (card.up || card.to == null || card.comes && card.body.moving)
      ..up = false
      ..to = to
      ..move = move;
    if (move == Duration.zero) {
      card.body.stand(to ?? card.home);
      onDock?.call();
      return;
    }
    card.body.go(to ?? card.home, speed: speed, onDock: onDock);
  }

  /// On the paper [card] went along with that, however far it was scrolled: from now
  /// on its place is seen from where the paper is now.
  void _comesAlong(_Card card) {
    if (card.to != null) card.body.shift(Offset(0, card.from - _offset));
    card.from = _offset;
  }

  /// On a paper that is longer than its window: gap [slot] comes into sight.
  void _reveal(int slot) {
    if (!_zones.scrolls || !_scroll.hasClients) return;
    final at = _slotRect(slot).shift(Offset(0, _offset));
    final window = _scroll.position.viewportDimension;
    final low = math.min(at.top, math.max(0.0, at.bottom + Space.sm - window));
    final double to = _offset
        .clamp(low, at.top)
        .clamp(0.0, _scroll.position.maxScrollExtent)
        .toDouble();
    if ((to - _offset).abs() < 1) return;
    if (context.reduceMotion) {
      _scroll.jumpTo(to);
    } else {
      unawaited(
        _scroll.animateTo(
          to,
          duration: ExerciseTiming.way,
          curve: AppMotion.settle,
        ),
      );
    }
  }

  // ---- In the hand ----------------------------------------------------------

  /// What a finger does with [card].
  InFinger _handOn(_Card card) => InFinger(
    onTake: () => _take(card),
    onMove: (way) => _carry(card, way),
    onLet: (speed) => _let(card, speed),
  );

  void _take(_Card card) {
    InHand.felt();
    // (While another finger holds one, the others can only be tapped.)
    if (_held != null) return;
    setState(() {
      // (From now on it doesn't go along with the paper.)
      _comesAlong(card);
      card
        ..body.hold()
        ..up = true;
      _held = _last = card;
      _heldAt = card.body.at;
      _carried = false;
      final slot = _fill.indexOf(card);
      _opens = slot < 0 ? null : slot;
      _clear();
    });
    _wordUp.value = true;
  }

  /// Who is in the sentence besides the word in the hand, and where that can go.
  void _clear() {
    final held = _held!;
    _others = TileOrder.without(_fill, held);
    _magnet = Magnet.pills(
      [
        for (var i = 0; i < _slots; i++)
          _placeOf(i, TileOrder.put(_others, held, i)),
      ],
      rest: _fill.contains(held) ? null : held.home.center + Offset(0, _offset),
    );
  }

  void _carry(_Card card, Offset way) {
    if (!identical(card, _held)) return;
    card.body.follow(_heldAt + way);
    // (A finger that only taps opens nothing.)
    if (!_carried && way.distance < InHand.slop) return;
    _carried = true;
    _steer();
  }

  /// The place next to the word in the hand opens, the one it left closes.
  void _steer() {
    final held = _held;
    if (held == null || !_carried) return;
    final at = held.body.at, paper = Offset(0, _offset);
    var over = _magnet.nearest(at + paper, now: _opens);
    // (From below the window it finds no place that isn't in sight.)
    if (over != null &&
        _zones.scrolls &&
        at.dy > _zones.openEnd &&
        (_magnet.places[over].center - paper).dy > _zones.openEnd) {
      over = null;
    }
    if (over == _opens) return;
    setState(() {
      _opens = over;
      _reflow(_motion(ExerciseTiming.way));
    });
    if (over == null) return;
    InHand.felt();
    _reveal(over);
  }

  /// Nothing is in the hand any more; [card] was, and is now where it is.
  void _putDown(_Card card) {
    card.from = _offset;
    _held = _opens = null;
    _wordUp.value = false;
  }

  /// [card] is let go: in the place that opened for it or, thrown at the
  /// paper, in the next empty one; else it goes home.
  void _let(_Card card, Offset? speed) {
    if (!identical(card, _held)) return;
    final at = card.body.at, over = _opens, others = _others;
    final before = _fill.indexOf(card);
    final next = others.indexOf(null);
    final paper = _zones.paper.shift(Offset(0, -_offset));
    int? place;
    if (speed == null) {
      place = before < 0 ? null : before;
    } else if (over != null) {
      // (Thrown back down, it isn't to stay there.)
      final away = speed.dy >= InHand.flick && speed.dy > speed.dx.abs();
      place = away ? null : over;
    } else if (next >= 0 &&
        (InHand.throwsAt(paper, at, speed) ||
            InHand.thrownTo(
                  [_magnet.places[next].center - Offset(0, _offset)],
                  at,
                  speed,
                ) !=
                null)) {
      place = next;
    }
    _putDown(card);
    final how = speed ?? Offset.zero;
    if (place == null) {
      _order(others, moved: card, speed: how);
    } else if (_build) {
      _order(TileOrder.put(others, card, place), moved: card, speed: how);
    } else {
      _answer(card, speed: how);
    }
  }

  // ---- Answers --------------------------------------------------------------

  List<_Card> get _built => [for (final c in _fill) ?c];
  _Card get _correct => _cards.firstWhere((c) => c.correct);

  /// Every place of a sentence to build is taken.
  bool get _full => _build && !_fill.contains(null);

  void _tap(_Card card) {
    if (identical(card, _held)) _putDown(card);
    if (!_open || _answered || card.gone) return;
    _last = card;
    if (!_build) return _answer(card);
    // Into the next empty place, or back out of its own.
    final next = _fill.indexOf(null);
    _order(
      _fill.contains(card)
          ? TileOrder.without(_fill, card)
          : next < 0
          ? _fill
          : TileOrder.put(_fill, card, next),
      moved: card,
    );
  }

  /// The sentence is built of [tiles] now; [moved] was tapped, or let go with
  /// [speed].
  void _order(List<_Card?> tiles, {required _Card moved, Offset? speed}) {
    final docks = tiles.contains(moved);
    setState(() {
      _fill.setAll(0, List.of(tiles));
      for (final card in _cards) {
        card.look = _fill.contains(card) ? CardLook.chosen : CardLook.offered;
      }
      // (Another finger may hold one meanwhile.)
      if (_held != null) _clear();
      _reflow(
        _motion(ExerciseTiming.way),
        thrown: moved,
        speed: speed,
        onDock: docks ? InHand.docked : null,
      );
    });
    final next = _fill.indexOf(null);
    if (docks) _reveal(next < 0 ? _slots - 1 : next);
  }

  /// "Prüfen": the built sentence is judged. (By what it says: of two tiles
  /// with the same word each may stand in the other's place.)
  void _check() {
    if (_answered || !_full) return;
    final right = _fill.indexed.every((e) => e.$2!.text == _asked.words[e.$1]);
    _answer(right ? _correct : _built.first, built: right);
  }

  /// The learner's answer, let go with [speed]; [card] null: "Weiß nicht".
  void _answer(_Card? card, {bool? built, Offset? speed}) {
    if (_answered) return;
    _answered = true;
    if (_held case final held?) _putDown(held);
    _outcome = card == null
        ? _Outcome.unsure
        : (built ?? card.correct)
        ? _Outcome.right
        : _Outcome.wrong;
    _chosen = card;
    if (_outcome == _Outcome.wrong) {
      _why = _build
          ? _whySentence([for (final tile in _built) tile.text])
          : _whyWord(card!.text);
      _turns = _turnsOf(card!);
      _forms = switch (_turns) {
        (:final card, :final instead) => _formsOf(card.text, instead.order),
        null when _build => null,
        null => _formsOf(card.text),
      };
    }
    if (_outcome == _Outcome.unsure && !_build) _forms = _formsOf(null);
    widget.onAnswer(_outcome == _Outcome.right);
    setState(() {
      // The cards not picked fade back where they are, all alike; and they are
      // gone at once, for the sheet comes down to them. (Not where one of them is
      // still to come: that would give it away before it is judged.)
      for (final other in _cards) {
        if (identical(other, card) || _fill.contains(other)) continue;
        other.look = CardLook.dimmed;
        if (_waits == null) _leaves(other);
      }
      if (card != null && !_build) {
        // Into the gap, which opens to its width.
        card.look = CardLook.chosen;
        _fill[0] = card;
      }
      _reflow(
        _motion(ExerciseTiming.way),
        thrown: card,
        speed: speed,
        // (What is felt then is whether it is right.)
        onDock: speed == null
            ? null
            : () {
                if (!_judged) InHand.docked();
              },
      );
    });
    if (card != null && !_build) _reveal(0);
    // (A built sentence stands already.)
    _build ? _react() : after(ExerciseTiming.takeIn, _react);
  }

  /// Why [word] is wrong in the gap; null: not certain, or not told.
  RuleReason? _whyWord(String word) => switch (widget.rule) {
    final rule? when widget.explains => WhyWrong.word(
      rule: rule,
      answer: _asked.words.first,
      chosen: word,
      sentence: _asked.sentence,
      options: _asked.words,
      show: _show,
    ),
    _ => null,
  };

  /// The same for a sentence built of [tiles].
  RuleReason? _whySentence(List<String> tiles) => switch (widget.rule) {
    final rule? when widget.explains => WhyWrong.sentence(
      rule: rule,
      right: StepsV1.filled(_asked.sentence, _asked.words),
      chosen: StepsV1.filled(_asked.sentence, tiles),
      show: _show,
    ),
    _ => null,
  };

  /// The sentence with a gap for the word that is asked for: a gap's own, or
  /// a built one's with its other words where they belong, open at [slot].
  String _gapped(int? slot) {
    if (slot == null) return _asked.sentence;
    var at = 0;
    return _asked.sentence.replaceAllMapped(PlacementItem.slot, (gap) {
      final i = at++;
      return i == slot ? gap[0]! : _asked.words[i];
    });
  }

  /// The words that can stand for the right one: a gap's others, or the tiles
  /// that don't belong.
  Iterable<String> get _wrongOnes => _asked.words.skip(_build ? _slots : 1);

  /// The forms to show under the sentence where [word] was picked (null: "Weiß
  /// nicht"), in a built one instead of the tile for [slot]; null: none.
  FormRow? _formsOf(String? word, [int? slot]) {
    if (!widget.explains) return null;
    final answer = _asked.words[slot ?? 0];
    if (_article) return FormRow.articles(answer: answer, chosen: word);
    return switch (widget.rule) {
      final rule? => FormRow.of(
        rule: rule,
        answer: answer,
        chosen: word,
        sentence: _gapped(slot),
        options: _wrongOnes,
        show: _show,
      ),
      null => null,
    };
  }

  /// Whether [word] is another form of the right one: of a gap's, or of the
  /// tile for [slot].
  bool _sameWord(String word, [int? slot]) =>
      _article ||
      switch (widget.rule) {
        final rule? => FormRow.sameWord(
          rule: rule,
          answer: _asked.words[slot ?? 0],
          chosen: word,
          sentence: _gapped(slot),
          options: _wrongOnes,
          show: _show,
        ),
        null => false,
      };

  /// Which word turns into which; null: none. [card]: the one in the gap.
  ({_Card card, _Card instead})? _turnsOf(_Card card) {
    if (!_build) {
      return _sameWord(card.text) ? (card: card, instead: _correct) : null;
    }
    // (One tile that doesn't belong, for the only one that is missing.)
    final wrong = _built.where((tile) => tile.order! >= _slots).toList();
    if (wrong.length != 1) return null;
    final missing = _cards.firstWhere(
      (tile) => tile.order! < _slots && !_fill.contains(tile),
    );
    return _sameWord(wrong.single.text, missing.order)
        ? (card: wrong.single, instead: missing)
        : null;
  }

  void _react() {
    final outcome = _outcome!;
    final reduce = context.reduceMotion;
    // (Of a sentence to build only the order is wrong: its rule is seen once that is
    // right.)
    final leads =
        !reduce &&
        !_build &&
        outcome != _Outcome.right &&
        (_signs?.leads ?? 0) > 0;
    setState(() {
      // (The way on is there as soon as it is judged.)
      _judged = true;
      if (outcome == _Outcome.right) _isRight(reduce);
      if (outcome == _Outcome.unsure && !leads) _comesRight();
      // The rest leave.
      for (final other in _cards) {
        if (_fill.contains(other) || identical(other, _waits)) continue;
        _leaves(other);
      }
    });
    if (_article && outcome == _Outcome.right) _drawAgain();
    if (leads) after(ExerciseTiming.why, _lead);
    switch (outcome) {
      case _Outcome.right:
        break;
      case _Outcome.unsure:
        if (leads) {
          after(ExerciseTiming.seesWhy, () => setState(_comesRight));
        }
        _rule(
          reduce
              ? Duration.zero
              : (leads ? ExerciseTiming.seesWhy : Duration.zero) +
                    ExerciseTiming.ruleAfterWrong,
        );
        return;
      case _Outcome.wrong:
        if (_why != null) {
          after(
            _motion(ExerciseTiming.why),
            () => setState(() => _told = true),
          );
        }
        after(
          ExerciseTiming.beforeMending(
            context,
            leads || _tells ? ExerciseTiming.seesWhy : ExerciseTiming.seesWrong,
          ),
          _mend,
        );
        return;
    }
    InHand.right();
    if (!reduce) {
      after(TopicTiming.ringAfter, () => unawaited(_ring.forward(from: 0)));
    }
    final at = reduce ? Duration.zero : ExerciseTiming.rule;
    if (_show != null || _note != null) _rule(at);
    // (A note is there to be read: the page waits for the learner.)
    if (_note != null) return;
    // On by itself, unless the learner stays: once what the rule says can have
    // been read.
    goOnAfter(switch (_show) {
      _ when _article =>
        (_drawing == null ? at + StageTiming.sign : _redraw) + AppMotion.enter,
      null => TopicTiming.onAfterRight,
      final show => at + TopicTiming.readingOf(show, help: widget.help),
    }, widget.cues.onNext);
  }

  /// Whether something is said, or shown, about what was wrong.
  bool get _tells => _why != null || _forms != null;

  /// The right word, where it is still to come into the gap from its place. (Only
  /// where its way is free: it would go right over what is said under the sentence.)
  _Card? get _waits => switch (_outcome) {
    _Outcome.unsure => _correct,
    _Outcome.wrong when !_build && _turns == null && !_tells => _correct,
    _ => null,
  };

  void _leaves(_Card card) => card
    ..opacity = 0
    ..gone = true;

  void _drawAgain() {
    if (context.reduceMotion) {
      _drawsAgain.value = 1;
    } else {
      unawaited(_drawsAgain.forward());
    }
  }

  /// Right: the word turns sage, a built sentence from its first tile to its
  /// last.
  void _isRight(bool reduce) {
    if (!_build) {
      _chosen!.look = CardLook.right;
      return;
    }
    for (final (i, tile) in _built.indexed) {
      if (reduce || i == 0) {
        tile.look = CardLook.right;
      } else {
        after(TopicTiming.ripple * i, () {
          setState(() => tile.look = CardLook.right);
        });
      }
    }
  }

  /// Not known: what is right comes into the sentence.
  void _comesRight() {
    if (_article) _drawAgain();
    _mended = true;
    _signed = null;
    if (_build) {
      _fill.setAll(0, _rightOrder());
      for (final tile in _built) {
        tile.look = CardLook.reveal;
      }
    } else {
      _fill[0] = _last = _correct..look = CardLook.reveal;
    }
    _reflow(_motion(ExerciseTiming.way));
  }

  // ---- What was wrong becomes right -----------------------------------------

  /// What decides lights up, and its line runs to the gap: when it arrives, the right
  /// word takes the place of what was there, or of nothing.
  void _lead() {
    final to = _signs!.leads;
    setState(() => _leads = true);
    unawaited(_sign.animateTo(to, duration: StageTiming.sign * to));
  }

  void _mend() {
    if (_article) _drawAgain();
    _signed = null;
    final before = List.of(_fill), from = _build ? _frameOf(before) : null;
    if (_turns case (:final card, :final instead)) card.says = instead.text;
    final right = _build ? _rightOrder() : null;
    setState(() => _mended = true);
    final stands = right != null && !listEquals(right, before)
        ? _reorder(from!, right)
        : _turns != null
        ? _turn()
        : _swap();
    _rule(context.reduceMotion ? Duration.zero : stands);
  }

  /// The sentence stands, and all of it is right by now.
  void _settled() {
    _plan = null;
    for (final card in _built) {
      card.look = CardLook.reveal;
    }
  }

  /// The learner's word turns into the right form, where it is; once that can
  /// be read, it has the look of what was put right.
  Duration _turn() {
    final reduce = context.reduceMotion;
    setState(() {
      _reflow(_motion(ExerciseTiming.way));
      if (reduce) _settled();
    });
    if (!reduce) after(TurningWord.reads, () => setState(_settled));
    return TurningWord.reads;
  }

  /// The learner's word steps down out of the sentence and stays under it,
  /// struck through; then the right one takes the gap, alone.
  Duration _swap() {
    final correct = _correct, reduce = context.reduceMotion;
    final flies = correct.opacity > 0;
    setState(() {
      _strike(_chosen!, 0);
      _fill[0] = _last = correct..look = CardLook.reveal;
      if (reduce) correct.opacity = 1;
      _late = !reduce;
      _reflow(_motion(ExerciseTiming.way));
    });
    if (reduce) return Duration.zero;
    after(TopicTiming.swap, () {
      setState(() {
        _late = false;
        if (!flies) _riseInto(0);
        _reflow(_motion(ExerciseTiming.way));
      });
    });
    return ExerciseTiming.ruleAfterWrong;
  }

  /// The word for [slot] comes up into it, from right under it.
  void _riseInto(int slot) {
    final card = _fill[slot]!..opacity = 1, at = _slotRect(slot);
    card.body.stand(at.shift(const Offset(0, 20)));
    _send(card, at, ExerciseTiming.way);
    card.comes = false;
  }

  /// The tiles of a built sentence that stood wrong ([from]) are lifted,
  /// carried and set down, so that it is [right]; the others make room. One
  /// that doesn't belong steps down out of the sentence, and the one that is
  /// missing comes in.
  Duration _reorder(PlacedFrame from, List<_Card> right) {
    final before = List.of(_fill);
    for (final (i, tile) in before.indexed) {
      if (!_belongs(tile!)) _strike(tile, i);
    }
    _fill.setAll(0, right);
    if (context.reduceMotion) {
      setState(() {
        for (final tile in right) {
          tile.opacity = 1;
        }
        _settled();
        _reflow(Duration.zero);
      });
      return Duration.zero;
    }
    // (What the rule is about gets its place: rather it is carried than what
    // is in its way.)
    final about = _show == null
        ? null
        : AnsweredSentence.maybe(
            show: _show,
            flow: _flow,
            fills: [for (final tile in right) tile.says],
          );
    final to = _frameOf(right);
    final ways = FlightPlan.of(
      from,
      to,
      _flow.bold,
      carry: {for (final slot in about?.slots ?? const {}) _idOf(right[slot])},
      room: _zones.over + SentencePaper.top + _head + to.words.first.rect.top,
    );
    final flight = ways.flights.isNotEmpty;
    // (What has no way of its own leaves, and comes in at its new place.)
    final comes = [
      for (final (i, tile) in right.indexed)
        if (!before.contains(tile) || ways.fading.contains(_idOf(tile))) i,
    ];
    final alone = comes.isNotEmpty && !flight && ways.fading.isEmpty;
    setState(() {
      _plan = (from: from, to: to, ways: ways, offset: _offset);
      _flowMove = _ordering.duration!;
      _flowCurve = _MakesRoom(flight: flight);
      for (final (i, tile) in right.indexed) {
        // (One that leaves its line does so from where it is.)
        _comesAlong(tile);
        tile
          ..to = _slotRect(i)
          ..move = Duration.zero;
        if (comes.contains(i)) tile.opacity = 0;
      }
    });
    unawaited(_ordering.forward(from: 0));
    if (comes.isNotEmpty) {
      after(
        alone
            ? TopicTiming.swap
            : ExerciseTiming.mends * StageTiming.comeFrom(flight: flight),
        () => setState(() => comes.forEach(_riseInto)),
      );
    }
    final stands = alone
        ? ExerciseTiming.ruleAfterWrong
        : ExerciseTiming.mends *
              (comes.isEmpty
                  ? StageTiming.landed
                  : StageTiming.came(flight: flight));
    after(stands, () => setState(_settled));
    return stands;
  }

  /// The tiles as they belong. What says the right word already stays, of two
  /// tiles with the same one, too.
  List<_Card> _rightOrder() {
    final words = _asked.words.take(_slots).toList();
    final open = _cards.where(_belongs).toList()
      ..sort((a, b) => a.order!.compareTo(b.order!));
    final stay = [
      for (final (i, tile) in _fill.indexed)
        tile != null && tile.says == words[i] && open.remove(tile)
            ? tile
            : null,
    ];
    return [
      for (final (i, tile) in stay.indexed)
        tile ??
            open.removeAt(open.indexWhere((other) => other.says == words[i])),
    ];
  }

  static String _idOf(_Card tile) => '${tile.index}';

  /// The built sentence with [tiles] in it as a state of the stage, for their
  /// ways: each tile is a word, as wide as its pill.
  PlacedFrame _frameOf(List<_Card?> tiles) {
    final laid = _flow.layout([for (final tile in tiles) tile!.says]);
    final lines = [
      for (final run in laid.runs)
        if (run.card) run.line,
    ];
    return PlacedFrame([
      for (final (i, tile) in tiles.indexed)
        PlacedWord(SceneWord(_idOf(tile!), tile.says), laid.slots[i], lines[i]),
    ], null);
  }

  /// How far the change of the stage is that carries the tiles.
  double get _wayAt => _ordering.value * StageTiming.landed;

  /// The tiles are where they are by now on their ways.
  void _carryOn() {
    final plan = _plan;
    if (plan == null) return;
    final (:from, :to, :ways, :offset) = plan;
    final slide = StageTiming.slide(_wayAt, flight: ways.flights.isNotEmpty);
    final paper = _wordsAt - Offset(0, offset);
    for (final word in to.words) {
      final was = from[word.id];
      if (was == null || ways.fading.contains(word.id)) continue;
      final tile = _cards[int.parse(word.id)];
      final at = switch (ways[word.id]) {
        null => Offset.lerp(was.rect.topLeft, word.rect.topLeft, slide)!,
        final flight =>
          FlightPlan.placeAt(word.id, _wayAt, from, to) -
              Offset(0, _upOf(tile) * flight.lift),
      };
      // (One that turns meanwhile gets the width of its new word.)
      final size = Size.lerp(was.rect.size, word.rect.size, slide)!;
      tile.body.stand(_touchOf((at + paper) & size));
    }
  }

  /// How high [tile] is on its way through the air, as a share of the whole
  /// lift; negative under its line.
  double _upOf(_Card tile) => switch (_plan) {
    (:final from, :final ways, to: _, offset: _) => switch (ways[_idOf(tile)]) {
      final flight? => -FlightPlan.upAt(flight, _wayAt, from),
      null => 0,
    },
    null => 0,
  };

  /// Whether [tile] has a place in the built sentence: its own, or that of the
  /// one it turns into.
  bool _belongs(_Card tile) => switch (_turns) {
    (:final card, :final instead) =>
      identical(tile, card) ||
          tile.order! < _slots && !identical(tile, instead),
    null => tile.order! < _slots,
  };

  /// Whether a wrong word stands under the sentence in the end: what is said
  /// there has its place under that.
  bool get _parks =>
      _outcome == _Outcome.wrong &&
      _turns == null &&
      (!_build ||
          _cards.any(
            (tile) =>
                !_belongs(tile) &&
                (tile.look == CardLook.struck || _fill.contains(tile)),
          ));

  /// A wrong word steps down out of [slot] and stays under the paper, struck
  /// through.
  void _strike(_Card card, int slot) {
    final gap = _slotRect(slot);
    final paper = _zones.paper;
    final side = gap.width / 2 * AnswerPill.struck;
    final height = _flow.slotHeight;
    card.look = CardLook.struck;
    _send(
      card,
      Rect.fromCenter(
        center: Offset(
          gap.center.dx.clamp(paper.left + side, paper.right - side),
          paper.bottom - _offset + _parkGap + height * AnswerPill.struck / 2,
        ),
        width: gap.width,
        height: height,
      ),
      _motion(ExerciseTiming.way),
    );
  }

  /// In a while the rule shows itself in the sentence as it stands then.
  void _rule(Duration at) => after(at, () {
    setState(() => _ruled = true);
    if (context.reduceMotion) {
      _sign.value = 1;
    } else {
      unawaited(_sign.forward());
    }
  });

  /// The answered sentence for the rule's sign, as it is laid out now: with the right
  /// words, on the pills of those that are still in their gaps.
  AnsweredSentence? get _signs => _show == null
      ? null
      : _signed ??= AnsweredSentence.maybe(
          show: _show,
          flow: _flow,
          fills: _build
              ? [for (final card in _fill) card!.says]
              : [_correct.text],
          on: [for (final card in _fill) card?.says],
          leads: !_build && _outcome != _Outcome.right,
        );
  AnsweredSentence? get _signedNow => _ruled || _leads ? _signs : null;

  /// The colour a word has: of der, die and das its own, from the start; in a
  /// sentence, its rule's, once that shows itself.
  String? _articleOf(_Card card) => _article
      ? card.says
      : !_ruled || _show == null || !_fill.contains(card)
      ? null
      : _show.words
            .where(
              (w) =>
                  w.article != null &&
                  sentenceWords(card.says).contains(w.bare),
            )
            .firstOrNull
            ?.article;

  /// Whether the ring of light leaves [card] (or, null, the built
  /// sentence): the learner's own right answer.
  bool _shines([_Card? card]) =>
      _outcome == _Outcome.right &&
      (_build ? card == null : identical(card, _chosen));

  static bool _under(_Card card) =>
      card.look == CardLook.struck || card.look == CardLook.dimmed;

  // ---- The page -------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final (de, en) = ExerciseStepView.headingOf(widget.step);
    return ExercisePage(
      task: de,
      taskEn: en,
      help: widget.help,
      answered: _answered,
      zones: _lay,
      scroll: _scroll,
      carrying: _held != null,
      onStay: stay,
      waits: _answered && _waits != null && !_fill.contains(_waits),
      paper: _paper,
      verdict: !_judged
          ? null
          : _outcome == _Outcome.right
          ? Verdict.right
          : Verdict.missed,
      forms: switch (_forms) {
        final row? => FormStrip(
          row,
          shown: _outcome == _Outcome.wrong ? _judged : _ruled,
          mended: _mended,
        ),
        null => null,
      },
      drop: _parks ? _dropped : 0,
      reason: PageReason.says(_show, _why, _note)
          ? PageReason(
              shown: _ruled,
              told: _told,
              help: widget.help,
              show: _show,
              why: _why,
              note: _note,
            )
          : null,
      over: _over,
      foot: PageFoot(
        step: _judged
            ? FootStep.next
            : _answered
            ? FootStep.none
            : _full
            ? FootStep.check
            : FootStep.unsure,
        onUnsure: () => _open ? _answer(null) : null,
        onCheck: _check,
        onNext: widget.cues.onNext,
      ),
    );
  }

  Widget _paper(BuildContext context, PageZones zones) {
    final signed = _signedNow, now = _now;
    return SentencePaper(
      flow: _flow,
      fills: [for (final card in now) card?.says],
      empty: [
        for (final card in now)
          card == null || _late || card.opacity == 0 || identical(card, _held),
      ],
      move: _flowMove,
      curve: _flowCurve,
      meaning: _meaning,
      head: _headOf(context),
      headHeight: _head,
      expecting: _wordUp,
      ring: _shines() ? _ring : null,
      sign: signed == null
          ? null
          : SentenceSign(signed, t: _sign, move: _flowMove, curve: _flowCurve),
    );
  }

  /// What stands over the sentence on its paper: a heard one's speaker, a
  /// noun's drawing.
  Widget? _headOf(BuildContext context) => switch (widget.step) {
    HearBuildStep() => Align(
      alignment: Alignment.topLeft,
      child: _clip == null
          ? null
          : HearButton(
              playing: hearing,
              breath: breath,
              onTap: _hear,
              size: ExerciseMetrics.touch,
              look: exerciseLook(
                hearing ? CardLook.chosen : CardLook.offered,
                scheme: context.colors,
                tutor: context.tutorColors,
              ),
            ),
    ),
    ArticleStep(:final article) when _drawing != null => Center(
      child: SizedBox.square(
        dimension: _head - Space.sm,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // (The old lines leave as the new ones are drawn over them.)
            FadeTransition(
              opacity: ReverseAnimation(_drawsAgain),
              child: WordDrawingView(drawing: _drawing, progress: _draws),
            ),
            if (_judged)
              WordDrawingView(
                drawing: _drawing,
                progress: _drawsAgain,
                color: context.tutorColors.ofArticle(article).edge,
                stroke: 1.8,
              ),
          ],
        ),
      ),
    ),
    _ => widget.head?.build(context),
  };

  List<Widget> _over(BuildContext context, PageZones zones) {
    final signed = _signedNow;
    // (The right word's own card isn't needed once the learner's has become
    // it.)
    final cards = [
      for (final card in _cards)
        if (!_mended || !identical(card, _turns?.instead)) card,
    ];
    // (Over those that stand: the one that moved last, and what is in the air.)
    int height(_Card card) => _plan?.ways[_idOf(card)] != null
        ? 2
        : identical(card, _last)
        ? 1
        : 0;
    final over = [
      for (var h = 0; h < 3; h++)
        for (final card in cards)
          if (!_under(card) && height(card) == h) card,
    ];
    return [
      for (final card in cards)
        if (_under(card)) _pill(card),
      for (final card in over) _pill(card),
      if (signed != null) _overWords(SignedLetters(signed, t: _sign)),
    ];
  }

  /// Something that lies over the sentence, and over the pills in it.
  Widget _overWords(Widget child) => Positioned(
    left: _wordsAt.dx,
    top: _wordsAt.dy,
    width: _flow.width,
    height: _flow.height,
    child: IgnorePointer(
      child: WithPaper(
        scroll: _scroll,
        window: _window?.shift(-_wordsAt),
        child: child,
      ),
    ),
  );

  /// On a paper longer than its window, what stands on it shows only as far as
  /// that does.
  Rect? get _window => !_zones.scrolls
      ? null
      : Rect.fromLTRB(
          0,
          0,
          _zones.room.width,
          _answered ? _zones.answeredEnd : _zones.openEnd,
        );

  Widget _pill(_Card card) {
    final held = identical(card, _held);
    final at = card.to, struck = card.look == CardLook.struck;
    final seated = at != null && !struck;
    final tappable = _open && !_answered && !card.gone;
    final size = at != null ? _flow.size : _rows.size;
    final along = at != null && !held;
    return CarriedTile(
      key: ValueKey('card-${card.index}'),
      body: card.body,
      scroll: along ? _scroll : null,
      from: card.from,
      window: along ? _window : null,
      // (What steps down does so on the paper; and as a sentence is put right, every
      // tile goes its way there.)
      goal: struck || _plan != null || !card.comes ? null : at?.topLeft,
      child: RiseIn(
        progress: _dealt,
        index: card.index,
        count: _cards.length,
        // (A built sentence is heard as a whole once it is answered. Its tiles would be
        // read in an order of their own, tall as they are on two lines. The word in a
        // gap stays: that is where a screen reader is by then.)
        child: ExcludeSemantics(
          excluding: _build && _answered,
          child: IgnorePointer(
            ignoring: !tappable,
            child: AnimatedOpacity(
              opacity: card.opacity,
              duration: _motion(
                card.gone ? ExerciseTiming.leaves : TopicTiming.aside,
              ),
              child: RepaintBoundary(
                child: ListenableBuilder(
                  listenable: _plan?.ways[_idOf(card)] == null
                      ? kAlwaysDismissedAnimation
                      : _ordering,
                  builder: (context, _) {
                    // (In the air a tile is no higher than its word: it passes
                    // over the others without covering theirs.)
                    final up = _upOf(card).abs();
                    final slim = (_flow.slotHeight - _flow.bold.height) / 2;
                    return AnswerPill(
                      text: card.says,
                      style: ExerciseMetrics.answerStyle(context.text, size),
                      look: card.look,
                      article: _articleOf(card),
                      inset: (seated ? _reach : 0) + slim * up,
                      move: card.move,
                      ring: _shines(card) ? _ring : null,
                      onTap: tappable ? () => _tap(card) : null,
                      hand: _handOn(card),
                      held: held || up > 0.5,
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// How the sentence's own words make room while its tiles go their ways.
class _MakesRoom extends Curve {
  const _MakesRoom({required this.flight});

  final bool flight;

  @override
  double transformInternal(double t) =>
      StageTiming.slide(t * StageTiming.landed, flight: flight);
}
