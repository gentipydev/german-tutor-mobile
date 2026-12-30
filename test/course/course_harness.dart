// The course's pages as their tests open them (2026-12-17): the Themen page
// as the course over the topics' fixture, a unit's training, and a learner
// going through its steps as they would (a swipe, a dot, an answer).
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/course/level_check.dart';
import 'package:german_tutor_mobile/course/station.dart';
import 'package:german_tutor_mobile/grammar/rule_ask.dart';
import 'package:german_tutor_mobile/grammar/rule_task.dart';
import 'package:german_tutor_mobile/grammar/word_parts.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/screens/topics_screen.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';
import 'package:german_tutor_mobile/topics/topic_store.dart';
import 'package:german_tutor_mobile/review/review_scheduler.dart' show Recall;
import 'package:german_tutor_mobile/widgets/continue_button.dart';
import 'package:german_tutor_mobile/widgets/exercise/exercise_parts.dart';
import 'package:german_tutor_mobile/widgets/grammar/deciding_word_view.dart';
import 'package:german_tutor_mobile/widgets/grammar/loose_word_view.dart';
import 'package:german_tutor_mobile/widgets/grammar/place_play_view.dart';
import 'package:german_tutor_mobile/widgets/grammar/rule_ask_view.dart';
import 'package:german_tutor_mobile/widgets/grammar/sort_view.dart';
import 'package:german_tutor_mobile/widgets/grammar/task_views.dart';
import 'package:german_tutor_mobile/widgets/grammar/word_parts_view.dart';
import 'package:german_tutor_mobile/widgets/progress_dot.dart';
import 'package:german_tutor_mobile/widgets/topics/finish_view.dart';
import 'package:german_tutor_mobile/widgets/topics/single_step.dart';
import 'package:german_tutor_mobile/widgets/topics/topic_card.dart';
import 'package:german_tutor_mobile/widgets/topics/topic_parts.dart';
import 'package:german_tutor_mobile/widgets/topics/training_view.dart';

import '../topics/fake_topics.dart';
import '../topics/topic_harness.dart';

/// A training's three stations (a unit of A0–A2, as this app shows it).
const allThree = {Station.words, Station.dialogue, Station.exercises};

/// The fixture's units of [level] ("A0"), in course order.
List<String> unitsOf(String level) => [
  for (final t in topicsAt(level)) t['id'] as String,
];

/// Those of them that make the level's core, which the Stufen-Check asks
/// ([LevelCheck.askedOf]); the ones after them are extra.
List<String> coreOf(String level) =>
    unitsOf(level).take(LevelCheck.coreUnits).toList();

/// A topic's title, as its card says it.
String titleOf(String id) => detailJson(id)['title_de'] as String;

/// The Themen page a test has open, and what is behind it.
class CoursePage {
  CoursePage(this.source, this.store);

  final FakeTopics source;
  final TopicStore store;
  final closed = <int>[];
}

/// The Themen page over [store], for a learner at [level], as the course or
/// not; through its entrance (the list, the cards, their drawings).
Future<void> showTopics(
  WidgetTester tester,
  TopicStore store, {
  CefrLevel level = CefrLevel.a0,
  bool course = true,
  String? openTopic,
  VoidCallback? onClose,
  ThemeData? theme,
  double textScale = 1,
  bool reduceMotion = false,
  int settle = 2000,
}) async {
  await show(
    tester,
    TopicsScreen(
      store: store,
      onClose: onClose ?? () {},
      level: level,
      course: course,
      openTopic: openTopic,
      random: math.Random(1),
    ),
    theme: theme,
    textScale: textScale,
    reduceMotion: reduceMotion,
  );
  await frames(tester, settle);
}

/// The same over the topics' fixture ([source], a fresh one if none).
Future<CoursePage> openCourse(
  WidgetTester tester, {
  FakeTopics? source,
  CefrLevel level = CefrLevel.a0,
  bool course = true,
  String? openTopic,
  ThemeData? theme,
  double textScale = 1,
  bool reduceMotion = false,
}) async {
  final fake = source ?? FakeTopics();
  final store = TopicStore(fake, ownerId: 'mia');
  addTearDown(store.dispose);
  final page = CoursePage(fake, store);
  await showTopics(
    tester,
    store,
    level: level,
    course: course,
    openTopic: openTopic,
    onClose: () => page.closed.add(1),
    theme: theme,
    textScale: textScale,
    reduceMotion: reduceMotion,
  );
  return page;
}

