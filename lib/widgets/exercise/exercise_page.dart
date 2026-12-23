import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../course/read_aloud.dart';
import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../notebook/notebook_parts.dart';
import 'exercise_metrics.dart';
import 'page_turn.dart';
import 'said_sentence.dart';

/// The room an exercise has for its paper and its answers: between the task and
/// the foot; where that is too little, the task scrolls away with the paper and
/// takes [lead] of it.
@immutable
class PageRoom {
  const PageRoom(this.width, this.height, {this.lead = 0, this.last = false});

  final double width, height, lead;

  /// There is no more to be had: what needs more makes the page longer.
  final bool last;

  @override
  bool operator ==(Object other) =>
      other is PageRoom &&
      other.width == width &&
      other.height == height &&
      other.lead == lead &&
      other.last == last;

  @override
  int get hashCode => Object.hash(width, height, lead, last);
}

/// Where the paper, the reason and the answers of an exercise stand in their
/// [PageRoom].
///
/// The paper's middle is a third of the way down. The answers are where the
/// thumb is: their last row ends [ExerciseMetrics.last] over the foot. Where
/// the reason would have no room under the paper, the paper stands higher from
/// the start; where even that isn't enough, paper and reason scroll in their
/// window, and the answers stay where they are. Only where the answers leave
/// no window at all (three long sentences in large text on a small phone) the
/// page is longer than its room, and scrolls as one.
@immutable
class PageZones {
  const PageZones._({
    required this.room,
    required this.paper,
    required this.answers,
    required this.openEnd,
    required this.answeredEnd,
    required this.scrolls,
    required this.crowded,
  });

  /// [paper] and [answers]: how tall they are; [answered]: the paper once it is
  /// answered, if it grows then; [reason]: the most that can come to stand
  /// under it, and [told]: before that, with the answers still there (why a part
  /// of a word is wrong). [stay]: they are still there then (a sort's columns).
  /// [coming]: they aren't there yet, so there is more to see of the paper.
  /// [whole]: they are about what stands on the paper, so all of it must be in
  /// sight with them; if need be it takes the task's place, and so does the
  /// reason once they are gone. [over]: a word that is lifted goes this far
  /// past the paper's upper edge; that room gives way where the page would have
  /// to scroll only for it. [middle]: how far down the paper's own middle is.
  /// [keyboard]: how far the keyboard is up (0–1): the paper comes down to it,
  /// with the [reason] under it, if there is one; [spare]: what it will still
  /// take of the room.
  factory PageZones.of(
    PageRoom room, {
    required double paper,
    double? answered,
    double reason = 0,
    double told = 0,
    double answers = 0,
    bool stay = false,
    bool coming = false,
    bool whole = false,
    double over = 0,
    double middle = third,
    double keyboard = 0,
    double spare = 0,
  }) {
    const last = ExerciseMetrics.last, between = ExerciseMetrics.between;
    final lead = room.lead;
    final all =
        lead +
        (answered ?? paper) +
        (reason == 0 ? 0 : ExerciseMetrics.under + reason);
    final open = paper + (told == 0 ? 0 : ExerciseMetrics.under + told);
    final taken = answers == 0 ? 0.0 : between + answers + last;
    final crowded = room.height - taken < math.min(lead + paper, _least);
    final height = crowded && room.last && answers > 0
        ? over + math.max(lead + paper + taken, all + (stay ? taken : 0))
        : room.height;
    final answersTop = answers == 0
        ? height
        : math.max(0.0, height - last - answers);
    final openEnd = math.max(0.0, height - taken);
    final answeredEnd = stay ? openEnd : math.max(0.0, height - Space.sm);
    final highest =
        lead +
        [
          over,
          // (What is left with it open, and then; where there is nothing left
          // it scrolls anyway.)
          for (final free in [openEnd - lead - open, answeredEnd - all])
            if (free >= 0) free,
        ].reduce(math.min);
    final said = all + highest - lead;
    final top = math.max(
      highest,
      [
        lead + (height - lead) * middle - paper / 2,
        openEnd - open,
        answeredEnd - (said - highest),
      ].reduce(math.min),
    );
    final low = math.max(
      highest,
      openEnd - ExerciseMetrics.overKeys - (said - highest),
    );
    return PageZones._(
      room: Size(room.width, height),
      paper: Rect.fromLTWH(
        ExerciseMetrics.side,
        top + (low - top) * keyboard,
        room.width - 2 * ExerciseMetrics.side,
        paper,
      ),
      answers: Rect.fromLTRB(
        ExerciseMetrics.side,
        answersTop,
        room.width - ExerciseMetrics.side,
        answers == 0 ? answersTop : height - last,
      ),
      openEnd: coming ? math.max(0.0, height - Space.sm) : openEnd,
      answeredEnd: answeredEnd,
      scrolls: highest + open > openEnd + 0.5 || said > answeredEnd + 0.5,
      crowded:
          crowded ||
          whole &&
              (lead + open + math.max(taken, ExerciseMetrics.overKeys) >
                      room.height - spare ||
                  all > answeredEnd),
    );
  }

