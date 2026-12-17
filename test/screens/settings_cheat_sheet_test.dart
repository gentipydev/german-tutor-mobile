import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/cheatsheet/cheat_sheet_prefs.dart';
import 'package:german_tutor_mobile/cheatsheet/level_cheat_sheet.dart';
import 'package:german_tutor_mobile/course/speech_model.dart';
import 'package:german_tutor_mobile/screens/settings_screen.dart';
import 'package:german_tutor_mobile/settings/learner_settings.dart';
import 'package:german_tutor_mobile/settings/settings_store.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/theme/theme_mode_scope.dart';
import 'package:german_tutor_mobile/tutors/tutor.dart';
import 'package:german_tutor_mobile/tutors/tutors.dart';
import 'package:german_tutor_mobile/widgets/settings/settings_parts.dart';
import 'package:german_tutor_mobile/widgets/tutor_presence.dart';

import 'cheat_sheet_harness.dart';

/// `/v1/me` at one level, nothing chosen.
class _Me implements SettingsSource {
  _Me(this.level);

  final String level;

  @override
  Future<LearnerSettings> readSettings() async =>
      LearnerSettings.fromJson({'level': level, 'topics': <String>[]});

  @override
  Future<LearnerSettings> saveSetting(Map<String, Object?> patch) =>
      readSettings();
}

const _label = SettingsScreen.cheatSheetLabel;

Finder get _row =>
    find.byWidgetPredicate((w) => w is SettingRow && w.label == _label);

String _value(WidgetTester tester) => tester.widget<SettingRow>(_row).value;

Finder _option(String text) => find.descendant(
  of: _row,
  matching: find.byWidgetPredicate((w) => w is SettingOption && w.text == text),
);

