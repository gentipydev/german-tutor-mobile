import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/learner/voice_consent.dart';
import 'package:german_tutor_mobile/level/level_card.dart';
import 'package:german_tutor_mobile/live/call_request.dart';
import 'package:german_tutor_mobile/screens/live_tutor_screen.dart';
import 'package:german_tutor_mobile/screens/settings_screen.dart';
import 'package:german_tutor_mobile/screens/topics_screen.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';
import 'package:german_tutor_mobile/widgets/hub/hub_button.dart';
import 'package:german_tutor_mobile/widgets/hub/today_card.dart';
import 'package:german_tutor_mobile/widgets/notebook/notebook_parts.dart';
import 'package:german_tutor_mobile/widgets/settings/settings_parts.dart';

import '../data/fake_backend.dart';
import '../places/gate_harness.dart';

const _path = '/v1/me/level-offer';
final _card = find.byType(LevelCard);
Finder _on(String text) =>
    find.descendant(of: _card, matching: find.text(text));

/// A suggested level through the whole app: from the backend to the card, and
/// from the answer to every page that goes by the level.
void main() {
  FakeBackend suggests(String kind, String level, String to) => FakeBackend()
    ..features = {'level'}
    ..levelOffer = FakeBackend.levelOfferJson(kind, level, to);

  Future<GateApp> open(
    WidgetTester tester,
    FakeBackend backend, {
    required String level,
    List<String> env = const [],
  }) async {
    final app = await openApp(
      tester,
      places: const [],
      level: level,
      backend: backend,
      env: env,
    );
    // (The course opens the page with its menu.)
    if (app.menuOpen) {
      expect(_card, findsNothing);
      await tester.tap(find.byTooltip(HubButton.closeLabel));
      await app.frames(3400);
    }
    return app;
  }

  Future<void> leave(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 3));
  }

  LiveTutorScreen page(WidgetTester tester) =>
      tester.widget(find.byType(LiveTutorScreen));

  /// The bodies of the profile's changes, as they went to the backend.
  List<Map<String, dynamic>> saved(FakeBackend backend) => [
    for (final request in backend.requests)
      if (request.method == 'PATCH')
        if (jsonDecode(request.body) as Map<String, dynamic> case final body
            when !body.containsKey('timezone'))
          body,
  ];
  Object? levelOf(FakeBackend backend) => backend.me['mia']!['level'];

  testWidgets('A2 tried out: at once in the whole app, and saved with the '
      'answer in one change', (tester) async {
    final backend = suggests('up', 'A1', 'A2');
    final app = await open(tester, backend, level: 'A1');
    expect(
      backend.requests
          .firstWhere((r) => r.url.path == '/v1/bootstrap')
          .url
          .queryParameters['can'],
      contains('level'),
    );
    expect(_on('Wie wäre es mit A2?'), findsOneWidget);
    expect(page(tester).help, isTrue);
    final name = backend.levelOffer!['name'];
    await tester.tap(_on('A2 ausprobieren'));
    await tester.pump();
    expect(_card, findsNothing);
    expect(page(tester).help, isFalse);
    await app.settle();
    expect(saved(backend), [
      {
        'level': 'A2',
        'level_source': 'tutor',
        'preferences': {
          'level_offer': {'offer': name, 'taken': true},
        },
      },
    ]);
    expect(levelOf(backend), 'A2');
    // The menu and Themen are A2's.
    await app.fromMenu('Themen');
    await app.frames(1500);
    expect(
      tester.widget<TopicsScreen>(find.byType(TopicsScreen)).level,
      CefrLevel.a2,
    );
    expect(find.text('Beim Arzt'), findsWidgets);
    expect(find.text('Beim Bäcker'), findsNothing);
    await leave(tester);
  });

  testWidgets('up out of the course, and down into it: Heute goes and comes '
      'with the answer', (tester) async {
    for (final (kind, from, to, yes, before, after) in [
      ('up', 'A2', 'B1', 'B1 ausprobieren', true, false),
      ('down', 'B1', 'A2', 'Zu A2 wechseln', false, true),
      ('back', 'B1', 'A2', 'Zurück zu A2', false, true),
    ]) {
      final backend = suggests(kind, from, to);
      final app = await open(tester, backend, level: from);
      expect(page(tester).today != null, before);
      // The line of the course is the first one.
      expect(
        _on(
          before
              ? 'Den Kurs gibt es bisher nur bis A2. „Heute“, „Grammatik“ und '
                    'der Stufen-Check fallen weg.'
              : 'Dazu kommt der Kurs mit „Heute“ und „Grammatik“.',
        ),
        findsOneWidget,
      );
      await tester.tap(_on(yes));
      await app.settle();
      expect(levelOf(backend), to);
      expect(page(tester).today != null, after);
      expect(app.menuOpen, isFalse, reason: 'nothing opens by itself');
      await app.openMenu();
      expect(find.byType(TodayCard), after ? findsOneWidget : findsNothing);
      await leave(tester);
    }
  });

  testWidgets('a no changes nothing, and is not asked again', (tester) async {
    final backend = suggests('up', 'B1', 'B2');
    final app = await open(tester, backend, level: 'B1');
    final name = backend.levelOffer!['name'];
    await tester.tap(_on('Bei B1 bleiben'));
    await app.settle();
    expect(saved(backend), [
      {
        'preferences': {
          'level_offer': {'offer': name, 'taken': false},
        },
      },
    ]);
    expect(levelOf(backend), 'B1');
    await leave(tester);
    await open(tester, backend, level: 'B1');
    await app.frames(6000);
    expect(_card, findsNothing);
    await leave(tester);
  });

  testWidgets('without an answer it comes again at the next start, once each', (
    tester,
  ) async {
    final backend = suggests('up', 'B1', 'B2');
    for (var start = 0; start < 2; start++) {
      final app = await open(tester, backend, level: 'B1');
      expect(_card, findsOneWidget);
      // To the settings and back: not a second time.
      await app.fromMenu('Einstellungen');
      await app.frames(1500);
      expect(find.byType(SettingsScreen), findsOneWidget);
      await tester.binding.handlePopRoute();
      await app.frames(1500);
      await tester.tap(find.byTooltip(HubButton.closeLabel));
      await app.frames(4000);
      expect(_card, findsNothing);
      await leave(tester);
    }
    expect(saved(backend), isEmpty);
  });

  testWidgets('without a network the yes counts at once, and goes later', (
    tester,
  ) async {
    final backend = suggests('up', 'A1', 'A2');
    final app = await open(tester, backend, level: 'A1');
    backend.reachable = false;
    await tester.tap(_on('A2 ausprobieren'));
    await app.settle();
    expect(page(tester).help, isFalse);
    expect(levelOf(backend), 'A1');
    backend.reachable = true;
    unawaited(app.data.flush(timeout: const Duration(seconds: 2)));
    await app.settle();
    expect(levelOf(backend), 'A2');
    expect(page(tester).help, isFalse);
    expect(backend.writes, ['PATCH /v1/me']);
    await leave(tester);
  });

  testWidgets('another phone has changed the level: its word counts, and the '
      'answer goes without one', (tester) async {
    final backend = suggests('up', 'A1', 'A2');
    final app = await open(tester, backend, level: 'A1');
    backend.me['mia'] = {...backend.me['mia']!, 'level': 'B2'};
    backend.levelOffer = null;
    await tester.tap(_on('A2 ausprobieren'));
    await app.settle();
    expect(levelOf(backend), 'B2');
    expect(page(tester).today, isNull, reason: 'B2 has no course');
    await leave(tester);

    // And if this phone hears of it before the tap.
    final again = suggests('up', 'A1', 'A2');
    final second = await open(tester, again, level: 'A1');
    expect(_card, findsOneWidget);
    again.me['mia'] = {...again.me['mia']!, 'level': 'B2'};
    again.levelOffer = null;
    await second.refresh();
    expect(_card, findsNothing);
    expect(saved(again), isEmpty);
    await leave(tester);
  });

  testWidgets(
    'up it stays quiet for who has passed the Stufen-Check, down not',
    (tester) async {
      for (final (kind, to) in [('up', 'A2'), ('down', 'A0')]) {
        final backend = suggests(kind, 'A1', to)
          ..courseCards['mia'] = {
            'check:a1': {
              'key': 'check:a1',
              'state': {'passed': true},
              'edited_at': '2026-12-16T12:00:00Z',
            },
          };
        final app = await open(tester, backend, level: 'A1');
        await app.settle();
        await app.frames(3000);
        expect(_card, kind == 'up' ? findsNothing : findsOneWidget);
        await leave(tester);
      }
    },
  );

  testWidgets('up it also stays quiet while the phone can\'t say how the '
      'Stufen-Check stands', (tester) async {
    for (final (kind, to) in [('up', 'A2'), ('down', 'A0')]) {
      for (final missing in ['/v1/content/topics', '/v1/me/course']) {
        final backend = suggests(kind, 'A1', to)..broken.add(missing);
        final app = await open(tester, backend, level: 'A1');
        await app.frames(3000);
        expect(
          _card,
          kind == 'up' ? findsNothing : findsOneWidget,
          reason: '$kind without $missing',
        );
        await leave(tester);
      }
    }
  });

  testWidgets('each learner of a phone is asked their own, once', (
    tester,
  ) async {
    final backend = suggests('up', 'B1', 'B2');
    final app = await open(tester, backend, level: 'B1');
    expect(_on('Wie wäre es mit B2?'), findsOneWidget);
    backend.profile('ben', level: 'B2')['preferences'] = {
      'voice_consent': VoiceConsent.said(given: true),
    };
    backend.levelOffer = FakeBackend.levelOfferJson('down', 'B2', 'B1');
    await app.handOver('ben');
    await app.frames(3000);
    expect(_on('Erst noch einmal B1?'), findsOneWidget);
    expect(saved(backend), isEmpty);
    await leave(tester);
  });

  testWidgets('after a conversation the backend is asked again, on the next '
      'visit', (tester) async {
    final backend = FakeBackend()..features = {'level'};
    final app = await open(tester, backend, level: 'B1');
    expect(_card, findsNothing);
    expect(backend.calls, isNot(contains('GET $_path')));
    page(tester).onCallEnded!();
    await app.settle();
    // Its review came to something meanwhile.
    backend.levelOffer = FakeBackend.levelOfferJson('up', 'B1', 'B2');
    await app.fromMenu('Einstellungen');
    await app.frames(1500);
    await tester.binding.handlePopRoute();
    await app.settle();
    expect(backend.calls, contains('GET $_path'));
    expect(app.menuOpen, isTrue);
    expect(_card, findsNothing);
    await tester.tap(find.byTooltip(HubButton.closeLabel));
    await app.frames(4000);
    expect(_on('Wie wäre es mit B2?'), findsOneWidget);
    await leave(tester);
  });

  testWidgets('a call the tutor was asked for takes its place', (tester) async {
    final backend = suggests('up', 'B1', 'B2');
    final app = await open(tester, backend, level: 'B1');
    expect(_card, findsOneWidget);
    app.alerts.tapped.add(null);
    await app.frames(300);
    expect(_card, findsNothing);
    await app.frames(2500);
    expect(app.calls, [null]);
    await app.frames(6000);
    expect(_card, findsNothing);
    expect(saved(backend), isEmpty);
    await leave(tester);
  });

  testWidgets('it waits while a conversation is asked for on another page', (
    tester,
  ) async {
    final backend = suggests('up', 'B1', 'B2');
    final app = await openApp(
      tester,
      places: const [],
      level: 'B1',
      backend: backend,
    );
    app.alerts.tapped.add(null);
    await app.frames(9000);
    expect(app.calls, <CallRequest?>[null]);
    expect(_card, findsNothing);
    await leave(tester);
  });

  group('without the feature', () {
    testWidgets('switched off: nothing is shown, and nothing asked', (
      tester,
    ) async {
      final backend = suggests('up', 'B1', 'B2')..features = {'chat'};
      final app = await open(tester, backend, level: 'B1');
      page(tester).onCallEnded!();
      await app.fromMenu('Einstellungen');
      await app.frames(1500);
      await tester.binding.handlePopRoute();
      await app.settle();
      await tester.tap(find.byTooltip(HubButton.closeLabel));
      await app.frames(6000);
      expect(_card, findsNothing);
      expect(backend.calls, isNot(contains('GET $_path')));
      await leave(tester);
    });

    testWidgets('switched off while it waits: it goes', (tester) async {
      final backend = suggests('up', 'B1', 'B2');
      final app = await open(tester, backend, level: 'B1');
      expect(_card, findsOneWidget);
      backend.features = {};
      await app.refresh();
      expect(_card, findsNothing);
      await leave(tester);
    });

    testWidgets('an older backend gets none of the new fields', (tester) async {
      // (openApp fills in the features of a backend that says none.)
      final backend = _Older();
      final app = await open(tester, backend, level: 'B1');
      page(tester).onCallEnded!();
      await app.settle();
      expect(_card, findsNothing);
      expect(backend.calls, isNot(contains('GET $_path')));
      await _pickLevel(tester, app, 'B2');
      expect(saved(backend), [
        {'level': 'B2'},
      ]);
      expect(levelOf(backend), 'B2');
      await leave(tester);
    });
  });

  testWidgets('one of my own choice (LEVEL_OFFER), whatever the backend has', (
    tester,
  ) async {
    final backend = _Older();
    final app = await open(
      tester,
      backend,
      level: 'A1',
      env: ['LEVEL_OFFER=up B1'],
    );
    expect(_on('Wie wäre es mit B1?'), findsOneWidget);
    await tester.tap(_on('B1 ausprobieren'));
    await app.settle();
    expect(saved(backend), [
      {'level': 'B1'},
    ]);
    expect(page(tester).today, isNull);
    await leave(tester);
  });

  testWidgets('what was begun is still there after another level and back', (
    tester,
  ) async {
    final backend = FakeBackend()
      ..features = {'level'}
      ..progress['mia'] = {
        'baecker': {
          'best_correct': 12,
          'best_total': 16,
          'last_correct': 12,
          'last_total': 16,
          'times_done': 1,
          'first_done_at': '2026-12-16T12:00:00Z',
          'last_done_at': '2026-12-16T12:00:00Z',
        },
      }
      ..kept['mia'] = {
        'baecker': {'das Brot'},
      }
      ..stations['mia'] = {
        'supermarkt': {'words': '2026-12-16T12:00:00Z'},
      };
    final app = await open(tester, backend, level: 'A1');

    Future<Map<String, (int?, int)>> themen() async {
      await app.fromMenu('Themen');
      await app.settle();
      final shown = tester
          .widget<TopicsScreen>(find.byType(TopicsScreen))
          .store
          .list!
          .topics;
      final begun = {
        for (final Topic topic in shown)
          if (topic.progress != null || topic.done.isNotEmpty)
            topic.id: (topic.progress?.bestCorrect, topic.done.length),
      };
      await tester.binding.handlePopRoute();
      await app.frames(1500);
      return begun;
    }

    final before = await themen();
    expect(before.keys, containsAll(['baecker', 'supermarkt']));
    await _pickLevel(tester, app, 'A2');
    await _pickLevel(tester, app, 'B1');
    await _pickLevel(tester, app, 'A1');
    expect(await themen(), before);
    expect(levelOf(backend), 'A1');
    expect(backend.kept['mia']!['baecker'], {'das Brot'});
    await leave(tester);
  });
}