// ---- The page's cards -----------------------------------------------------------

/// The card of topic [id] on the list (not its copy growing into the page).
Finder unitCard(String id) => find.byWidgetPredicate(
  (w) => w is TopicCard && w.topic.id == id && w.drawingKey != null,
);

TopicCard cardWidget(WidgetTester tester, String id) =>
    tester.widget<TopicCard>(unitCard(id));

/// The topics on the page, in the order the page gives them: top left, then
/// top right, then the next of each column. The first ones come in in that
/// order, and none before one over it.
List<String> shownOrder(WidgetTester tester) {
  final columns = <int, List<({double top, int turn, String id})>>{};
  for (final element in find.byType(TopicCard).evaluate()) {
    final card = element.widget as TopicCard;
    RiseIn? rise;
    element.visitAncestorElements((a) {
      if (a.widget case final RiseIn r) {
        rise = r;
        return false;
      }
      return true;
    });
    if (rise == null) continue;
    final at = tester.getRect(find.byWidget(card));
    (columns[at.left.round()] ??= []).add((
      top: at.top,
      turn: rise!.index,
      id: card.topic.id,
    ));
  }
  for (final column in columns.values) {
    column.sort((a, b) => a.top.compareTo(b.top));
  }
  final inTurn = [for (final x in columns.keys.toList()..sort()) columns[x]!];
  final rows = inTurn.fold(0, (n, column) => math.max(n, column.length));
  final shown = [
    for (var row = 0; row < rows; row++)
      for (final column in inTurn)
        if (row < column.length) column[row],
  ];
  final turns = [for (final card in shown) card.turn];
  expect(turns, [...turns]..sort());
  return [for (final card in shown) card.id];
}

/// [id]'s station marks, as its card shows them; null: none.
StationMarks? marksOn(WidgetTester tester, String id) {
  final found = find.descendant(
    of: unitCard(id),
    matching: find.byType(StationMarks),
  );
  return found.evaluate().isEmpty ? null : tester.widget<StationMarks>(found);
}

/// How many of [id]'s marks are drawn filled.
int filledOn(WidgetTester tester, String id) => tester
    .widgetList<AnimatedContainer>(
      find.descendant(
        of: find.descendant(
          of: unitCard(id),
          matching: find.byType(StationMarks),
        ),
        matching: find.byType(AnimatedContainer),
      ),
    )
    .where((c) => (c.decoration! as BoxDecoration).color != null)
    .length;

/// The cards that say "Als Nächstes".
List<String> upNextOn(WidgetTester tester) => [
  for (final card in tester.widgetList<TopicCard>(find.byType(TopicCard)))
    if (card.upNext && card.drawingKey != null) card.topic.id,
];

/// What [id]'s card says to a screen reader.
String spokenOf(WidgetTester tester, String id) =>
    tester.getSemantics(unitCard(id)).label;

// ---- A training -----------------------------------------------------------------

/// A tap on [id]'s card, and its training grown into the page.
Future<void> openUnit(WidgetTester tester, String id) async {
  await tester.ensureVisible(unitCard(id));
  await tester.pump();
  await tester.tap(unitCard(id));
  await tester.pump();
  await frames(tester, 1600);
}

TrainingView training(WidgetTester tester) =>
    tester.widget<TrainingView>(find.byType(TrainingView));

/// The pill's marks, as the training shows them now. (A round within a step has
/// dots of its own, under them.)
List<StepMark> marks(WidgetTester tester) =>
    tester.widget<ProgressDots>(find.byType(ProgressDots).first).marks;

/// The step shown (its index); the steps' count on Fertig.
int pageOf(WidgetTester tester) {
  final at = marks(tester).indexOf(StepMark.current);
  return at < 0 ? marks(tester).length : at;
}

