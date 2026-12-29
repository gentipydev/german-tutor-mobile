import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';

import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../edge_fade.dart';
import '../notebook/notebook_parts.dart';
import 'exercise_metrics.dart';
import 'exercise_parts.dart';
import 'page_turn.dart';
import 'same_paper.dart';
import 'shows_once.dart';
import 'verdict.dart';

/// The room an exercise has for its paper and its answers: between the task and
/// the foot; where that is too little, the task scrolls away with the paper and
/// takes [lead] of it.
@immutable
class PageRoom {
  const PageRoom(
    this.width,
    this.height, {
    this.lead = 0,
    this.last = false,
    this.verdict = 0,
  });

  final double width, height, lead;

  /// There is no more to be had: what needs more makes the page longer.
  final bool last;

  /// How tall the line is that says how it went ([VerdictLine]); 0: the page
  /// asks nothing.
  final double verdict;

  /// What there is of it under the task, while the exercise is open. (Where even
  /// that is too little, the learner scrolls the task away.)
  double get free => last ? height : height - lead;

  /// There is so much height that the sentence may be set larger
  /// ([ExerciseMetrics.larger]).
  bool get tall => height - lead >= _tall;
  static const _tall = 460.0;

  @override
  bool operator ==(Object other) =>
      other is PageRoom &&
      other.width == width &&
      other.height == height &&
      other.lead == lead &&
      other.last == last &&
      other.verdict == verdict;

  @override
  int get hashCode => Object.hash(width, height, lead, last, verdict);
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
    required this.sheet,
    required this.answers,
    required this.openEnd,
    required this.answeredEnd,
    required this.scrolls,
    required this.crowded,
    required this.long,
    required this.grown,
    required this.over,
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
  /// take of the room. [verdict]: how much of the line that says how it went is
  /// there by now, if not all of it. [ends]: how tall paper and reason are once all
  /// of them is there, where they are only on their way to that.
  factory PageZones.of(
    PageRoom room, {
    required double paper,
    double? answered,
    double reason = 0,
    double? told,
    double answers = 0,
    bool stay = false,
    bool coming = false,
    bool whole = false,
    double over = 0,
    double middle = third,
    double keyboard = 0,
    double spare = 0,
    double? verdict,
    double? ends,
  }) {
    const last = ExerciseMetrics.last, between = ExerciseMetrics.between;
    final lead = room.lead;
    double saying(double reason) => said(verdict ?? room.verdict, reason);
    final all = lead + (answered ?? paper) + saying(reason);
    final open = paper + (told == null ? 0 : saying(told));
    final taken = answers == 0 ? 0.0 : between + answers + last;
    // (A task that goes along is a part of what must show of the paper.)
    final shows = math.min(room.last ? lead + paper : paper, _least);
    final crowded = room.free - taken < shows;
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
    final below = all - lead;
    final top = math.max(
      highest,
      [
        lead + (height - lead) * middle - paper / 2,
        openEnd - open,
        answeredEnd - below,
      ].reduce(math.min),
    );
    final low = math.max(highest, openEnd - ExerciseMetrics.overKeys - below);
    final at = top + (low - top) * keyboard;
    // The sheet begins right under the task, and is a stage for the sentence:
    // that has its middle there, unless what is said under it needs the room.
    final from = math.min(at, lead + _underTask);
    final to = math.max(
      at + paper,
      math.min(
        lead + (height - lead) * math.min(2 * middle, _stage) - _underTask,
        openEnd - spare,
      ),
    );
    return PageZones._(
      room: Size(room.width, height),
      paper: Rect.fromLTWH(
        ExerciseMetrics.side,
        at,
        room.width - 2 * ExerciseMetrics.side,
        paper,
      ),
      sheet: Rect.fromLTRB(
        ExerciseMetrics.side,
        from,
        room.width - ExerciseMetrics.side,
        to,
      ),
      answers: Rect.fromLTRB(
        ExerciseMetrics.side,
        answersTop,
        room.width - ExerciseMetrics.side,
        answers == 0 ? answersTop : height - last,
      ),
      openEnd: coming ? math.max(0.0, height - Space.sm) : openEnd,
      answeredEnd: answeredEnd,
      scrolls:
          highest + open > openEnd + 0.5 || highest + below > answeredEnd + 0.5,
      crowded:
          crowded ||
          whole &&
              lead + open + math.max(taken, ExerciseMetrics.overKeys) >
                  room.height - spare,
      long: (ends == null ? all : lead + ends) > answeredEnd,
      grown: math.max(0, (answered ?? paper) - paper),
      over: at - lead,
    );
  }