/// A backend from before the first of the features: it says none, and refuses
/// what it doesn't know.
class _Older extends FakeBackend {
  @override
  Set<String>? get features => null;

  @override
  set features(Set<String>? _) {}
}

/// Another level by hand: the settings' two taps, and back in the menu.
Future<void> _pickLevel(WidgetTester tester, GateApp app, String code) async {
  await app.fromMenu('Einstellungen');
  await app.frames(1500);
  final row = find.byWidgetPredicate(
    (w) => w is SettingRow && w.label == SettingsScreen.levelLabel,
  );
  await tester.ensureVisible(row);
  await app.frames(300);
  await tester.tap(
    find.descendant(of: row, matching: find.text(SettingsScreen.levelLabel)),
  );
  await app.frames(900);
  final option = find.byWidgetPredicate(
    (w) => w is LevelOption && w.level.code == code,
  );
  await tester.ensureVisible(option);
  await app.frames(300);
  await tester.tap(option);
  await app.frames(900);
  final yes = find.ancestor(
    of: find.descendant(
      of: option,
      matching: find.widgetWithText(GermanText, 'Zu $code wechseln'),
    ),
    matching: find.byType(TextButton),
  );
  await tester.ensureVisible(yes);
  await app.frames(300);
  await tester.tap(yes);
  await app.settle();
  await tester.binding.handlePopRoute();
  await app.frames(1500);
}