/// On to the next page of a training (or, [back], to the one before), as a
/// learner gets there since 2026-12-27: a finger across the page, from the last
/// step to Fertig too, answered or not.
Future<void> swipe(WidgetTester tester, {bool back = false}) async {
  final at = pageOf(tester);
  final to = back ? at - 1 : at + 1;
  if (to < 0 || to > marks(tester).length) {
    fail('no page ${back ? 'before' : 'after'} $at');
  }
  await drag(tester, back: back);
  expect(pageOf(tester), to, reason: 'swiped from $at');
}

/// A tap on the pill's dot of step [i].
Future<void> toStep(WidgetTester tester, int i) async {
  await tester.tap(
    find
        .descendant(
          of: find.byType(ProgressDots),
          matching: find.byType(GestureDetector),
        )
        .at(i),
  );
  await tester.pump();
  await frames(tester, 900);
}

/// "×": the training shrinks back into its card.
Future<void> leave(WidgetTester tester) async {
  await tester.tap(find.byIcon(Icons.close_rounded).first);
  await tester.pump();
  await frames(tester, 900);
}

Future<void> until(WidgetTester tester, Finder finder) async {
  for (var t = 0; t < 12000; t += 50) {
    if (finder.hitTestable().evaluate().isNotEmpty) {
      await frames(tester, 400);
      return;
    }
    await tester.pump(const Duration(milliseconds: 50));
  }
  fail('never came: $finder');
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.tap(finder.hitTestable().first);
  await tester.pump();
}

/// [finder] scrolled into view (a long text, many points), then tapped.
Future<void> _reach(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder.last);
  await tester.pump();
  await frames(tester, 100);
  await _tap(tester, finder);
}

/// A grammar card's round, from its first exercise to "Geübt", every one
/// right (or, those of [wrong], not); the exercises, as they came: of one
/// asked in a new way (Warum?, Satzbahn, Wortbau) the exercise it was made of.
Future<List<TopicStep>> playRound(
  WidgetTester tester, {
  Set<int> wrong = const {},
}) async => [
  for (final asked in await playAsks(tester, wrong: wrong))
    switch (asked) {
      final RuleAsk ask => ask.step!,
      _ => asked as TopicStep,
    },
];

/// The same for a round that also asks for something to write or to say: each
/// exercise's step, or its [RuleTask]; of one asked in a new way its [RuleAsk],
/// which says how.
Future<List<Object>> playAsks(
  WidgetTester tester, {
  Set<int> wrong = const {},
}) async {
  // (The one that goes folds into its dot over the one that comes.)
  Object? shown() => tester
      .widgetList(
        find.byWidgetPredicate(
          (w) =>
              w is RuleAskView ||
              w is SingleStepView ||
              w is WriteTaskView ||
              w is SayTaskView,
        ),
      )
      .map(
        (w) => switch (w) {
          RuleAskView(:final ask, :final cues) when cues.active =>
            ask.way != AskWay.usual ? ask : ask.task ?? ask.step,
          SingleStepView(:final step, :final cues) when cues.active => step,
          WriteTaskView(:final task, :final cues) ||
          SayTaskView(:final task, :final cues) when cues.active => task,
          _ => null,
        },
      )
      .nonNulls
      .lastOrNull;
  final asked = <Object>[];
  await frames(tester, 1200);
  // (Wohin oder wo? has its picture to play with first: nothing is asked there.)
  if (find.byType(PlacePlayView).evaluate().isNotEmpty) {
    await _tap(tester, wayOn());
    await frames(tester, 1200);
  }
  while (shown() != null) {
    final now = shown()!;
    expect(asked, isNot(contains(same(now))), reason: 'each once');
    final bad = wrong.contains(asked.length);
    await switch (now) {
      final TopicStep step => answer(tester, step, wrong: bad),
      final RuleAsk ask => answerSo(tester, ask, wrong: bad),
      _ => answerTask(tester, now as RuleTask, wrong: bad),
    };
    asked.add(now);
    // On by itself after a right answer, or by its way on.
    for (var t = 0; t < 9000 && identical(shown(), now); t += 300) {
      final go = wayOn();
      if (t > 1200 && go.evaluate().isNotEmpty) await tester.tap(go.first);
      await frames(tester, 300);
    }
    expect(identical(shown(), now), isFalse, reason: 'on from $now');
    await frames(tester, 1200);
  }
  return asked;
}

