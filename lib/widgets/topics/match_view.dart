import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../placement/placement_items.dart';
import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../../topics/topic_models.dart';
import '../placement/answer_card.dart';
import '../placement/placement_metrics.dart';
import 'reply_card.dart';
import 'step_cues.dart';
import 'step_swipe.dart';
import 'topic_card_layout.dart';
import 'topic_parts.dart';
import 'word_drawings.dart';

/// What goes together: the German words on the left, what they mean on the
/// right, each column in an order of its own and a little loose (every other
/// card a few points in), never a grid.
///
/// One word is asked at a time (picked: the first still open, or whichever
/// is tapped). The right meaning turns sage, sends one ring of light and
/// glides beside its word, the two then a pair; a wrong one stays where it
/// is, faded for a moment, and the right one lights up where it is and then
/// glides over. "Weiß nicht" shows the asked word's meaning the same way.
/// With reduce motion nothing glides: it's there at once.
class MatchStepView extends StatefulWidget {
  const MatchStepView({
    super.key,
    required this.step,
    required this.help,
    required this.seed,
    required this.cues,
    required this.onAnswer,
  });

  final MatchStep step;
  final bool help;
  final int seed;

  /// Where it is in the training, and how to go on.
  final StepCues cues;

  /// The [q]th pair matched (in the order they were matched): right at the
  /// first pick or not.
  final void Function(int q, bool right) onAnswer;

  /// Whether its meanings show as the words' drawings (A0): asked for, and
  /// the app has every one of them.
  static bool picturesFor(MatchStep step) =>
      step.pictures && step.pairs.every((p) => WordDrawings.knows(p.drawing));

  /// How far every other card sits in from its column's edge.
  static const loose = 10.0;

  /// How wide the words of each column may be in [room], and how much smaller
  /// they are written (1: as they are). Half of it each; but where the longest
  /// word of one ([german], [meaning]) needs more ("Kündigungsfrist"), it takes
  /// that from the other, and only where both are too long for the page, at
  /// large text, the words are made smaller: none is ever broken in two.
  static ({double german, double meaning, double scale}) columns(
    double room, {
    required double german,
    required double meaning,
  }) {
    final half = room / 2;
    if (german <= half && meaning <= half) {
      return (german: half, meaning: half, scale: 1);
    }
    // (Cards this wide would touch where both sit in a little.)
    final apart = room - 2 * loose;
    if (german + meaning > apart) {
      final scale = apart / (german + meaning);
      return (german: german * scale, meaning: meaning * scale, scale: scale);
    }
    return german > meaning
        ? (german: german, meaning: apart - german, scale: 1)
        : (german: apart - meaning, meaning: meaning, scale: 1);
  }

  /// A wrong pick: how long until the right meaning glides over.
  static const showRight = Duration(milliseconds: 900);

  @override
  State<MatchStepView> createState() => _MatchStepViewState();
}

class _Side {
  _Side({required this.pair, required this.row});

  /// Which pair it belongs to.
  final int pair;

  /// The row it's in now.
  int row;
  Rect rect = Rect.zero;
  CardLook look = CardLook.idle;
  bool matched = false;
}