  /// How tall what is said under the paper is with the room around it: the
  /// [verdict], and the [reason] under that. (That room comes with it, where the
  /// two grow from nothing.)
  static double said(double verdict, double reason) {
    const under = ExerciseMetrics.under;
    final all = verdict + reason;
    final between = verdict == 0 || reason == 0 ? 0.0 : ExerciseMetrics.forms;
    return all + (2 * under + between) * math.min(1, all / under);
  }

  /// Where a paper has its middle; and one that is itself what the learner
  /// touches, a little nearer to the thumb. (Either way that is the middle of its
  /// sheet as well.)
  static const third = 1 / 3, inReach = _stage / 2;

  /// The sheet begins so far under the task, and while nothing is said on it, it
  /// ends so far down the page at the most.
  static const _underTask = Space.md, _stage = 0.8;

  /// The least that must show of the paper over the answers.
  static const _least = 96.0;

  /// The room it stands in; longer than the page has where nothing else helps.
  final Size room;

  /// [paper]: what the view puts on the [sheet], which goes past it over it and
  /// under it; that is how it is while nothing is said on it yet.
  final Rect paper, sheet, answers;

  /// Where the window of paper and reason ends, while the exercise is open and
  /// once it is answered.
  final double openEnd, answeredEnd;

  /// Whether they may need more than their window.
  final bool scrolls;

  /// Whether the answers leave too little of the paper in sight; and whether
  /// there is more to see in the end than there is room for.
  final bool crowded, long;

  /// How much taller the paper itself becomes once it is answered.
  final double grown;

  /// So far past the paper's upper edge a word can be lifted: there is the task, or
  /// where that has left, the edge of the window.
  final double over;

  /// These, while the paper and its sheet are at [t] of their way here from where
  /// they [stood], now [down] from there; the page has only so much [height] as yet
  /// (the keyboard leaves). A paper that is taller here goes past its sheet meanwhile:
  /// what stands on it comes down with the sheet's edge.
  PageZones comingFrom(
    PageZones stood,
    double t, {
    required double down,
    required double height,
  }) {
    double way(double from, double to) => from + down + (to - from - down) * t;
    final top = way(stood.paper.top, paper.top);
    return PageZones._(
      room: Size(room.width, height),
      paper: Rect.fromLTWH(paper.left, top, paper.width, paper.height),
      sheet: Rect.fromLTRB(
        sheet.left,
        math.min(top, way(stood.sheet.top, sheet.top)),
        sheet.right,
        way(stood.sheet.bottom, sheet.bottom),
      ),
      answers: answers,
      openEnd: openEnd,
      answeredEnd: answeredEnd,
      scrolls: scrolls,
      crowded: crowded,
      long: long,
      grown: grown,
      over: over,
    );
  }

  /// The sheet goes on so far under the paper at least. (One that has grown has
  /// taken that up: the window doesn't go on under it.)
  double under({required bool answered}) =>
      math.max(0, sheet.bottom - paper.bottom - (answered ? grown : 0));

