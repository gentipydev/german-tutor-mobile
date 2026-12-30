import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/course/course_place.dart';
import 'package:german_tutor_mobile/notebook/demo_notebook.dart';
import 'package:german_tutor_mobile/notebook/notebook_api.dart';
import 'package:german_tutor_mobile/notebook/notebook_models.dart';
import 'package:german_tutor_mobile/notebook/notebook_store.dart';
import 'package:german_tutor_mobile/review/review_cards.dart';
import 'package:german_tutor_mobile/review/review_session.dart';
import 'package:german_tutor_mobile/screens/notebook_screen.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/widgets/notebook/notebook_parts.dart';
import 'package:german_tutor_mobile/widgets/tutor_character.dart';
import 'package:german_tutor_mobile/widgets/tutor_placement.dart';
import 'package:german_tutor_mobile/widgets/tutor_presence.dart';

import '../../course/fake_course_state.dart';
import '../../grammar/fake_grammar.dart';
import '../../review/review_engine_test.dart' show pattern;

/// A fixed evening, so that days and pictures never move.
final today = DateTime(2026, 12, 9, 18, 30);

/// The demo with a fixed clock; it fails on request, and may answer late.
class FixedNotebook implements NotebookSource {
  FixedNotebook({
    String level = 'B1',
    int? reviewPolls = 0,
    Duration delay = Duration.zero,
  }) : demo = DemoNotebook(
         level: level,
         reviewPolls: reviewPolls,
         delay: delay,
         clock: () => today,
       );

  final DemoNotebook demo;
  ApiException? failing;

  Future<T> ask<T>(Future<T> Function() answer) async {
    if (failing case final e?) throw e;
    return answer();
  }

  @override
  Future<NotebookOverview> overview() => ask(demo.overview);
  @override
  Future<WordPage> words({String? before}) =>
      ask(() => demo.words(before: before));
  @override
  Future<Practice> practice() => ask(demo.practice);
  @override
  Future<ConversationPage> conversations({String? before}) =>
      ask(() => demo.conversations(before: before));
  @override
  Future<ConversationDetail> conversation(String id) =>
      ask(() => demo.conversation(id));
  @override
  void close() {}
}

/// The notebook on a phone, and what it has done.
class OpenBook {
  OpenBook(this.presence, this.store, this.closed);

  final TutorPresence presence;
  final NotebookStore store;

  /// How often it has closed itself.
  final List<int> closed;
}

Future<OpenBook> openBook(
  WidgetTester tester, {
  NotebookSource? source,
  Size size = const Size(390, 844),
  double textScale = 1,
  ThemeData? theme,
  bool reduceMotion = false,
  TutorMood? handedOver = TutorMood.attentive,
  TutorPlace? handedOverPlace = TutorPlace.portrait,
  String? talk,
  NotebookCourse? course,
  DateTime? now,
  void Function(TutorPresence presence)? before,
}) async {
  tester.view.physicalSize = size * 3;
  tester.view.devicePixelRatio = 3;
  tester.view.padding = size.height < 700
      ? const FakeViewPadding(top: 20 * 3)
      : const FakeViewPadding(top: 47 * 3, bottom: 34 * 3);
  addTearDown(tester.view.reset);
  final presence = TutorPresence()
    ..handedOverMood = handedOver
    ..handedOverPlace = handedOverPlace;
  before?.call(presence);
  final store = NotebookStore(source ?? FixedNotebook(), ownerId: 'mia');
  final closed = <int>[];
  addTearDown(() {
    store.dispose();
    presence.dispose();
  });
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: theme ?? AppTheme.light,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
          disableAnimations: reduceMotion,
        ),
        child: child!,
      ),
      home: NotebookScreen(
        presence: presence,
        store: store,
        onClose: () => closed.add(1),
        talk: talk,
        course: course,
        now: now ?? today,
      ),
    ),
  );
  return OpenBook(presence, store, closed);
}

/// [time] in frames, so that everything that waits for one goes on.
Future<void> run(WidgetTester tester, [int ms = 1200]) async {
  for (var t = 0; t < ms; t += 50) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

/// The course in Üben; what is opened goes into [log]. [cards]: today's review
/// has some.
NotebookCourse aCourse(List<String> log, {bool cards = true}) => NotebookCourse(
  grammar: fixtureGrammar(),
  learner: FakeCourseState(),
  review: () => ReviewPlan(
    [
      if (cards)
        ReviewTurn(
          reviewItems(
            units: const [],
            patterns: [
              pattern('case.accusative', 'Akkusativ', [('a', 'b')]),
            ],
          ).single,
          ReviewKind.choose,
        ),
    ],
    due: 1,
    fresh: 0,
  ),
  openReview: (_) => log.add('review'),
  openGrammar: (_, key) => log.add('grammar $key'),
);

/// From the first page through its row [title], and [ms] of the way.
Future<void> into(WidgetTester tester, String title, {int ms = 1200}) async {
  await tester.tap(
    await reach(
      tester,
      find.descendant(
        of: find.byType(NotebookCard),
        matching: find.text(title),
      ),
    ),
  );
  await tester.pump();
  await run(tester, ms);
}

/// The ×, and the way back.
Future<void> cross(WidgetTester tester) async {
  await tester.tap(find.byIcon(Icons.close_rounded));
  await tester.pump();
  await run(tester);
}

/// How far the page on top is scrolled.
ScrollPosition scrollOf(WidgetTester tester) => tester
    .state<ScrollableState>(
      find
          .descendant(
            of: find.byType(CustomScrollView).last,
            matching: find.byType(Scrollable),
          )
          .first,
    )
    .position;

/// The page on top, scrolled until [what] is built and in sight.
Future<Finder> reach(
  WidgetTester tester,
  Finder what, {
  double by = 120,
}) async {
  for (var i = 0; i < 200 && what.evaluate().isEmpty; i++) {
    final page = scrollOf(tester);
    page.jumpTo((page.pixels + by).clamp(0, page.maxScrollExtent));
    await run(tester, 100);
  }
  if (what.hitTestable().evaluate().isEmpty) {
    await Scrollable.ensureVisible(what.evaluate().last, alignment: 0.5);
    await tester.pump();
  }
  return what.last;
}
