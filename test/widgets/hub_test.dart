import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/screens/live_tutor_screen.dart';
import 'package:german_tutor_mobile/screens/settings_screen.dart';
import 'package:german_tutor_mobile/settings/learner_settings.dart';
import 'package:german_tutor_mobile/settings/settings_store.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/theme/theme_mode_scope.dart';
import 'package:german_tutor_mobile/tutors/tutors.dart';
import 'package:german_tutor_mobile/widgets/hub/hub_button.dart';
import 'package:german_tutor_mobile/widgets/hub/hub_card.dart';
import 'package:german_tutor_mobile/widgets/hub/hub_drawings.dart';
import 'package:german_tutor_mobile/widgets/hub/hub_view.dart';
import 'package:german_tutor_mobile/widgets/loose_columns.dart';
import 'package:german_tutor_mobile/widgets/tutor_character.dart';
import 'package:german_tutor_mobile/widgets/tutor_orb.dart';
import 'package:german_tutor_mobile/widgets/tutor_placement.dart';
import 'package:german_tutor_mobile/widgets/tutor_presence.dart';

/// The view the tests show pages in: an iPhone 17 Pro Max by default.
const _phone = Size(440, 956);
const _top = 62.0, _bottom = 34.0;

Future<void> _show(
  WidgetTester tester,
  Widget home, {
  Size size = _phone,
  double textScale = 1,
  bool reduceMotion = false,
  Brightness brightness = Brightness.light,
}) async {
  tester.view.physicalSize = size * 3;
  tester.view.devicePixelRatio = 3;
  tester.view.padding = const FakeViewPadding(
    top: _top * 3,
    bottom: _bottom * 3,
  );
  addTearDown(tester.view.reset);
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
        home: home,
      ),
    ),
  );
  if (brightness == Brightness.dark) {
    ThemeModeScope.choose(tester.element(find.byWidget(home)), brightness);
    await tester.pump();
  }
}

