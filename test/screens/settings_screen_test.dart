import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/screens/settings_screen.dart';
import 'package:german_tutor_mobile/settings/learner_settings.dart';
import 'package:german_tutor_mobile/settings/settings_store.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/theme/theme_mode_scope.dart';
import 'package:german_tutor_mobile/tutors/tutor.dart';
import 'package:german_tutor_mobile/tutors/tutors.dart';
import 'package:german_tutor_mobile/widgets/answer_chip.dart';
import 'package:german_tutor_mobile/widgets/notebook/notebook_parts.dart';
import 'package:german_tutor_mobile/widgets/settings/settings_parts.dart';
import 'package:german_tutor_mobile/widgets/tutor_character.dart';
import 'package:german_tutor_mobile/widgets/tutor_presence.dart';

/// The backend's `/v1/me` as the settings see it: one learner, whose
/// `automatic` is resolved from their level as `Learner.automatic_preferences`
/// does; saves can fail, or wait, as a test asks.
class _Backend implements SettingsSource {
  _Backend({
    this.level = 'A1',
    Map<String, Object?>? preferences,
    List<String>? topics,
    this.dailyGoal,
    this.withAutomatic = true,
  }) : preferences = {...?preferences},
       topics = [...?topics];

  String level;
  final Map<String, Object?> preferences;
  List<String> topics;
  int? dailyGoal;

  /// An older backend says nothing about automatic.
  final bool withAutomatic;

  /// Saves fail (as a dropped connection would).
  bool failing = false;

  /// Reads fail.
  bool readFailing = false;

  /// Each answer waits for this, when set.
  Completer<void>? hold;

  int reads = 0;
  final patches = <Map<String, Object?>>[];

  Map<String, dynamic> get _json => {
    'level': level,
    'topics': topics,
    'daily_goal_minutes': dailyGoal,
    'preferences': {
      'speaking_pace': null,
      'explanations_in': null,
      'explanation_amount': null,
      'corrections': null,
      'address': null,
      ...preferences,
    },
    if (withAutomatic)
      'automatic': {
        'speaking_pace': switch (level) {
          'A0' || 'A1' => 'slow',
          'A2' || 'B1' => 'normal',
          _ => 'natural',
        },
        'explanations_in': 'en',
        'explanation_amount': switch (level) {
          'A0' || 'A1' || 'A2' => 'often',
          'B1' || 'B2' => 'when_stuck',
          _ => 'german_only',
        },
        'corrections': switch (level) {
          'A0' || 'A1' => 'light',
          'A2' || 'B1' => 'normal',
          _ => 'thorough',
        },
        'address': 'du',
      },
  };

  @override
  Future<LearnerSettings> readSettings() async {
    reads++;
    await hold?.future;
    if (readFailing) throw Exception('down');
    return LearnerSettings.fromJson(_json);
  }

  @override
  Future<LearnerSettings> saveSetting(Map<String, Object?> patch) async {
    patches.add(patch);
    await hold?.future;
    if (failing) throw Exception('down');
    if (patch['preferences'] case final Map<String, Object?> p) {
      preferences.addAll(p);
    }
    if (patch.containsKey('topics')) {
      topics = [...(patch['topics']! as List).cast<String>()];
    }
    if (patch.containsKey('daily_goal_minutes')) {
      dailyGoal = patch['daily_goal_minutes'] as int?;
    }
    return LearnerSettings.fromJson(_json);
  }
}

class _Page {
  _Page(this.presence, this.store, this.backend);

  final TutorPresence presence;
  final SettingsStore store;
  final _Backend backend;
  final closed = <int>[];
  final switched = <int>[];
  int signOuts = 0;
  Completer<void> signingOut = Completer<void>();
  bool switchOpens = true;
}

