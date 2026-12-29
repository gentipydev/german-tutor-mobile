/// The lab's own hand (`lib/main_exercise_lab.dart`): it answers the exercise
/// that is shown as a learner would, by touching what is there. So each kind can
/// be seen, recorded and timed right, wrong and unsure, always in the same way.
///
/// Not part of the app: nothing that `lib/main.dart` reaches imports it.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';

import '../grammar/deciding_word.dart';
import '../grammar/loose_word.dart';
import '../grammar/rule_task.dart';
import '../grammar/word_parts.dart';
import '../review/review_scheduler.dart' show Recall;
import '../topics/topic_models.dart';
import '../widgets/continue_button.dart';
import '../widgets/exercise/answer_pill.dart';
import '../widgets/exercise/exercise_parts.dart';
import '../widgets/grammar/deciding_word_view.dart';
import '../widgets/grammar/loose_word_view.dart';
import '../widgets/grammar/place_play_view.dart';
import '../widgets/grammar/task_views.dart';
import '../widgets/grammar/word_parts_view.dart';
import '../widgets/topics/choice_view.dart';
import '../widgets/topics/single_step.dart';

/// How an exercise is answered in the lab: by whoever holds the phone, or by
/// [LabHand].
enum LabAnswer { hand, right, wrong, unsure }

/// Nothing to touch was found: the lab says so, and stops.
class LabLost implements Exception {
  const LabLost(this.what);

  final String what;

  @override
  String toString() => 'The lab\'s hand found no $what';
}

class LabHand {
  LabHand(this._stage, {this.drags = false});

  /// Where it looks: the context of what the lab shows; null: it is gone.
  final BuildContext? Function() _stage;

  /// It carries what can be carried, instead of tapping.
  final bool drags;

  /// Where it touches now; null: nowhere.
  final finger = ValueNotifier<Offset?>(null);

  bool _lifted = false;

  /// It does nothing more.
  void lift() {
    _lifted = true;
    finger.value = null;
  }

  // ---- A round ---------------------------------------------------------------------

  /// A round to its end: all right, or (not [LabAnswer.right]) its first and its
  /// fourth exercise so.
  Future<void> round(LabAnswer how) async {
    for (var at = 0; ; at++) {
      await _until(() => _asked != null || _over || _plays);
      if (_plays) {
        await _onward();
        continue;
      }
      if (_over) return;
      await wait(900);
      final asked = _asked;
      await answer(at == 0 || at == 3 ? how : LabAnswer.right);
      await _until(() => _way != null || _asked != asked);
      if (_asked != asked) continue;
      await wait(1500);
      if (_asked == asked) await _onward();
      await _until(() => _asked != asked || _over);
    }
  }

  bool get _plays => _find((w) => w is PlacePlayView) != null;

  /// Its exercises are all answered: nothing is asked any more.
  bool get _over =>
      _asked == null && _find((w) => w is Text && w.data == 'Geübt') != null;

  Element? get _way =>
      _find((w) => w is ContinueButton && w.text == 'Weiter', shown: true);

  Future<void> _onward() async {
    await _until(() => _way != null);
    await tap(_way!, 'way on');
  }

  // ---- One exercise ----------------------------------------------------------------

  /// What is asked now: the view that has the page.
  Widget? get _asked => _find(
    (w) => switch (w) {
      SingleStepView(:final cues) ||
      DecidingWordView(:final cues) ||
      LooseWordView(:final cues) ||
      WordPartsView(:final cues) ||
      WriteTaskView(:final cues) ||
      SayTaskView(:final cues) => cues.active,
      _ => false,
    },
  )?.widget;