  /// Where a paper has its middle; and one that is itself what the learner
  /// touches, just above the page's.
  static const third = 1 / 3, inReach = 0.47;

  /// The least that must show of the paper over the answers.
  static const _least = 96.0;

  /// The room it stands in; longer than the page has where nothing else helps.
  final Size room;
  final Rect paper, answers;

  /// Where the window of paper and reason ends, while the exercise is open and
  /// once it is answered.
  final double openEnd, answeredEnd;

  /// Whether they may need more than their window.
  final bool scrolls;

  /// Whether the answers leave too little of the paper in sight.
  final bool crowded;
}

/// The one page every exercise stands on (2026-12-23): a gap, a sentence to
/// build or to change, der or die or das, three sentences, words to sort, a
/// table of endings, a line to write, a sentence to say.
///
/// From the top: the task, and nothing else there; the paper with the
/// sentence, the largest thing on the page; under it, once it is answered, the
/// reason; the answers, where the thumb is; and the foot, one place for one
/// button. The page owns these zones ([PageZones]), a view only fills them.
/// What moves from one zone to another ([over]) lies above them all.
///
/// Once it is answered, a small speaker in the paper's corner says the finished
/// sentence ([said]), where the phone has a German voice.
///
/// In a round ([PageTurn]) it comes up from where its answers are, and once it
/// is done its paper folds into its dot. There the sentence is also read out by
/// itself, if the learner wants that ([ReadAloud]).
class ExercisePage extends StatefulWidget {
  const ExercisePage({
    super.key,
    required this.task,
    required this.taskEn,
    required this.help,
    required this.zones,
    required this.answered,
    required this.paper,
    required this.foot,
    this.forms,
    this.reason,
    this.tells = false,
    this.drop = 0,
    this.over,
    this.scroll,
    this.carrying = false,
    this.onStay,
    this.keepsBelow = false,
    this.said,
  });

  /// What to do, and its English for A0 and A1.
  final String task, taskEn;
  final bool help;

  /// Measures the zones for the room there is.
  final PageZones Function(BuildContext context, PageRoom room) zones;

  /// It is answered: the window reaches down to the foot (or to answers that
  /// stay), and the [reason] may stand under the paper.
  final bool answered;

  final Widget Function(BuildContext context, PageZones zones) paper;

  /// Right under the paper and as wide as it: the forms of the word that is
  /// asked for (`FormStrip`).
  final Widget? forms;

  /// What stands under the paper, on the sentence's left edge, once it is
  /// answered; [tells]: before that, too. [drop]: this much lower (a wrong word
  /// stands there first).
  final Widget? reason;
  final bool tells;
  final double drop;

  /// The answers, and all that travels between the zones, from the room's top
  /// left corner.
  final List<Widget> Function(BuildContext context, PageZones zones)? over;

  final Widget foot;

  /// Where the window is scrolled to, for what travels with the paper.
  final ScrollController? scroll;

  /// Something is in the learner's hand, which may take it anywhere.
  final bool carrying;

  /// A finger came down on the answered paper, or on what stands under it.
  final VoidCallback? onStay;

  /// What it is about is in the answers' zone in the end, not on the paper: a
  /// sort's columns. In a round that folds into the page's dot.
  final bool keepsBelow;

  /// What can be heard of it; null: nothing. The paper has kept the room for
  /// its speaker ([SentenceSpeaker.roomOn]).
  final SaidSentence? said;