Future<_Page> _open(
  WidgetTester tester, {
  _Backend? backend,
  Size size = const Size(390, 844),
  double textScale = 1,
  Brightness brightness = Brightness.light,
  bool reduceMotion = false,
  TutorMood? handedOver = TutorMood.attentive,
  Tutor? tutor,
  bool switching = true,
  bool signOut = true,
}) async {
  tester.view.physicalSize = size * 3;
  tester.view.devicePixelRatio = 3;
  tester.view.padding = const FakeViewPadding(top: 47 * 3, bottom: 34 * 3);
  addTearDown(tester.view.reset);
  final source = backend ?? _Backend();
  final presence = TutorPresence(tutor: tutor ?? Tutors.nico)
    ..handedOverMood = handedOver;
  final store = SettingsStore(source, ownerId: 'mia');
  final page = _Page(presence, store, source);
  addTearDown(() {
    store.dispose();
    presence.dispose();
  });
  await tester.pumpWidget(
    ThemeModeScope(
      builder: (context, mode) => MaterialApp(
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        themeMode: mode,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(textScale),
            disableAnimations: reduceMotion,
          ),
          child: child!,
        ),
        home: SettingsScreen(
          presence: presence,
          store: store,
          onClose: () => page.closed.add(1),
          onSwitchTutor: switching
              ? () {
                  page.switched.add(1);
                  return page.switchOpens;
                }
              : null,
          onSignOut: signOut
              ? () {
                  page.signOuts++;
                  return page.signingOut.future;
                }
              : null,
        ),
      ),
    ),
  );
  if (brightness == Brightness.dark) {
    ThemeModeScope.choose(
      tester.element(find.byType(SettingsScreen)),
      Brightness.dark,
    );
    await tester.pump();
  }
  return page;
}

