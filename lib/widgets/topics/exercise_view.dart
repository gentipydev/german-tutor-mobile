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
import '../continue_button.dart';
import '../grammar/rule_words.dart';
import '../grammar/stage/answered_sentence.dart';
import '../grammar/stage/stage_painter.dart';
import '../grammar/stage/stage_timing.dart';
import '../placement/answer_card.dart';
import '../placement/placement_metrics.dart';
import '../placement/sentence_card.dart';
import '../placement/sentence_flow.dart';
import '../notebook/notebook_parts.dart';
import 'hear_views.dart';
import 'step_cues.dart';
import 'topic_card_layout.dart';
import 'topic_parts.dart';

/// A gap, der/die/das, or a sentence to build: the placement check's gap and
/// build cards (`PlacementScreen`), without a tutor.
///
/// The sentence on its paper at the top ([SentenceCard], [SentenceFlow]),
/// the words rising in under it, "Weiß nicht" under them. A tapped word
/// flies into its slot; a build's tiles go in as they're tapped (and back
/// out with another tap). Right: the word turns sage and sends one ring of
/// light (a built sentence turns sage tile by tile), and the page goes on by
/// itself. Wrong: a gap's wrong word steps down out of the sentence, struck
/// through, and the right one takes its place; a build's tiles go into the
/// right order, one that doesn't belong ([BuildStep.others]) steps down like a
/// gap's; "Weiter" waits until the learner has read it. With reduce
/// motion every change is instant; the pauses stay.
///
/// Its cards come in the first time its step is shown; its answer counts as
/// it's given ([onAnswer]); a step of a preparation (B1–C2) says what it
/// practises above it and, once answered, why ([GapStep.note]).
///
/// On a grammar card (2026-12-21) the rule then shows itself in the answered
/// sentence ([showOf]): a thin line runs from "mit" to "dem", an ending
/// lights, and a few words under it say why. The page goes on by itself once
/// they can have been read; "Weiter" is there at once. For a learner of A0 to
/// A2 a wrong answer is told first why it is wrong ([rule], [WhyWrong]).
///
/// Hör und bau ([HearBuildStep], the course, 2026-12-17) is a build whose
/// sentence is heard: its line plays by itself as the step is first shown,
/// and the speaker under the heading ([HearButton]) plays it again as often
/// as wanted, never at a cost.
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

  /// The step as one of the placement check's items, so its sentence and
  /// cards are drawn and measured exactly as there.
  static PlacementItem itemOf(TopicStep step) => switch (step) {
    GapStep(:final sentence, :final options) => PlacementItem(
      id: 'topic-gap',
      band: PlacementBand.a1,
      kind: PlacementKind.gap,
      sentence: sentence,
      options: [for (final o in options) PlacementOption(o)],
    ),
    ArticleStep(:final noun, :final article) => PlacementItem(
      id: 'topic-article',
      band: PlacementBand.a1,
      kind: PlacementKind.gap,
      sentence: '${PlacementItem.slot} $noun',
      options: [
        PlacementOption(article),
        for (final a in articles)
          if (a != article) PlacementOption(a),
      ],
    ),
    BuildStep(:final sentence, :final tiles) ||
    HearBuildStep(:final sentence, :final tiles) => PlacementItem(
      id: 'topic-build',
      band: PlacementBand.a1,
      kind: PlacementKind.build,
      sentence: sentence,
      options: [
        for (final t in tiles) PlacementOption(t),
        if (step case BuildStep(:final others))
          for (final t in others) PlacementOption(t),
      ],
    ),
    _ => throw ArgumentError.value(step, 'step', 'not an exercise of words'),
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
  /// exercises); null: nothing.
  static RuleShow? showOf(TopicStep step) => switch (step) {
    GapStep(:final show) || BuildStep(:final show) => show,
    ArticleStep(coloured: true, :final noun, :final article) => RuleShow(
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

/// One card on the page.
class _Card {
  _Card({
    required this.index,
    required this.option,
    required this.correct,
    this.order,
  });

  final int index;

  /// Null: "Weiß nicht".
  final PlacementOption? option;
  final bool correct;

  /// A build tile's place in the right order; past the slots: it has none.
  final int? order;

  Rect slot = Rect.zero;
  Size size = Size.zero;
  Rect? to; // where it's going now; null: its slot
  Duration move = Duration.zero;
  double opacity = 1;
  CardLook look = CardLook.idle;
  bool gone = false;
  int? placed; // a build tile in this slot

  bool get unsure => option == null;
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

  /// Between the sentence and a wrong word parked under it.
  static const _parkGap = 4.0;

  /// Under each line of a sentence whose rule draws a line or a tag there.
  static const _signRoom = 14.0;

  /// Room kept at the bottom for "Weiter", and for the note if there is one.
  double _footer = ContinueButton.height + Space.md;

  late final PlacementItem _item = ExerciseStepView.itemOf(widget.step);
  bool get _build => _item.kind == PlacementKind.build;

  late final List<_Card> _cards = _deal();
  late final _dealt = AnimationController(
    vsync: this,
    duration: RiseIn.total(_cards.length),
  );
  late final _ring = AnimationController(vsync: this, duration: AppMotion.ring);
  final _wordDown = ValueNotifier<bool>(false);

  // The layout, made for one size and text scale.
  Size? _laidFor;
  TextScaler? _scaledFor;
  late SentenceFlow _flow;
  late OptionLayout _layout;
  late final List<_Card?> _fill = List.filled(_slots, null);
  late final List<bool> _empty = List.filled(_slots, true);
  Duration _flowMove = Duration.zero;

  int get _slots => PlacementItem.slot.allMatches(_item.sentence!).length;

  bool _open = false, _answered = false, _waiting = false, _begun = false;
  _Outcome? _outcome;
  _Card? _chosen;

  /// Why the learner's answer is wrong, where that can be said.
  RuleReason? _why;

  /// What the rule shows in the answered sentence, and how far it is; null
  /// (or [_ruled] not yet): nothing.
  late final RuleShow? _show = ExerciseStepView.showOf(widget.step);
  late final _sign = AnimationController(
    vsync: this,
    duration: StageTiming.sign,
  );
  bool _ruled = false;
  AnsweredSentence? _signed;

  List<_Card> _deal() {
    final random = math.Random(widget.seed);
    final order = [for (var i = 0; i < _item.options.length; i++) i];
    if (widget.step is! ArticleStep) {
      // A build's tiles never already in order.
      do {
        order.shuffle(random);
      } while (_build && order.indexed.every((e) => e.$1 == e.$2));
    } else {
      // der, die, das: in their own order, wherever the right one is.
      order.sort(
        (a, b) => ExerciseStepView.articles
            .indexOf(_item.options[a].text)
            .compareTo(
              ExerciseStepView.articles.indexOf(_item.options[b].text),
            ),
      );
    }
    return [
      for (final (n, i) in order.indexed)
        _Card(
          index: n,
          option: _item.options[i],
          correct: i == 0,
          order: _build ? i : null,
        ),
      _Card(index: order.length, option: null, correct: false),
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
      _open = true;
    } else {
      unawaited(_dealt.forward());
      _after(
        Duration(
          milliseconds: (TopicTiming.cardIn.inMilliseconds * TopicTiming.ready)
              .round(),
        ),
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
    _dealt.dispose();
    _ring.dispose();
    _sign.dispose();
    _wordDown.dispose();
    super.dispose();
  }

  void _after(Duration d, VoidCallback run) => after(d, run);

  Duration _motion(Duration d) => context.motion(d);

  // ---- Layout ---------------------------------------------------------------

  void _lay(BuildContext context, Size size) {
    final scaler = MediaQuery.textScalerOf(context);
    if (_laidFor == size && _scaledFor == scaler) return;
    _laidFor = size;
    _scaledFor = scaler;
    final text = context.text;
    _footer = ContinueButton.height + Space.md + _noteRoom(size.width);
    _flow = SentenceFlow.of(
      _item,
      text: text,
      scaler: scaler,
      screenWidth: size.width,
      under: switch (_show?.sign) {
        null || RuleSign.light || RuleSign.article => 0,
        _ => _signRoom * scaler.scale(1),
      },
    );
    _signed = null;
    final unsure = PlacementMetrics.unsure(text: text, scaler: scaler);
    final options = _cards.where((c) => !c.unsure).toList();
    final sizes = [
      for (final c in options)
        PlacementMetrics.card(
          c.option!,
          _item.kind,
          text: text,
          scaler: scaler,
          screenWidth: size.width,
        ),
    ];
    OptionLayout lay(double top) => TopicCardLayout.layout(
      width: size.width,
      top: top,
      bottom: size.height - _footer,
      prompt: _flow.reserve,
      cards: sizes,
      unsure: unsure,
    );
    _layout = lay(0);
    // A little into the free room, not hugging the heading.
    final free = size.height - _footer - _layout.unsure.bottom;
    if (free > 0) _layout = lay(math.min(64, free * 0.3));
    for (final (i, c) in options.indexed) {
      c
        ..slot = _layout.cards[i]
        ..size = _layout.cards[i].size;
    }
    _cards.last
      ..slot = _layout.unsure
      ..size = _layout.unsure.size;
    // Seated words follow the new measure at once.
    _reflow(Duration.zero);
  }

  /// The sentence's fillings as [SentenceFlow] takes them: each seated card's
  /// width, unscaled.
  List<double?> get _fills => [
    for (final card in _fill)
      card == null ? null : card.size.width / _layout.scale,
  ];

  /// The sentence's paper, as it is (or is on its way to be).
  Rect get _sentence {
    final paper = _flow.layout(_fills).size * _layout.scale;
    final prompt = _layout.prompt;
    return Rect.fromLTWH(
      prompt.center.dx - paper.width / 2,
      prompt.top,
      paper.width,
      paper.height,
    );
  }

  Rect _slotRect(int slot, Size size) {
    final laid = _flow.layout(_fills);
    final centre = _sentence.topLeft + laid.slots[slot].center * _layout.scale;
    return Rect.fromCenter(
      center: centre,
      width: size.width,
      height: size.height,
    );
  }

  /// The sentence follows what sits in its slots, over [move], and every
  /// seated card goes to where its slot will be.
  void _reflow(Duration move) {
    _flowMove = move;
    for (final (i, card) in _fill.indexed) {
      if (card == null) continue;
      card
        ..to = _slotRect(i, card.size)
        ..move = move;
    }
  }

  // ---- Answers --------------------------------------------------------------

  List<_Card> get _built => [for (final c in _fill) ?c];
  Iterable<_Card> get _options => _cards.where((c) => !c.unsure);
  _Card get _correct => _options.firstWhere((c) => c.correct);

  void _tap(_Card card) {
    if (!_open || _answered || card.gone) return;
    if (_build && !card.unsure) {
      _place(card);
      return;
    }
    _answer(card);
  }

  /// A build tile: into the next slot, or back out of its slot.
  void _place(_Card card) {
    setState(() {
      if (card.placed != null) {
        final left = _built..remove(card);
        card
          ..placed = null
          ..to = null
          ..move = _motion(TopicTiming.away)
          ..look = CardLook.idle;
        for (var i = 0; i < _slots; i++) {
          _fill[i] = i < left.length ? left[i] : null;
          _empty[i] = i >= left.length;
          if (i < left.length) left[i].placed = i;
        }
        _reflow(_motion(TopicTiming.away));
        return;
      }
      final at = _built.length;
      if (at >= _slots) return;
      card
        ..placed = at
        ..look = CardLook.chosen;
      _fill[at] = card;
      _empty[at] = false;
      _reflow(_motion(TopicTiming.toPlace));
    });
    if (_built.length == _slots) {
      _after(_motion(const Duration(milliseconds: 350)), () {
        // Still full (a tile may have been sent back since)?
        final built = _built;
        if (built.length != _slots || _answered) return;
        final right = [for (final tile in built) tile.order!];
        final inOrder = right.indexed.every((e) => e.$1 == e.$2);
        _answer(inOrder ? _correct : built.first, built: inOrder);
      });
    }
  }

  void _answer(_Card card, {bool? built}) {
    if (_answered) return;
    _answered = true;
    _outcome = card.unsure
        ? _Outcome.unsure
        : (built ?? card.correct)
        ? _Outcome.right
        : _Outcome.wrong;
    _chosen = card;
    if (_outcome == _Outcome.wrong) _why = _whyWrong(card);
    widget.onAnswer(_outcome == _Outcome.right);
    setState(() {
      // The cards not picked fade back where they are, all alike.
      for (final other in _cards) {
        if (identical(other, card) || other.placed != null) continue;
        other.look = CardLook.dimmed;
      }
      card.look = CardLook.chosen;
      if (!card.unsure && !_build) {
        // Into the gap, which opens to its width.
        _fill[0] = card;
        _empty[0] = false;
        _reflow(_motion(TopicTiming.toPlace));
      }
    });
    _after(TopicTiming.takeIn, _react);
  }

  /// Why what was picked, or built, is wrong; null: not certain, or not asked.
  RuleReason? _whyWrong(_Card card) {
    final rule = widget.rule;
    if (rule == null) return null;
    final sentence = _item.sentence!,
        texts = [for (final option in _item.options) option.text];
    return _build
        ? WhyWrong.sentence(
            rule: rule,
            right: StepsV1.filled(sentence, texts),
            chosen: StepsV1.filled(sentence, [
              for (final tile in _built) tile.option!.text,
            ]),
            show: _show,
          )
        : WhyWrong.word(
            rule: rule,
            answer: texts.first,
            chosen: card.option!.text,
            sentence: sentence,
            options: texts,
            show: _show,
          );
  }

  void _react() {
    final outcome = _outcome!;
    final card = _chosen!;
    final reduce = context.reduceMotion;
    setState(() {
      switch (outcome) {
        case _Outcome.right:
          if (_build) {
            // Sage from the first tile to the last.
            for (final (i, tile) in _built.indexed) {
              if (reduce || i == 0) {
                tile.look = CardLook.right;
              } else {
                _after(TopicTiming.ripple * i, () {
                  setState(() => tile.look = CardLook.right);
                });
              }
            }
          } else {
            card.look = CardLook.right;
          }
        case _Outcome.wrong || _Outcome.unsure:
          if (_build) {
            // The tiles go into the right order.
            final tiles = _options.where(_belongs).toList()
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
            _reflow(_motion(TopicTiming.toPlace));
          } else {
            // The right word takes the gap, alone: a wrong one steps down out
            // of the sentence first, and stays under it, struck through.
            final correct = _correct;
            _fill[0] = correct;
            _flowMove = _motion(TopicTiming.toPlace);
            correct.look = CardLook.reveal;
            void land() {
              _empty[0] = false;
              _reflow(_motion(TopicTiming.toPlace));
            }

            if (card.unsure) {
              land();
            } else {
              _strike(card, 0);
              if (reduce) {
                land();
              } else {
                _empty[0] = true;
                _after(TopicTiming.swap, () => setState(land));
              }
            }
          }
      }
      // The rest leave; what was picked and what was right stay.
      for (final other in _cards) {
        final stays =
            !other.unsure &&
            (_build
                ? _belongs(other) || other.look == CardLook.struck
                : other.correct || identical(other, card));
        if (stays) continue;
        other
          ..opacity = 0
          ..gone = true;
      }
    });
    if (outcome == _Outcome.right) {
      unawaited(HapticFeedback.lightImpact());
      if (!reduce) {
        _after(TopicTiming.ringAfter, () => unawaited(_ring.forward(from: 0)));
      }
      if (_show case final show?) {
        // The rule shows itself; on by itself once it can have been read.
        final at = reduce
            ? Duration.zero
            : TopicTiming.ruleAfter +
                  TopicTiming.ripple * (_build ? _slots - 1 : 0);
        _rule(at);
        _after(at, () => setState(() => _waiting = true));
        if (ExerciseStepView.noteOf(widget.step) == null) {
          afterIfStill(
            at + TopicTiming.reading(show.de, widget.help ? show.en : ''),
            widget.cues.onNext,
          );
        }
      } else if (ExerciseStepView.noteOf(widget.step) != null) {
        // A note to read: "Weiter" waits for the learner.
        _after(TopicTiming.takeIn, () => setState(() => _waiting = true));
      } else {
        // On by itself (only if the learner is still here), and "Weiter"
        // for when they come back.
        afterIfStill(TopicTiming.onAfterRight, widget.cues.onNext);
        _after(TopicTiming.onAfterRight, () => setState(() => _waiting = true));
      }
    } else {
      // (der, die and das say it in colour, without a word.)
      if (_show != null || _why != null) {
        _rule(reduce ? Duration.zero : TopicTiming.ruleAfterWrong);
      }
      setState(() => _waiting = true);
    }
  }

  /// Whether [tile] has a place in the built sentence.
  bool _belongs(_Card tile) => tile.order! < _slots;

  /// A wrong word steps down out of [slot] and stays under the sentence, struck
  /// through.
  void _strike(_Card card, int slot) {
    final gap = _slotRect(slot, card.size);
    final shown = card.size.height * PlacementCard.struckScale;
    final width = _laidFor!.width;
    final side = TopicCardLayout.side + card.size.width / 2;
    card
      ..look = CardLook.struck
      ..move = _motion(TopicTiming.away)
      ..to = Rect.fromCenter(
        center: Offset(
          gap.center.dx.clamp(side, math.max(side, width - side)),
          _sentence.bottom + _parkGap + shown / 2,
        ),
        width: card.size.width,
        height: card.size.height,
      );
  }

  /// In a while the rule shows itself in the sentence as it stands then.
  void _rule(Duration at) => _after(at, () {
    setState(() => _ruled = true);
    if (context.reduceMotion) {
      _sign.value = 1;
    } else {
      unawaited(_sign.forward());
    }
  });

  /// The answered sentence for the rule's sign, as it is laid out now.
  AnsweredSentence? _signedNow(BuildContext context) => !_ruled || _show == null
      ? null
      : _signed ??= AnsweredSentence.maybe(
          show: _show,
          flow: _flow,
          laid: _flow.layout(_fills),
          fills: [for (final card in _fill) card!.option!.text],
          text: context.text,
        );

  /// The colour a seated card takes from its rule: its article's.
  String? _articleOf(_Card card) =>
      !_ruled || _show == null || !_fill.contains(card)
      ? null
      : _show.words
            .where(
              (w) =>
                  w.article != null &&
                  sentenceWords(card.option!.text).contains(w.bare),
            )
            .firstOrNull
            ?.article;

  /// Where the words that say why begin: under the sentence, and under a
  /// wrong word parked there.
  double get _reasonTop {
    final struck = _cards.where((c) => c.look == CardLook.struck).firstOrNull;
    return struck == null
        ? _sentence.bottom + Space.md
        : struck.to!.center.dy +
              struck.size.height * PlacementCard.struckScale / 2 +
              Space.sm +
              2;
  }

  void _leave() => widget.cues.onNext();

  /// The note's room above "Weiter": its lines at this width, if it has one.
  double _noteRoom(double width) {
    final note = ExerciseStepView.noteOf(widget.step);
    if (note == null) return 0;
    final painter = TextPainter(
      text: TextSpan(text: note, style: _noteStyle(context)),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 4,
    )..layout(maxWidth: width - 2 * Space.lg);
    final height = painter.height + Space.sm;
    painter.dispose();
    return height;
  }

  TextStyle? _noteStyle(BuildContext context) => context.text.bodySmall
      ?.copyWith(color: context.colors.onSurfaceVariant, height: 1.35);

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
    final more = switch (widget.step) {
      GapStep(:final en) ||
      BuildStep(:final en) ||
      HearBuildStep(:final en) ||
      ArticleStep(:final en) => en,
      _ => null,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StepHeading(de, english: en, help: widget.help, more: more),
        if (_clip != null)
          Center(
            child: HearButton(
              playing: hearing,
              breath: breath,
              onTap: _hear,
              size: 56,
            ),
          ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              _lay(context, constraints.biggest);
              final signed = _signedNow(context);
              final colors = signed == null ? null : StageColors.of(context);
              return Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned.fromRect(
                    rect: _layout.prompt,
                    child: IgnorePointer(
                      child: SentenceCard(
                        item: _item,
                        flow: _flow,
                        fills: _fills,
                        empty: List.of(_empty),
                        move: _flowMove,
                        scale: _layout.scale,
                        expecting: _wordDown,
                        ring: _shines() ? _ring : null,
                        sign: signed == null
                            ? null
                            : AnimatedBuilder(
                                animation: _sign,
                                builder: (context, _) => CustomPaint(
                                  painter: StagePainter(
                                    pose: signed.poseAt(_sign.value),
                                    measure: signed.plain,
                                    colors: colors!,
                                    tag: context.text.labelMedium!.copyWith(
                                      height: 1.2,
                                    ),
                                    words: false,
                                  ),
                                ),
                              ),
                      ),
                    ),
                  ),
                  for (final card in _cards)
                    if (_under(card)) _cardView(card),
                  for (final card in _cards)
                    if (!_under(card)) _cardView(card),
                  if (signed != null && signed.underlined.isNotEmpty)
                    Positioned.fromRect(
                      rect: _sentence,
                      child: IgnorePointer(
                        child: FittedBox(
                          fit: BoxFit.fill,
                          child: CustomPaint(
                            size: _sentence.size / _layout.scale,
                            painter: CardUnderlinePainter(
                              sentence: signed,
                              t: _sign,
                              color: colors!.line,
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (AnswerReason.says(_show, _why))
                    _reason(context, constraints.biggest),
                  if (ExerciseStepView.noteOf(widget.step) case final note?)
                    Positioned(
                      left: Space.lg,
                      right: Space.lg,
                      bottom: Space.md + ContinueButton.height + Space.sm,
                      child: AnimatedOpacity(
                        opacity: _answered && _outcome != null ? 1 : 0,
                        duration: _motion(AppMotion.enter),
                        curve: AppMotion.settle,
                        child: ExcludeSemantics(
                          excluding: !_answered,
                          child: GermanText(
                            note,
                            textAlign: TextAlign.center,
                            style: _noteStyle(context),
                          ),
                        ),
                      ),
                    ),
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: Space.md,
                    child: Center(
                      child: AnimatedOpacity(
                        opacity: _waiting ? 1 : 0,
                        duration: _motion(AppMotion.standard),
                        child: IgnorePointer(
                          ignoring: !_waiting,
                          child: ExcludeSemantics(
                            excluding: !_waiting,
                            child: ContinueButton(onPressed: _leave),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  /// Why, in a few words, under the sentence: in the room the words to pick
  /// from had, smaller where that isn't enough.
  Widget _reason(BuildContext context, Size size) {
    final top = _answered && _outcome != null ? _reasonTop : 0.0;
    return Positioned(
      top: top,
      left: Space.lg,
      right: Space.lg,
      height: math.max(0, size.height - _footer - top),
      child: IgnorePointer(
        child: ExcludeSemantics(
          excluding: !_ruled,
          child: AnimatedOpacity(
            opacity: _ruled ? 1 : 0,
            duration: _motion(AppMotion.enter),
            curve: AppMotion.settle,
            child: Align(
              alignment: Alignment.topCenter,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.topCenter,
                child: SizedBox(
                  width: size.width - 2 * Space.lg,
                  child: Semantics(
                    liveRegion: _ruled,
                    child: AnswerReason(
                      show: _show,
                      why: _why,
                      help: widget.help,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _cardView(_Card card) {
    final seated = _fill.contains(card);
    final tappable = _open && !_answered && !card.gone;
    return AnimatedPositioned.fromRect(
      key: ValueKey('card-${card.index}'),
      rect: card.to ?? card.slot,
      duration: card.move,
      curve: AppMotion.settle,
      child: RiseIn(
        progress: _dealt,
        index: card.index,
        count: _cards.length,
        child: IgnorePointer(
          ignoring: !tappable && !(seated && _build && !_answered),
          child: AnimatedOpacity(
            opacity: card.opacity,
            duration: _motion(card.gone ? TopicTiming.away : TopicTiming.aside),
            child: RepaintBoundary(
              child: PlacementCard(
                option: card.option,
                kind: _item.kind,
                size: card.size,
                look: card.look,
                scale: _layout.scale,
                seated: seated,
                ring: _shines(card) ? _ring : null,
                article: _articleOf(card),
                onTap: tappable ? () => _tap(card) : null,
                onPress: card.unsure
                    ? null
                    : (down) => _wordDown.value = down && !seated,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
