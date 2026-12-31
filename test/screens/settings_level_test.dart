import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/cheatsheet/cheat_sheet_prefs.dart';
import 'package:german_tutor_mobile/cheatsheet/level_cheat_sheet.dart';
import 'package:german_tutor_mobile/course/course_switches.dart';
import 'package:german_tutor_mobile/learner/learner_patch.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/level/level_words.dart';
import 'package:german_tutor_mobile/screens/settings_screen.dart';
import 'package:german_tutor_mobile/settings/learner_settings.dart';
import 'package:german_tutor_mobile/settings/settings_store.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/tutors/tutor.dart';
import 'package:german_tutor_mobile/tutors/tutors.dart';
import 'package:german_tutor_mobile/widgets/notebook/notebook_parts.dart';
import 'package:german_tutor_mobile/widgets/settings/settings_parts.dart';
import 'package:german_tutor_mobile/widgets/tutor_character.dart';
import 'package:german_tutor_mobile/widgets/tutor_presence.dart';

import 'cheat_sheet_harness.dart';

/// The backend's `/v1/me` as the settings see it: one learner, whose level
/// can be set, and whose `automatic` follows it as the backend resolves it.
class _Backend implements SettingsSource {
  _Backend({String? level = 'A1', Map<String, dynamic> preferences = const {}})
    : _me = {
        'level': level,
        'topics': <String>[],
        'daily_goal_minutes': null,
        'preferences': preferences,
      };

  Map<String, dynamic> _me;

  /// Saves fail (as a dropped connection would).
  bool failing = false;

  /// Each save waits for this, when set.
  Completer<void>? hold;

  final patches = <Map<String, Object?>>[];

  String? get level => _me['level'] as String?;

  /// Changed on another phone.
  set level(String? level) => _me = {..._me, 'level': level};

  Map<String, dynamic> get _json => {
    ..._me,
    if (level != null) 'automatic': LearnerPatch.automaticFor(_me),
  };

  @override
  Future<LearnerSettings> readSettings() async =>
      LearnerSettings.fromJson(_json);

  @override
  Future<LearnerSettings> saveSetting(Map<String, Object?> patch) async {
    patches.add(patch);
    await hold?.future;
    if (failing) throw Exception('down');
    _me = LearnerPatch.applyPatch(_me, patch);
    return LearnerSettings.fromJson(_json);
  }
}

class _Page {
  _Page(this.presence, this.store, this.backend);

  final TutorPresence presence;
  final SettingsStore store;
  final _Backend backend;
  int closed = 0;
}

Future<_Page> _open(
  WidgetTester tester, {
  _Backend? backend,
  Size size = const Size(390, 844),
  double textScale = 1,
  bool reduceMotion = false,
  Tutor? tutor,
  Brightness brightness = Brightness.light,
  CourseSwitches course = const CourseSwitches(levels: {'A0', 'A1', 'A2'}),
  CheatSheetPrefs? cheatSheet,
}) async {
  tester.view.physicalSize = size * 3;
  tester.view.devicePixelRatio = 3;
  tester.view.padding = const FakeViewPadding(top: 47 * 3, bottom: 34 * 3);
  addTearDown(tester.view.reset);
  final source = backend ?? _Backend();
  final presence = TutorPresence(tutor: tutor ?? Tutors.nico)
    ..handedOverMood = TutorMood.attentive;
  final store = SettingsStore(source, ownerId: 'mia');
  final page = _Page(presence, store, source);
  addTearDown(() {
    store.dispose();
    presence.dispose();
  });
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: brightness == Brightness.light ? AppTheme.light : AppTheme.dark,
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
        course: course,
        cheatSheet: cheatSheet,
        cheatSheetSource: const LevelCheatSheet(),
        onClose: () => page.closed++,
        onSwitchTutor: () => true,
        onSignOut: () async {},
      ),
    ),
  );
  // Through the entrance, the read and the carried mood.
  for (var t = 0; t < 1400; t += 50) {
    await tester.pump(const Duration(milliseconds: 50));
  }
  return page;
}