  /// Where the sheet ends once it is answered, with so much [said] on it.
  double endWith(double said) =>
      paper.bottom + grown + math.max(under(answered: true), said);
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
/// In a round ([PageTurn]) it comes up right behind the page before it, and once
/// it is done its paper folds into its dot.
///
/// No voice is heard on it but the tutor's own, in a sentence to hear and build:
/// the phone's never is (2026-12-28).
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
    this.hints = false,
    this.verdict,
    this.verdicts = const [Verdict.missed],
    this.forms,
    this.reason,
    this.tells = false,
    this.drop = 0,
    this.over,
    this.scroll,
    this.carrying = false,
    this.onStay,
    this.waits = false,
    this.compares = false,
    this.keepsBelow = false,
    this.shows,
  });

  /// What to do, and its English for A0 and A1.
  final String task, taskEn;
  final bool help;

  /// Measures the zones for the room there is.
  final PageZones Function(BuildContext context, PageRoom room) zones;

  /// It is answered: the window reaches down to the foot (or to answers that
  /// stay), and the [reason] may stand under the paper. [hints]: it isn't yet, but
  /// what helps with another try stands there in the same way. (The view brings
  /// that into sight.)
  final bool answered, hints;

  final Widget Function(BuildContext context, PageZones zones) paper;

  /// How it went, from the moment it is judged: the sheet shows it, and a line
  /// under the sentence says it. That has its room as soon as it is [answered],
  /// for the longest of [verdicts]; none: there is no such line (the view says it
  /// on its paper itself, or asks nothing).
  final Verdict? verdict;
  final List<Verdict> verdicts;

  /// Under the verdict: the forms of the word that is asked for (`FormStrip`).
  final Widget? forms;

  /// What stands under that, once it is answered; [tells]: before that, too.
  /// [drop]: all of it this much lower (a wrong word stands there first).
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

  /// The page waits for the learner now: a finger came down on the answered paper, or
  /// on what stands under it; or there is no room for the rule beside the sentence.
  final VoidCallback? onStay;

  /// It is answered, but the word that is right still lies where the answers were: a
  /// paper that is longer than its window goes on behind it only once it has left.
  final bool waits;

  /// The learner still compares the finished sentence with what they said: it stays in
  /// sight, also where there is no room for its rule beside it. The page goes on to
  /// that once this is over.
  final bool compares;

  /// What it is about is in the answers' zone in the end, not on the paper: a
  /// sort's columns. In a round that folds into the page's dot.
  final bool keepsBelow;

  /// A gesture that can't be seen on the page shows itself, once on this phone.
  final GestureShow? shows;

  /// What is [to] down in the window of [scroll] comes to its top, or as far up
  /// as it goes.
  static Future<void> bring(
    BuildContext context,
    ScrollController scroll,
    double to, {
    Curve curve = AppMotion.settle,
  }) async {
    if (!scroll.hasClients) return;
    final at = math.min(to, scroll.position.maxScrollExtent);
    if ((scroll.offset - at).abs() < 0.5) return;
    if (context.reduceMotion) return scroll.jumpTo(at);
    await scroll.animateTo(at, duration: ExerciseTiming.way, curve: curve);
  }

  @override
  State<ExercisePage> createState() => _ExercisePageState();
}

