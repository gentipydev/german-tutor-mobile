import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../course/unit_clips.dart';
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
import '../exercise/in_hand.dart';
import '../exercise/with_paper.dart';
import '../grammar/stage/answered_sentence.dart';
import '../grammar/stage/stage_painter.dart';
import '../grammar/stage/stage_timing.dart';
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
/// stays on the paper. Wrong: a gap's wrong word steps down out of the
/// sentence, struck through, and the right one takes its place; a build's
/// tiles go into the right order, one that doesn't belong ([BuildStep.others])
/// steps down like a gap's; "Weiter" waits until the learner has read it. With
/// reduce motion every change is instant, and a word can still be carried; the
/// pauses stay.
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
/// they can have been read; "Weiter" is there from the moment the answer is
/// judged. For a learner of A0 to A2 a wrong answer is told first why it is
/// wrong ([rule], [WhyWrong]).
///
/// Hör und bau ([HearBuildStep], the course, 2026-12-17) is a build whose
/// sentence is heard: its line plays by itself as the step is first shown,
/// and the speaker on the paper ([HearButton]) plays it again as often as
/// wanted, never at a cost.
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

  /// The grammar rule it tests, for a learner who is told why a wrong answer
  /// is wrong; null: nothing is said of it.
  final String? rule;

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
    ArticleStep(:final noun, :final article) => RuleShow(
      sign: RuleSign.article,
      words: [
        for (final (i, word) in sentenceWords('$article $noun').indexed)
          ShownWord(at: i, word: bareWord(word), article: article),
      ],
      de: '',
      en: '',
    ),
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

  /// Why the learner's answer is wrong, where that can be said.
  RuleReason? _why;

  /// What the rule shows in the answered sentence, and how far it is; null
  /// (or [_ruled] not yet): nothing.
  late final RuleShow? _show = ExerciseStepView.showOf(widget.step);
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
    if (widget.cues.active && !old.cues.active) {
      _begin();
      resumeTimers();
    } else if (!widget.cues.active && old.cues.active) {
      hush();
    }
  }

  /// The cards come in the first time the step is shown (complete at once if
  /// this visit has shown them before).
  void _begin() {
    if (_begun || !widget.cues.active) return;
    _begun = true;
    if (context.reduceMotion || widget.cues.entered) {
      _dealt.value = 1;
      _draws.value = 1;
      _open = true;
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
    for (final c in [_dealt, _ring, _sign, _draws, _drawsAgain]) {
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
      lines: _article ? 1 : ExerciseMetrics.lines,
      centred: _article,
      hangs: hangsUnder(_show),
    );
    _signed = null;
    _head = switch (widget.step) {
      ArticleStep() when _drawing != null => room.height < 400 ? 68 : 104,
      HearBuildStep() => 56,
      _ => 0,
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
        room.height / 2,
        room.height - paper - ExerciseMetrics.between - ExerciseMetrics.last,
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
    _reflow(Duration.zero);
    return _zones;
  }

  /// The room for the longest reason that can come under the paper, a struck
  /// word over it.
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
    if (!_build) {
      return [
        tall(null),
        for (final card in _cards)
          if (!card.correct) tall(_whyWord(card.text)) + _dropped,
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
    ].reduce(math.max);
  }

  /// How much lower the reason stands for a struck word over it.
  double get _dropped =>
      _parkGap + _flow.slotHeight * AnswerPill.struck - Space.xs;

  double get _offset => _scroll.hasClients ? _scroll.offset : 0;

  /// Where gap [slot] is with [cards] in the sentence, on a paper that isn't
  /// scrolled: with the room to its neighbours, for a finger.
  Rect _placeOf(int slot, List<_Card?> cards) {
    final at = _flow
        .layout([for (final card in cards) card?.text])
        .slots[slot]
        .shift(
          _zones.paper.topLeft +
              Offset(ExerciseMetrics.inset, SentencePaper.top + _head),
        );
    return Rect.fromLTRB(
      at.left,
      at.top - _reach,
      at.right,
      at.bottom + _reach,
    );
  }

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
    // (On the paper it went along with it.)
    final along = card.to == null ? 0.0 : card.from - _offset;
    card
      ..to = to
      ..from = _offset
      ..move = move;
    if (move == Duration.zero) {
      card.body.stand(to ?? card.home);
      onDock?.call();
      return;
    }
    card.body
      ..shift(Offset(0, along))
      ..go(to ?? card.home, speed: speed, onDock: onDock);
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
      if (card.to != null) card.body.shift(Offset(0, card.from - _offset));
      card.body.hold();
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
    }
    widget.onAnswer(_outcome == _Outcome.right);
    setState(() {
      // The cards not picked fade back where they are, all alike.
      for (final other in _cards) {
        if (identical(other, card) || _fill.contains(other)) continue;
        other.look = CardLook.dimmed;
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

  /// Why [word] is wrong in the gap; null: not certain, or not asked.
  RuleReason? _whyWord(String word) => switch (widget.rule) {
    final rule? => WhyWrong.word(
      rule: rule,
      answer: _asked.words.first,
      chosen: word,
      sentence: _asked.sentence,
      options: _asked.words,
      show: _show,
    ),
    null => null,
  };

  /// The same for a sentence built of [tiles].
  RuleReason? _whySentence(List<String> tiles) => switch (widget.rule) {
    final rule? => WhyWrong.sentence(
      rule: rule,
      right: StepsV1.filled(_asked.sentence, _asked.words),
      chosen: StepsV1.filled(_asked.sentence, tiles),
      show: _show,
    ),
    null => null,
  };

  void _react() {
    final outcome = _outcome!;
    final reduce = context.reduceMotion;
    setState(() {
      // (The way on is there as soon as it is judged.)
      _judged = true;
      outcome == _Outcome.right ? _isRight(reduce) : _comesRight(reduce);
      // The rest leave; what was picked and what was right stay.
      for (final other in _cards) {
        final stays =
            other.look == CardLook.struck ||
            (_build ? _belongs(other) : other.correct);
        if (stays) continue;
        other
          ..opacity = 0
          ..gone = true;
      }
    });
    if (_article) {
      reduce ? _drawsAgain.value = 1 : unawaited(_drawsAgain.forward());
    }
    if (outcome != _Outcome.right) {
      if (_show != null || _why != null || _note != null) {
        _rule(reduce ? Duration.zero : ExerciseTiming.ruleAfterWrong);
      }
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
      final show? =>
        at + TopicTiming.reading(show.de, widget.help ? show.en : ''),
      null => TopicTiming.onAfterRight,
    }, widget.cues.onNext);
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

  /// Wrong, or not known: what is right comes into the sentence.
  void _comesRight(bool reduce) {
    if (_build) {
      // The tiles go into the right order.
      final tiles = _cards.where(_belongs).toList()
        ..sort((a, b) => a.order!.compareTo(b.order!));
      for (final (i, tile) in _fill.indexed.toList()) {
        if (tile != null && !_belongs(tile)) _strike(tile, i);
      }
      for (final (i, tile) in tiles.indexed) {
        _fill[i] = tile;
        tile.look = CardLook.reveal;
      }
      _reflow(_motion(ExerciseTiming.way));
      return;
    }
    // The right word takes the gap, alone: a wrong one steps down out of the
    // sentence first, and stays under it, struck through.
    final correct = _correct, wrong = _chosen;
    if (wrong != null) _strike(wrong, 0);
    _fill[0] = correct;
    correct.look = CardLook.reveal;
    _last = correct;
    _late = wrong != null && !reduce;
    _reflow(_motion(ExerciseTiming.way));
    if (!_late) return;
    after(TopicTiming.swap, () {
      setState(() {
        _late = false;
        _reflow(_motion(ExerciseTiming.way));
      });
    });
  }

  /// Whether [tile] has a place in the built sentence.
  bool _belongs(_Card tile) => tile.order! < _slots;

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

  /// The answered sentence for the rule's sign, as it is laid out now.
  AnsweredSentence? get _signedNow => !_ruled || _show == null
      ? null
      : _signed ??= AnsweredSentence.maybe(
          show: _show,
          flow: _flow,
          fills: [for (final card in _fill) card!.text],
        );

  /// The colour a word has: of der, die and das its own, from the start; in a
  /// sentence, its rule's, once that shows itself.
  String? _articleOf(_Card card) => _article
      ? card.text
      : !_ruled || _show == null || !_fill.contains(card)
      ? null
      : _show.words
            .where(
              (w) =>
                  w.article != null &&
                  sentenceWords(card.text).contains(w.bare),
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
      paper: _paper,
      drop: _cards.any((c) => c.look == CardLook.struck) ? _dropped : 0,
      reason: PageReason.says(_show, _why, _note)
          ? PageReason(
              shown: _ruled,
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
      fills: [for (final card in now) card?.text],
      empty: [
        for (final card in now) card == null || _late || identical(card, _held),
      ],
      move: _flowMove,
      meaning: _meaning,
      head: _headOf(context),
      headHeight: _head,
      expecting: _wordUp,
      ring: _shines() ? _ring : null,
      sign: signed == null
          ? null
          : AnimatedBuilder(
              animation: _sign,
              builder: (context, _) => CustomPaint(
                painter: StagePainter(
                  pose: signed.poseAt(_sign.value),
                  measure: _flow.plain,
                  colors: StageColors.of(context),
                  tag: context.text.labelMedium!.copyWith(height: 1.2),
                  words: false,
                ),
              ),
            ),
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
    _ => null,
  };

  List<Widget> _over(BuildContext context, PageZones zones) {
    final signed = _signedNow;
    final over = [
      for (final card in _cards)
        if (!_under(card) && !identical(card, _last)) card,
      if (_last case final last? when !_under(last)) last,
    ];
    return [
      for (final card in _cards)
        if (_under(card)) _pill(card),
      for (final card in over) _pill(card),
      if (signed != null && signed.underlined.isNotEmpty)
        Positioned(
          left: zones.paper.left + ExerciseMetrics.inset,
          top: zones.paper.top + SentencePaper.top + _head,
          width: _flow.width,
          height: _flow.height,
          child: IgnorePointer(
            child: WithPaper(
              scroll: _scroll,
              window: _windowFrom(
                zones.paper.topLeft +
                    Offset(ExerciseMetrics.inset, SentencePaper.top + _head),
              ),
              child: CustomPaint(
                painter: CardUnderlinePainter(
                  sentence: signed,
                  t: _sign,
                  color: context.colors.primary,
                ),
              ),
            ),
          ),
        ),
    ];
  }

  /// On a paper longer than its window, what stands on it shows only as far as
  /// that does: the window, for something put [at] there.
  Rect? _windowFrom(Offset at) {
    if (!_zones.scrolls) return null;
    final end = _answered ? _zones.answeredEnd : _zones.openEnd;
    return Rect.fromLTRB(0, 0, _zones.room.width, end).shift(-at);
  }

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
      window: along ? _windowFrom(at.topLeft) : null,
      child: RiseIn(
        progress: _dealt,
        index: card.index,
        count: _cards.length,
        child: IgnorePointer(
          ignoring: !tappable,
          child: AnimatedOpacity(
            opacity: card.opacity,
            duration: _motion(card.gone ? TopicTiming.away : TopicTiming.aside),
            child: RepaintBoundary(
              child: AnswerPill(
                text: card.text,
                style: ExerciseMetrics.answerStyle(context.text, size),
                look: card.look,
                article: _articleOf(card),
                inset: seated ? _reach : 0,
                move: card.move,
                ring: _shines(card) ? _ring : null,
                onTap: tappable ? () => _tap(card) : null,
                hand: _handOn(card),
                held: held,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