/// Answers [ask], which is put in one of the new ways, on the page that shows
/// it now: a line to the word that decides (wrong: to another), the loose word
/// into its place (wrong: into one that is certainly wrong), the word built out
/// of its parts (wrong: a part that doesn't belong tried first). Where nothing
/// wrong is certain: "Weiß nicht".
Future<void> answerSo(
  WidgetTester tester,
  RuleAsk ask, {
  bool wrong = false,
}) async {
  Finder inPage<T extends Widget>(Finder what, bool Function(T) shown) =>
      find.descendant(
        of: find.byWidgetPredicate((w) => w is T && shown(w)),
        matching: what,
      );
  Future<void> unsure() async {
    await _tap(tester, find.text(PageFoot.unsure));
    await frames(tester, 900);
  }

  switch (ask) {
    case RuleAsk(way: AskWay.why, :final why?):
      final words = why.sentence.split(' ').length;
      final pick = wrong
          ? [
              for (var i = 0; i < words; i++)
                if (!why.right.contains(i) && !why.lit.contains(i)) i,
            ].first
          : why.by;
      final word = inPage<DecidingWordView>(
        find.byKey(ValueKey('word-$pick')),
        (view) => view.cues.active,
      );
      await tester.ensureVisible(word);
      await tester.pump();
      await tester.tapAt(tester.getCenter(word));
      // (A wrong one goes back first, and the right line draws itself.)
      await frames(tester, wrong ? 2400 : 900);
    case RuleAsk(way: AskWay.rail, :final loose?):
      bool active(LooseWordView view) => view.cues.active;
      final place = wrong
          ? loose.places.indexWhere((p) => p.counts == Recall.notYet)
          : loose.at - loose.from;
      if (place < 0) return unsure();
      // (The sentence it was before stands there first.)
      await until(
        tester,
        inPage<LooseWordView>(find.byKey(const ValueKey('loose')), active),
      );
      await _tap(
        tester,
        inPage<LooseWordView>(find.byKey(const ValueKey('loose')), active),
      );
      await frames(tester, 900);
      await _tap(
        tester,
        inPage<LooseWordView>(
          find.byKey(ValueKey('dock-${loose.from + place}')),
          active,
        ),
      );
      await frames(tester, wrong ? 2400 : 900);
    case RuleAsk(way: AskWay.parts, :final parts?):
      final view = tester
          .widgetList<WordPartsView>(find.byType(WordPartsView))
          .firstWhere((view) => view.cues.active);
      final shuffled = [...parts.tiles]..shuffle(math.Random(view.seed));
      Future<void> put(PartTile tile, PartPlace to) async {
        await _tap(
          tester,
          find.descendant(
            of: find.byWidget(view),
            matching: find.byKey(ValueKey('tile-${shuffled.indexOf(tile)}')),
          ),
        );
        await frames(tester, 300);
        final place = find.byKey(ValueKey('place-${to.name}')).hitTestable();
        if (place.evaluate().isNotEmpty) await tester.tap(place.first);
        await frames(tester, 900);
      }

      if (wrong) {
        final trap = parts.tiles.where((t) => t.trap != null).firstOrNull;
        if (trap == null) return unsure();
        await put(trap, trap.trap!);
      }
      for (final tile in parts.tiles) {
        if (tile.home case final home?) await put(tile, home);
      }
      await frames(tester, 1200);
    default:
      fail('not asked in a new way: $ask');
  }
}

/// Something wrong to write for [task]: a form it knows, else its words in
/// another order.
String wrongFor(RuleTask task) => task.wrong.isNotEmpty
    ? task.wrong.first
    : task.answer
          .replaceAll(RegExp(r'[.!?]'), '')
          .split(' ')
          .reversed
          .join(' ');