  /// Answers what is asked now. Not [checks]: the words of a sentence that is built
  /// lie in it then, and "Prüfen" is left.
  Future<void> answer(LabAnswer how, {bool checks = true}) async {
    final wrong = how != LabAnswer.right;
    if (how == LabAnswer.unsure && _asked is! SayTaskView) {
      await tapText(PageFoot.unsure);
      // (Of words to sort and of endings only the first was not known.)
      if (_asked case SingleStepView(step: final SortStep step, :final seed)) {
        await _sorts(step, seed, wrong: false, from: 1);
      } else if (_asked case SingleStepView(step: final EndingsStep step)) {
        await wait(1100);
        await _ends(step, wrong: false, from: 1);
      }
      return;
    }
    await switch (_asked) {
      DecidingWordView(:final ask) => _why(ask, wrong: wrong),
      LooseWordView(:final ask) => _loose(ask, wrong: wrong),
      WordPartsView(:final ask, :final seed) => _parts(ask, seed, wrong: wrong),
      WriteTaskView(:final task) => _write(task, wrong: wrong),
      SayTaskView() => _say(wrong: wrong),
      SingleStepView(:final step, :final seed) => _step(
        step,
        seed,
        wrong: wrong,
        checks: checks,
      ),
      _ => throw const LabLost('exercise'),
    };
  }

  Future<void> _step(
    TopicStep step,
    int seed, {
    required bool wrong,
    required bool checks,
  }) async {
    switch (step) {
      case GapStep(:final options):
        await _pill(options[wrong ? 1 : 0], to: 'slot-0');
      case ArticleStep(:final article):
        await _pill(
          wrong
              ? const ['der', 'die', 'das'].firstWhere((a) => a != article)
              : article,
        );
      case BuildStep(:final tiles) || HearBuildStep(:final tiles):
        for (final (i, tile) in (wrong ? tiles.reversed : tiles).indexed) {
          await _pill(tile, to: 'slot-$i');
          await wait(260);
        }
        if (checks) await tapText(PageFoot.checks);
      case ChoiceStep(:final options):
        final pick = options[wrong ? 1 : 0];
        await tap(
          _need((w) => w is OptionCard && w.text == pick, 'card "$pick"'),
          'card',
        );
      case SortStep():
        await _sorts(step, seed, wrong: wrong);
      case EndingsStep():
        await _ends(step, wrong: wrong);
      case ChangeStep(:final tap, :final offered):
        final id = wrong ? offered.firstWhere((w) => w.id != tap).id : tap;
        await tapKey('change-$id');
      case PlaceStep(:final answer, :final gap, :final picture):
        final pick = wrong ? answer.other : answer;
        picture
            ? await tapKey('place-${pick.name}')
            : await _pill(gap.pillOf(pick), to: 'slot-0');
      default:
        throw LabLost('way to answer $step');
    }
  }

  /// The pill with [text], tapped; or carried to what has the key [to].
  Future<void> _pill(String text, {String? to}) async {
    final pill = _need(
      (w) => w is AnswerPill && w.text == text,
      'pill "$text"',
    );
    to == null || !drags
        ? await tap(pill, 'pill "$text"')
        : await carry(_middleOf(pill), _middleOf(_needKey(to)));
  }

  Future<void> _sorts(
    SortStep step,
    int seed, {
    required bool wrong,
    int from = 0,
  }) async {
    // (The order the view asks them in.)
    final items = [...step.items]..shuffle(math.Random(seed));
    for (var i = from; i < items.length; i++) {
      await wait(i == 0 ? 0 : 750);
      final column = wrong && i == 0
          ? (items[i].column + 1) % step.columns.length
          : items[i].column;
      if (!drags) {
        await tapKey('column-$column');
        continue;
      }
      final word = _middleOf(_needKey('word'));
      final to = _middleOf(_needKey('column-$column'));
      // (A card of the deck is swiped to its side as a thumb does it, a word carried
      // down.)
      step.columns.length == 2
          ? await carry(
              word,
              word + Offset(to.dx < word.dx ? -120 : 120, 0),
              ms: 180,
              thrown: true,
            )
          : await carry(word, to);
    }
  }

  Future<void> _ends(
    EndingsStep step, {
    required bool wrong,
    int from = 0,
  }) async {
    for (final (i, row) in step.rows.indexed.skip(from)) {
      await wait(i == from ? 0 : (wrong && i == 1 ? 1700 : 700));
      final right = step.offer.indexOf(row.ending);
      await tapKey(
        'ending-${wrong && i == 0 ? (right + 1) % step.offer.length : right}',
      );
    }
  }

