import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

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
/// words to pick from are where the thumb is. A tapped word flies into its
/// gap; a build's tiles go in as they're tapped (and back out with another
/// tap). Right: the word turns sage and sends one ring of light (a built
/// sentence turns sage tile by tile), and the page goes on by itself. Wrong: a
/// gap's wrong word steps down out of the sentence, struck through, and the
/// right one takes its place; a build's tiles go into the right order, one
/// that doesn't belong ([BuildStep.others]) steps down like a gap's; "Weiter"
/// waits until the learner has read it. With reduce motion every change is
/// instant; the pauses stay.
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
    this.order,
  });

  final int index;
  final String text;
  final bool correct;

  /// A build tile's place in the right order; past the gaps: it has none.
  final int? order;

  /// Among the answers.
  Rect home = Rect.zero;

  /// Where it's going now; null: home. On the paper as it was scrolled when
  /// it left ([from]).
  Rect? to;
  double from = 0;
  Duration move = Duration.zero;
  double opacity = 1;
  CardLook look = CardLook.offered;
  bool gone = false;
  int? placed; // a build tile in this gap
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
  final _wordDown = ValueNotifier<bool>(false);
  final _scroll = ScrollController();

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
  late final List<bool> _empty = List.filled(_slots, true);
  Duration _flowMove = Duration.zero;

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
    _wordDown.dispose();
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
    // Seated words follow the new measure at once.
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

  /// Where gap [slot] is in the room, as the paper is scrolled now: with the
  /// room to its neighbours, for a finger.
  Rect _slotRect(int slot) {
    final laid = _flow.layout(_fills);
    final at = laid.slots[slot].shift(
      _zones.paper.topLeft +
          Offset(ExerciseMetrics.inset, SentencePaper.top + _head - _offset),
    );
    return Rect.fromLTRB(
      at.left,
      at.top - _reach,
      at.right,
      at.bottom + _reach,
    );
  }

  /// How far a seated word's touch reaches past its pill.
  double get _reach => (_flow.pitch - _flow.slotHeight) / 2;

  List<String?> get _fills => [for (final card in _fill) card?.text];

  /// The sentence follows what sits in its gaps, over [move], and every
  /// seated word goes to where its gap will be.
  void _reflow(Duration move) {
    _flowMove = move;
    for (final (i, card) in _fill.indexed) {
      if (card == null) continue;
      card
        ..to = _slotRect(i)
        ..from = _offset
        ..move = move;
    }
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

  // ---- Answers --------------------------------------------------------------

  List<_Card> get _built => [for (final c in _fill) ?c];
  _Card get _correct => _cards.firstWhere((c) => c.correct);

  void _tap(_Card card) {
    if (!_open || _answered || card.gone) return;
    _build ? _place(card) : _answer(card);
  }

  /// A build tile: into the next gap, or back out of its gap.
  void _place(_Card card) {
    setState(() {
      if (card.placed != null) {
        final left = _built..remove(card);
        card
          ..placed = null
          ..to = null
          ..move = _motion(ExerciseTiming.way)
          ..look = CardLook.offered;
        for (var i = 0; i < _slots; i++) {
          _fill[i] = i < left.length ? left[i] : null;
          _empty[i] = i >= left.length;
          if (i < left.length) left[i].placed = i;
        }
        _reflow(_motion(ExerciseTiming.way));
        return;
      }
      final at = _built.length;
      if (at >= _slots) return;
      card
        ..placed = at
        ..look = CardLook.chosen;
      _fill[at] = card;
      _empty[at] = false;
      _reflow(_motion(ExerciseTiming.way));
    });
    if (card.placed case final at?) _reveal(math.min(at + 1, _slots - 1));
    if (_built.length == _slots) {
      after(_motion(const Duration(milliseconds: 350)), () {
        // Still full (a tile may have been sent back since)?
        final built = _built;
        if (built.length != _slots || _answered) return;
        final right = built.indexed.every((e) => e.$2.order == e.$1);
        _answer(right ? _correct : built.first, built: right);
      });
    }
  }

  /// The learner's answer; [card] null: "Weiß nicht".
  void _answer(_Card? card, {bool? built}) {
    if (_answered) return;
    _answered = true;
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
        if (identical(other, card) || other.placed != null) continue;
        other.look = CardLook.dimmed;
      }
      if (card != null && !_build) {
        // Into the gap, which opens to its width.
        card.look = CardLook.chosen;
        _fill[0] = card;
        _empty[0] = false;
        _reflow(_motion(ExerciseTiming.way));
        _reveal(0);
      }
    });
    // (A built sentence stands already.)
    after(
      _build ? ExerciseTiming.takeIn * 0.35 : ExerciseTiming.takeIn,
      _react,
    );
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
    unawaited(HapticFeedback.lightImpact());
    if (!reduce) {
      after(TopicTiming.ringAfter, () => unawaited(_ring.forward(from: 0)));
    }
    final at = reduce ? Duration.zero : ExerciseTiming.rule;
    if (_show != null || _note != null) _rule(at);
    // (A note is there to be read: the page waits for the learner.)
    if (_note != null) return;
    // On by itself, if the learner is still here: once what the rule says can
    // have been read.
    afterIfStill(switch (_show) {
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
      for (final tile in _built) {
        if (!_belongs(tile)) _strike(tile, tile.placed!);
      }
      for (final (i, tile) in tiles.indexed) {
        _fill[i] = tile;
        _empty[i] = false;
        tile
          ..look = CardLook.reveal
          ..placed = i;
      }
      _reflow(_motion(ExerciseTiming.way));
      return;
    }
    // The right word takes the gap, alone: a wrong one steps down out of the
    // sentence first, and stays under it, struck through.
    final correct = _correct, wrong = _chosen;
    if (wrong != null) _strike(wrong, 0);
    _fill[0] = correct;
    _flowMove = _motion(ExerciseTiming.way);
    correct.look = CardLook.reveal;
    void land() {
      _empty[0] = false;
      _reflow(_motion(ExerciseTiming.way));
    }

    if (wrong == null || reduce) {
      land();
    } else {
      _empty[0] = true;
      after(TopicTiming.swap, () => setState(land));
    }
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
    card
      ..look = CardLook.struck
      ..placed = null
      ..move = _motion(TopicTiming.away)
      ..from = _offset
      ..to = Rect.fromCenter(
        center: Offset(
          gap.center.dx.clamp(paper.left + side, paper.right - side),
          paper.bottom - _offset + _parkGap + height * AnswerPill.struck / 2,
        ),
        width: gap.width,
        height: height,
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
            : FootStep.unsure,
        onUnsure: () => _open ? _answer(null) : null,
        onNext: widget.cues.onNext,
      ),
    );
  }

  Widget _paper(BuildContext context, PageZones zones) {
    final signed = _signedNow;
    return SentencePaper(
      flow: _flow,
      fills: _fills,
      empty: List.of(_empty),
      move: _flowMove,
      meaning: _meaning,
      head: _headOf(context),
      headHeight: _head,
      expecting: _wordDown,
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
    return [
      for (final card in _cards)
        if (_under(card)) _pill(card),
      for (final card in _cards)
        if (!_under(card)) _pill(card),
      if (signed != null && signed.underlined.isNotEmpty)
        Positioned(
          left: zones.paper.left + ExerciseMetrics.inset,
          top: zones.paper.top + SentencePaper.top + _head,
          width: _flow.width,
          height: _flow.height,
          child: IgnorePointer(
            child: WithPaper(
              scroll: _scroll,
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

  Widget _pill(_Card card) {
    final seated = _fill.contains(card);
    final onPaper = seated || card.look == CardLook.struck;
    final tappable = _open && !_answered && !card.gone;
    final size = onPaper ? _flow.size : _rows.size;
    final at = card.to ?? card.home;
    return AnimatedPositioned.fromRect(
      key: ValueKey('card-${card.index}'),
      rect: at,
      duration: card.move,
      curve: AppMotion.settle,
      child: RiseIn(
        progress: _dealt,
        index: card.index,
        count: _cards.length,
        child: IgnorePointer(
          ignoring: !tappable,
          child: AnimatedOpacity(
            opacity: card.opacity,
            duration: _motion(card.gone ? TopicTiming.away : TopicTiming.aside),
            child: WithPaper(
              scroll: onPaper ? _scroll : null,
              from: card.from,
              // (On a paper longer than its window, no word stands beside it.)
              window: onPaper && _zones.scrolls
                  ? Rect.fromLTRB(
                      -at.left,
                      -at.top,
                      _zones.room.width - at.left,
                      (_answered ? _zones.answeredEnd : _zones.openEnd) -
                          at.top,
                    )
                  : null,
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
                  onPress: (down) => _wordDown.value = down && !seated,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