  /// What is [to] down in the window of [scroll] comes to its top, or as far up
  /// as it goes.
  static Future<void> bring(
    BuildContext context,
    ScrollController scroll,
    double to,
  ) async {
    if (!scroll.hasClients) return;
    final at = math.min(to, scroll.position.maxScrollExtent);
    if ((scroll.offset - at).abs() < 0.5) return;
    if (context.reduceMotion) return scroll.jumpTo(at);
    await scroll.animateTo(
      at,
      duration: ExerciseTiming.way,
      curve: AppMotion.settle,
    );
  }

  @override
  State<ExercisePage> createState() => _ExercisePageState();
}

class _ExercisePageState extends State<ExercisePage> {
  /// A page that is longer than its room; and what is in it, which stays the
  /// same as it becomes that (on a phone that is turned).
  final _whole = ScrollController(), _zoned = GlobalKey();

  /// Whether finished sentences are read out by themselves.
  final _aloud = ReadAloud.current;

  /// It is about to be read out.
  Timer? _reads;

  @override
  void initState() {
    super.initState();
    _aloud.addListener(_turned);
  }

  @override
  void didUpdateWidget(ExercisePage old) {
    super.didUpdateWidget(old);
    if (widget.said case final said?) {
      if (!said.active) {
        _hush();
      } else if (said.stands && !(old.said?.stands ?? false)) {
        // (First what is to be seen: the rule draws itself in the sentence.)
        _readOut(context.motion(ExerciseTiming.reads));
      }
    }
    if (!widget.answered || old.answered) return;
    if (widget.scroll case final scroll?
        when scroll.hasClients && scroll.offset > 0 && !context.reduceMotion) {
      _from = scroll.offset;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // What it was about is on the paper, at the page's top.
      ExercisePage.bring(context, _whole, 0);
      _stands();
    });
  }

  /// How far the paper was scrolled up as it was answered: its window is larger
  /// now and may hold all of it. It comes down from there, and isn't at its
  /// place at once.
  double? _from;
  final _sheet = GlobalKey();

  /// The paper goes to where it stands once it is answered. (A task that goes
  /// along with it makes room for what comes under it.)
  void _stands() {
    final scroll = widget.scroll;
    if (scroll == null || !scroll.hasClients) return;
    final more =
        _sheet.currentContext!.size!.height - scroll.position.viewportDimension;
    final to = _way == _Way.along ? _lead : scroll.offset;
    ExercisePage.bring(
      context,
      scroll,
      math.max(0, math.min(to, more)),
    ).whenComplete(() {
      if (mounted && _from != null) setState(() => _from = null);
    });
  }

  /// Reading out was turned on or off: that counts for the sentence that stands
  /// there, too.
  void _turned() {
    final said = widget.said;
    if (said == null || !said.stands || !said.active) return;
    _aloud.value ? _readOut(Duration.zero) : _hush();
  }

  void _readOut(Duration after) {
    // (Only a round's header has the switch for it.)
    if (!_aloud.value || PageTurn.maybeOf(context) == null) return;
    _reads?.cancel();
    _reads = Timer(after, () {
      final text = widget.said!.text;
      // (Not from the start again, if the learner had it said meanwhile.)
      if (!SaidSentence.isSaid(text)) SaidSentence.say(text);
    });
  }

  void _hush() {
    _reads?.cancel();
    if (widget.said case final said?) SaidSentence.hush(said.text);
  }

  /// How tall the task is that stands over the paper in its window.
  double _lead = 0;

  @override
  void dispose() {
    _aloud.removeListener(_turned);
    _hush();
    _whole.dispose();
    super.dispose();
  }

  /// How the page is laid out, for the size and text it was found for.
  (Size, TextScaler)? _foundFor;
  _Way _way = _Way.whole;

  void _touched(PointerDownEvent event, PageZones zones) {
    final scroll = widget.scroll;
    final up = scroll != null && scroll.hasClients ? scroll.offset : 0.0;
    if (widget.answered && event.localPosition.dy >= zones.paper.top - up) {
      widget.onStay?.call();
    }
  }

  /// How far under its place a round's page begins to come up: where its
  /// answers are, but not from further than that.
  static const _leastWay = 96.0, _mostWay = 260.0;
  static double _wayOf(PageZones zones) =>
      (zones.answers.top - zones.paper.top).clamp(_leastWay, _mostWay);

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    // (The foot lies under what is carried over it.)
    verticalDirection: VerticalDirection.up,
    children: [
      _inSight(widget.foot, begin: 0.5, end: 1),
      Expanded(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final size = constraints.biggest;
            final scaler = MediaQuery.textScalerOf(context);
            PageTask task(_Way way) => PageTask(
              widget.task,
              english: widget.taskEn,
              help: widget.help,
              small: way != _Way.whole,
            );
            PageRoom room(_Way way) {
              final tall = task(way).heightIn(context, size.width);
              return way == _Way.along
                  ? PageRoom(size.width, size.height, lead: tall, last: true)
                  : PageRoom(size.width, math.max(0, size.height - tall));
            }

            if (_foundFor != (size, scaler)) {
              _foundFor = (size, scaler);
              final before = _way;
              _way = _Way.values.firstWhere(
                (way) =>
                    way == _Way.values.last ||
                    !widget.zones(context, room(way)).crowded,
              );
              if (widget.answered && before == _Way.along && before != _way) {
                // (The keyboard is gone and the task has its place again: the
                // paper is at its window's top.)
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (!mounted) return;
                  if (widget.scroll case final scroll?) {
                    ExercisePage.bring(context, scroll, 0);
                  }
                });
              }
            }
            final along = _way == _Way.along;
            final its = room(_way);
            _lead = its.lead;
            final zones = widget.zones(context, its);
            final turn = PageTurn.maybeOf(context);
            final stack = Listener(
              key: _zoned,
              behavior: HitTestBehavior.translucent,
              onPointerDown: (event) => _touched(event, zones),
              child: Stack(
                // (A page that is too long for its room keeps to it; else the
                // light that leaves the paper may go where it wants.)
                clipBehavior: zones.scrolls && !widget.carrying
                    ? Clip.hardEdge
                    : Clip.none,
                children: turn == null
                    ? _parts(context, zones, along ? task(_way) : null)
                    : [
                        Positioned.fill(
                          child: ComesUp(
                            turn: turn,
                            from: _wayOf(zones),
                            child: Stack(
                              clipBehavior: Clip.none,
                              children: _parts(
                                context,
                                zones,
                                along ? task(_way) : null,
                                turn: turn,
                              ),
                            ),
                          ),
                        ),
                      ],
              ),
            );
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!along) _inSight(task(_way), begin: 0.3, end: 0.8),
                Expanded(
                  child: zones.room.height <= its.height + 0.5
                      ? stack
                      : _bar(
                          context,
                          _whole,
                          SingleChildScrollView(
                            controller: _whole,
                            child: SizedBox(
                              height: zones.room.height,
                              child: stack,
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

  Widget _inSight(Widget child, {required double begin, required double end}) =>
      switch (PageTurn.maybeOf(context)) {
        final turn? => ComesInSight(
          turn: turn,
          begin: begin,
          end: end,
          child: child,
        ),
        null => child,
      };

  /// The window with the paper, and over it all that travels.
  List<Widget> _parts(
    BuildContext context,
    PageZones zones,
    PageTask? task, {
    PageTurn? turn,
  }) {
    final window = _window(context, zones, task, turn);
    final over = widget.over?.call(context, zones) ?? const <Widget>[];
    return [
      Positioned(
        left: 0,
        right: 0,
        top: 0,
        height: widget.answered ? zones.answeredEnd : zones.openEnd,
        child: turn == null ? window : ComesInSight(turn: turn, child: window),
      ),
      if (turn == null)
        ...over
      else
        Positioned.fill(
          child: ComesInSight(
            turn: turn,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                if (widget.keepsBelow)
                  Positioned.fromRect(
                    rect: zones.answers,
                    child: IgnorePointer(
                      child: SizedBox.expand(key: turn.leaf),
                    ),
                  ),
                ...over,
              ],
            ),
          ),
        ),
    ];
  }

  /// The [paper], and in its corner the speaker, once the sentence stands.
  Widget _heard(BuildContext context, Widget paper) => switch (widget.said) {
    SaidSentence(:final text, :final stands) => Stack(
      fit: StackFit.passthrough,
      clipBehavior: Clip.none,
      children: [
        paper,
        Positioned(
          right: SentenceSpeaker.fromRight - OrbSize.minTapTarget / 2,
          bottom: SentenceSpeaker.fromBottom - OrbSize.minTapTarget / 2,
          child: IgnorePointer(
            ignoring: !stands,
            child: ExcludeSemantics(
              excluding: !stands,
              child: AnimatedOpacity(
                opacity: stands ? 1 : 0,
                duration: context.motion(ExerciseTiming.words),
                child: SentenceSpeaker(text, help: widget.help),
              ),
            ),
          ),
        ),
      ],
    ),
    null => paper,
  };

  Widget _window(
    BuildContext context,
    PageZones zones,
    PageTask? task,
    PageTurn? turn,
  ) {
    final column = SingleChildScrollView(
      controller: widget.scroll,
      physics: zones.scrolls ? null : const NeverScrollableScrollPhysics(),
      clipBehavior: zones.scrolls ? Clip.hardEdge : Clip.none,
      child: Stack(
        children: [
          ?task,
          Padding(
            key: _sheet,
            padding: EdgeInsets.fromLTRB(
              zones.paper.left,
              zones.paper.top,
              zones.room.width - zones.paper.right,
              0,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                RepaintBoundary(
                  key: widget.keepsBelow ? null : turn?.leaf,
                  child: _heard(context, widget.paper(context, zones)),
                ),
                if (widget.forms case final forms? when widget.answered)
                  Padding(
                    padding: const EdgeInsets.only(top: ExerciseMetrics.forms),
                    child: forms,
                  ),
                if (widget.reason case final reason?
                    when widget.answered || widget.tells)
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      ExerciseMetrics.inset,
                      (widget.forms == null
                              ? ExerciseMetrics.under
                              : ExerciseMetrics.forms) +
                          widget.drop,
                      ExerciseMetrics.inset,
                      Space.sm,
                    ),
                    child: reason,
                  ),
              ],
            ),
          ),
          if (_from case final from?)
            SizedBox(height: zones.answeredEnd + from),
        ],
      ),
    );
    // (The bar is there on every page, shown or not: where a page grows longer
    // than its window, it keeps the place it is scrolled to.)
    return _bar(context, widget.scroll, column, shown: zones.scrolls);
  }

  /// There is more than shows.
  static Widget _bar(
    BuildContext context,
    ScrollController? scroll,
    Widget child, {
    bool shown = true,
  }) => RawScrollbar(
    controller: scroll,
    thumbVisibility: shown,
    interactive: shown,
    thickness: 3,
    radius: const Radius.circular(2),
    crossAxisMargin: Space.sm,
    thumbColor: context.colors.primary.withValues(alpha: 0.4),
    child: child,
  );
}