/// Through the entrance, the read and the carried mood.
Future<void> _settle(WidgetTester tester) async {
  for (var t = 0; t < 1400; t += 50) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

TutorCharacter _face(WidgetTester tester) =>
    tester.widget<TutorCharacter>(find.byType(TutorCharacter));

Finder _chip(String text) =>
    find.byWidgetPredicate((w) => w is AnswerChip && w.text == text);

/// The chip saying [text] in the group of [label] ("Sprechtempo").
Finder _chipIn(String label, String text) => find.descendant(
  of: find.byWidgetPredicate(
    (w) =>
        w is SettingGroup &&
        (w.label == label || (label == '' && w.label == null)),
  ),
  matching: _chip(text),
);

bool _picked(WidgetTester tester, Finder chip) =>
    tester.widget<AnswerChip>(chip).selected;

/// The settings' own list, scrolled until [finder] shows.
Future<void> _scrollTo(WidgetTester tester, Finder finder) async {
  final lists = find.byWidgetPredicate(
    (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
  );
  await tester.scrollUntilVisible(finder, 80, scrollable: lists.last);
  await tester.pump();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await _scrollTo(tester, finder);
  await tester.tap(finder);
  await tester.pump();
}

/// Every word on the page.
Iterable<String> _words(WidgetTester tester) => [
  for (final w in tester.widgetList<Text>(find.byType(Text)))
    w.data ?? w.textSpan?.toPlainText() ?? '',
  for (final w in tester.widgetList<RichText>(find.byType(RichText)))
    w.text.toPlainText(),
];

/// Every change the page makes, the chip to tap, and the patch it sends.
final _changes = <(String label, String chip, Map<String, Object?> patch)>[
  (
    'Sprechtempo',
    'Natürlich',
    {
      'preferences': {'speaking_pace': 'natural'},
    },
  ),
  (
    'Anrede',
    'Formell',
    {
      'preferences': {'address': 'sie'},
    },
  ),
  (
    'Sprache',
    'Español',
    {
      'preferences': {'explanations_in': 'es'},
    },
  ),
  (
    'Wie oft in dieser Sprache',
    'Nur Deutsch',
    {
      'preferences': {'explanation_amount': 'german_only'},
    },
  ),
  (
    'Korrekturen',
    'Gründlich',
    {
      'preferences': {'corrections': 'thorough'},
    },
  ),
  ('Pro Tag', '20 Min.', {'daily_goal_minutes': 20}),
  (
    '',
    'Musik',
    {
      'topics': ['music'],
    },
  ),
];

void main() {
  testWidgets('each preference offers "Automatisch" first, with what it means '
      'for this learner now', (tester) async {
    await _open(tester, backend: _Backend(level: 'B2'));
    await _settle(tester);
    for (final (label, auto) in const [
      ('Sprechtempo', 'Automatisch · natürlich'),
      ('Anrede', 'Automatisch · informell'),
      ('Sprache', 'Automatisch · Englisch'),
      ('Wie oft in dieser Sprache', 'Automatisch · bei Bedarf'),
      ('Korrekturen', 'Automatisch · gründlich'),
    ]) {
      final chips = tester
          .widgetList<AnswerChip>(
            find.descendant(
              of: find.byWidgetPredicate(
                (w) => w is SettingGroup && w.label == label,
              ),
              matching: find.byType(AnswerChip),
            ),
          )
          .toList();
      expect(chips.first.text, auto, reason: label);
      expect(chips.first.selected, isTrue, reason: label);
      expect(chips.skip(1).where((c) => c.selected), isEmpty, reason: label);
      expect(chips.every((c) => c.exclusive), isTrue, reason: label);
    }
    // The daily goal can't be automatic: it can be left open.
    expect(_picked(tester, _chipIn('Pro Tag', 'Kein festes Ziel')), isTrue);
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('A1: slow, often, gentle on automatic', (tester) async {
    await _open(tester);
    await _settle(tester);
    expect(_chip('Automatisch · langsam'), findsOneWidget);
    expect(_chip('Automatisch · oft'), findsOneWidget);
    await _scrollTo(tester, _chip('Automatisch · sanft'));
    expect(_chip('Automatisch · sanft'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('an older backend that doesn\'t say what automatic means: '
      'just "Automatisch"', (tester) async {
    await _open(tester, backend: _Backend(withAutomatic: false));
    await _settle(tester);
    expect(_chipIn('Sprechtempo', 'Automatisch'), findsOneWidget);
    expect(_chipIn('Sprache', 'Automatisch'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('what the learner chose shows picked', (tester) async {
    await _open(
      tester,
      backend: _Backend(
        level: 'B1',
        preferences: {
          'speaking_pace': 'slow',
          'address': 'sie',
          'explanations_in': 'tr',
          'explanation_amount': 'often',
          'corrections': 'light',
        },
        topics: ['music', 'gardening'],
        dailyGoal: 25,
      ),
    );
    await _settle(tester);
    expect(_picked(tester, _chipIn('Sprechtempo', 'Langsam')), isTrue);
    expect(_picked(tester, _chipIn('Anrede', 'Formell')), isTrue);
    expect(_picked(tester, _chipIn('Sprache', 'Türkçe')), isTrue);
    expect(
      _picked(tester, _chipIn('Wie oft in dieser Sprache', 'Oft')),
      isTrue,
    );
    expect(_picked(tester, _chipIn('Korrekturen', 'Sanft')), isTrue);
    expect(
      _picked(tester, _chipIn('Sprechtempo', 'Automatisch · normal')),
      isFalse,
    );
    // A goal off the steps, and a topic not offered, stay as they are.
    expect(_picked(tester, _chipIn('Pro Tag', '25 Min.')), isTrue);
    expect(_picked(tester, _chipIn('', 'Musik')), isTrue);
    expect(_picked(tester, _chipIn('', 'gardening')), isTrue);
    expect(_picked(tester, _chipIn('', 'Reisen')), isFalse);
    await tester.pump(const Duration(seconds: 4));
  });

  group('each change', () {
    for (final (label, chip, patch) in _changes) {
      testWidgets('saves at once: $chip', (tester) async {
        final page = await _open(tester);
        await _settle(tester);
        final hold = page.backend.hold = Completer<void>();
        await _tap(tester, _chipIn(label, chip));
        // Shown before the backend answers.
        expect(_picked(tester, _chipIn(label, chip)), isTrue);
        expect(page.backend.patches, [patch]);
        hold.complete();
        await page.store.settled;
        await tester.pump();
        expect(_picked(tester, _chipIn(label, chip)), isTrue);
        expect(find.text(SettingsUnsavedLine.text), findsNothing);
        await tester.pump(const Duration(seconds: 4));
      });

      testWidgets('goes back, with a quiet line, if it isn\'t saved: $chip', (
        tester,
      ) async {
        final page = await _open(tester);
        await _settle(tester);
        final before = _picked(tester, _chipIn(label, chip));
        page.backend
          ..failing = true
          ..hold = Completer<void>();
        await _tap(tester, _chipIn(label, chip));
        expect(_picked(tester, _chipIn(label, chip)), !before);
        page.backend.hold!.complete();
        await page.store.settled;
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(_picked(tester, _chipIn(label, chip)), before);
        // Pinned at the bottom, over the list, wherever it is scrolled (the
        // header beside the portrait stays where it is).
        expect(find.text(SettingsUnsavedLine.text), findsOneWidget);
        final screen = tester.view.physicalSize / tester.view.devicePixelRatio;
        final safeBottom =
            screen.height -
            tester.view.padding.bottom / tester.view.devicePixelRatio;
        expect(
          tester.getBottomLeft(find.text(SettingsUnsavedLine.text)).dy,
          inInclusiveRange(safeBottom - 60, safeBottom),
        );
        // A while later, it goes.
        await tester.pump(const Duration(seconds: 6));
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.text(SettingsUnsavedLine.text), findsNothing);
      });
    }

    testWidgets('"Automatisch" resets a preference to the tutor\'s choice', (
      tester,
    ) async {
      final page = await _open(
        tester,
        backend: _Backend(preferences: {'corrections': 'thorough'}),
      );
      await _settle(tester);
      await _tap(tester, _chipIn('Korrekturen', 'Automatisch · sanft'));
      await page.store.settled;
      await tester.pump();
      expect(page.backend.patches, [
        {
          'preferences': {'corrections': null},
        },
      ]);
      expect(_picked(tester, _chipIn('Korrekturen', 'Gründlich')), isFalse);
      expect(
        _picked(tester, _chipIn('Korrekturen', 'Automatisch · sanft')),
        isTrue,
      );
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets('topics: a tap adds one, another takes it away; one not '
        'offered stays until taken away', (tester) async {
      final page = await _open(
        tester,
        backend: _Backend(topics: ['gardening']),
      );
      await _settle(tester);
      await _tap(tester, _chipIn('', 'Reisen'));
      await _tap(tester, _chipIn('', 'Musik'));
      await _tap(tester, _chipIn('', 'Reisen'));
      await _tap(tester, _chipIn('', 'gardening'));
      await page.store.settled;
      await tester.pump();
      expect(page.backend.patches, [
        {
          'topics': ['gardening', 'travel'],
        },
        {
          'topics': ['gardening', 'travel', 'music'],
        },
        {
          'topics': ['gardening', 'music'],
        },
        {
          'topics': ['music'],
        },
      ]);
      expect(page.backend.topics, ['music']);
      expect(_chipIn('', 'gardening'), findsNothing);
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets('changes save one after another; one that fails goes back '
        'only if nothing newer was chosen for it', (tester) async {
      final page = await _open(tester);
      await _settle(tester);
      page.backend
        ..failing = true
        ..hold = Completer<void>();
      await _tap(tester, _chipIn('Sprechtempo', 'Normal'));
      await _tap(tester, _chipIn('Sprechtempo', 'Natürlich'));
      expect(_picked(tester, _chipIn('Sprechtempo', 'Natürlich')), isTrue);
      page.backend.hold!.complete();
      await page.store.settled;
      await tester.pump();
      // Both failed: back to what the backend has (automatic).
      expect(
        _picked(tester, _chipIn('Sprechtempo', 'Automatisch · langsam')),
        isTrue,
      );
      expect(page.backend.patches, hasLength(2));

      // The first fails, the second goes through: the second stays.
      page.backend.patches.clear();
      var calls = 0;
      final backend = page.backend;
      backend
        ..failing = false
        ..hold = null;
      final flaky = _Flaky(backend, failFirst: () => calls++ == 0);
      await tester.pump(const Duration(seconds: 7));
      final store = SettingsStore(flaky, ownerId: 'mia');
      addTearDown(store.dispose);
      await store.show();
      store
        ..change(Setting.pace, 'normal')
        ..change(Setting.pace, 'natural');
      await store.settled;
      expect(store.settings![Setting.pace], 'natural');
      expect(store.unsaved, isFalse);
      await tester.pump(const Duration(seconds: 7));
    });
  });

  group('the tutor', () {
    testWidgets('keeps the mood they came with for a second, eyes on the '
        'learner, then rests', (tester) async {
      final page = await _open(tester);
      await tester.pump();
      expect(_face(tester).mood, TutorMood.attentive);
      expect(_face(tester).calm, isTrue);
      expect(_face(tester).handingOver, isTrue);
      expect(page.presence.look.natural, isTrue);
      expect(page.presence.look.autoGlances, isFalse);
      await tester.pump(const Duration(milliseconds: 1100));
      expect(_face(tester).mood, TutorMood.neutral);
      expect(_face(tester).handingOver, isFalse);
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets('nods at a change, at most every 2.5 s, and looks at what '
        'was touched', (tester) async {
      final page = await _open(tester);
      await _settle(tester);
      final gestures = <TutorGesture>[];
      final sub = _face(tester).gestures!.listen(gestures.add);
      addTearDown(sub.cancel);
      await _tap(tester, _chipIn('Sprechtempo', 'Normal'));
      expect(gestures, [TutorGesture.nod]);
      // Under him: he looks down at it (up is positive).
      await tester.pump(const Duration(milliseconds: 200));
      expect(page.presence.look.target.dy, lessThan(0));
      await tester.pump(const Duration(milliseconds: 800));
      await _tap(tester, _chipIn('Sprechtempo', 'Langsam'));
      expect(gestures, [TutorGesture.nod]);
      await tester.pump(const Duration(milliseconds: 1800));
      await _tap(tester, _chipIn('Sprechtempo', 'Natürlich'));
      expect(gestures, [TutorGesture.nod, TutorGesture.nod]);
      // A tap on what's already picked changes nothing: no nod.
      await tester.pump(const Duration(seconds: 3));
      await _tap(tester, _chipIn('Sprechtempo', 'Natürlich'));
      expect(gestures, hasLength(2));
      expect(gestures.every((g) => g == TutorGesture.nod), isTrue);
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets('encouraging for 3 s when the daily goal goes up, not when it '
        'goes down', (tester) async {
      await _open(tester, backend: _Backend(dailyGoal: 10));
      await _settle(tester);
      await _tap(tester, _chipIn('Pro Tag', '15 Min.'));
      expect(_face(tester).mood, TutorMood.encouraging);
      await tester.pump(const Duration(milliseconds: 2900));
      expect(_face(tester).mood, TutorMood.encouraging);
      await tester.pump(const Duration(milliseconds: 200));
      expect(_face(tester).mood, TutorMood.neutral);
      await _tap(tester, _chipIn('Pro Tag', '5 Min.'));
      expect(_face(tester).mood, TutorMood.neutral);
      await _tap(tester, _chipIn('Pro Tag', 'Kein festes Ziel'));
      expect(_face(tester).mood, TutorMood.neutral);
      // From none, any goal is up.
      await _tap(tester, _chipIn('Pro Tag', '5 Min.'));
      expect(_face(tester).mood, TutorMood.encouraging);
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets('with reduce motion: no entrance, no gestures, no looks', (
      tester,
    ) async {
      final page = await _open(tester, reduceMotion: true);
      await tester.pump();
      final gestures = <TutorGesture>[];
      final sub = _face(tester).gestures!.listen(gestures.add);
      addTearDown(sub.cancel);
      final bar = find.ancestor(
        of: find.byTooltip('Zurück'),
        matching: find.byType(FadeTransition),
      );
      expect(tester.widget<FadeTransition>(bar.first).opacity.value, 1);
      await _settle(tester);
      await _tap(tester, _chipIn('Sprechtempo', 'Normal'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(gestures, isEmpty);
      expect(page.presence.look.target, Offset.zero);
      await tester.pump(const Duration(seconds: 4));
    });
  });

  group('the words', () {
    testWidgets('A1: an English help line under each German one', (
      tester,
    ) async {
      await _open(tester);
      await _settle(tester);
      expect(find.text(SettingsNote.textEn), findsOneWidget);
      // Beside the portrait: how the tutor teaches, in English too.
      expect(find.text(Tutors.nico.teachesEn), findsOneWidget);
      for (final (german, english) in const [
        ('Sprechen', 'Speaking'),
        ('Sprechtempo', 'Speaking pace'),
        ('Erklärungen', 'Explanations'),
        ('Ziele', 'Goals'),
        ('Themen', 'Topics to talk about'),
        ('Darstellung', 'Appearance'),
      ]) {
        await _scrollTo(tester, find.text(german));
        expect(find.text(english), findsOneWidget, reason: german);
      }
      // And under each choice.
      expect(_chip('Natürlich'), findsOneWidget);
      final natural = tester.widget<AnswerChip>(_chip('Natürlich'));
      expect(natural.hint, 'Natural');
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets('B1: German only', (tester) async {
      await _open(tester, backend: _Backend(level: 'B1'));
      await _settle(tester);
      expect(find.byType(HelpLine), findsNothing);
      expect(
        tester
            .widgetList<AnswerChip>(find.byType(AnswerChip))
            .map((c) => c.hint),
        everyElement(isNull),
      );
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets('never "du" or "Sie", nor their forms, on the page', (
      tester,
    ) async {
      await _open(tester);
      await _settle(tester);
      final address = RegExp(r'\b(du|dich|dir|dein\w*|Sie|Ihnen|Ihr\w*)\b');
      final list = find.byWidgetPredicate(
        (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
      );
      for (var i = 0; i < 12; i++) {
        for (final words in _words(tester)) {
          expect(address.hasMatch(words), isFalse, reason: words);
        }
        await tester.drag(list.last, const Offset(0, -200));
        await tester.pump();
      }
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets('languages are named in themselves, and read in their own '
        'voice', (tester) async {
      await _open(tester, backend: _Backend(level: 'B1'));
      await _settle(tester);
      final chip = tester.widget<AnswerChip>(_chipIn('Sprache', 'Español'));
      expect(chip.locale, const Locale('es'));
      final german = tester.widget<AnswerChip>(
        _chipIn('Sprache', 'Automatisch · Englisch'),
      );
      expect(german.locale, isNull);
      await tester.pump(const Duration(seconds: 4));
    });

    test('nothing in the settings is red, and no spinner', () {
      final files = [
        File('lib/screens/settings_screen.dart'),
        ...Directory('lib/widgets/settings').listSync().whereType<File>(),
      ];
      for (final file in files) {
        final text = file.readAsStringSync();
        for (final banned in [
          'colors.error',
          'colorScheme.error',
          'errorContainer',
          'Colors.red',
          'Colors.redAccent',
          'CircularProgressIndicator',
          'LinearProgressIndicator',
        ]) {
          expect(
            text.contains(banned),
            isFalse,
            reason: '${file.path}: $banned',
          );
        }
      }
    });
  });

  group('reading', () {
    testWidgets('a slow read shows quiet blocks, never a spinner; who teaches '
        'and the app part are there at once', (tester) async {
      final backend = _Backend()..hold = Completer<void>();
      await _open(tester, backend: backend);
      await tester.pump(const Duration(milliseconds: 800));
      expect(find.byType(NotebookPlaceholders), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.text('Nico'), findsOneWidget);
      await _scrollTo(tester, find.text(SettingsScreen.signOut));
      expect(find.text('Hell'), findsOneWidget);
      backend.hold!.complete();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(NotebookPlaceholders), findsNothing);
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets('a read that fails says so, quietly, and tries again', (
      tester,
    ) async {
      final backend = _Backend()..readFailing = true;
      await _open(tester, backend: backend);
      await _settle(tester);
      expect(find.text(SettingsReadError.text), findsOneWidget);
      // Signing out never waits for the backend.
      await _scrollTo(tester, find.text(SettingsScreen.signOut));
      backend.readFailing = false;
      await _tap(tester, find.text('Nochmal versuchen'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text(SettingsReadError.text), findsNothing);
      expect(backend.reads, 2);
      await _scrollTo(tester, find.text('Sprechtempo'));
      expect(find.text('Sprechtempo'), findsOneWidget);
      await tester.pump(const Duration(seconds: 4));
    });
  });

  group('the app part', () {
    testWidgets('"Hell" and "Dunkel" switch the theme', (tester) async {
      await _open(tester);
      await _settle(tester);
      BuildContext page() => tester.element(find.byType(TutorCharacter));
      expect(Theme.of(page()).brightness, Brightness.light);
      await _scrollTo(tester, _chipIn('Darstellung', 'Hell'));
      expect(_picked(tester, _chipIn('Darstellung', 'Hell')), isTrue);
      await _tap(tester, _chipIn('Darstellung', 'Dunkel'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(Theme.of(page()).brightness, Brightness.dark);
      expect(_picked(tester, _chipIn('Darstellung', 'Dunkel')), isTrue);
      await tester.pump(const Duration(seconds: 3));
      await _tap(tester, _chipIn('Darstellung', 'Hell'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(Theme.of(page()).brightness, Brightness.light);
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets('signing out shows here until it is done: the button says '
        'so, never a spinner, the rest dims, the tutor nods', (tester) async {
      final page = await _open(tester);
      await _settle(tester);
      final gestures = <TutorGesture>[];
      final sub = _face(tester).gestures!.listen(gestures.add);
      addTearDown(sub.cancel);
      double dimmed(Finder of) => tester
          .widget<AnimatedOpacity>(
            find.ancestor(of: of, matching: find.byType(AnimatedOpacity)).first,
          )
          .opacity;

      await _tap(tester, find.text(SettingsScreen.signOut));
      await tester.pump(const Duration(milliseconds: 400));
      expect(page.signOuts, 1);
      expect(find.text(SettingsScreen.signingOut), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(gestures, [TutorGesture.nod]);
      expect(dimmed(find.text('Hell')), lessThan(1));
      expect(dimmed(find.text('App')), lessThan(1));
      // Only its own button stays as it is.
      expect(
        find.ancestor(
          of: find.text(SettingsScreen.signingOut),
          matching: find.byType(Dimmed),
        ),
        findsNothing,
      );
      expect(
        tester
            .widget<IconButton>(
              find.widgetWithIcon(IconButton, Icons.arrow_back_rounded),
            )
            .onPressed,
        isNull,
      );
      // Taps do nothing meanwhile.
      await tester.tap(find.text(SettingsScreen.signingOut));
      await tester.tap(_chipIn('Darstellung', 'Dunkel'), warnIfMissed: false);
      await tester.pump(const Duration(milliseconds: 100));
      expect(page.signOuts, 1);
      expect(page.backend.patches, isEmpty);
      await tester.binding.handlePopRoute();
      await tester.pump(const Duration(milliseconds: 500));
      expect(page.closed, isEmpty);

      // Done, but the page still here: it comes back as it was.
      page.signingOut.complete();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text(SettingsScreen.signOut), findsOneWidget);
      expect(dimmed(find.text('Hell')), 1);
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets('without a way out or a choice of tutor, no such buttons', (
      tester,
    ) async {
      await _open(tester, switching: false, signOut: false);
      await _settle(tester);
      expect(find.text(SettingsScreen.switchTutor), findsNothing);
      await _scrollTo(tester, find.text('Hell'));
      expect(find.text(SettingsScreen.signOut), findsNothing);
      await tester.pump(const Duration(seconds: 4));
    });
  });

  group('leaving', () {
    testWidgets('back: the controls leave, then the page hands the tutor '
        'back, their blinks held, mood handed over', (tester) async {
      final page = await _open(tester, handedOver: null);
      await _settle(tester);
      await _tap(tester, _chipIn('Pro Tag', '10 Min.'));
      expect(_face(tester).mood, TutorMood.encouraging);
      await tester.tap(find.byTooltip('Zurück'));
      await tester.pump();
      expect(_face(tester).handingOver, isTrue);
      expect(page.closed, isEmpty);
      await tester.pump(const Duration(milliseconds: 400));
      expect(page.closed, [1]);
      expect(page.presence.handedOverMood, TutorMood.encouraging);
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets('Android\'s back closes the settings, not the app', (
      tester,
    ) async {
      final left = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          left.add(call.method);
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      final page = await _open(tester);
      await _settle(tester);
      await tester.binding.handlePopRoute();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(page.closed, [1]);
      expect(left, isNot(contains('SystemNavigator.pop')));
    });

    testWidgets('on iOS a swipe from the left edge goes back', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      try {
        final page = await _open(tester);
        await _settle(tester);
        await tester.dragFrom(const Offset(6, 600), const Offset(140, 0));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(page.closed, [1]);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('"Tutor wechseln": the page clears itself away, then the '
        'carousel; one that can\'t open leaves the page as it was', (
      tester,
    ) async {
      final page = await _open(tester)
        ..switchOpens = false;
      await _settle(tester);
      final portrait = tester.getRect(find.byType(TutorCharacter));
      await tester.tap(find.text(SettingsScreen.switchTutor));
      await tester.pump();
      expect(page.switched, isEmpty);
      expect(_face(tester).handingOver, isTrue);
      // The carousel has them big: they go back down to the stage first.
      for (var t = 0; t < 700; t += 16) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(page.switched, [1]);
      expect(
        tester.getRect(find.byType(TutorCharacter)).width,
        greaterThan(portrait.width * 1.5),
      );
      expect(page.presence.handedOverPlace, isNull);
      await tester.pump(const Duration(milliseconds: 800));
      // Back as it was: taking taps, the tutor at rest.
      expect(_face(tester).handingOver, isFalse);
      expect(page.presence.handedOverMood, isNull);
      await _tap(tester, _chipIn('Sprechtempo', 'Normal'));
      expect(page.backend.patches, hasLength(1));
      await tester.pump(const Duration(seconds: 4));
    });
  });

  group('fits', () {
    for (final size in const [Size(375, 667), Size(390, 844), Size(440, 956)]) {
      for (final textScale in const [1.0, 1.3, 2.0]) {
        for (final level in const ['A1', 'B1']) {
          testWidgets(
            '${size.width.round()}×${size.height.round()}, text ×$textScale, '
            '$level: all of it, down to signing out',
            (tester) async {
              await _open(
                tester,
                backend: _Backend(level: level),
                size: size,
                textScale: textScale,
              );
              await _settle(tester);
              expect(tester.takeException(), isNull);
              await _scrollTo(tester, find.text(SettingsScreen.signOut));
              expect(tester.takeException(), isNull);
              await tester.pump(const Duration(seconds: 4));
            },
          );
        }
      }
    }
  });

  for (final tutor in [Tutors.nico, Tutors.emma]) {
    for (final (name, brightness) in const [
      ('light', Brightness.light),
      ('dark', Brightness.dark),
    ]) {
      for (final (size, textScale) in const [('small', 1.0), ('large', 2.0)]) {
        testWidgets('golden: ${tutor.id}, $name, $size text', (tester) async {
          await _open(
            tester,
            tutor: tutor,
            brightness: brightness,
            textScale: textScale,
            handedOver: null,
          );
          await _settle(tester);
          await tester.pump(const Duration(seconds: 4));
          await expectLater(
            find.byType(SettingsScreen),
            matchesGoldenFile('goldens/settings_${tutor.id}_${name}_$size.png'),
          );
        });
      }
    }
  }
}

/// A source whose first save fails, then works.
class _Flaky implements SettingsSource {
  _Flaky(this._inner, {required this.failFirst});

  final _Backend _inner;
  final bool Function() failFirst;

  @override
  Future<LearnerSettings> readSettings() => _inner.readSettings();

  @override
  Future<LearnerSettings> saveSetting(Map<String, Object?> patch) {
    if (failFirst()) return Future.error(Exception('dropped'));
    return _inner.saveSetting(patch);
  }
}