/// Writes [task]'s answer (or a wrong one), or says it and says how it went,
/// whichever page shows it. (Something that isn't known to be wrong is asked for
/// again: then it is nonsense.) [compares]: what was said aloud is shown, and not
/// judged yet.
Future<void> answerTask(
  WidgetTester tester,
  RuleTask task, {
  bool wrong = false,
  Future<void> Function()? compares,
}) async {
  if (find.byType(WriteTaskView).evaluate().isNotEmpty) {
    await tester.enterText(
      find.byType(TextField).last,
      wrong ? wrongFor(task) : task.answer,
    );
    await tester.pump();
    await _reach(tester, find.text(WriteTaskView.check));
    if (wrong && task.wrong.isEmpty) {
      await frames(tester, 300);
      if (find.byType(TextField).evaluate().isNotEmpty) {
        await tester.enterText(find.byType(TextField).last, 'xyz');
        await tester.pump();
        await _reach(tester, find.text(WriteTaskView.check));
      }
    }
  } else {
    await _reach(tester, find.text(SayTaskView.show));
    await frames(tester, 1000);
    await compares?.call();
    await _reach(tester, find.text(wrong ? 'Noch nicht' : 'Richtig'));
  }
  await frames(tester, 700);
}

/// The word on a sort's paper, as a screen reader is given it.
String sortedNow(WidgetTester tester) {
  final view = find.ancestor(
    of: find.byKey(const ValueKey('column-0')).hitTestable(),
    matching: find.byType(SortStepView),
  );
  final step = tester.widget<SortStepView>(view).step;
  for (final s in tester.widgetList<Semantics>(
    find.descendant(of: view, matching: find.byType(Semantics)),
  )) {
    final said = s.properties.attributedLabel?.string;
    if (s.properties.liveRegion != true || said == null) continue;
    // (First how the one before it went.)
    final asks = said.replaceFirst(RegExp(r'^(Richtig|Noch nicht: .+)\. '), '');
    for (final item in step.items) {
      if (asks == item.de || asks == '${item.de}, ${item.en}') return item.de;
    }
  }
  fail('no word to sort');
}