class _ExercisePageState extends State<ExercisePage>
    with TickerProviderStateMixin {
  /// How far the sheet reaches under the sentence for what is said there: it
  /// goes down as that comes.
  late final _said = AnimationController.unbounded(vsync: this);

  /// What stands there keeps its place from the start; only the sheet's edge
  /// moves. (Not while the page itself is laid out anew.)
  bool _anew = true;

  void _says(double height, double least) {
    final to = math.max(least, height);
    var from = math.max(least, _said.value);
    if (_drew case final was?) {
      // (The paper may be taller now than all of the sheet was: that goes on from there.)
      final reached = math.max(
        was.sheet.bottom - was.paper.top,
        was.paper.height + _said.value,
      );
      if (reached < _draws!.paper.height) from = reached - _draws!.paper.height;
    }
    if (_anew || context.reduceMotion || from == to) {
      _said.value = height;
    } else {
      // (More may be said while it is on its way.)
      const time = ExerciseTiming.way;
      final on = SettleCurve.going(_said.velocity, way: to - from, time: time);
      _said.value = from;
      unawaited(_said.animateTo(to, duration: time, curve: on));
    }
  }

  /// How the page is laid out, and how it was before that.
  PageZones? _draws, _drew;

  /// A page that is longer than its room; and what is in it, which stays the
  /// same as it becomes that (on a phone that is turned).
  final _whole = ScrollController(), _zoned = GlobalKey();

  /// Something is said under the paper: it is answered, or there is a hint.
  bool get _isSaid => widget.answered || widget.hints;

  @override
  void didUpdateWidget(ExercisePage old) {
    super.didUpdateWidget(old);
    // (For a hint the task may have to make room.)
    if (widget.hints && !old.hints && _way.inWindow) _left = true;
    if (old.compares && !widget.compares) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_last case final last?) _goesTo(last);
      });
    }
    if (old.waits && !widget.waits && _opens.value < 1) {
      unawaited(_opens.forward());
    }
    if (!widget.answered || old.answered) return;
    _aim = null;
    if (widget.scroll case final scroll?
        when scroll.hasClients && !context.reduceMotion) {
      if (scroll.offset > 0) _from = scroll.offset;
      _ended = scroll.position.viewportDimension;
      _behind = scroll.position.extentAfter;
      _opens.value = 0;
      if (!widget.waits) unawaited(_opens.forward());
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

  /// Where the window ended then, and how much of the paper was behind that edge. It
  /// goes on over the place of the answers once they have left; and where new ones need
  /// more room than there was, it draws back for them first. (Until 2026-12-29 it did
  /// either in one frame, and one text was read through the other.)
  double _ended = 0, _behind = 0;
  bool _closes = false;
  late final _opens =
      AnimationController(vsync: this, duration: EdgeFade.opening, value: 1)
        ..addStatusListener((status) {
          // (Then the paper is clipped by its window again.)
          if (status.isCompleted && _closes) setState(() => _closes = false);
        });
  final _sheet = GlobalKey();

  /// The paper goes to where it stands once it is answered: its sentence is in
  /// sight, wherever the window was. A task in the window stays there if there is
  /// room for both; else all of it makes room.
  void _stands() {
    final scroll = widget.scroll;
    if (scroll == null || !scroll.hasClients) return;
    final more =
        _sheet.currentContext!.size!.height - scroll.position.viewportDimension;
    if (_way.inWindow && more > 0.5) {
      _leaves(scroll);
    } else {
      _goes(scroll, math.max(0, math.min(scroll.offset, more)));
    }
  }

  /// The task makes room, all of it: it is there or it isn't, never cut in half.
  void _leaves(ScrollController scroll) {
    setState(() => _left = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _goes(scroll, _lead);
    });
  }

  /// Where the window is on its way to, or is, once the page moved it; null: the
  /// learner did.
  double? _aim;

  void _goes(ScrollController scroll, double to) {
    // (Asked again on its way there, it doesn't begin anew.)
    if (to == _aim && scroll.position.isScrollingNotifier.value) return;
    _aim = to;
    _brings(scroll, to).whenComplete(() {
      // (Not when it only goes on to somewhere else.)
      if (mounted && _from != null && (_aim ?? to) == to) {
        setState(() => _from = null);
      }
    });
    // (That may be back from where the rule was in sight already.)
    if (_last case final last? when !(_shows?.isActive ?? false)) {
      _goesTo(last);
    }
  }

  /// How tall the task is that stands over the paper in its window.
  double _lead = 0;

  /// How far down the sentence's first line is, on a page that isn't scrolled.
  double _sentence = 0;

  /// The task has made room for what is said under the paper.
  bool _left = false;

  /// What was said last; and the page is about to go on to that.
  RenderObject? _last;
  Timer? _shows;

  /// The rule is what the learner is to take along, so all of it is in sight once
  /// it shows itself (2026-12-28: with large text the foot used to cut it). Where
  /// the page is longer than its window, it goes on to what is said last, but not
  /// past where that begins. What it leaves behind fades out at the edge.
  ///
  /// Where there is no room for both (the largest text on the smallest phone), the
  /// finished sentence is seen with its sign first; and from then on the page waits
  /// for the learner, who may want to look at it again. (Who still
  /// [ExercisePage.compares] needs it: there the rule begins at the edge that fades.)
  void _comesInSight(RenderObject what) {
    _shows?.cancel();
    _last = what;
    if (!_leavesFor(what)) return _goesTo(what);
    widget.onStay?.call();
    _shows = Timer(ExerciseTiming.seesSign, () => _goesTo(what));
  }

  /// Whether the sentence has to leave for [what].
  bool _leavesFor(RenderObject what) =>
      _waysTo(what).any((way) => way.$2 > _sentence);

  void _goesTo(RenderObject what) {
    if (!mounted || !what.attached) return;
    if (widget.compares && _leavesFor(what)) return;
    for (final (scroll, to) in _waysTo(what)) {
      final its = scroll == widget.scroll;
      if (to <= (its ? _aim ?? scroll.offset : scroll.offset)) continue;
      if (its && _way.inWindow && to < _lead) {
        _leaves(scroll);
        continue;
      }
      if (its) _aim = to;
      its ? _brings(scroll, to) : ExercisePage.bring(context, scroll, to);
    }
  }

  /// Goes along with the paper wherever the page brings it: a scroll view doesn't tell
  /// how fast it goes.
  late final _pace = AnimationController.unbounded(vsync: this);

  /// The paper goes on to there in its window. (On its way to somewhere else it goes on
  /// as fast as it goes. Until 2026-12-29 it stood still for a moment, and set off
  /// again.)
  Future<void> _brings(ScrollController scroll, double to) async {
    const time = ExerciseTiming.way;
    if (_pace.isAnimating) {
      // (At the beginning of a frame one way goes over into the other. In between two
      // of them it would stand still for one.)
      final frame = Completer<void>();
      SchedulerBinding.instance.scheduleFrameCallback((_) => frame.complete());
      await frame.future;
      if (!mounted || !scroll.hasClients || _aim != to) return;
    }
    final at = scroll.offset;
    final goal = math.min(to, scroll.position.maxScrollExtent);
    final on = SettleCurve.going(_pace.velocity, way: goal - at, time: time);
    _pace.value = at;
    if (!context.reduceMotion) {
      unawaited(_pace.animateTo(goal, duration: time, curve: on));
    }
    await ExercisePage.bring(context, scroll, to, curve: on);
  }

  /// What has to be scrolled for [what] to be in sight, and how far at least: the
  /// window of the paper, and around that the page.
  List<(ScrollController, double)> _waysTo(RenderObject what) {
    final ways = <(ScrollController, double)>[];
    var view = RenderAbstractViewport.maybeOf(what);
    for (final scroll in [widget.scroll, _whole]) {
      if (view == null) break;
      if (scroll != null && scroll.hasClients) {
        ways.add((
          scroll,
          math.min(
            view.getOffsetToReveal(what, 1).offset + ExerciseMetrics.under,
            view.getOffsetToReveal(what, 0).offset - EdgeFade.reach,
          ),
        ));
      }
      view = RenderAbstractViewport.maybeOf(view.parent);
    }
    return ways;
  }

  bool _heard(Notification now) {
    switch (now) {
      case SaidNow(:final what):
        _comesInSight(what);
        return true;
      // (The learner looks round for themselves.)
      case ScrollStartNotification(dragDetails: _?):
        _shows?.cancel();
        _pace.stop();
        _aim = _last = null;
      default:
    }
    return false;
  }

  @override
  void dispose() {
    _shows?.cancel();
    _whole.dispose();
    _said.dispose();
    _opens.dispose();
    _pace.dispose();
    super.dispose();
  }

  /// How the page is laid out, for the size and text it was found for.
  (Size, TextScaler)? _foundFor;
  _Way _way = _Way.whole;

  /// The width and the text what is said was laid out for.
  (double, TextScaler)? _saidFor;

  /// How tall the task is, as large as the text or small, and the line that says how
  /// it went: measured once for the text as it is set now. (While a written answer
  /// goes to its place, the page is built in every frame.)
  (double, TextScaler, String, bool)? _measuredFor;
  final _measured = <Object, double>{};
  double _once(Object what, double Function() measure) =>
      _measured[what] ??= measure();

  void _touched(PointerDownEvent event, PageZones zones) {
    final scroll = widget.scroll;
    final up = scroll != null && scroll.hasClients ? scroll.offset : 0.0;
    if (_isSaid &&
        !widget.compares &&
        event.localPosition.dy >= zones.paper.top - up) {
      widget.onStay?.call();
    }
  }

  /// How far under its place a round's page begins to come up, if what moves of it
  /// begins at [top] there: right behind what goes before it.
  static double _wayOf(PageTurn turn, double top) =>
      math.max(0, turn.behind - top) + Space.md;

  @override
  Widget build(BuildContext context) => switch (widget.shows) {
    final show? => ShowsOnce(show: show, child: _page(context)),
    null => _page(context),
  };

  Widget _page(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    // (The foot lies under what is carried over it.)
    verticalDirection: VerticalDirection.up,
    children: [
      _inSight(widget.foot, begin: 0.6, end: 0.95),
      Expanded(
        child: NotificationListener(
          onNotification: _heard,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final size = constraints.biggest;
              final scaler = MediaQuery.textScalerOf(context);
              PageTask task(_Way way) => PageTask(
                widget.task,
                english: widget.taskEn,
                help: widget.help,
                small: way.isSmall,
              );
              final set = (size.width, scaler, widget.task, widget.help);
              if (_measuredFor != set) {
                _measuredFor = set;
                _measured.clear();
              }
              double tallIn(_Way way) => _once(
                way.isSmall,
                () => task(way).heightIn(context, size.width),
              );
              final verdict = _once(
                Object.hashAll(widget.verdicts),
                () => VerdictLine.heightOf(
                  help: widget.help,
                  text: context.text,
                  scaler: scaler,
                  width:
                      size.width -
                      2 * (ExerciseMetrics.side + ExerciseMetrics.inset),
                  verdicts: widget.verdicts,
                ),
              );
              PageRoom room(_Way way) {
                final tall = tallIn(way);
                return way.inWindow
                    ? PageRoom(
                        size.width,
                        size.height,
                        lead: tall,
                        last: way == _Way.along,
                        verdict: verdict,
                      )
                    : PageRoom(
                        size.width,
                        math.max(0, size.height - tall),
                        verdict: verdict,
                      );
              }

              if (_saidFor != (size.width, scaler)) {
                _saidFor = (size.width, scaler);
                _anew = true;
                WidgetsBinding.instance.addPostFrameCallback(
                  (_) => _anew = false,
                );
              }

              if (_foundFor != (size, scaler)) {
                final before = _way;
                // (As the keyboard goes, what is answered stays as it stands.)
                final stays =
                    _isSaid &&
                    _foundFor?.$1.width == size.width &&
                    _foundFor?.$2 == scaler;
                _foundFor = (size, scaler);
                _way = _Way.values.firstWhere(
                  (way) =>
                      (!stays || way.follows(before)) &&
                      way.suits(widget.zones(context, room(way))),
                );
                if (_isSaid && (before.inWindow || _way.inWindow)) {
                  // (The keyboard goes, and the page gets its room back.)
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted) _stands();
                  });
                }
              }
              final along = _way.inWindow;
              final its = room(_way);
              _lead = its.lead;
              final zones = widget.zones(context, its);
              _sentence = zones.paper.top + SentencePaper.top;
              final turn = PageTurn.maybeOf(context);
              final over = along ? 0.0 : tallIn(_way);
              final head = along
                  ? null
                  : (task: widget.task, small: _way.isSmall, height: over);
              turn?.heads(head);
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
                              from: _wayOf(
                                turn,
                                along ? 0 : over + zones.sheet.top,
                              ),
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
                  if (!along)
                    // (What the page before asked, too, stays there.)
                    turn?.before == head
                        ? task(_way)
                        : _inSight(task(_way), begin: 0.15, end: 0.5),
                  Expanded(
                    child: zones.room.height <= its.height + 0.5
                        ? stack
                        : _Bar(
                            scroll: _whole,
                            child: EdgeFade(
                              child: SingleChildScrollView(
                                controller: _whole,
                                child: SizedBox(
                                  height: zones.room.height,
                                  child: stack,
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
        height: _isSaid ? zones.answeredEnd : zones.openEnd,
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
                      child: SizedBox.expand(key: turn.table),
                    ),
                  ),
                ...over,
              ],
            ),
          ),
        ),
    ];
  }

  Widget _window(
    BuildContext context,
    PageZones zones,
    PageTask? task,
    PageTurn? turn,
  ) {
    final under = zones.under(answered: _isSaid);
    _drew = _draws;
    _draws = zones;
    _closes = _opens.value < 1 && zones.answeredEnd < _ended - 0.5;
    final column = SingleChildScrollView(
      controller: widget.scroll,
      physics: zones.scrolls ? null : const NeverScrollableScrollPhysics(),
      clipBehavior: zones.scrolls && !_closes ? Clip.hardEdge : Clip.none,
      child: Stack(
        children: [
          ?task,
          Padding(
            key: _sheet,
            padding: EdgeInsets.fromLTRB(
              zones.sheet.left,
              zones.sheet.top,
              zones.room.width - zones.sheet.right,
              0,
            ),
            child: PaperHere(
              key: turn?.leaf,
              radius: PagePaper.radius,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(height: zones.paper.top - zones.sheet.top),
                  RepaintBoundary(
                    child: PageSheet(
                      above: zones.paper.top - zones.sheet.top,
                      least: zones.sheet.bottom - zones.paper.top,
                      said: _said,
                      verdict: widget.verdict,
                      child: widget.paper(context, zones),
                    ),
                  ),
                  _Said(
                    least: under,
                    reaches: _said,
                    onHeight: (height) => _says(height, under),
                    child: _underSentence(context),
                  ),
                ],
              ),
            ),
          ),
          // (So long that it can be scrolled there.)
          if (_from case final from?)
            SizedBox(height: zones.answeredEnd + from),
          if (_left) SizedBox(height: zones.answeredEnd + _lead),
        ],
      ),
    );
    // (The bar is there on every page, shown or not: where a page grows longer
    // than its window, it keeps the place it is scrolled to.)
    return _Bar(
      scroll: widget.scroll,
      shown: zones.scrolls,
      child: EdgeFade(
        below: zones.scrolls,
        // (Where nothing was behind its edge, there was nothing to open.)
        opens: _closes || _behind > 0.5 ? _opens : kAlwaysCompleteAnimation,
        from: _ended,
        behind: _behind,
        // (On its way down from where it was scrolled to, the paper comes out from under
        // the window's edge, and not over the task. Until 2026-12-29 its shadow was cut
        // at the lower edge as well, and was there all at once in the end.)
        child: ClipRect(
          clipper: const _UnderEdge(),
          clipBehavior: _from == null ? Clip.none : Clip.hardEdge,
          child: column,
        ),
      ),
    );
  }

  /// What is said on the sheet under the sentence, all of it on the sentence's
  /// left edge.
  Widget _underSentence(BuildContext context) {
    final says = _isSaid || widget.tells;
    final parts = [
      if (widget.verdicts.isNotEmpty)
        if (widget.verdict case final verdict?)
          SaidLast(
            shown: widget.answered && widget.reason == null,
            child: VerdictLine(verdict, help: widget.help),
          )
        else if (widget.answered)
          // (So much of it is there in any case. One that needs two lines, in large
          // text, takes the sheet further down; room that it doesn't need would let
          // the sheet come back up.)
          SizedBox(
            height: VerdictLine.leastOf(
              context.text,
              MediaQuery.textScalerOf(context),
            ),
          ),
      if (widget.forms case final forms? when widget.answered) forms,
      if (widget.reason case final reason? when says) reason,
    ];
    if (parts.isEmpty) return const SizedBox(width: double.infinity);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        ExerciseMetrics.inset,
        // (A hint is about the line right over it, and over a keyboard every bit of
        // room counts.)
        widget.hints && !widget.answered
            ? Space.xs
            : ExerciseMetrics.under + widget.drop,
        ExerciseMetrics.inset,
        ExerciseMetrics.under,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, part) in parts.indexed) ...[
            if (i > 0) const SizedBox(height: ExerciseMetrics.forms),
            part,
          ],
        ],
      ),
    );
  }
}