class _MatchStepViewState extends State<MatchStepView>
    with TickerProviderStateMixin, StepTimers {
  late final List<_Side> _words, _meanings;
  late final _in = AnimationController(
    vsync: this,
    duration: RiseIn.total(widget.step.pairs.length * 2 + 1),
  );
  late final _ring = AnimationController(vsync: this, duration: AppMotion.ring);
  final _answers = <bool>[];

  int? _asked; // the pair asked now
  int? _ringOn; // the pair whose meaning sends the light
  bool _busy = false, _waiting = false, _open = false, _begun = false;
  late final bool _pictures = MatchStepView.picturesFor(widget.step);

  Size? _laidFor;
  TextScaler? _scaledFor;
  double _rowHeight = 48, _top = 0;
  ({double german, double meaning, double scale}) _columns = (
    german: 0,
    meaning: 0,
    scale: 1,
  );

  /// What the cards' words are written at.
  TextScaler _scaler = TextScaler.noScaling;
  Rect _unsure = Rect.zero;

  List<MatchPair> get _pairs => widget.step.pairs;

  @override
  void initState() {
    super.initState();
    final random = math.Random(widget.seed);
    final n = _pairs.length;
    final left = [for (var i = 0; i < n; i++) i]..shuffle(random);
    List<int> right;
    // The meanings never in the words' order.
    do {
      right = [for (var i = 0; i < n; i++) i]..shuffle(random);
    } while (n > 1 && right.indexed.every((e) => left[e.$1] == e.$2));
    _words = [
      for (final (row, pair) in left.indexed) _Side(pair: pair, row: row),
    ];
    _meanings = [
      for (final (row, pair) in right.indexed) _Side(pair: pair, row: row),
    ];
    _askNext();
  }

  @override
  bool get stepActive => widget.cues.active;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _begin();
  }

  @override
  void didUpdateWidget(MatchStepView old) {
    super.didUpdateWidget(old);
    _begin();
    if (widget.cues.active && !old.cues.active) {
      resumeTimers();
    }
  }

  /// The cards come in the first time the step is shown.
  void _begin() {
    if (_begun || !widget.cues.comes) return;
    _begun = true;
    if (context.reduceMotion || widget.cues.entered) {
      _in.value = 1;
      _open = true;
    } else {
      unawaited(_in.forward());
      _after(
        Duration(
          milliseconds: (TopicTiming.cardIn.inMilliseconds * TopicTiming.ready)
              .round(),
        ),
        () => setState(() => _open = true),
      );
    }
    widget.cues.onEntered();
  }

  @override
  void dispose() {
    _in.dispose();
    _ring.dispose();
    super.dispose();
  }

  void _after(Duration d, VoidCallback run) => after(d, run);

  Duration _motion(Duration d) => context.motion(d);

  _Side _wordOf(int pair) => _words.firstWhere((w) => w.pair == pair);
  _Side _meaningOf(int pair) => _meanings.firstWhere((m) => m.pair == pair);

  /// The first word still open, from the top, is asked.
  void _askNext() {
    final open = _words.where((w) => !w.matched).toList()
      ..sort((a, b) => a.row.compareTo(b.row));
    _asked = open.isEmpty ? null : open.first.pair;
    for (final w in _words) {
      if (!w.matched) {
        w.look = w.pair == _asked ? CardLook.chosen : CardLook.idle;
      }
    }
  }

  void _ask(_Side word) {
    if (_busy || word.matched || !_open) return;
    HapticFeedback.selectionClick();
    setState(() {
      _asked = word.pair;
      for (final w in _words) {
        if (!w.matched) {
          w.look = w.pair == _asked ? CardLook.chosen : CardLook.idle;
        }
      }
    });
  }

  void _pick(_Side meaning) {
    final asked = _asked;
    if (_busy || asked == null || meaning.matched || !_open) return;
    _busy = true;
    final right = meaning.pair == asked;
    _answers.add(right);
    widget.onAnswer(_answers.length - 1, right);
    final word = _wordOf(asked);
    final answer = _meaningOf(asked);
    if (right) {
      unawaited(HapticFeedback.lightImpact());
      setState(() {
        answer.look = CardLook.right;
        word.look = CardLook.right;
        _ringOn = asked;
      });
      if (!context.reduceMotion) {
        _after(TopicTiming.ringAfter, () => unawaited(_ring.forward(from: 0)));
      }
      _after(_motion(const Duration(milliseconds: 250)), () => _join(asked));
    } else {
      _reveal(asked, wrong: meaning);
    }
  }

  /// "Weiß nicht": the asked word's meaning shows, as after a wrong pick.
  void _dontKnow() {
    final asked = _asked;
    if (_busy || asked == null || !_open) return;
    _busy = true;
    _answers.add(false);
    widget.onAnswer(_answers.length - 1, false);
    _reveal(asked);
  }

  void _reveal(int pair, {_Side? wrong}) {
    setState(() {
      wrong?.look = CardLook.dimmed;
      _meaningOf(pair).look = CardLook.reveal;
      _wordOf(pair).look = CardLook.reveal;
      _ringOn = null;
    });
    _after(MatchStepView.showRight, () {
      if (wrong != null && !wrong.matched) {
        setState(() => wrong.look = CardLook.idle);
      }
      _join(pair);
    });
  }

  /// The pair's meaning glides beside its word (the meaning in that row
  /// takes its place); the next word is asked.
  void _join(int pair) {
    final word = _wordOf(pair);
    final meaning = _meaningOf(pair);
    setState(() {
      if (meaning.row != word.row) {
        final there = _meanings.firstWhere((m) => m.row == word.row);
        there.row = meaning.row;
        meaning.row = word.row;
      }
      word.matched = meaning.matched = true;
    });
    _after(_motion(TopicTiming.toPlace), () {
      setState(() {
        _busy = false;
        _askNext();
      });
      if (_asked == null) _finish();
    });
  }

  void _finish() {
    if (_answers.every((right) => right)) {
      // On by itself (only if the learner is still here), and the way on for
      // when they come back.
      afterIfStill(TopicTiming.onAfterRight, _done);
      _after(TopicTiming.onAfterRight, () => setState(() => _waiting = true));
    } else {
      setState(() => _waiting = true);
    }
  }

  void _done() => widget.cues.onNext();

  // ---- Layout ---------------------------------------------------------------

  void _lay(BuildContext context, Size size) {
    final scaler = MediaQuery.textScalerOf(context);
    if (_laidFor == size && _scaledFor == scaler) return;
    _laidFor = size;
    _scaledFor = scaler;
    final text = context.text;
    double widest(Iterable<String> words) => words
        .map((w) => ReplyCard.widestWord(w, theme: text, scaler: scaler))
        .reduce(math.max);
    _columns = MatchStepView.columns(
      size.width -
          2 * TopicCardLayout.side -
          Space.md -
          2 * PlacementMetrics.replyPadding.horizontal,
      german: widest(_pairs.map((p) => p.de)),
      meaning: _pictures ? 0 : widest(_pairs.map((p) => p.en)),
    );
    final bodySize = PlacementMetrics.replyStyle(text).fontSize!;
    _scaler = _columns.scale == 1
        ? scaler
        : TextScaler.linear(
            scaler.scale(bodySize) / bodySize * _columns.scale * 0.995,
          );
    var tallest = PlacementMetrics.tapHeight;
    for (final p in _pairs) {
      tallest = math.max(tallest, _measure(p.de, left: true).height);
      if (_pictures) continue;
      tallest = math.max(tallest, _measure(p.en, left: false).height);
    }
    if (_pictures) tallest = math.max(tallest, ReplyCard.pictureSize.height);
    _rowHeight = tallest;
    final unsure = PlacementMetrics.unsure(text: text, scaler: scaler);
    final rows = _pairs.length;
    final height =
        rows * _rowHeight + (rows - 1) * Space.sm + Space.md + unsure.height;
    final room = size.height - StepOn.height - Space.md;
    // A little into the free room, not hugging the heading.
    _top = math.max(0, math.min(64, (room - height) * 0.3));
    _unsure = Rect.fromCenter(
      center: Offset(
        size.width / 2,
        _rowTop(rows - 1) + _rowHeight + Space.md + unsure.height / 2,
      ),
      width: unsure.width,
      height: unsure.height,
    );
  }

  double _rowTop(int row) => _top + row * (_rowHeight + Space.sm);

  /// The widest a card of a column is.
  double _widest({required bool left}) =>
      (left ? _columns.german : _columns.meaning) +
      PlacementMetrics.replyPadding.horizontal;

  Size _measure(String text, {required bool left}) => ReplyCard.measure(
    text,
    maxWidth: _widest(left: left),
    theme: context.text,
    scaler: _scaler,
  );

  Rect _rectOf(_Side side, {required bool left, required String text}) {
    final width = !left && _pictures
        ? ReplyCard.pictureSize.width
        : math.min(_widest(left: left), _measure(text, left: left).width);
    final inset = side.row.isOdd ? MatchStepView.loose : 0.0;
    final x = left
        ? TopicCardLayout.side + inset
        : _laidFor!.width - TopicCardLayout.side - inset - width;
    return Rect.fromLTWH(x, _rowTop(side.row), width, _rowHeight);
  }

  // ---- The page -------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StepHeading(
          'Was gehört zusammen?',
          english: 'What goes together?',
          help: widget.help,
        ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              _lay(context, constraints.biggest);
              final count = _pairs.length * 2 + 1;
              return Stack(
                clipBehavior: Clip.none,
                children: [
                  for (final (i, w) in _words.indexed)
                    _card(w, left: true, index: i, count: count),
                  for (final (i, m) in _meanings.indexed)
                    _card(
                      m,
                      left: false,
                      index: _pairs.length + i,
                      count: count,
                    ),
                  Positioned.fromRect(
                    rect: _unsure,
                    child: RiseIn(
                      progress: _in,
                      index: count - 1,
                      count: count,
                      child: AnimatedOpacity(
                        opacity: _asked == null ? 0 : 1,
                        duration: _motion(TopicTiming.away),
                        child: PlacementCard(
                          option: null,
                          kind: PlacementKind.talk,
                          size: _unsure.size,
                          onTap: _asked == null || _busy ? null : _dontKnow,
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: Space.md,
                    child: Center(
                      child: StepOn(shown: _waiting, onNext: _done),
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

  Widget _card(
    _Side side, {
    required bool left,
    required int index,
    required int count,
  }) {
    final pair = _pairs[side.pair];
    final text = left ? pair.de : pair.en;
    final rect = _rectOf(side, left: left, text: text);
    final tappable = _open && !_busy && !side.matched && _asked != null;
    return AnimatedPositioned.fromRect(
      key: ValueKey('${left ? 'de' : 'en'}-${side.pair}'),
      rect: rect,
      duration: _motion(TopicTiming.toPlace),
      curve: AppMotion.settle,
      child: RiseIn(
        progress: _in,
        index: index,
        count: count,
        child: MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: _scaler),
          child: ReplyCard(
            text: text,
            // The meanings are English: read in an English voice.
            english: !left,
            picture: !left && _pictures ? pair.drawing : null,
            size: rect.size,
            look: side.look,
            ring: !left && _ringOn == side.pair ? _ring : null,
            onTap: !tappable
                ? null
                : left
                ? () => _ask(side)
                : () => _pick(side),
          ),
        ),
      ),
    );
  }
}