/// Answers the step shown ([step]) as the learner would, every question of
/// it, all right (or, [wrong], its first one not); a step that asks nothing
/// is only looked at. The page stays where the step leaves it.
Future<void> answer(
  WidgetTester tester,
  TopicStep step, {
  bool wrong = false,
}) async {
  switch (step) {
    case WordsStep() || ExpressionsStep():
      break;
    case DialogueStep(:final lines):
      for (final (i, line) in lines.where((l) => l.asks).indexed) {
        final pick = line.choices![wrong && i == 0 ? 1 : 0].de;
        await until(tester, replyOf(pick));
        await _tap(tester, replyOf(pick));
        await frames(tester, wrong && i == 0 ? 1800 : 600);
      }
    case GapStep(:final options):
      await _tap(tester, cardOf(options[wrong ? 1 : 0]));
      await frames(tester, 700);
    case ArticleStep(:final article):
      await _tap(
        tester,
        cardOf(
          wrong
              ? const ['der', 'die', 'das'].firstWhere((a) => a != article)
              : article,
        ),
      );
      await frames(tester, 700);
    case BuildStep(:final tiles):
      for (final tile in wrong ? tiles.reversed : tiles) {
        await _tap(tester, cardOf(tile));
        await frames(tester, 300);
      }
      await _tap(tester, pruefen());
      await frames(tester, 900);
    case MatchStep(:final pairs):
      for (final (i, p) in pairs.indexed) {
        await _tap(tester, replyOf(p.de));
        await _tap(tester, replyOf(wrong && i == 0 ? pairs[1].en : p.en));
        await frames(tester, wrong && i == 0 ? 1800 : 900);
      }
    case ReadingStep(:final asked):
      for (final (i, q) in asked.indexed) {
        await frames(tester, 1500);
        await _reach(tester, replyOf(q.options[wrong && i == 0 ? 1 : 0]));
        await frames(tester, 400);
      }
      await frames(tester, 1200);
    case ChoiceStep(:final options):
      await _reach(tester, replyOf(options[wrong ? 1 : 0]));
      await frames(tester, 700);
    // (The listening steps, since 2026-12-17: only with their sound on the
    // phone, so only in the tests that give them one.)
    case ListenStep():
      await until(tester, find.text('Noch einmal'));
    case HearPickStep(:final options):
      await _reach(tester, replyOf(options[wrong ? 1 : 0]));
      await frames(tester, 700);
    case HearWordStep(:final options):
      await _reach(tester, replyOf(options[wrong ? 1 : 0].en));
      await frames(tester, 700);
    case HearBuildStep(:final tiles):
      for (final tile in wrong ? tiles.reversed : tiles) {
        await _tap(tester, cardOf(tile));
        await frames(tester, 300);
      }
      await _tap(tester, pruefen());
      await frames(tester, 900);
    // (Grammatik, since phase 4: only with its card on the phone. Its
    // exercises are a round drawn for the learner since 2026-12-21: what is
    // shown is what is answered.)
    case GrammarStep():
      await until(tester, find.text('Üben'));
      await _reach(tester, find.text('Üben'));
      await playRound(tester);
    // (The grammar cards' own kinds, 2026-12-21.)
    case SortStep(:final items, :final columns):
      for (var n = 0; n < items.length; n++) {
        await until(tester, find.byKey(const ValueKey('column-0')));
        final now = sortedNow(tester);
        final item = items.firstWhere((i) => i.de == now);
        final to = wrong && n == 0
            ? (item.column + 1) % columns.length
            : item.column;
        await _tap(tester, find.byKey(ValueKey('column-$to')));
        await frames(tester, wrong && n == 0 ? 2200 : 1500);
      }
    case EndingsStep(:final rows, :final offer):
      for (final (n, row) in rows.indexed) {
        final right = offer.indexOf(row.ending);
        final pick = wrong && n == 0 ? (right + 1) % offer.length : right;
        await _tap(tester, find.byKey(ValueKey('ending-$pick')));
        await frames(tester, wrong && n == 0 ? 1900 : 900);
      }
    case ChangeStep(:final tap, :final offered):
      final id = wrong ? offered.firstWhere((w) => w.id != tap).id : tap;
      await _tap(tester, find.byKey(ValueKey('change-$id')));
      await frames(tester, 900);
    // (Wohin oder wo?, 2026-12-23: a picture to pick, or a word.)
    case PlaceStep(:final answer, :final gap, :final picture):
      final pick = wrong ? answer.other : answer;
      await _tap(
        tester,
        picture
            ? find.byKey(ValueKey('place-${pick.name}'))
            : cardOf(gap.pillOf(pick)),
      );
      await frames(tester, 900);
    case ArgueStep(:final sides, :final points):
      String de(String id) => points.firstWhere((p) => p.id == id).de;
      if (wrong) await _reach(tester, replyOf(de(sides.last.points.first)));
      for (final id in sides.first.points) {
        await _reach(tester, replyOf(de(id)));
        await frames(tester, 200);
      }
      await frames(tester, 1400);
      for (final side in sides) {
        for (final id in [
          ...side.points.where((id) => id != side.conclusion),
          side.conclusion,
        ]) {
          await _reach(tester, replyOf(de(id)));
          await frames(tester, 250);
        }
        await frames(tester, 2600);
      }
  }
}

/// On from step [i], if the page hasn't gone on by itself (a right answer
/// does): its way on where the step offers one, else a swipe. No step has a
/// button for it (2026-12-27).
Future<void> onFrom(WidgetTester tester, int i) async {
  // A right answer goes on by itself a moment later.
  await frames(tester, 2000);
  if (pageOf(tester) != i) {
    await frames(tester, 600);
    return;
  }
  expect(
    find.byType(ContinueButton).hitTestable(),
    findsNothing,
    reason: 'step $i has the old button',
  );
  final go = wayOn();
  if (go.evaluate().isNotEmpty) {
    await tester.ensureVisible(go.first);
    await tester.pump();
    await tester.tap(go.first);
    await tester.pump();
    await frames(tester, 900);
    if (pageOf(tester) != i) return;
  }
  await swipe(tester);
  expect(pageOf(tester), i + 1, reason: 'on from step $i');
}

/// Step [i] of [detail], which is the one shown: answered, then on to the
/// next page.
Future<void> doStep(
  WidgetTester tester,
  TopicDetail detail,
  int i, {
  bool wrong = false,
}) async {
  expect(pageOf(tester), i, reason: 'step $i is the one shown');
  await answer(tester, detail.steps[i], wrong: wrong);
  await onFrom(tester, i);
}

bool onFertig(WidgetTester tester) =>
    find.byType(FinishView).hitTestable().evaluate().isNotEmpty;