/// Nothing shows over the upper edge of a window. (Under the lower one there is room for
/// the shadow of what it holds.)
class _UnderEdge extends CustomClipper<Rect> {
  const _UnderEdge();

  @override
  Rect getClip(Size size) =>
      Offset.zero & Size(size.width, size.height + 2 * ExerciseMetrics.side);

  @override
  bool shouldReclip(_UnderEdge old) => false;
}

/// There is more than shows: a thin bar, which comes in as the page grows longer than
/// its window. (Until 2026-12-29 it was there in the frame an answer landed in.)
class _Bar extends StatefulWidget {
  const _Bar({required this.scroll, required this.child, this.shown = true});

  final ScrollController? scroll;
  final bool shown;
  final Widget child;

  @override
  State<_Bar> createState() => _BarState();
}

class _BarState extends State<_Bar> {
  bool _longer = false;

  bool _measured(ScrollMetricsNotification now) {
    final longer = now.metrics.maxScrollExtent > 0;
    if (longer != _longer) setState(() => _longer = longer);
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final shown = widget.shown && _longer;
    return NotificationListener(
      onNotification: _measured,
      child: RawScrollbar(
        controller: widget.scroll,
        thumbVisibility: shown,
        interactive: shown,
        fadeDuration: context.motion(AppMotion.standard),
        thickness: 3,
        radius: const Radius.circular(2),
        crossAxisMargin: Space.sm,
        thumbColor: context.colors.primary.withValues(alpha: 0.4),
        child: widget.child,
      ),
    );
  }
}