  Future<void> _why(DecidingWord ask, {required bool wrong}) async {
    final words = ask.sentence.split(' ').length;
    final pick = !wrong
        ? ask.by
        : [
            for (var i = 0; i < words; i++)
              if (!ask.right.contains(i) && !ask.lit.contains(i)) i,
          ].first;
    final word = _needKey('word-$pick');
    if (!drags) return tapAt(_middleOf(word));
    await carry(
      _middleOf(_needKey('word-${ask.lit.first}')),
      _middleOf(word),
      ms: 700,
      holds: 250,
    );
  }

  Future<void> _loose(LooseWord ask, {required bool wrong}) async {
    final place = wrong
        ? ask.places.indexWhere((p) => p.counts == Recall.notYet)
        : ask.at - ask.from;
    // (The sentence it was before stands there first.)
    await _until(() => _keyed('loose', shown: true) != null);
    if (!drags) {
      await tapKey('loose');
      await wait(700);
      return tapKey('dock-${ask.from + math.max(0, place)}');
    }
    final loose = _middleOf(_needKey('loose'));
    final down = _press(loose);
    await wait(250);
    await _carried(
      down,
      loose,
      _middleOf(_needKey('dock-${ask.from + math.max(0, place)}')),
      ms: 700,
      holds: 250,
    );
  }

  Future<void> _parts(WordParts ask, int seed, {required bool wrong}) async {
    // (The order the view lays them out in.)
    final laid = [...ask.tiles]..shuffle(math.Random(seed));
    Future<void> put(PartTile tile, PartPlace to) async {
      await tapKey('tile-${laid.indexOf(tile)}');
      await wait(320);
      if (_keyed('place-${to.name}', shown: true) case final place?) {
        await tap(place, 'place ${to.name}');
      }
      await wait(900);
    }

    if (wrong) {
      final trap = ask.tiles.where((t) => t.trap != null).firstOrNull;
      if (trap != null) await put(trap, trap.trap!);
      // (It sits there, and goes home again.)
      await wait(700);
    }
    for (final tile in ask.tiles) {
      if (tile.home case final home?) await put(tile, home);
    }
  }

  Future<void> _write(RuleTask task, {required bool wrong}) async {
    final said = !wrong
        ? task.answer
        : task.wrong.firstOrNull ??
              task.answer
                  .replaceAll(RegExp('[.!?]'), '')
                  .split(' ')
                  .reversed
                  .join(' ');
    final field = _need((w) => w is EditableText, 'field');
    await tap(field, 'field');
    await wait(700);
    for (var i = 1; i <= said.length; i++) {
      ((field as StatefulElement).state as EditableTextState)
          .userUpdateTextEditingValue(
            TextEditingValue(
              text: said.substring(0, i),
              selection: TextSelection.collapsed(offset: i),
            ),
            SelectionChangedCause.keyboard,
          );
      await wait(90);
    }
    await wait(200);
    await tapText(WriteTaskView.check);
  }

  Future<void> _say({required bool wrong}) async {
    await tapText(SayTaskView.show);
    await wait(1400);
    await tapText(wrong ? 'Noch nicht' : 'Richtig');
  }

  // ---- What it finds ---------------------------------------------------------------

  /// The last widget that is [like] that; [shown]: that can be touched, too.
  Element? _find(bool Function(Widget) like, {bool shown = false}) {
    final stage = _stage();
    if (stage == null || !stage.mounted) return null;
    Element? found;
    void visit(Element element) {
      if (like(element.widget) && (!shown || _touchable(element))) {
        found = element;
      }
      element.debugVisitOnstageChildren(visit);
    }

    visit(stage as Element);
    return found;
  }

  Element _need(bool Function(Widget) like, String what) =>
      _find(like, shown: true) ?? _find(like) ?? (throw LabLost(what));

  Element? _keyed(String key, {bool shown = false}) =>
      _find((w) => w.key == ValueKey(key), shown: shown);
  Element _needKey(String key) => _need((w) => w.key == ValueKey(key), key);

  static Offset _middleOf(Element element) {
    final box = element.renderObject! as RenderBox;
    return box.localToGlobal(box.size.center(Offset.zero));
  }