/// [ms] of 16 ms frames.
Future<void> _frames(WidgetTester tester, int ms) async {
  for (var t = 0; t < ms; t += 16) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

Finder get _face => find.byType(TutorCharacter);

/// The circle about the face, as drawn, from the face's drawn box and its
/// box on the stage ([home]).
Rect _circle(Rect drawn, Rect home) {
  final face = TutorPlacement.faceIn(home.size);
  final scale = drawn.width / home.width;
  return Rect.fromLTWH(
    drawn.left + face.left * scale,
    drawn.top + face.top * scale,
    face.width * scale,
    face.height * scale,
  );
}

/// The portrait's slot on a phone of [size], on the screen.
PortraitGeometry _geometry([Size size = _phone]) =>
    PortraitGeometry.of(Size(size.width, size.height - _top - _bottom));

Rect _onScreen(Rect r) => r.shift(const Offset(0, _top));

LiveTutorScreen _tutorPage({bool help = false, TutorPresence? presence}) =>
    LiveTutorScreen(
      presence: presence,
      help: help,
      onTopics: () => true,
      onNotebook: () => true,
      onSettings: () => true,
    );

class _Backend implements SettingsSource {
  @override
  Future<LearnerSettings> readSettings() async =>
      LearnerSettings.fromJson(const {'level': 'B1', 'topics': <String>[]});

  @override
  Future<LearnerSettings> saveSetting(Map<String, Object?> patch) =>
      readSettings();
}

/// The tutor page's microphone plugin, answered with nothing.
const _recorder = MethodChannel('com.llfbandit.record/messages');

void main() {
  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_recorder, (_) async => null);
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_recorder, null);
  });

  group('PortraitGeometry', () {
    test('88 pt on a tall phone, 72 on a short one, under the bar at the '
        'left; up in the bar, 32 pt beside the back button', () {
      final tall = PortraitGeometry.of(const Size(440, 860));
      expect(tall.slot, const Rect.fromLTWH(24, 56, 88, 88));
      expect(tall.textLeft, 24 + 88 + 16);
      final short = PortraitGeometry.of(const Size(375, 647));
      expect(short.slot.width, 72);
      expect(tall.at(0), tall.slot);
      expect(tall.at(1), tall.barSlot);
      expect(tall.barSlot, const Rect.fromLTWH(60, 8, 32, 32));
      expect(tall.at(0.5).width, 60);
    });
  });

  group('TutorPlacement', () {
    const stage = Rect.fromLTWH(60, 80, 300, 420);
    const portrait = Rect.fromLTWH(24, 56, 88, 88);

    test('at 0 exactly where the stage has them, at 1 the face is the '
        'portrait; smaller and nearer all the way', () {
      expect(TutorPlacement.scaleAt(0, stage, portrait), 1);
      final face = TutorPlacement.faceIn(stage.size).shift(stage.topLeft);
      final start = TutorPlacement.faceAt(0, stage, portrait);
      expect(start.left, closeTo(face.left, 1e-9));
      expect(start.top, closeTo(face.top, 1e-9));
      expect(start.width, closeTo(face.width, 1e-9));
      final end = TutorPlacement.faceAt(1, stage, portrait);
      expect(end.left, closeTo(portrait.left, 1e-9));
      expect(end.top, closeTo(portrait.top, 1e-9));
      expect(end.width, closeTo(portrait.width, 1e-9));
      var last = TutorPlacement.faceAt(0, stage, portrait);
      for (var i = 1; i <= 100; i++) {
        final now = TutorPlacement.faceAt(i / 100, stage, portrait);
        expect(now.width, lessThan(last.width));
        expect(
          (now.center - portrait.center).distance,
          lessThan((last.center - portrait.center).distance),
        );
        last = now;
      }
    });

    test('the face the portrait shows is inside the artboard, a square', () {
      const f = PortraitGeometry.face;
      const art = TutorCharacter.artboard;
      expect(f.width, f.height);
      expect(f.left, greaterThanOrEqualTo(0));
      expect(f.right, lessThanOrEqualTo(art.width));
      expect(f.top, greaterThanOrEqualTo(0));
      expect(f.bottom, lessThanOrEqualTo(art.height));
    });
  });

  group('the drawings', () {
    for (final drawing in HubDrawing.values) {
      test('${drawing.name}: strokes inside their box', () {
        final strokes = HubDrawings.strokes(drawing);
        expect(strokes, isNotEmpty);
        final box = Offset.zero & HubDrawings.box;
        for (final path in strokes) {
          expect(box.inflate(1).contains(path.getBounds().topLeft), isTrue);
          expect(box.inflate(1).contains(path.getBounds().bottomRight), isTrue);
        }
        expect(HubDrawings.lengths(drawing).total, greaterThan(50));
      });
    }
  });

  group('the menu', () {
    testWidgets('opens to the portrait in its slot, the cards under it; the '
        'button\'s dots have turned into a ×', (tester) async {
      await _show(tester, _tutorPage());
      await _frames(tester, 1000);
      final home = tester.getRect(_face);
      expect(find.byTooltip(HubButton.openLabel), findsOneWidget);
      await tester.tap(find.byTooltip(HubButton.openLabel));
      await _frames(tester, 1600);
      expect(find.byTooltip(HubButton.closeLabel), findsOneWidget);
      final circle = _circle(tester.getRect(_face), home);
      final slot = _onScreen(_geometry().slot);
      expect(circle.left, closeTo(slot.left, 0.01));
      expect(circle.top, closeTo(slot.top, 0.01));
      expect(circle.width, closeTo(slot.width, 0.01));
      // Every card is under the portrait, and its words beside it.
      for (final card in tester.widgetList<HubCard>(find.byType(HubCard))) {
        expect(
          tester.getTopLeft(find.byWidget(card)).dy,
          greaterThan(slot.bottom),
        );
      }
      expect(
        tester.getTopLeft(find.text(Tutors.nico.name)).dx,
        closeTo(_geometry().textLeft, 0.01),
      );
    });

    testWidgets('with reduce motion it is there at once: nothing travels', (
      tester,
    ) async {
      await _show(tester, _tutorPage(), reduceMotion: true);
      await tester.pump();
      final home = tester.getRect(_face);
      await tester.tap(find.byTooltip(HubButton.openLabel));
      await tester.pump();
      await tester.pump();
      final circle = _circle(tester.getRect(_face), home);
      expect(circle.top, closeTo(_onScreen(_geometry().slot).top, 0.01));
      await tester.tap(find.byTooltip(HubButton.closeLabel));
      await tester.pump();
      await tester.pump();
      expect(tester.getRect(_face), home);
    });

    testWidgets('large text: the cards in one column', (tester) async {
      await _show(tester, _tutorPage(help: true), textScale: 2);
      await _frames(tester, 1000);
      await tester.tap(find.byTooltip(HubButton.openLabel));
      await _frames(tester, 1600);
      final lefts = {
        for (final card in tester.widgetList<HubCard>(find.byType(HubCard)))
          tester.getTopLeft(find.byWidget(card)).dx.round(),
      };
      // One column, every other card a little in.
      expect(lefts.length, 2);
      expect((lefts.first - lefts.last).abs(), closeTo(24, 0.5));
      expect(
        LooseColumns.oneColumnFor(tester.element(find.byType(HubView))),
        isTrue,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('his glow takes no tap: the orb gets its taps under it', (
      tester,
    ) async {
      WidgetController.hitTestWarningShouldBeFatal = true;
      addTearDown(() => WidgetController.hitTestWarningShouldBeFatal = false);
      await _show(tester, _tutorPage());
      await _frames(tester, 1000);
      // Throws if anything over it took the tap.
      await tester.tap(find.byType(TutorOrb));
      await _frames(tester, 300);
    });

    testWidgets('nor do the cards beside the portrait lose theirs to him', (
      tester,
    ) async {
      WidgetController.hitTestWarningShouldBeFatal = true;
      addTearDown(() => WidgetController.hitTestWarningShouldBeFatal = false);
      final opened = <String>[];
      await _show(
        tester,
        LiveTutorScreen(
          onTopics: () {
            opened.add('topics');
            return false;
          },
          onNotebook: () {
            opened.add('notebook');
            return false;
          },
          onSettings: () {
            opened.add('settings');
            return false;
          },
        ),
      );
      await _frames(tester, 1000);
      await tester.tap(find.byTooltip(HubButton.openLabel));
      await _frames(tester, 1600);
      for (final (title, id) in const [
        ('Themen', 'topics'),
        ('Notizbuch', 'notebook'),
        ('Einstellungen', 'settings'),
      ]) {
        await tester.tap(
          find.byWidgetPredicate((w) => w is HubCard && w.entry.title == title),
        );
        await _frames(tester, 1500);
        expect(opened.last, id);
      }
    });

    testWidgets('the tour is in the menu, at the end', (tester) async {
      await _show(tester, _tutorPage());
      await _frames(tester, 1000);
      await tester.tap(find.byTooltip(HubButton.openLabel));
      await _frames(tester, 1600);
      await tester.ensureVisible(find.text(HubView.tour));
      expect(find.text(HubView.tour), findsOneWidget);
    });

    testWidgets('the orb sinks away and back', (tester) async {
      await _show(tester, _tutorPage());
      await _frames(tester, 1000);
      final orb = tester.getRect(find.byType(TutorOrb));
      await tester.tap(find.byTooltip(HubButton.openLabel));
      await _frames(tester, 200);
      expect(tester.getRect(find.byType(TutorOrb)).top, greaterThan(orb.top));
      await _frames(tester, 1400);
      await tester.tap(find.byTooltip(HubButton.closeLabel));
      await _frames(tester, 1600);
      expect(tester.getRect(find.byType(TutorOrb)), orb);
    });

    for (final (name, brightness) in const [
      ('light', Brightness.light),
      ('dark', Brightness.dark),
    ]) {
      for (final (size, textScale, help) in const [
        ('small', 1.0, false),
        ('help', 1.0, true),
        ('large', 2.0, true),
      ]) {
        testWidgets('golden: menu, $name, $size', (tester) async {
          final presence = TutorPresence(tutor: Tutors.emma);
          addTearDown(presence.dispose);
          final page = _tutorPage(help: help, presence: presence);
          await _show(
            tester,
            page,
            textScale: textScale,
            brightness: brightness,
          );
          await _frames(tester, 1000);
          await tester.tap(find.byTooltip(HubButton.openLabel));
          await _frames(tester, 3000);
          await expectLater(
            find.byType(LiveTutorScreen),
            matchesGoldenFile('goldens/menu_${name}_$size.png'),
          );
        });
      }
    }
  });

  group('the settings', () {
    Future<void> settings(
      WidgetTester tester, {
      TutorPlace? place = TutorPlace.portrait,
      double textScale = 1,
    }) async {
      final presence = TutorPresence()..handedOverPlace = place;
      final store = SettingsStore(_Backend(), ownerId: 'mia');
      addTearDown(() {
        store.dispose();
        presence.dispose();
      });
      await _show(
        tester,
        SettingsScreen(
          presence: presence,
          store: store,
          onClose: () {},
          onSwitchTutor: () => true,
          onSignOut: () async {},
        ),
        textScale: textScale,
      );
    }

    /// The tutor's box on the stage, as the plain stage lays it out.
    Future<Rect> stageBox(WidgetTester tester) async {
      await _show(tester, const LiveTutorScreen());
      await tester.pump();
      return tester.getRect(_face);
    }

    testWidgets('from the menu, the portrait is in its slot from the first '
        'frame', (tester) async {
      final home = await stageBox(tester);
      await settings(tester);
      final slot = _onScreen(_geometry().slot);
      for (var t = 0; t < 1000; t += 16) {
        await tester.pump(const Duration(milliseconds: 16));
        final circle = _circle(tester.getRect(_face), home);
        expect(circle.top, closeTo(slot.top, 0.01));
        expect(circle.width, closeTo(slot.width, 0.01));
      }
    });

    testWidgets('from the carousel, the tutor comes big and goes up into the '
        'portrait as the page comes in', (tester) async {
      final home = await stageBox(tester);
      await settings(tester, place: null);
      await tester.pump();
      expect(tester.getRect(_face), home);
      await _frames(tester, 1000);
      final circle = _circle(tester.getRect(_face), home);
      expect(circle.top, closeTo(_onScreen(_geometry().slot).top, 0.01));
    });

    testWidgets('scrolled, the portrait goes up into the bar with the name '
        'and "Tutor wechseln" beside it; back down at the top', (tester) async {
      final home = await stageBox(tester);
      await settings(tester);
      await _frames(tester, 1400);
      expect(find.byTooltip(SettingsScreen.switchTutor), findsNothing);
      final list = find.byType(Scrollable).last;
      await tester.drag(list, const Offset(0, -300));
      await _frames(tester, 600);
      final circle = _circle(tester.getRect(_face), home);
      final bar = _onScreen(_geometry().barSlot);
      expect(circle.left, closeTo(bar.left, 0.01));
      expect(circle.top, closeTo(bar.top, 0.01));
      expect(circle.width, closeTo(bar.width, 0.01));
      expect(find.byTooltip(SettingsScreen.switchTutor), findsOneWidget);
      await tester.drag(list, const Offset(0, 600));
      await _frames(tester, 600);
      final back = _circle(tester.getRect(_face), home);
      expect(back.top, closeTo(_onScreen(_geometry().slot).top, 0.01));
    });

    testWidgets('golden: scrolled, the portrait in the bar', (tester) async {
      await settings(tester);
      await _frames(tester, 1400);
      await tester.drag(find.byType(Scrollable).last, const Offset(0, -300));
      await _frames(tester, 3000);
      await expectLater(
        find.byType(SettingsScreen),
        matchesGoldenFile('goldens/settings_scrolled.png'),
      );
    });
  });
}