Future<void> _settle(WidgetTester tester, [int ms = 1400]) async {
  for (var t = 0; t < ms; t += 50) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

/// The settings page at [level], with the Spickzettel's row when [prefs]
/// are given.
Future<void> _open(
  WidgetTester tester, {
  String level = 'A1',
  CheatSheetPrefs? prefs,
  RecognitionOffer? recognition,
  Tutor? tutor,
  Brightness brightness = Brightness.light,
}) async {
  tester.view.physicalSize = const Size(390, 844) * 3;
  tester.view.devicePixelRatio = 3;
  tester.view.padding = const FakeViewPadding(top: 47 * 3, bottom: 34 * 3);
  addTearDown(tester.view.reset);
  final presence = TutorPresence(tutor: tutor ?? Tutors.nico);
  final store = SettingsStore(_Me(level), ownerId: 'mia');
  addTearDown(() {
    store.dispose();
    presence.dispose();
  });
  await tester.pumpWidget(
    ThemeModeScope(
      builder: (context, mode) => MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        themeMode: mode,
        home: SettingsScreen(
          presence: presence,
          store: store,
          onClose: () {},
          cheatSheet: prefs,
          cheatSheetSource: const LevelCheatSheet(),
          recognition: recognition,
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
  await _settle(tester);
}

Future<void> _openRow(WidgetTester tester) async {
  await tester.ensureVisible(_row);
  await tester.pump();
  await tester.tap(find.descendant(of: _row, matching: find.text(_label)));
  await _settle(tester, 900);
}

CheatSheetPrefs _prefs(MemoryStore store) {
  final prefs = CheatSheetPrefs(ownerId: 'mia', store: store);
  addTearDown(prefs.dispose);
  return prefs;
}

/// The speech model, as a test has it: what was downloaded.
class _Model implements SpeechModel {
  bool here = false;
  int downloads = 0;

  @override
  int get bytes => 77691713;
  @override
  Future<bool> present() async => here;
  @override
  Future<void> download() async {
    downloads++;
    here = true;
  }

  @override
  Future<String?> transcribe(String wav, {required String prompt}) async =>
      null;
  @override
  Future<void> release() async {}
}

Finder get _listens => find.byWidgetPredicate(
  (w) => w is SettingRow && w.label == SettingsScreen.recognitionLabel,
);

// "Spickzettel im Gespräch" on the settings page. Until 2026-12-17 the row
// was "Aufwärmen vor Gesprächen" (the warm-up before a call, which went):
// the same place, the same three choices, the same value on the device
// (`warmup.<id>.on`), so what a learner chose there holds.
void main() {
  group('"Mithören in der Probe" (the course, phase 5)', () {
    testWidgets('not before Probe has asked: Probe explains it first', (
      tester,
    ) async {
      final offer = RecognitionOffer(store: MemoryStore(), model: _Model());
      addTearDown(offer.dispose);
      await _open(tester, recognition: offer);
      expect(_listens, findsNothing);
    });

    testWidgets('declined there, it can be turned on here: the model comes '
        'then, and the choice is kept', (tester) async {
      final store = MemoryStore();
      await store.write(RecognitionOffer.key, 'off');
      final model = _Model();
      final offer = RecognitionOffer(store: store, model: model);
      addTearDown(offer.dispose);
      await _open(tester, recognition: offer);
      expect(tester.widget<SettingRow>(_listens).value, SettingsScreen.off);
      expect(model.downloads, 0);

      await tester.ensureVisible(_listens);
      await tester.pump();
      await tester.tap(find.text(SettingsScreen.recognitionLabel));
      await _settle(tester, 900);
      // What it costs is said before it is chosen.
      await tester.tap(find.text('An · 78 MB'));
      await _settle(tester);
      expect(offer.ready, isTrue);
      expect(model.downloads, 1);
      expect(await store.read(RecognitionOffer.key), 'on');
      expect(tester.widget<SettingRow>(_listens).value, SettingsScreen.on);
    });
  });

  testWidgets('without its prefs, no such row: the page as it was', (
    tester,
  ) async {
    await _open(tester);
    expect(_row, findsNothing);
  });

  testWidgets('it is "Spickzettel im Gespräch"; "Aufwärmen vor Gesprächen" '
      'is gone', (tester) async {
    await _open(tester, prefs: _prefs(MemoryStore()));
    expect(_label, 'Spickzettel im Gespräch');
    expect(_row, findsOneWidget);
    expect(find.textContaining('Aufwärmen'), findsNothing);
  });

  testWidgets('a learner who had switched the warm-up off keeps the '
      'Spickzettel off; one who had it on keeps it on', (tester) async {
    for (final (kept, shown) in [
      ('off', SettingsScreen.off),
      ('on', SettingsScreen.on),
    ]) {
      final prefs = _prefs(MemoryStore()..values['warmup.mia.on'] = kept);
      await prefs.load();
      await _open(tester, level: 'A1', prefs: prefs);
      expect(_value(tester), shown, reason: kept);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('under "Sprechen", after the Anrede', (tester) async {
    await _open(tester, prefs: _prefs(MemoryStore()));
    final rows = tester
        .widgetList<SettingRow>(find.byType(SettingRow))
        .map((r) => r.label)
        .toList();
    expect(rows.indexOf(_label), rows.indexOf('Anrede') + 1);
  });

  testWidgets('its default by level: "Automatisch · an" up to B1, '
      '"Automatisch · aus" from B2', (tester) async {
    for (final (level, on) in [
      ('A0', true),
      ('A1', true),
      ('A2', true),
      ('B1', true),
      ('B2', false),
      ('C1', false),
    ]) {
      await _open(tester, level: level, prefs: _prefs(MemoryStore()));
      expect(
        _value(tester),
        on ? 'Automatisch · an' : 'Automatisch · aus',
        reason: level,
      );
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('a choice is saved on the device at once, and kept whatever '
      'the level', (tester) async {
    final store = MemoryStore();
    await _open(tester, prefs: _prefs(store));
    await _openRow(tester);
    await tester.tap(_option(SettingsScreen.off));
    await _settle(tester, 900);
    expect(store.values['warmup.mia.on'], 'off');
    expect(_value(tester), SettingsScreen.off);
    await tester.pumpWidget(const SizedBox());

    // Later, at another level, on the same phone: still off.
    for (final level in ['A0', 'B2']) {
      final prefs = _prefs(store);
      await prefs.load();
      await _open(tester, level: level, prefs: prefs);
      expect(_value(tester), SettingsScreen.off, reason: level);
      await tester.pumpWidget(const SizedBox());
    }

    // "An" at B2, where it is off by default.
    final prefs = _prefs(store);
    await prefs.load();
    await _open(tester, level: 'B2', prefs: prefs);
    await _openRow(tester);
    await tester.tap(_option(SettingsScreen.on));
    await _settle(tester, 900);
    expect(store.values['warmup.mia.on'], 'on');
    expect(prefs.isOn(byDefault: false), isTrue);
  });

  testWidgets('"Automatisch" gives it back to the level', (tester) async {
    final store = MemoryStore()..values['warmup.mia.on'] = 'off';
    final prefs = _prefs(store);
    await prefs.load();
    await _open(tester, level: 'A1', prefs: prefs);
    expect(_value(tester), SettingsScreen.off);
    await _openRow(tester);
    await tester.tap(_option('Automatisch · an'));
    await _settle(tester, 900);
    expect(prefs.choice, isNull);
    expect(store.values['warmup.mia.on'], 'auto');
    expect(_value(tester), 'Automatisch · an');
  });

  testWidgets('A1: its English under it; B1: German only', (tester) async {
    await _open(tester, level: 'A1', prefs: _prefs(MemoryStore()));
    await tester.ensureVisible(_row);
    await tester.pump();
    expect(
      find.descendant(
        of: _row,
        matching: find.text(SettingsScreen.cheatSheetEn),
      ),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox());
    await _open(tester, level: 'B1', prefs: _prefs(MemoryStore()));
    await tester.ensureVisible(_row);
    await tester.pump();
    expect(find.text(SettingsScreen.cheatSheetEn), findsNothing);
  });

  for (final (tutor, brightness) in [
    (Tutors.nico, Brightness.light),
    (Tutors.emma, Brightness.dark),
  ]) {
    testWidgets('golden: the row open, ${tutor.id}, ${brightness.name}', (
      tester,
    ) async {
      await _open(
        tester,
        tutor: tutor,
        brightness: brightness,
        prefs: _prefs(MemoryStore()),
      );
      await _openRow(tester);
      await tester.pump(const Duration(seconds: 4));
      await expectLater(
        find.byType(SettingsScreen),
        matchesGoldenFile(
          'goldens/cheat_sheet_setting_${tutor.id}_${brightness.name}.png',
        ),
      );
    });
  }
}
