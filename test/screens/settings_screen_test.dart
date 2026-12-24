import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/data/api_client.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/licenses.dart';
import 'package:german_tutor_mobile/screens/settings_screen.dart';
import 'package:german_tutor_mobile/settings/learner_settings.dart';
import 'package:german_tutor_mobile/settings/settings_store.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/theme/theme_mode_scope.dart';
import 'package:german_tutor_mobile/tutors/tutor.dart';
import 'package:german_tutor_mobile/tutors/tutor_texts.dart';
import 'package:german_tutor_mobile/tutors/tutors.dart';
import 'package:german_tutor_mobile/widgets/answer_chip.dart';
import 'package:german_tutor_mobile/widgets/exam_date.dart';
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
  int deletions = 0;
  Completer<void> deleting = Completer<void>();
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
          onDeleteAccount: signOut
              ? () {
                  page.deletions++;
                  return page.deleting.future;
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

/// Every setting's row, by its name, top to bottom.
const _rows = [
  'Sprechtempo',
  'Anrede',
  'Muttersprache',
  'Sprache',
  'Wie oft in dieser Sprache',
  'Korrekturen',
  // (The level row, under Ziele, since the course: 2026-12-17.)
  'Stufe',
  'Prüfung',
  'Pro Tag',
  'Interessen',
  SettingsScreen.voiceLabel,
  'Darstellung',
];

/// The row of the setting called [label] ("Sprechtempo").
Finder _row(String label) =>
    find.byWidgetPredicate((w) => w is SettingRow && w.label == label);

SettingRow _rowOf(WidgetTester tester, String label) =>
    tester.widget<SettingRow>(_row(label));

/// What [label]'s row says it's set to.
String _value(WidgetTester tester, String label) => _rowOf(tester, label).value;

/// The choice saying [text] in [label]'s row, while it's open: one of its
/// options, or an interest's chip.
Finder _choice(String label, String text) => find.descendant(
  of: _row(label),
  matching: find.byWidgetPredicate(
    (w) =>
        (w is SettingOption && w.text == text) ||
        (w is AnswerChip && w.text == text),
  ),
);

bool _picked(WidgetTester tester, Finder choice) =>
    switch (tester.widget(choice)) {
      final SettingOption option => option.selected,
      final AnswerChip chip => chip.selected,
      final other => throw StateError('not a choice: $other'),
    };

/// The settings' own list.
Finder get _list => find
    .byWidgetPredicate(
      (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
    )
    .last;

/// The settings' own list, scrolled until [finder] shows.
Future<void> _scrollTo(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(finder, 80, scrollable: _list);
  await tester.pump();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await _scrollTo(tester, finder);
  await tester.tap(finder);
  await tester.pump();
}

/// Through a row's opening or closing, and the scroll that shows it.
Future<void> _rowSettles(WidgetTester tester) async {
  for (var t = 0; t < 900; t += 50) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

/// A tap on [label]'s row, where its name is.
Future<void> _tapRow(WidgetTester tester, String label) =>
    _tap(tester, find.descendant(of: _row(label), matching: find.text(label)));

/// [label]'s row opened, if it isn't, with its choices in.
Future<void> _openRow(WidgetTester tester, String label) async {
  // (Too far above, the list has let go of it: down again from the top.)
  if (_row(label).evaluate().isEmpty) {
    tester.state<ScrollableState>(_list).position.jumpTo(0);
    await tester.pump();
  }
  await _scrollTo(tester, _row(label));
  if (_rowOf(tester, label).open) return;
  await _tapRow(tester, label);
  await _rowSettles(tester);
}

/// [text] picked in [label]'s row, opening it first if it isn't open.
Future<void> _choose(WidgetTester tester, String label, String text) async {
  await _openRow(tester, label);
  await _tap(tester, _choice(label, text));
}

/// "Konto löschen" tapped, and its question in.
Future<void> _openDelete(WidgetTester tester) async {
  await _tap(tester, find.text(DeleteAccount.label));
  await _rowSettles(tester);
}

/// Every word on the page.
Iterable<String> _words(WidgetTester tester) => [
  for (final w in tester.widgetList<Text>(find.byType(Text)))
    w.data ?? w.textSpan?.toPlainText() ?? '',
  for (final w in tester.widgetList<RichText>(find.byType(RichText)))
    w.text.toPlainText(),
];

/// Every change the page makes: the row, the choice to tap, and the patch
/// it sends. Each row then says the choice.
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
  ('Muttersprache', 'Türkçe', {'native_language': 'tr'}),
  ('Prüfung', 'DTZ', {'exam': 'dtz', 'target_level': null}),
  ('Prüfung', 'Goethe B1', {'exam': 'goethe', 'target_level': 'B1'}),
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
    'Interessen',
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
      // The row says it, closed ...
      expect(_value(tester, label), auto, reason: label);
      // ... and open, it's the first choice, picked.
      await _openRow(tester, label);
      final options = tester
          .widgetList<SettingOption>(
            find.descendant(
              of: _row(label),
              matching: find.byType(SettingOption),
            ),
          )
          .toList();
      expect(options.first.text, auto, reason: label);
      expect(options.first.selected, isTrue, reason: label);
      expect(options.skip(1).where((o) => o.selected), isEmpty, reason: label);
    }
    // The daily goal can't be automatic: it can be left open.
    expect(_value(tester, 'Pro Tag'), SettingsScreen.noGoal);
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('A1: slow, often, gentle on automatic', (tester) async {
    await _open(tester);
    await _settle(tester);
    expect(_value(tester, 'Sprechtempo'), 'Automatisch · langsam');
    expect(_value(tester, 'Wie oft in dieser Sprache'), 'Automatisch · oft');
    expect(_value(tester, 'Korrekturen'), 'Automatisch · sanft');
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('an older backend that doesn\'t say what automatic means: '
      'just "Automatisch"', (tester) async {
    await _open(tester, backend: _Backend(withAutomatic: false));
    await _settle(tester);
    expect(_value(tester, 'Sprechtempo'), 'Automatisch');
    expect(_value(tester, 'Sprache'), 'Automatisch');
    await _openRow(tester, 'Sprechtempo');
    expect(_picked(tester, _choice('Sprechtempo', 'Automatisch')), isTrue);
    await tester.pump(const Duration(seconds: 4));
  });

  group('the rows', () {
    testWidgets('at rest, no choice is on the page: each row says what '
        'it\'s set to', (tester) async {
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
            'voice_consent': {'given': true, 'version': 3},
          },
          topics: ['music', 'gardening'],
          dailyGoal: 25,
        ),
      );
      await _settle(tester);
      expect(find.byType(SettingOption), findsNothing);
      expect(find.byType(AnswerChip), findsNothing);
      for (final (label, value) in const [
        ('Sprechtempo', 'Langsam'),
        ('Anrede', 'Formell'),
        ('Sprache', 'Türkçe'),
        ('Wie oft in dieser Sprache', 'Oft'),
        ('Korrekturen', 'Sanft'),
        ('Stufe', 'B1 · Alltag & Gespräche'),
        // A goal off the steps, and a topic not offered, as they are.
        ('Pro Tag', '25 Min.'),
        ('Interessen', 'Musik, gardening'),
        ('Stimme an OpenAI', 'Erlaubt'),
        ('Darstellung', 'Hell'),
      ]) {
        await _scrollTo(tester, _row(label));
        expect(_value(tester, label), value, reason: label);
        expect(_rowOf(tester, label).open, isFalse, reason: label);
      }
      expect(find.byType(SettingRow), findsNWidgets(_rows.length));
      expect(find.byType(SettingOption), findsNothing);
      // A language named in itself is read in its own voice.
      expect(_rowOf(tester, 'Sprache').valueLocale, const Locale('tr'));
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets('the voice to OpenAI: not asked yet, allowed, taken back; '
        'each choice says what it means', (tester) async {
      const row = SettingsScreen.voiceLabel;
      SettingOption option(String text) =>
          tester.widget<SettingOption>(_choice(row, text));
      final page = await _open(tester, backend: _Backend(level: 'B1'));
      await _settle(tester);
      await _openRow(tester, row);
      expect(_value(tester, row), SettingsScreen.voiceUnasked);
      expect(option(SettingsScreen.voiceAllowed).selected, isFalse);
      expect(option(SettingsScreen.voiceDenied).selected, isFalse);
      expect(option(SettingsScreen.voiceAllowed).hint, Tutors.nico.voiceGoesTo);
      // (A yes said here counts as the card's, so it names the age too.)
      expect(Tutors.nico.voiceGoesTo, contains('Ab 16 Jahren'));
      expect(Tutors.nico.voiceGoesToEn, contains('age 16'));
      expect(
        option(SettingsScreen.voiceDenied).hint,
        SettingsScreen.voiceDeniedMeans,
      );
      for (final (choice, given) in [
        (SettingsScreen.voiceAllowed, true),
        (SettingsScreen.voiceDenied, false),
      ]) {
        await _choose(tester, row, choice);
        await _settle(tester);
        expect(_value(tester, row), choice);
        expect(page.backend.patches.last, {
          'preferences': {
            'voice_consent': {'given': given, 'version': 3},
          },
        });
      }
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets('the voice to OpenAI, in English for a beginner', (
      tester,
    ) async {
      const row = SettingsScreen.voiceLabel;
      await _open(tester);
      await _settle(tester);
      await _openRow(tester, row);
      expect(_rowOf(tester, row).help, SettingsScreen.voiceEn);
      expect(_rowOf(tester, row).valueHelp, SettingsScreen.voiceUnaskedEn);
      final options = tester.widgetList<SettingOption>(
        find.descendant(of: _row(row), matching: find.byType(SettingOption)),
      );
      expect(options.map((o) => o.hint), [
        Tutors.nico.voiceGoesToEn,
        SettingsScreen.voiceDeniedMeansEn,
      ]);
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets('what the learner chose shows picked when its row opens', (
      tester,
    ) async {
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
      for (final (label, picked) in const [
        ('Sprechtempo', 'Langsam'),
        ('Anrede', 'Formell'),
        ('Sprache', 'Türkçe'),
        ('Wie oft in dieser Sprache', 'Oft'),
        ('Korrekturen', 'Sanft'),
        ('Pro Tag', '25 Min.'),
      ]) {
        await _openRow(tester, label);
        expect(_picked(tester, _choice(label, picked)), isTrue, reason: label);
        final others = tester
            .widgetList<SettingOption>(
              find.descendant(
                of: _row(label),
                matching: find.byType(SettingOption),
              ),
            )
            .where((o) => o.selected && o.text != picked);
        expect(others, isEmpty, reason: label);
      }
      await _openRow(tester, 'Interessen');
      expect(_picked(tester, _choice('Interessen', 'Musik')), isTrue);
      expect(_picked(tester, _choice('Interessen', 'gardening')), isTrue);
      expect(_picked(tester, _choice('Interessen', 'Reisen')), isFalse);
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets('one row is open at a time; a tap on its name closes it; '
        'screen readers hear it open and what it says', (tester) async {
      final semantics = tester.ensureSemantics();
      await _open(tester);
      await _settle(tester);
      final name = find.descendant(
        of: _row('Sprechtempo'),
        matching: find.text('Sprechtempo'),
      );
      expect(
        tester.getSemantics(name),
        isSemantics(
          label:
              'Sprechtempo: Automatisch · langsam, Speaking pace: '
              'Automatic · slow',
          isButton: true,
          hasExpandedState: true,
          isExpanded: false,
        ),
      );

      // Opened where it is: it fits under the portrait, so nothing scrolls.
      await tester.tap(name);
      await tester.pump();
      await _rowSettles(tester);
      expect(tester.state<ScrollableState>(_list).position.pixels, 0);
      expect(_rowOf(tester, 'Sprechtempo').open, isTrue);
      expect(find.byType(SettingOption), findsNWidgets(4));
      expect(
        tester.getSemantics(name),
        isSemantics(
          label: 'Sprechtempo, Speaking pace',
          isButton: true,
          hasExpandedState: true,
          isExpanded: true,
        ),
      );
      expect(
        tester.getSemantics(_choice('Sprechtempo', 'Langsam')),
        isSemantics(
          label: 'Langsam, Slow',
          isButton: true,
          isInMutuallyExclusiveGroup: true,
          isSelected: false,
        ),
      );

      // Another opens: the first closes.
      await _openRow(tester, 'Anrede');
      expect(_rowOf(tester, 'Anrede').open, isTrue);
      expect(_rowOf(tester, 'Sprechtempo').open, isFalse);
      expect(
        find.descendant(
          of: _row('Sprechtempo'),
          matching: find.byType(SettingOption),
        ),
        findsNothing,
      );
      expect(find.byType(SettingOption), findsNWidgets(3));

      // A tap on its name closes it, nothing picked.
      await _tapRow(tester, 'Anrede');
      await _rowSettles(tester);
      expect(_rowOf(tester, 'Anrede').open, isFalse);
      expect(find.byType(SettingOption), findsNothing);
      semantics.dispose();
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets('a pick shows at once, then its row closes and says it', (
      tester,
    ) async {
      final page = await _open(tester);
      await _settle(tester);
      await _choose(tester, 'Korrekturen', 'Gründlich');
      expect(_picked(tester, _choice('Korrekturen', 'Gründlich')), isTrue);
      expect(page.backend.patches, hasLength(1));
      // The check mark lands first.
      expect(_rowOf(tester, 'Korrekturen').open, isTrue);
      await tester.pump(const Duration(milliseconds: 320));
      expect(_rowOf(tester, 'Korrekturen').open, isFalse);
      await _rowSettles(tester);
      expect(find.byType(SettingOption), findsNothing);
      expect(_value(tester, 'Korrekturen'), 'Gründlich');

      // What's picked already closes it too, and saves nothing.
      await _choose(tester, 'Korrekturen', 'Gründlich');
      await tester.pump(const Duration(milliseconds: 320));
      expect(_rowOf(tester, 'Korrekturen').open, isFalse);
      expect(page.backend.patches, hasLength(1));
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets('interests: the row stays open through several picks, and '
        'says which; "Noch keine" without any', (tester) async {
      await _open(tester);
      await _settle(tester);
      expect(_value(tester, 'Interessen'), SettingsScreen.noInterests);
      expect(
        _rowOf(tester, 'Interessen').valueHelp,
        SettingsScreen.noInterestsEn,
      );
      await _openRow(tester, 'Interessen');
      await _tap(tester, _choice('Interessen', 'Musik'));
      await _tap(tester, _choice('Interessen', 'Reisen'));
      await tester.pump(const Duration(seconds: 1));
      expect(_rowOf(tester, 'Interessen').open, isTrue);
      expect(_value(tester, 'Interessen'), 'Musik, Reisen');
      expect(_rowOf(tester, 'Interessen').valueHelp, 'Music, Travel');
      // Closed by its name, it says them.
      await _tapRow(tester, 'Interessen');
      await _rowSettles(tester);
      expect(find.byType(AnswerChip), findsNothing);
      expect(
        find.descendant(
          of: _row('Interessen'),
          matching: find.text('Musik, Reisen'),
        ),
        findsOneWidget,
      );
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets('a row opened low on the screen scrolls its choices into '
        'view; one taller than the list brings its name to the top', (
      tester,
    ) async {
      await _open(tester, size: const Size(375, 667));
      await _settle(tester);
      final list = tester.getRect(_list);
      ScrollPosition position() =>
          tester.state<ScrollableState>(_list).position;
      // Not scrolled: the row shows, low on the screen.
      expect(position().pixels, 0);
      expect(tester.getRect(_row('Sprechtempo')).bottom, lessThan(list.bottom));
      await tester.tap(
        find.descendant(
          of: _row('Sprechtempo'),
          matching: find.text('Sprechtempo'),
        ),
      );
      await tester.pump();
      await _rowSettles(tester);
      // Opened, it scrolled just enough for its last choice, and a little
      // room under it.
      expect(position().pixels, greaterThan(0));
      expect(
        tester.getRect(_row('Sprechtempo')).bottom,
        moreOrLessEquals(list.bottom - 8, epsilon: 0.5),
      );
      expect(
        tester.getRect(_choice('Sprechtempo', 'Natürlich')).bottom,
        lessThan(list.bottom),
      );

      // Thirteen languages, more than the list holds: shown lower down,
      // and opened, the name goes to the top.
      await _scrollTo(tester, _row('Sprache'));
      await tester.timedDrag(
        _list,
        const Offset(0, 160),
        const Duration(milliseconds: 600),
      );
      await _rowSettles(tester);
      expect(tester.getRect(_row('Sprache')).top, greaterThan(list.top + 100));
      await tester.tap(
        find.descendant(of: _row('Sprache'), matching: find.text('Sprache')),
      );
      await tester.pump();
      await _rowSettles(tester);
      expect(tester.getRect(_row('Sprache')).height, greaterThan(list.height));
      expect(
        tester.getRect(_row('Sprache')).top,
        moreOrLessEquals(list.top + 8, epsilon: 0.5),
      );
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets('with reduce motion, rows open and close at once', (
      tester,
    ) async {
      await _open(tester, reduceMotion: true);
      await _settle(tester);
      final closed = tester.getSize(_row('Sprechtempo')).height;
      await _tapRow(tester, 'Sprechtempo');
      await tester.pump();
      final open = tester.getSize(_row('Sprechtempo')).height;
      expect(open, greaterThan(closed));
      expect(find.byType(SettingOption), findsNWidgets(4));
      await tester.pump(const Duration(seconds: 1));
      expect(tester.getSize(_row('Sprechtempo')).height, open);

      await _tap(tester, _choice('Sprechtempo', 'Normal'));
      // The check mark's beat, then shut at once.
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      expect(tester.getSize(_row('Sprechtempo')).height, closed);
      await tester.pump(const Duration(seconds: 4));
    });
  });

  group('each change', () {
    for (final (label, chip, patch) in _changes) {
      testWidgets('saves at once: $chip', (tester) async {
        final page = await _open(tester);
        await _settle(tester);
        final hold = page.backend.hold = Completer<void>();
        await _choose(tester, label, chip);
        // Shown before the backend answers.
        expect(_picked(tester, _choice(label, chip)), isTrue);
        expect(_value(tester, label), chip);
        expect(page.backend.patches, [patch]);
        hold.complete();
        await page.store.settled;
        await tester.pump();
        await _rowSettles(tester);
        expect(_value(tester, label), chip);
        expect(find.text(SettingsUnsavedLine.text), findsNothing);
        await tester.pump(const Duration(seconds: 4));
      });

      testWidgets('goes back, with a quiet line, if it isn\'t saved: $chip', (
        tester,
      ) async {
        final page = await _open(tester);
        await _settle(tester);
        final before = _value(tester, label);
        page.backend
          ..failing = true
          ..hold = Completer<void>();
        await _choose(tester, label, chip);
        expect(_value(tester, label), chip);
        page.backend.hold!.complete();
        await page.store.settled;
        await tester.pump();
        await _rowSettles(tester);
        expect(_value(tester, label), before);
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
      expect(_value(tester, 'Korrekturen'), 'Gründlich');
      await _choose(tester, 'Korrekturen', 'Automatisch · sanft');
      await page.store.settled;
      await tester.pump();
      expect(page.backend.patches, [
        {
          'preferences': {'corrections': null},
        },
      ]);
      expect(_picked(tester, _choice('Korrekturen', 'Gründlich')), isFalse);
      expect(
        _picked(tester, _choice('Korrekturen', 'Automatisch · sanft')),
        isTrue,
      );
      await _rowSettles(tester);
      expect(_value(tester, 'Korrekturen'), 'Automatisch · sanft');
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets('the exam\'s day: its row comes with an exam, the day from '
        'the calendar, and both go with "Keine Prüfung"', (tester) async {
      final page = await _open(tester);
      await _settle(tester);
      final patches = page.backend.patches;
      expect(_row('Prüfungstermin'), findsNothing);
      await _choose(tester, 'Prüfung', 'DTZ');
      await _rowSettles(tester);
      await _scrollTo(tester, _row('Prüfungstermin'));
      expect(_value(tester, 'Prüfungstermin'), 'Weiß noch nicht');
      await _choose(tester, 'Prüfungstermin', 'Datum wählen');
      await _rowSettles(tester);
      await tester.tap(find.byTooltip('Nächster Monat'));
      await _rowSettles(tester);
      await tester.tap(find.text('1'));
      await tester.pump();
      await tester.tap(find.text('OK'));
      await _rowSettles(tester);
      final today = DateTime.now();
      final day = DateTime(today.year, today.month + 1);
      expect(_value(tester, 'Prüfungstermin'), ExamDate.label(day));
      expect(patches.last, {'target_date': TargetExam.wireDay(day)});
      await _choose(tester, 'Prüfung', 'Keine Prüfung');
      await _rowSettles(tester);
      expect(_row('Prüfungstermin'), findsNothing);
      expect(patches.sublist(patches.length - 2), [
        {'exam': null, 'target_level': null},
        {'target_date': null},
      ]);
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets('topics: a tap adds one, another takes it away; one not '
        'offered stays until taken away', (tester) async {
      final page = await _open(
        tester,
        backend: _Backend(topics: ['gardening']),
      );
      await _settle(tester);
      await _openRow(tester, 'Interessen');
      await _tap(tester, _choice('Interessen', 'Reisen'));
      await _tap(tester, _choice('Interessen', 'Musik'));
      await _tap(tester, _choice('Interessen', 'Reisen'));
      await _tap(tester, _choice('Interessen', 'gardening'));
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
      expect(_choice('Interessen', 'gardening'), findsNothing);
      expect(_value(tester, 'Interessen'), 'Musik');
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets('changes save one after another; one that fails goes back '
        'only if nothing newer was chosen for it', (tester) async {
      final page = await _open(tester);
      await _settle(tester);
      page.backend
        ..failing = true
        ..hold = Completer<void>();
      await _choose(tester, 'Sprechtempo', 'Normal');
      await _choose(tester, 'Sprechtempo', 'Natürlich');
      expect(_picked(tester, _choice('Sprechtempo', 'Natürlich')), isTrue);
      page.backend.hold!.complete();
      await page.store.settled;
      await tester.pump();
      await _rowSettles(tester);
      // Both failed: back to what the backend has (automatic).
      expect(_value(tester, 'Sprechtempo'), 'Automatisch · langsam');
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
      // Opening a row changes nothing: no nod. Opened where it is, not
      // scrolled, its choices are under him.
      await tester.tap(
        find.descendant(
          of: _row('Sprechtempo'),
          matching: find.text('Sprechtempo'),
        ),
      );
      await tester.pump();
      await _rowSettles(tester);
      expect(gestures, isEmpty);
      await tester.tap(_choice('Sprechtempo', 'Normal'));
      await tester.pump();
      expect(gestures, [TutorGesture.nod]);
      // Under him: he looks down at it (up is positive).
      await tester.pump(const Duration(milliseconds: 200));
      expect(page.presence.look.target.dy, lessThan(0));
      // About 1.6 s after the nod: none.
      await tester.pump(const Duration(milliseconds: 500));
      await _choose(tester, 'Sprechtempo', 'Langsam');
      expect(gestures, [TutorGesture.nod]);
      await tester.pump(const Duration(milliseconds: 1800));
      await _choose(tester, 'Sprechtempo', 'Natürlich');
      expect(gestures, [TutorGesture.nod, TutorGesture.nod]);
      // A tap on what's already picked changes nothing: no nod.
      await tester.pump(const Duration(seconds: 3));
      await _choose(tester, 'Sprechtempo', 'Natürlich');
      expect(gestures, hasLength(2));
      expect(gestures.every((g) => g == TutorGesture.nod), isTrue);
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets('encouraging for 3 s when the daily goal goes up, not when it '
        'goes down', (tester) async {
      await _open(tester, backend: _Backend(dailyGoal: 10));
      await _settle(tester);
      await _choose(tester, 'Pro Tag', '15 Min.');
      expect(_face(tester).mood, TutorMood.encouraging);
      await tester.pump(const Duration(milliseconds: 2900));
      expect(_face(tester).mood, TutorMood.encouraging);
      await tester.pump(const Duration(milliseconds: 200));
      expect(_face(tester).mood, TutorMood.neutral);
      await _choose(tester, 'Pro Tag', '5 Min.');
      expect(_face(tester).mood, TutorMood.neutral);
      await _choose(tester, 'Pro Tag', 'Kein festes Ziel');
      expect(_face(tester).mood, TutorMood.neutral);
      // From none, any goal is up.
      await _choose(tester, 'Pro Tag', '5 Min.');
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
      await _choose(tester, 'Sprechtempo', 'Normal');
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
        ('Interessen', 'Interests'),
        ('Darstellung', 'Appearance'),
      ]) {
        await _scrollTo(tester, find.text(german));
        expect(find.text(english), findsOneWidget, reason: german);
      }
      // Under what each row says ...
      expect(_rowOf(tester, 'Darstellung').valueHelp, 'Light');
      await _scrollTo(tester, _row('Sprechtempo'));
      expect(_rowOf(tester, 'Sprechtempo').valueHelp, 'Automatic · slow');
      // ... and under each choice, at any text size.
      await _openRow(tester, 'Sprechtempo');
      final natural = tester.widget<SettingOption>(
        _choice('Sprechtempo', 'Natürlich'),
      );
      expect(natural.hint, 'Natural');
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets('A1, text set large: English under choices, none in the '
        'topics\' chips (as onboarding\'s answers)', (tester) async {
      await _open(tester, textScale: 1.3);
      await _settle(tester);
      await _openRow(tester, 'Anrede');
      expect(
        tester.widget<SettingOption>(_choice('Anrede', 'Formell')).hint,
        'Formal',
      );
      await _openRow(tester, 'Interessen');
      expect(
        tester.widget<AnswerChip>(_choice('Interessen', 'Musik')).hint,
        isNull,
      );
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets('B1: German only', (tester) async {
      await _open(tester, backend: _Backend(level: 'B1'));
      await _settle(tester);
      expect(find.byType(HelpLine), findsNothing);
      for (final label in _rows) {
        await _scrollTo(tester, _row(label));
        final row = _rowOf(tester, label);
        expect(row.help, isNull, reason: label);
        expect(row.valueHelp, isNull, reason: label);
      }
      await _openRow(tester, 'Sprache');
      expect(
        tester
            .widgetList<SettingOption>(find.byType(SettingOption))
            .map((o) => o.hint),
        everyElement(isNull),
      );
      await _openRow(tester, 'Interessen');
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
      void check() {
        for (final words in _words(tester)) {
          expect(address.hasMatch(words), isFalse, reason: words);
        }
      }

      for (var i = 0; i < 12; i++) {
        check();
        await tester.drag(_list, const Offset(0, -200));
        await tester.pump();
      }
      // And every row's choices.
      for (final label in _rows) {
        await _openRow(tester, label);
        check();
      }
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets('languages are named in themselves, and read in their own '
        'voice', (tester) async {
      await _open(tester, backend: _Backend(level: 'B1'));
      await _settle(tester);
      await _openRow(tester, 'Sprache');
      final chip = tester.widget<SettingOption>(_choice('Sprache', 'Español'));
      expect(chip.locale, const Locale('es'));
      final german = tester.widget<SettingOption>(
        _choice('Sprache', 'Automatisch · Englisch'),
      );
      expect(german.locale, isNull);
      // Picked, the row says it in its own voice too.
      await _tap(tester, _choice('Sprache', 'Español'));
      await _rowSettles(tester);
      expect(_value(tester, 'Sprache'), 'Español');
      expect(_rowOf(tester, 'Sprache').valueLocale, const Locale('es'));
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
      expect(_value(tester, 'Darstellung'), 'Hell');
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
      await _scrollTo(tester, _row('Darstellung'));
      expect(_value(tester, 'Darstellung'), 'Hell');
      await _openRow(tester, 'Darstellung');
      expect(_picked(tester, _choice('Darstellung', 'Hell')), isTrue);
      await _tap(tester, _choice('Darstellung', 'Dunkel'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(Theme.of(page()).brightness, Brightness.dark);
      await _rowSettles(tester);
      expect(_rowOf(tester, 'Darstellung').open, isFalse);
      expect(_value(tester, 'Darstellung'), 'Dunkel');
      await tester.pump(const Duration(seconds: 3));
      await _choose(tester, 'Darstellung', 'Hell');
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
      expect(dimmed(find.text('Darstellung')), lessThan(1));
      expect(dimmed(find.text('App')), lessThan(1));
      // Only its own button stays as it is.
      expect(
        tester
            .widgetList<Dimmed>(
              find.ancestor(
                of: find.text(SettingsScreen.signingOut),
                matching: find.byType(Dimmed),
              ),
            )
            .where((d) => d.dim),
        isEmpty,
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
      await tester.tap(find.text('Darstellung'), warnIfMissed: false);
      await tester.pump(const Duration(milliseconds: 100));
      expect(page.signOuts, 1);
      expect(_rowOf(tester, 'Darstellung').open, isFalse);
      expect(page.backend.patches, isEmpty);
      await tester.binding.handlePopRoute();
      await tester.pump(const Duration(milliseconds: 500));
      expect(page.closed, isEmpty);

      // Done, but the page still here: it comes back as it was.
      page.signingOut.complete();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text(SettingsScreen.signOut), findsOneWidget);
      expect(dimmed(find.text('Darstellung')), 1);
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets('without a way out or a choice of tutor, no such buttons', (
      tester,
    ) async {
      await _open(tester, switching: false, signOut: false);
      await _settle(tester);
      expect(find.text(SettingsScreen.switchTutor), findsNothing);
      await _scrollTo(tester, find.text('Darstellung'));
      expect(find.text(SettingsScreen.signOut), findsNothing);
      expect(find.text(DeleteAccount.label), findsNothing);
      await tester.pump(const Duration(seconds: 4));
    });
  });

  group('deleting the account', () {
    testWidgets('a tap only opens the question, in its place, with what goes; '
        '"Abbrechen" closes it', (tester) async {
      final page = await _open(tester);
      await _settle(tester);
      expect(find.text(DeleteAccount.goes).hitTestable(), findsNothing);
      await _openDelete(tester);
      expect(page.deletions, 0);
      for (final words in const [
        DeleteAccount.goes,
        DeleteAccount.goesEn,
        DeleteAccount.delete,
        DeleteAccount.deleteEn,
        DeleteAccount.keep,
        DeleteAccount.keepEn,
      ]) {
        expect(find.text(words).hitTestable(), findsOneWidget, reason: words);
      }
      await tester.tap(find.text(DeleteAccount.keep));
      await _rowSettles(tester);
      expect(find.text(DeleteAccount.goes).hitTestable(), findsNothing);
      expect(page.deletions, 0);
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets('its English shows at every level: it cannot be undone', (
      tester,
    ) async {
      await _open(tester, backend: _Backend(level: 'B2'));
      await _settle(tester);
      await _openDelete(tester);
      expect(find.text(DeleteAccount.goesEn).hitTestable(), findsOneWidget);
      expect(find.text(DeleteAccount.labelEn), findsNothing);
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets('"Endgültig löschen": it says so until it is done, the rest '
        'dims and takes no taps, and nobody nods', (tester) async {
      final page = await _open(tester);
      await _settle(tester);
      final gestures = <TutorGesture>[];
      final sub = _face(tester).gestures!.listen(gestures.add);
      addTearDown(sub.cancel);
      await _openDelete(tester);
      // Two quick taps, before the page has drawn the first.
      await tester.tap(find.text(DeleteAccount.delete));
      await tester.tap(find.text(DeleteAccount.delete));
      await tester.pump(const Duration(milliseconds: 400));
      expect(page.deletions, 1);
      expect(find.text(DeleteAccount.deleting), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(gestures, isEmpty);
      bool dimmed(Finder of) => tester
          .widgetList<Dimmed>(
            find.ancestor(of: of, matching: find.byType(Dimmed)),
          )
          .any((d) => d.dim);
      expect(dimmed(find.text(SettingsScreen.signOut)), isTrue);
      expect(dimmed(find.text('Darstellung')), isTrue);
      expect(dimmed(find.text(DeleteAccount.deleting)), isFalse);
      // Nothing else happens meanwhile: not twice, not out, not back.
      for (final other in [
        find.text(DeleteAccount.deleting),
        find.text(DeleteAccount.keep),
        find.text(DeleteAccount.label),
        find.text(SettingsScreen.signOut),
        find.byTooltip('Zurück'),
      ]) {
        await tester.tap(other, warnIfMissed: false);
        await tester.pump(const Duration(milliseconds: 50));
      }
      await tester.binding.handlePopRoute();
      await tester.pump(const Duration(milliseconds: 500));
      expect((page.deletions, page.signOuts), (1, 0));
      expect(page.closed, isEmpty);
      expect(find.text(DeleteAccount.deleting).hitTestable(), findsOneWidget);
      page.deleting.complete();
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets('if it did not work, a quiet line says so there, and it can '
        'be tried again', (tester) async {
      final page = await _open(tester);
      await _settle(tester);
      await _openDelete(tester);
      await tester.tap(find.text(DeleteAccount.delete));
      await tester.pump(const Duration(milliseconds: 100));
      page.deleting.completeError(const ApiException(ApiFailure.offline));
      await _rowSettles(tester);
      expect(find.text(DeleteAccount.failedText).hitTestable(), findsOneWidget);
      expect(
        find.text(DeleteAccount.failedTextEn).hitTestable(),
        findsOneWidget,
      );
      expect(find.text(DeleteAccount.deleting), findsNothing);
      page.deleting = Completer<void>();
      await tester.tap(find.text(DeleteAccount.delete));
      await _rowSettles(tester);
      expect(page.deletions, 2);
      expect(find.text(DeleteAccount.failedText).hitTestable(), findsNothing);
      // Failed once more, closed, and opened again: a fresh question.
      page.deleting.completeError(const ApiException(ApiFailure.server));
      await _rowSettles(tester);
      await tester.tap(find.text(DeleteAccount.keep));
      await _rowSettles(tester);
      await _openDelete(tester);
      expect(find.text(DeleteAccount.failedText).hitTestable(), findsNothing);
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets('a row that is open closes for it, and it for a row', (
      tester,
    ) async {
      await _open(tester);
      await _settle(tester);
      await _openRow(tester, 'Darstellung');
      await _openDelete(tester);
      expect(_rowOf(tester, 'Darstellung').open, isFalse);
      await _openRow(tester, 'Darstellung');
      expect(find.text(DeleteAccount.goes).hitTestable(), findsNothing);
      await tester.pump(const Duration(seconds: 4));
    });
  });

  group('leaving', () {
    testWidgets('back: the controls leave, then the page hands the tutor '
        'back, their blinks held, mood handed over', (tester) async {
      final page = await _open(tester, handedOver: null);
      await _settle(tester);
      await _choose(tester, 'Pro Tag', '10 Min.');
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
      await _choose(tester, 'Sprechtempo', 'Normal');
      expect(page.backend.patches, hasLength(1));
      await tester.pump(const Duration(seconds: 4));
    });
  });

  testWidgets('"Lizenzen" opens Flutter\'s licence page, with those of the '
      'drawings', (tester) async {
    LicenseRegistry.reset();
    addTearDown(LicenseRegistry.reset);
    addLicenses();
    final handle = tester.ensureSemantics();
    await _open(tester, backend: _Backend(level: 'A1'));
    await _settle(tester);
    await _scrollTo(tester, find.text(SettingsScreen.licenses));
    expect(find.text(SettingsScreen.licensesEn), findsOneWidget);
    expect(
      tester.getSemantics(find.bySemanticsLabel('Lizenzen, Licences')),
      isSemantics(isButton: true, hasTapAction: true),
    );
    handle.dispose();
    await tester.tap(find.text(SettingsScreen.licenses));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(LicensePage), findsOneWidget);
    expect(find.text('Sprechi'), findsWidgets);
    expect(find.text('Lucide'), findsOneWidget);
    await tester.tap(find.text('Feather'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.textContaining('The MIT License (MIT)'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('without help "Lizenzen" has no English', (tester) async {
    await _open(tester, backend: _Backend(level: 'B1'));
    await _settle(tester);
    await _scrollTo(tester, find.text(SettingsScreen.licenses));
    expect(find.text(SettingsScreen.licensesEn), findsNothing);
    await tester.pump(const Duration(seconds: 4));
  });

  group('fits', () {
    for (final size in const [Size(375, 667), Size(390, 844), Size(440, 956)]) {
      for (final textScale in const [1.0, 1.3, 2.0]) {
        for (final level in const ['A1', 'B1']) {
          testWidgets(
            '${size.width.round()}×${size.height.round()}, text ×$textScale, '
            '$level: all of it, down to signing out, and the longest row '
            'open',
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
              await _openDelete(tester);
              expect(tester.takeException(), isNull);
              await _scrollTo(tester, find.text(DeleteAccount.keep));
              await tester.tap(find.text(DeleteAccount.keep));
              await _rowSettles(tester);
              expect(find.text(DeleteAccount.goes).hitTestable(), findsNothing);
              // Thirteen languages, each with its English for A1.
              await _openRow(tester, 'Sprache');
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

  // A row open: its choices in its place. Sprechtempo opened where it is,
  // not scrolled; Sprache, at large text, from the top of the list.
  for (final (tutor, name, brightness, size, textScale, row) in [
    (Tutors.nico, 'light', Brightness.light, 'small', 1.0, 'Sprechtempo'),
    (Tutors.emma, 'dark', Brightness.dark, 'large', 2.0, 'Sprache'),
  ]) {
    testWidgets('golden: ${tutor.id}, $name, $size text, $row open', (
      tester,
    ) async {
      await _open(
        tester,
        tutor: tutor,
        brightness: brightness,
        textScale: textScale,
        handedOver: null,
      );
      await _settle(tester);
      if (textScale == 1.0) {
        await tester.tap(
          find.descendant(of: _row(row), matching: find.text(row)),
        );
        await tester.pump();
        await _rowSettles(tester);
      } else {
        await _openRow(tester, row);
      }
      await tester.pump(const Duration(seconds: 4));
      await expectLater(
        find.byType(SettingsScreen),
        matchesGoldenFile(
          'goldens/settings_${tutor.id}_${name}_${size}_open.png',
        ),
      );
    });
  }

  // The question before an account goes, at the end of the list.
  for (final (tutor, name, brightness, size, textScale, level) in [
    (Tutors.nico, 'light', Brightness.light, 'small', 1.0, 'A1'),
    (Tutors.emma, 'dark', Brightness.dark, 'small', 1.0, 'B1'),
    (Tutors.emma, 'light', Brightness.light, 'large', 2.0, 'A1'),
  ]) {
    testWidgets('golden: ${tutor.id}, $name, $size text, deleting asked', (
      tester,
    ) async {
      await _open(
        tester,
        backend: _Backend(level: level),
        tutor: tutor,
        brightness: brightness,
        textScale: textScale,
        handedOver: null,
      );
      await _settle(tester);
      await _openDelete(tester);
      await tester.pump(const Duration(seconds: 4));
      await expectLater(
        find.byType(SettingsScreen),
        matchesGoldenFile(
          'goldens/settings_${tutor.id}_${name}_${size}_delete.png',
        ),
      );
    });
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
