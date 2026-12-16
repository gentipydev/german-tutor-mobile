import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/data/topic_repository.dart';
import 'package:german_tutor_mobile/screens/topics_screen.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';
import 'package:german_tutor_mobile/topics/topic_store.dart';
import 'package:german_tutor_mobile/widgets/continue_button.dart';
import 'package:german_tutor_mobile/widgets/topics/dialogue_view.dart';
import 'package:german_tutor_mobile/widgets/topics/word_cards.dart';

import 'fake_topics.dart';
import 'topic_harness.dart';

/// The topics as the phone keeps them (the local database in front of the
/// backend): what's kept at once, and a refresh behind it whenever
/// [refresh] is called, as the database's answers arrive. Every detail it
/// gives is a new object, as the store's `_fromCache` then puts in place.
class _KeptTopics extends FakeTopics implements TopicCache {
  final _changes = StreamController<void>.broadcast();

  @override
  Future<void> warm() async {}

  @override
  TopicList? get keptList =>
      TopicList.fromJson(listJson(help: help, progress: progress));

  @override
  TopicDetail? keptDetail(String id) =>
      TopicDetail.fromJson(detailJson(id, help: help));

  @override
  Stream<void> get changes => _changes.stream;

  void refresh() => _changes.add(null);

  @override
  void close() {
    super.close();
    unawaited(_changes.close());
  }
}

/// How far each word of [step] on the page has come in: its rise's
/// opacity (0 → 1 once per entrance).
Map<String, double> _risen(WidgetTester tester, WordsStep step) => {
  for (final w in step.words)
    if (find.text(w.de).evaluate().isNotEmpty)
      w.de: tester
          .widget<FadeTransition>(
            find
                .ancestor(
                  of: find.text(w.de).first,
                  matching: find.byType(FadeTransition),
                )
                .first,
          )
          .opacity
          .value,
};

/// Watches the words step frame by frame for [ms]: it is built once (one
/// `State` all along) and every word only ever rises, never again from
/// below. [each] runs before every frame (a refresh behind the page).
Future<void> _watchWords(
  WidgetTester tester,
  WordsStep step, {
  required int ms,
  void Function(int ms)? each,
  Map<String, double>? highest,
  List<State>? states,
}) async {
  final top = highest ?? <String, double>{};
  final seen = states ?? <State>[];
  for (var t = 0; t < ms; t += 16) {
    each?.call(t);
    await tester.pump(const Duration(milliseconds: 16));
    final view = find.byType(WordsStepView);
    if (view.evaluate().isEmpty) continue;
    final state = tester.state(view);
    if (seen.isEmpty) seen.add(state);
    expect(
      identical(state, seen.first),
      isTrue,
      reason: 'the words step was built again at $t ms',
    );
    for (final MapEntry(:key, :value) in _risen(tester, step).entries) {
      final before = top[key] ?? 0;
      expect(
        value,
        greaterThanOrEqualTo(before - 1e-9),
        reason: '"$key" rose again at $t ms ($before → $value)',
      );
      top[key] = math.max(before, value);
    }
  }
}

Future<TopicStore> _page(WidgetTester tester, FakeTopics source) async {
  final store = TopicStore(source, ownerId: 'mia');
  addTearDown(store.dispose);
  await show(
    tester,
    TopicsScreen(store: store, onClose: () {}, random: math.Random(1)),
  );
  return store;
}

void main() {
  testWidgets('opening a topic, its words rise once, whatever refreshes '
      'behind it', (tester) async {
    final source = _KeptTopics();
    final store = await _page(tester, source);
    await frames(tester, 2000);
    final step = store.detailOf('baecker')!.steps.first as WordsStep;
    await tester.tap(find.text('Beim Bäcker'));
    final highest = <String, double>{};
    // Through the card's growth and well after it, the phone's copy
    // answering again and again behind the page.
    await _watchWords(
      tester,
      step,
      ms: 2600,
      highest: highest,
      each: (t) {
        if (t % 160 == 0) source.refresh();
      },
    );
    expect(highest.keys, unorderedEquals([for (final w in step.words) w.de]));
    expect(highest.values, everyElement(closeTo(1, 1e-9)));
  });

  testWidgets('steps that come late: the words rise once, when they come', (
    tester,
  ) async {
    final source = FakeTopics(delay: const Duration(milliseconds: 400));
    await _page(tester, source);
    // The list is in, the topic's steps are still on their way.
    await frames(tester, 550);
    final step =
        detailOf('baecker').steps.first as WordsStep; // the same content
    await tester.tap(find.text('Beim Bäcker'));
    final highest = <String, double>{};
    await _watchWords(tester, step, ms: 3000, highest: highest);
    expect(highest.values, everyElement(closeTo(1, 1e-9)));
    expect(highest, hasLength(step.words.length));
    // The rest of the topics, read behind the page, answer at once now.
    source.delay = Duration.zero;
    await frames(tester, 1000);
  });

  testWidgets('closing, the training shrinks as it was left: it never starts '
      'over at its words', (tester) async {
    await _page(tester, FakeTopics());
    await frames(tester, 2000);
    await tester.tap(find.text('Beim Bäcker'));
    await frames(tester, 2000);
    // On to the dialogue, then "×".
    await tester.tap(find.byType(ContinueButton));
    await frames(tester, 1200);
    expect(find.byType(DialogueStepView), findsOneWidget);
    final dialogue = tester.state(find.byType(DialogueStepView));
    await tester.tap(find.byIcon(Icons.close_rounded));
    for (var t = 0; t < 900; t += 16) {
      await tester.pump(const Duration(milliseconds: 16));
      expect(
        find.byType(WordsStepView),
        findsNothing,
        reason: 'the training started over at $t ms of its shrinking',
      );
      final view = find.byType(DialogueStepView);
      if (view.evaluate().isEmpty) continue;
      expect(
        identical(tester.state(view), dialogue),
        isTrue,
        reason: 'the training was built again at $t ms of its shrinking',
      );
    }
    expect(find.byType(DialogueStepView), findsNothing);
  });
}