  /// Whether a finger on its middle would touch it.
  bool _touchable(Element element) {
    final box = element.renderObject;
    if (box is! RenderBox || !box.attached || !box.hasSize) return false;
    final hit = HitTestResult();
    WidgetsBinding.instance.hitTestInView(hit, _middleOf(element), _view);
    return hit.path.any((entry) {
      for (Object? at = entry.target; at is RenderObject; at = at.parent) {
        if (identical(at, box)) return true;
      }
      return false;
    });
  }

  int get _view => View.of(_stage()!).viewId;

  // ---- What it does ----------------------------------------------------------------

  /// [ms] of the page's own time. (In slow motion the lab stretches every
  /// timer.)
  Future<void> wait(int ms) async {
    await Future<void>.delayed(Duration(milliseconds: ms));
    if (_lifted || !(_stage()?.mounted ?? false)) throw const LabLost('page');
  }

  Future<void> _until(bool Function() there) async {
    for (var tried = 0; !there(); tried++) {
      if (tried > 200) throw const LabLost('way on');
      await wait(50);
    }
  }

  Future<void> tapKey(String key) => tap(_needKey(key), key);

  Future<void> tapText(String text) async {
    bool like(Widget w) => w is Text && w.data == text;
    for (var tried = 0; _find(like, shown: true) == null; tried++) {
      if (tried > 40) throw LabLost('"$text"');
      await wait(50);
    }
    await tap(_need(like, '"$text"'), text);
  }

  /// A tap on its middle, scrolled into sight first where it has to be.
  Future<void> tap(Element element, String what) async {
    if (!_touchable(element)) {
      await Scrollable.ensureVisible(element, alignment: 0.5);
      await wait(60);
    }
    await tapAt(_middleOf(element));
  }

  static int _pointer = 9000;
  final _clock = Stopwatch()..start();

  int _press(Offset at) {
    final pointer = ++_pointer;
    finger.value = at;
    GestureBinding.instance.handlePointerEvent(
      PointerDownEvent(
        viewId: _view,
        pointer: pointer,
        position: at,
        timeStamp: _clock.elapsed,
      ),
    );
    return pointer;
  }

  void _release(int pointer, Offset at, {Duration? time}) {
    finger.value = null;
    GestureBinding.instance.handlePointerEvent(
      PointerUpEvent(
        viewId: _view,
        pointer: pointer,
        position: at,
        timeStamp: time ?? _clock.elapsed,
      ),
    );
  }

  Future<void> tapAt(Offset at) async {
    final pointer = _press(at);
    await wait(70);
    _release(pointer, at);
  }

  /// Down at [from], to [to] in [ms], there for [holds], and up; [thrown]: let go
  /// in full flight.
  Future<void> carry(
    Offset from,
    Offset to, {
    int ms = 380,
    int holds = 120,
    bool thrown = false,
  }) async {
    final pointer = _press(from);
    await wait(60);
    await _carried(pointer, from, to, ms: ms, holds: holds, thrown: thrown);
  }

  Future<void> _carried(
    int pointer,
    Offset from,
    Offset to, {
    required int ms,
    required int holds,
    bool thrown = false,
  }) async {
    // (By the frames' own time: in slow motion that runs slower, too, so the
    // finger is as fast for the page as ever.)
    final pressed = _clock.elapsed;
    Duration? first;
    var last = from, time = pressed;
    for (var t = 0.0; t < 1;) {
      final frame = Completer<Duration>();
      SchedulerBinding.instance.scheduleFrameCallback(frame.complete);
      final now = await frame.future;
      if (_lifted) return;
      final since = now - (first ??= now);
      t = math.min(1, since.inMilliseconds / ms);
      time = pressed + since;
      final at = Offset.lerp(
        from,
        to,
        (thrown ? Curves.easeIn : Curves.easeInOut).transform(t),
      )!;
      finger.value = at;
      GestureBinding.instance.handlePointerEvent(
        PointerMoveEvent(
          viewId: _view,
          pointer: pointer,
          position: at,
          delta: at - last,
          timeStamp: time,
        ),
      );
      last = at;
    }
    if (thrown) return _release(pointer, to, time: time);
    await wait(holds);
    _release(pointer, to, time: time + Duration(milliseconds: holds));
  }
}