/// What is said under the sentence: it has its room at once, and says how tall it
/// is, so that the sheet can go down to it. It shows as far as the sheet is there:
/// nothing of it stands on the bare page.
class _Said extends SingleChildRenderObjectWidget {
  const _Said({
    required this.least,
    required this.reaches,
    required this.onHeight,
    required super.child,
  });

  /// The sheet goes on under the sentence so far in any case; and so far by now.
  final double least;
  final ValueListenable<double> reaches;
  final ValueChanged<double> onHeight;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderSaid(least, reaches, onHeight);

  @override
  void updateRenderObject(BuildContext context, _RenderSaid renderObject) =>
      renderObject
        ..least = least
        ..onHeight = onHeight;
}

class _RenderSaid extends RenderProxyBox {
  _RenderSaid(this._least, this._reaches, this.onHeight);

  final ValueListenable<double> _reaches;

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _reaches.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    _reaches.removeListener(markNeedsPaint);
    super.detach();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final reaches = math.max(_least, _reaches.value);
    if (reaches >= child!.size.height - 0.5) {
      layer = null;
      return super.paint(context, offset);
    }
    layer = context.pushClipRect(
      needsCompositing,
      offset,
      Offset.zero & Size(size.width, reaches),
      super.paint,
      oldLayer: layer as ClipRectLayer?,
    );
  }

  double _least;
  set least(double value) {
    if (value == _least) return;
    _least = value;
    markNeedsLayout();
  }

  ValueChanged<double> onHeight;
  double? _told;

  @override
  void performLayout() {
    final child = this.child!
      ..layout(constraints.loosen(), parentUsesSize: true);
    final height = child.size.height;
    size = constraints.constrain(
      Size(constraints.maxWidth, math.max(_least, height)),
    );
    if (height == _told) return;
    _told = height;
    onHeight(height);
  }
}

/// Where the task stands: over the room, as big as the text is set; [small]
/// there, where it would take the answers' room. Either way it [leaves] from
/// there once the exercise is answered, if what is said then needs its room:
/// rather that goes out of sight than the sentence (2026-12-28). Where even a
/// small one leaves the answers too little, it goes [along] with the paper from
/// the start.
enum _Way {
  whole,
  leaves,
  small,
  smallLeaves,
  along;

  bool get isSmall => index >= small.index;

  /// The task is in the paper's window.
  bool get inWindow => this != whole && this != small;

  /// Whether a page that stood as [before] may go over to it once it is answered,
  /// when there is suddenly more room: the task stays as large as it was, and where
  /// it was, but that it may leave. (Else it would grow in one frame, and push the
  /// sentence down as the answer lands.)
  bool follows(_Way before) =>
      this == along ||
      isSmall == before.isSmall && (inWindow || !before.inWindow);

  /// Whether a page with [zones] has its room this way.
  bool suits(PageZones zones) => switch (this) {
    whole || small => !zones.crowded && !zones.long,
    leaves || smallLeaves => !zones.crowded,
    along => true,
  };
}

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