/// Where the task stands: over the room, as big as the text is set; smaller
/// there, where that leaves the answers no room; or on the way with the paper.
enum _Way { whole, small, along }

/// What to do, 18 pt and bold, and under it the English for A0 and A1. [small]:
/// large text makes it only a little larger, where the answers need the room.
class PageTask extends StatelessWidget {
  const PageTask(
    this.task, {
    super.key,
    required this.english,
    required this.help,
    this.small = false,
  });

  final String task, english;
  final bool help, small;

  static const _under = Space.sm, _most = 1.25;

  TextScaler _scaler(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    return small ? scaler.clamp(maxScaleFactor: _most) : scaler;
  }

  /// How tall it is, [width] wide with the page's edges.
  double heightIn(BuildContext context, double width) {
    double tall(String text, TextStyle? style) => ExerciseMetrics.heightOf(
      text,
      style,
      scaler: _scaler(context),
      width: width - 2 * ExerciseMetrics.side,
    );
    return (tall(task, ExerciseMetrics.taskStyle(context.text)) +
            (help ? tall(english, context.text.bodySmall) : 0) +
            _under)
        .ceilToDouble();
  }

  @override
  Widget build(BuildContext context) => MediaQuery(
    data: MediaQuery.of(context).copyWith(textScaler: _scaler(context)),
    child: SizedBox(
      width: double.infinity,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          ExerciseMetrics.side,
          0,
          ExerciseMetrics.side,
          _under,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              header: true,
              child: GermanText(
                task,
                style: ExerciseMetrics.taskStyle(context.text)
                    .copyWith(color: context.colors.onSurface),
              ),
            ),
            if (help && english.isNotEmpty) HelpLine(english),
          ],
        ),
      ),
    ),
  );
}