const _label = SettingsScreen.levelLabel;

Finder _row(String label) =>
    find.byWidgetPredicate((w) => w is SettingRow && w.label == label);

SettingRow _rowOf(WidgetTester tester, [String label = _label]) =>
    tester.widget<SettingRow>(_row(label));

Finder get _list => find
    .byWidgetPredicate(
      (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
    )
    .last;

Future<void> _scrollTo(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(finder, 80, scrollable: _list);
  await tester.pump();
}

Future<void> _settles(WidgetTester tester) async {
  for (var t = 0; t < 900; t += 50) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

/// The level row opened, its choices in.
Future<void> _openRow(WidgetTester tester) async {
  await _scrollTo(tester, _row(_label));
  if (_rowOf(tester).open) return;
  final name = find.descendant(of: _row(_label), matching: find.text(_label));
  await _scrollTo(tester, name);
  await tester.tap(name);
  await tester.pump();
  await _settles(tester);
}

Finder _option(CefrLevel level) => find.descendant(
  of: _row(_label),
  matching: find.byWidgetPredicate(
    (w) => w is SettingOption && w.text == level.label,
  ),
);

List<SettingOption> _options(WidgetTester tester) => tester
    .widgetList<SettingOption>(
      find.descendant(of: _row(_label), matching: find.byType(SettingOption)),
    )
    .toList();

/// A tap on [level] in the level row (opened first). Nothing more: another
/// one than theirs is only asked about.
Future<void> _touch(WidgetTester tester, CefrLevel level) async {
  await _openRow(tester);
  await _scrollTo(tester, _option(level));
  await tester.tap(_option(level));
  await tester.pump();
  await _settles(tester);
}

/// The question's two buttons.
Finder _switchTo(CefrLevel level) => _button(LevelWords.switchTo(level).de);
Finder _stayAt(CefrLevel level) => _button(LevelWords.stayAt(level).de);
Finder _button(String words) => find.widgetWithText(TextButton, words);

/// [level] picked in the level row: touched, and the question under it
/// answered with yes; the save answered.
Future<void> _pick(WidgetTester tester, CefrLevel level) async {
  await _touch(tester, level);
  await tester.tap(_switchTo(level));
  await tester.pump();
  await _settles(tester);
}

/// What the open question says, its title first; empty: none is open.
List<String> _asked(WidgetTester tester) => [
  for (final text in tester.widgetList<GermanText>(
    find.descendant(
      of: find.byWidgetPredicate((w) => w is LevelOption && w.change != null),
      matching: find.byType(GermanText),
    ),
  ))
    text.text,
];

/// Whether all of [finder] shows between the bar and the lower edge.
void _expectInView(WidgetTester tester, Finder finder) {
  final list = tester.getRect(_list), box = tester.getRect(finder);
  expect(box.top, greaterThanOrEqualTo(list.top - 0.5), reason: '$finder');
  expect(box.bottom, lessThanOrEqualTo(list.bottom + 0.5), reason: '$finder');
}

/// The English help lines on the page.
List<String> _helps(WidgetTester tester) => [
  for (final line in tester.widgetList<HelpLine>(find.byType(HelpLine)))
    line.text,
];

/// The level row (the course, 2026-12-17): under "Ziele", first; it shows
/// the learner's level, lists the six, and saves a pick as `{'level': …}`;
/// the page's English help follows the level. A pick takes two taps
/// (2026-12-30): the first one says what would change.
void main() {
  testWidgets('under "Ziele", the first row: "Stufe", saying the learner\'s '
      'level', (tester) async {
    await _open(tester);
    await _scrollTo(tester, _row(_label));
    expect(_rowOf(tester).value, 'A1 · Grundlagen');
    expect(_rowOf(tester).value, CefrLevel.a1.label);
    expect(_rowOf(tester).open, isFalse);
    // In the card of "Ziele", over "Pro Tag".
    final section = find.ancestor(
      of: _row(_label),
      matching: find.byType(SettingsSection),
    );
    expect(tester.widget<SettingsSection>(section).title, 'Ziele');
    expect(
      find.descendant(of: section, matching: _row('Pro Tag')),
      findsOneWidget,
    );
    final rows = tester
        .widgetList<SettingRow>(
          find.descendant(of: section, matching: find.byType(SettingRow)),
        )
        .map((r) => r.label)
        .toList();
    expect(rows, [_label, 'Prüfung', 'Pro Tag']);
    expect(
      tester.getRect(_row(_label)).bottom,
      lessThanOrEqualTo(tester.getRect(_row('Pro Tag')).top),
    );
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('A0 and A1: "Level" under "Stufe", and the level\'s meaning in '
      'English under its German', (tester) async {
    await _open(tester);
    await _scrollTo(tester, _row(_label));
    final row = _rowOf(tester);
    expect(row.help, SettingsScreen.levelLabelEn);
    expect(row.help, 'Level');
    expect(row.valueHelp, 'The basics');
    expect(
      find.descendant(
        of: _row(_label),
        matching: find.widgetWithText(HelpLine, 'Level'),
      ),
      findsOneWidget,
    );
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('from A2 on: German alone', (tester) async {
    await _open(tester, backend: _Backend(level: 'B1'));
    await _scrollTo(tester, _row(_label));
    final row = _rowOf(tester);
    expect(row.value, 'B1 · Alltag & Gespräche');
    expect((row.help, row.valueHelp), (null, null));
    expect(find.byType(HelpLine), findsNothing);
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('every level has its English', (tester) async {
    for (final level in CefrLevel.values) {
      expect(SettingsScreen.levelEn(level), isNotEmpty, reason: level.code);
    }
    expect({
      for (final level in CefrLevel.values) SettingsScreen.levelEn(level),
    }, hasLength(CefrLevel.values.length));
  });

  testWidgets('opened, it lists the six levels in order, the learner\'s own '
      'picked; with help, each with its English', (tester) async {
    await _open(tester);
    await _openRow(tester);
    expect(_rowOf(tester).open, isTrue);
    final options = _options(tester);
    expect(options.map((o) => o.text), [
      'A0 · Ganz neu',
      'A1 · Grundlagen',
      'A2 · Einfache Sätze',
      'B1 · Alltag & Gespräche',
      'B2 · Fließend & sicher',
      'C1+ · Fortgeschritten',
    ]);
    expect(options.map((o) => o.selected), [
      false,
      true,
      false,
      false,
      false,
      false,
    ]);
    expect(options.map((o) => o.hint), [
      for (final level in CefrLevel.values) SettingsScreen.levelEn(level),
    ]);
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('without help the six have no English', (tester) async {
    await _open(tester, backend: _Backend(level: 'A2'));
    await _openRow(tester);
    final options = _options(tester);
    expect(options, hasLength(6));
    expect(options.map((o) => o.hint), everyElement(isNull));
    expect(options.singleWhere((o) => o.selected).text, CefrLevel.a2.label);
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('a pick is saved as {level: …}, once; the row says the new '
      'level and closes; the tutor nods', (tester) async {
    final page = await _open(tester);
    final gestures = <TutorGesture>[];
    final sub = tester
        .widget<TutorCharacter>(find.byType(TutorCharacter))
        .gestures!
        .listen(gestures.add);
    addTearDown(sub.cancel);
    await _touch(tester, CefrLevel.a2);
    expect(gestures, isEmpty, reason: 'the first tap changes nothing');
    expect(page.backend.patches, isEmpty);
    await tester.tap(_switchTo(CefrLevel.a2));
    await tester.pump();
    // At once, before the backend has answered.
    expect(gestures, [TutorGesture.nod]);
    expect(page.store.settings!.level, CefrLevel.a2);
    await _settles(tester);
    expect(page.backend.patches, [
      {'level': 'A2'},
    ]);
    expect(page.backend.level, 'A2');
    expect(_rowOf(tester).value, 'A2 · Einfache Sätze');
    expect(_rowOf(tester).open, isFalse);
    expect(page.store.unsaved, isFalse);
    // Nothing more goes later.
    await tester.pump(const Duration(seconds: 4));
    expect(page.backend.patches, hasLength(1));
    expect(gestures, [TutorGesture.nod]);
  });

  testWidgets('"C1+" is saved as the backend names it', (tester) async {
    final page = await _open(tester, backend: _Backend(level: 'B2'));
    await _pick(tester, CefrLevel.c1);
    expect(page.backend.patches, [
      {'level': 'C1'},
    ]);
    expect(_rowOf(tester).value, 'C1+ · Fortgeschritten');
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('the level they have, picked again: nothing is sent, no nod; '
      'the row closes', (tester) async {
    final page = await _open(tester);
    final gestures = <TutorGesture>[];
    final sub = tester
        .widget<TutorCharacter>(find.byType(TutorCharacter))
        .gestures!
        .listen(gestures.add);
    addTearDown(sub.cancel);
    await _touch(tester, CefrLevel.a1);
    expect(page.backend.patches, isEmpty);
    expect(gestures, isEmpty);
    expect(_asked(tester), isEmpty);
    expect(_rowOf(tester).open, isFalse);
    expect(_rowOf(tester).value, CefrLevel.a1.label);
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('A1 to B1: the page loses its English help lines, at once, '
      'and what "Automatisch" means follows the new level', (tester) async {
    final page = await _open(tester);
    expect(_helps(tester), isNotEmpty);
    expect(_helps(tester), contains('Goals'));
    expect(_rowOf(tester, 'Sprechtempo').value, 'Automatisch · langsam');
    page.backend.hold = Completer<void>();
    await _touch(tester, CefrLevel.b1);
    await tester.tap(_switchTo(CefrLevel.b1));
    await tester.pump();
    // Before the backend has answered: no English left on the page, once
    // the question is gone.
    await _settles(tester);
    expect(_helps(tester), isEmpty);
    expect(page.store.settings!.help, isFalse);
    page.backend.hold!.complete();
    await _settles(tester);
    expect(page.backend.patches, [
      {'level': 'B1'},
    ]);
    expect(_helps(tester), isEmpty);
    expect(_rowOf(tester).value, 'B1 · Alltag & Gespräche');
    expect((_rowOf(tester).help, _rowOf(tester).valueHelp), (null, null));
    await tester.drag(_list, const Offset(0, 2000));
    await _settles(tester);
    expect(_rowOf(tester, 'Sprechtempo').value, 'Automatisch · normal');
    expect(_rowOf(tester, 'Sprechtempo').help, isNull);
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('B1 to A0: the English help lines come', (tester) async {
    final page = await _open(tester, backend: _Backend(level: 'B1'));
    expect(_helps(tester), isEmpty);
    await _pick(tester, CefrLevel.a0);
    expect(page.backend.patches, [
      {'level': 'A0'},
    ]);
    expect(_helps(tester), isNotEmpty);
    final row = _rowOf(tester);
    expect(
      (row.value, row.help, row.valueHelp),
      ('A0 · Ganz neu', 'Level', 'Brand new'),
    );
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('one level after another: each saved once, in order, and the '
      'row ends on the last', (tester) async {
    final page = await _open(tester);
    await _pick(tester, CefrLevel.a2);
    await tester.pump(const Duration(seconds: 3));
    await _pick(tester, CefrLevel.a0);
    await tester.pump(const Duration(seconds: 3));
    await _pick(tester, CefrLevel.a1);
    expect(page.backend.patches, [
      {'level': 'A2'},
      {'level': 'A0'},
      {'level': 'A1'},
    ]);
    expect(page.backend.level, 'A1');
    expect(_rowOf(tester).value, CefrLevel.a1.label);
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('a save that fails: the row goes back to the level the '
      'backend has, the help with it, and the page says so quietly', (
    tester,
  ) async {
    final page = await _open(tester);
    page.backend.failing = true;
    await _pick(tester, CefrLevel.b2);
    expect(page.backend.patches, [
      {'level': 'B2'},
    ]);
    expect(page.backend.level, 'A1');
    expect(page.store.unsaved, isTrue);
    expect(_rowOf(tester).value, CefrLevel.a1.label);
    expect(page.store.settings!.level, CefrLevel.a1);
    // Their English is back with their level.
    expect(_helps(tester), contains('Level'));
    expect(
      tester
          .widget<SettingsUnsavedLine>(find.byType(SettingsUnsavedLine))
          .unsaved,
      isTrue,
    );
    await tester.pump(const Duration(seconds: 8));
  });

  testWidgets('a learner without a level yet: a dash, and a pick sets it', (
    tester,
  ) async {
    final page = await _open(tester, backend: _Backend(level: null));
    await _scrollTo(tester, _row(_label));
    expect(_rowOf(tester).value, '–');
    expect(_rowOf(tester).valueHelp, isNull);
    await _openRow(tester);
    expect(_options(tester).where((o) => o.selected), isEmpty);
    // One tap: there is nothing to compare it with.
    await _touch(tester, CefrLevel.a1);
    expect(page.backend.patches, [
      {'level': 'A1'},
    ]);
    expect(_rowOf(tester).value, CefrLevel.a1.label);
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('what a screen reader hears: "Stufe: A1 · Grundlagen", then '
      'its English; open, only its name', (tester) async {
    final handle = tester.ensureSemantics();
    await _open(tester);
    await _scrollTo(tester, _row(_label));
    expect(
      find.bySemanticsLabel('Stufe: A1 · Grundlagen, Level: The basics'),
      findsOneWidget,
    );
    await _openRow(tester);
    expect(find.bySemanticsLabel('Stufe, Level'), findsOneWidget);
    handle.dispose();
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('with reduce motion a pick is saved the same, without a nod', (
    tester,
  ) async {
    final page = await _open(tester, reduceMotion: true);
    final gestures = <TutorGesture>[];
    final sub = tester
        .widget<TutorCharacter>(find.byType(TutorCharacter))
        .gestures!
        .listen(gestures.add);
    addTearDown(sub.cancel);
    await _pick(tester, CefrLevel.b1);
    expect(page.backend.patches, [
      {'level': 'B1'},
    ]);
    expect(gestures, isEmpty);
    expect(_rowOf(tester).value, CefrLevel.b1.label);
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('large text (1.5): the open row with its six levels and their '
      'English fits, nothing overflows', (tester) async {
    await _open(tester, textScale: 1.5);
    await _openRow(tester);
    expect(tester.takeException(), isNull);
    for (final level in CefrLevel.values) {
      await _scrollTo(tester, _option(level));
      expect(tester.takeException(), isNull, reason: level.code);
    }
    await tester.pump(const Duration(seconds: 4));
  });

  group('what another level changes, before it does', () {
    testWidgets('a tap opens it under that level, both buttons in view; '
        'nothing has changed yet', (tester) async {
      final page = await _open(tester);
      await _touch(tester, CefrLevel.a2);
      expect(_asked(tester), [
        'Von A1 zu A2',
        'Die englischen Zeilen unter dem Deutschen verschwinden.',
        'Unter „Themen“ stehen dann die Themen für A2.',
        'Nico spricht etwas schneller.',
        'Nico korrigiert öfter.',
        'Alles Gelernte bleibt gespeichert. Zurück geht es jederzeit.',
        'Zu A2 wechseln',
        'Bei A1 bleiben',
      ]);
      // Right under the level it is about, and above the next one.
      Rect at(Finder finder) => tester.getRect(finder);
      expect(
        at(find.text('Von A1 zu A2')).top,
        greaterThanOrEqualTo(at(_option(CefrLevel.a2)).bottom),
      );
      expect(
        at(_stayAt(CefrLevel.a1)).bottom,
        lessThanOrEqualTo(at(_option(CefrLevel.b1)).top),
      );
      _expectInView(tester, _option(CefrLevel.a2));
      _expectInView(tester, _switchTo(CefrLevel.a2));
      _expectInView(tester, _stayAt(CefrLevel.a1));
      // Theirs is still the one they had.
      expect(
        _options(tester).singleWhere((o) => o.selected).text,
        CefrLevel.a1.label,
      );
      expect(page.store.settings!.level, CefrLevel.a1);
      expect(page.backend.patches, isEmpty);
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets('its English shows at every level', (tester) async {
      await _open(tester, backend: _Backend(level: 'B2'));
      expect(_helps(tester), isEmpty);
      await _touch(tester, CefrLevel.b1);
      expect(_helps(tester), [
        'From B2 to B1',
        '“Themen” then shows the topics for B1.',
        'Nico speaks more slowly.',
        'Nico corrects less often.',
        'Everything learned is saved. You can go back at any time.',
        'Switch to B1',
        'Stay at B2',
      ]);
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets('a third level takes it over; "Bei A1 bleiben" closes it, and '
        'the row stays open', (tester) async {
      final page = await _open(tester);
      await _touch(tester, CefrLevel.b2);
      expect(_asked(tester).first, 'Von A1 zu B2');
      await _touch(tester, CefrLevel.a0);
      expect(_asked(tester).first, 'Von A1 zu A0');
      expect(_switchTo(CefrLevel.b2), findsNothing);
      _expectInView(tester, _option(CefrLevel.a0));
      _expectInView(tester, _stayAt(CefrLevel.a1));
      await tester.tap(_stayAt(CefrLevel.a1));
      await tester.pump();
      await _settles(tester);
      expect(_asked(tester), isEmpty);
      expect(_rowOf(tester).open, isTrue);
      expect(page.backend.patches, isEmpty);
      expect(page.store.settings!.level, CefrLevel.a1);
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets('from a level far down to one above it: the question comes '
        'into view again', (tester) async {
      // (What closes over it moves it up, out of the list on a small phone.)
      await _open(tester, size: const Size(375, 667), textScale: 1.3);
      await _touch(tester, CefrLevel.a0);
      final position = tester.state<ScrollableState>(_list).position;
      double top() => tester.getRect(_option(CefrLevel.a2)).top;
      position.jumpTo(position.pixels + top() - tester.getRect(_list).top - 20);
      await tester.pump();
      expect(top(), closeTo(tester.getRect(_list).top + 20, 1));
      await tester.tap(_option(CefrLevel.a2));
      await tester.pump();
      await _settles(tester);
      _expectInView(tester, _option(CefrLevel.a2));
      await tester.pump(const Duration(seconds: 4));
    });

    for (final (from, to) in [
      ('A1', CefrLevel.a2), // the English lines of the whole page go,
      ('A0', CefrLevel.c1),
      ('B1', CefrLevel.a1), // or they come
      ('C1', CefrLevel.a0),
      ('A2', CefrLevel.c1), // (none before, none after)
    ]) {
      testWidgets(
        '$from to ${to.code}, yes: the level stays where it is on the '
        'screen, and as the row closes its name is in view',
        (tester) async {
          await _open(tester, backend: _Backend(level: from));
          await _touch(tester, to);
          final before = tester.getRect(_option(to)).top;
          await tester.tap(_switchTo(to));
          await tester.pump();
          // (In the very first frame: nothing flickers.)
          expect(tester.getRect(_option(to)).top, closeTo(before, 1));
          await tester.pump(const Duration(milliseconds: 100));
          expect(tester.getRect(_option(to)).top, closeTo(before, 1));
          await _settles(tester);
          expect(_rowOf(tester).open, isFalse);
          final value = find.descendant(
            of: _row(_label),
            matching: find.text(to.label),
          );
          _expectInView(
            tester,
            find.descendant(of: _row(_label), matching: find.text(_label)),
          );
          _expectInView(tester, value);
          await tester.pump(const Duration(seconds: 4));
        },
      );
    }

    testWidgets('their own level, the row closed, or the page left: nothing '
        'has changed, and nothing is asked next time', (tester) async {
      final page = await _open(tester);
      await _touch(tester, CefrLevel.a2);
      await _touch(tester, CefrLevel.a1);
      expect(_rowOf(tester).open, isFalse);
      await _openRow(tester);
      expect(_asked(tester), isEmpty);

      await _touch(tester, CefrLevel.a2);
      final name = find.descendant(
        of: _row(_label),
        matching: find.text(_label),
      );
      await _scrollTo(tester, name);
      // Closed and opened again before it has gone: no trouble either.
      await tester.tap(name);
      await tester.pump(const Duration(milliseconds: 60));
      await tester.tap(name);
      await tester.pump();
      await _settles(tester);
      expect(tester.takeException(), isNull);
      expect(_rowOf(tester).open, isTrue);
      expect(_asked(tester), isEmpty);

      await _touch(tester, CefrLevel.b1);
      expect(_asked(tester), isNotEmpty);
      await tester.tap(find.byTooltip('Zurück'));
      await _settles(tester);
      expect(page.closed, 1);
      expect(page.backend.patches, isEmpty);
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets('two quick taps on "Zu A2 wechseln" save it once', (
      tester,
    ) async {
      final page = await _open(tester);
      await _touch(tester, CefrLevel.a2);
      await tester.tap(_switchTo(CefrLevel.a2));
      await tester.pump(const Duration(milliseconds: 20));
      await tester.tap(_switchTo(CefrLevel.a2), warnIfMissed: false);
      await _settles(tester);
      expect(page.backend.patches, [
        {'level': 'A2'},
      ]);
      expect(_rowOf(tester).open, isFalse);
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets('changed on another phone meanwhile: it speaks of the level '
        'they have, and goes once it is the one asked about', (tester) async {
      final page = await _open(tester);
      await _touch(tester, CefrLevel.b1);
      expect(_asked(tester).first, 'Von A1 zu B1');
      page.backend.level = 'A2';
      await page.store.show();
      await tester.pump();
      await _settles(tester);
      expect(_asked(tester).first, 'Von A2 zu B1');
      expect(_stayAt(CefrLevel.a2), findsOneWidget);
      page.backend.level = 'B1';
      await page.store.show();
      await tester.pump();
      await _settles(tester);
      expect(_asked(tester), isEmpty);
      expect(page.backend.patches, isEmpty);
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets('it says only what changes for them: their own choices stay, '
        'the course and the Spickzettel are theirs', (tester) async {
      final prefs = CheatSheetPrefs(ownerId: 'mia', store: MemoryStore());
      addTearDown(prefs.dispose);
      await _open(
        tester,
        backend: _Backend(
          level: 'B1',
          preferences: {'speaking_pace': 'slow', 'corrections': 'light'},
        ),
        tutor: Tutors.emma,
        cheatSheet: prefs,
      );
      await _touch(tester, CefrLevel.b2);
      expect(_asked(tester).sublist(1, 3), [
        'Unter „Themen“ stehen dann die Themen für B2.',
        'Der Spickzettel im Gespräch ist dann aus.',
      ]);
      await prefs.choose(true);
      await tester.pump();
      expect(_asked(tester)[2], LevelWords.kept.de);
      await _touch(tester, CefrLevel.a2);
      expect(_asked(tester).sublist(1, 4), [
        'Dazu kommt der Kurs mit „Heute“ und „Grammatik“.',
        'Unter „Themen“ stehen dann die Themen für A2.',
        'Emma erklärt weniger auf Deutsch.',
      ]);
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets('a screen reader hears it as it opens, and each button says '
        'its level', (tester) async {
      final handle = tester.ensureSemantics();
      await _open(tester);
      await _touch(tester, CefrLevel.a2);
      final said = tester.getSemantics(find.text('Von A1 zu A2'));
      expect(said.flagsCollection.isLiveRegion, isTrue);
      expect(said.label, startsWith('Von A1 zu A2\nFrom A1 to A2\n'));
      expect(said.label, contains('Zurück geht es jederzeit.'));
      expect(
        find.bySemanticsLabel('Zu A2 wechseln\nSwitch to A2'),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel('Bei A1 bleiben\nStay at A1'),
        findsOneWidget,
      );
      handle.dispose();
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets('with reduce motion it is there at once, in view', (
      tester,
    ) async {
      await _open(tester, reduceMotion: true);
      await _openRow(tester);
      await tester.tap(_option(CefrLevel.a2));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1));
      await tester.pump();
      expect(_asked(tester).first, 'Von A1 zu A2');
      _expectInView(tester, _stayAt(CefrLevel.a1));
      await tester.pump(const Duration(seconds: 4));
    });

    for (final textScale in [1.0, 1.3, 2.0]) {
      testWidgets('a small phone, text ×$textScale: nothing is cut off', (
        tester,
      ) async {
        await _open(tester, size: const Size(320, 568), textScale: textScale);
        for (final level in [CefrLevel.a2, CefrLevel.c1]) {
          await _touch(tester, level);
          expect(tester.takeException(), isNull);
          for (final button in [_switchTo(level), _stayAt(CefrLevel.a1)]) {
            await _scrollTo(tester, button);
            expect(tester.takeException(), isNull);
            _expectInView(tester, button);
          }
        }
        await tester.pump(const Duration(seconds: 4));
      });
    }

    for (final (tutor, name, brightness, size, look, textScale, from, to) in [
      (
        Tutors.nico,
        'light',
        Brightness.light,
        const Size(390, 844),
        'phone',
        1.0,
        'A1',
        CefrLevel.a2,
      ),
      (
        Tutors.nico,
        'dark',
        Brightness.dark,
        const Size(390, 844),
        'phone',
        1.0,
        'A2',
        CefrLevel.b1,
      ),
      (
        Tutors.emma,
        'light',
        Brightness.light,
        const Size(375, 667),
        'small',
        1.0,
        'B2',
        CefrLevel.b1,
      ),
      (
        Tutors.emma,
        'dark',
        Brightness.dark,
        const Size(375, 667),
        'small_large_text',
        2.0,
        'A2',
        CefrLevel.a1,
      ),
    ]) {
      testWidgets('golden: ${tutor.id}, $name, $look, $from to ${to.code}', (
        tester,
      ) async {
        await _open(
          tester,
          backend: _Backend(level: from),
          tutor: tutor,
          brightness: brightness,
          size: size,
          textScale: textScale,
        );
        await _touch(tester, to);
        await tester.pump(const Duration(seconds: 4));
        await expectLater(
          find.byType(SettingsScreen),
          matchesGoldenFile(
            'goldens/settings_level_${tutor.id}_${name}_$look.png',
          ),
        );
      });
    }
  });

  group('the settings as values', () {
    test('the level is a setting of its own key, never left to the tutor', () {
      expect(Setting.level.patch('A2'), {'level': 'A2'});
      expect(Setting.level.automatic, isFalse);
      expect(Setting.level.readFrom({'level': 'B1'}), 'B1');
      expect(Setting.level.readFrom({'level': ''}), isNull);
    });

    test('with a new level, the learner\'s level and their help change; any '
        'other setting leaves the level alone', () {
      final a1 = LearnerSettings.fromJson(const {'level': 'A1'});
      expect(a1.help, isTrue);
      final b1 = a1.withValue(Setting.level, 'B1');
      expect(
        (b1.level, b1.help, b1[Setting.level]),
        (CefrLevel.b1, false, 'B1'),
      );
      final paced = b1.withValue(Setting.pace, 'slow');
      expect(paced.level, CefrLevel.b1);
      // A level the app doesn't know keeps the one they have.
      expect(a1.withValue(Setting.level, 'Z9').level, CefrLevel.a1);
    });

    test('the store shows the change at once and saves that one key', () async {
      final backend = _Backend();
      final store = SettingsStore(backend, ownerId: 'mia');
      await store.show();
      expect(store.change(Setting.level, 'A2'), isTrue);
      expect(store.settings!.level, CefrLevel.a2);
      expect(store.change(Setting.level, 'A2'), isFalse);
      await store.settled;
      expect(backend.patches, [
        {'level': 'A2'},
      ]);
      expect(store.settings!.level, CefrLevel.a2);
      store.dispose();
    });
  });
}
