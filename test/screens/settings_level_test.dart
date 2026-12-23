import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/learner/learner_patch.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/screens/settings_screen.dart';
import 'package:german_tutor_mobile/settings/learner_settings.dart';
import 'package:german_tutor_mobile/settings/settings_store.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/widgets/notebook/notebook_parts.dart';
import 'package:german_tutor_mobile/widgets/settings/settings_parts.dart';
import 'package:german_tutor_mobile/widgets/tutor_character.dart';
import 'package:german_tutor_mobile/widgets/tutor_presence.dart';

/// The backend's `/v1/me` as the settings see it: one learner, whose level
/// can be set, and whose `automatic` follows it as the backend resolves it.
class _Backend implements SettingsSource {
  _Backend({String? level = 'A1'})
    : _me = {
        'level': level,
        'topics': <String>[],
        'daily_goal_minutes': null,
        'preferences': <String, dynamic>{},
      };

  Map<String, dynamic> _me;

  /// Saves fail (as a dropped connection would).
  bool failing = false;

  /// Each save waits for this, when set.
  Completer<void>? hold;

  final patches = <Map<String, Object?>>[];

  String? get level => _me['level'] as String?;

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
}

Future<_Page> _open(
  WidgetTester tester, {
  _Backend? backend,
  double textScale = 1,
  bool reduceMotion = false,
}) async {
  tester.view.physicalSize = const Size(390, 844) * 3;
  tester.view.devicePixelRatio = 3;
  tester.view.padding = const FakeViewPadding(top: 47 * 3, bottom: 34 * 3);
  addTearDown(tester.view.reset);
  final source = backend ?? _Backend();
  final presence = TutorPresence()..handedOverMood = TutorMood.attentive;
  final store = SettingsStore(source, ownerId: 'mia');
  addTearDown(() {
    store.dispose();
    presence.dispose();
  });
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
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
        onClose: () {},
        onSwitchTutor: () => true,
        onSignOut: () async {},
      ),
    ),
  );
  // Through the entrance, the read and the carried mood.
  for (var t = 0; t < 1400; t += 50) {
    await tester.pump(const Duration(milliseconds: 50));
  }
  return _Page(presence, store, source);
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

/// [level] picked in the level row (opened first), and the save answered.
Future<void> _pick(WidgetTester tester, CefrLevel level) async {
  await _openRow(tester);
  await _scrollTo(tester, _option(level));
  await tester.tap(_option(level));
  await tester.pump();
  await _settles(tester);
}

/// The English help lines on the page.
List<String> _helps(WidgetTester tester) => [
  for (final line in tester.widgetList<HelpLine>(find.byType(HelpLine)))
    line.text,
];

/// The level row (the course, 2026-12-17): under "Ziele", first; it shows
/// the learner's level, lists the six, and saves a pick as `{'level': …}`;
/// the page's English help follows the level.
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
    await _openRow(tester);
    expect(gestures, isEmpty, reason: 'opening changes nothing');
    await _scrollTo(tester, _option(CefrLevel.a2));
    await tester.tap(_option(CefrLevel.a2));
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
    await _pick(tester, CefrLevel.a1);
    expect(page.backend.patches, isEmpty);
    expect(gestures, isEmpty);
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
    await _openRow(tester);
    await _scrollTo(tester, _option(CefrLevel.b1));
    await tester.tap(_option(CefrLevel.b1));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    // Before the backend has answered: no English left on the page.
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
    await _pick(tester, CefrLevel.a1);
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
