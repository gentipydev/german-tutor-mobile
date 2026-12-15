import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/live/viseme_track.dart';
import 'package:german_tutor_mobile/live/voice_clip.dart';
import 'package:german_tutor_mobile/screens/tutor_choice_screen.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/tutors/tutor.dart';
import 'package:german_tutor_mobile/tutors/tutor_figure.dart';
import 'package:german_tutor_mobile/tutors/tutors.dart';
import 'package:german_tutor_mobile/widgets/greeting_words.dart';
import 'package:german_tutor_mobile/widgets/progress_dot.dart';
import 'package:german_tutor_mobile/widgets/spoken_text.dart';
import 'package:german_tutor_mobile/widgets/tutor_character.dart';
import 'package:german_tutor_mobile/widgets/tutor_presence.dart';

/// What the tutors' recorded voices are doing: which clip each was asked to
/// play, and which are sounding now. Two never may at once.
class _Voices {
  final made = <_Voice>[];
  final sounding = <_Voice>{};
  final played = <String>[];
  final faded = <String>[];
  var most = 0;

  VoiceClip make(String asset, TutorLipSync lipSync, {VisemeTrack? track}) =>
      _Voice(this, asset, lipSync, track: track);
}

/// A silent recording: it runs its cues on the clock, as if it played.
class _Voice extends VoiceClip {
  _Voice(this.all, super.asset, super.lipSync, {super.track}) {
    all.made.add(this);
  }

  final _Voices all;
  final _timers = <Timer>[];

  @override
  Future<bool> load() async => true;

  @override
  Future<void> play({List<ClipCue> cues = const []}) async {
    all
      ..played.add(asset)
      ..sounding.add(this);
    if (all.sounding.length > all.most) all.most = all.sounding.length;
    final end = cues.isEmpty
        ? Duration.zero
        : cues.map((c) => c.at).reduce((a, b) => a > b ? a : b);
    for (final cue in cues) {
      _timers.add(Timer(cue.at, cue.run));
    }
    _timers.add(Timer(end, () => all.sounding.remove(this)));
  }

  void _quiet() {
    all.sounding.remove(this);
    for (final timer in _timers) {
      timer.cancel();
    }
  }

  @override
  Future<void> fadeOut() async {
    all.faded.add(asset);
    _quiet();
  }

  @override
  Future<void> stop() async => _quiet();

  @override
  Future<void> dispose() async => _quiet();
}

/// The haptics felt, in order.
List<String> _feel(WidgetTester tester) {
  final felt = <String>[];
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    SystemChannels.platform,
    (call) async {
      if (call.method == 'HapticFeedback.vibrate') {
        felt.add('${call.arguments}');
      }
      return null;
    },
  );
  addTearDown(
    () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      null,
    ),
  );
  return felt;
}

class _Page {
  _Page(this.tutors, this.voices);

  final List<TutorPresence> tutors;
  final _Voices voices;
  final chosen = <Tutor>[];
  var back = 0;
}

/// The carousel with [tutors] (Nico and Emma unless given), on a phone at
/// [hour] o'clock.
Future<_Page> _open(
  WidgetTester tester, {
  List<Tutor>? tutors,
  int first = 0,
  ChoiceArrival arrival = ChoiceArrival.opening,
  int? current,
  bool nudges = true,
  bool reduceMotion = false,
  bool screenReader = false,
  Size size = const Size(440, 956),
  double textScale = 1,
  int hour = 14,
}) async {
  tester.view.physicalSize = size * 3;
  tester.view.devicePixelRatio = 3;
  tester.view.padding = const FakeViewPadding(top: 62 * 3, bottom: 34 * 3);
  addTearDown(tester.view.reset);
  final presences = [
    for (final tutor in tutors ?? Tutors.all) TutorPresence(tutor: tutor),
  ];
  for (final p in presences) {
    addTearDown(p.dispose);
  }
  final page = _Page(presences, _Voices());
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          disableAnimations: reduceMotion,
          accessibleNavigation: screenReader,
          textScaler: TextScaler.linear(textScale),
        ),
        child: child!,
      ),
      home: TutorChoiceScreen(
        tutors: presences,
        first: first,
        arrival: arrival,
        current: current == null ? null : presences[current],
        onBack: current == null ? null : () => page.back++,
        nudges: nudges,
        onChosen: (p) => page.chosen.add(p.tutor),
        clock: () => DateTime(2026, 12, 14, hour),
        voice: page.voices.make,
      ),
    ),
  );
  return page;
}

/// [ms] of 16 ms frames.
Future<void> _frames(WidgetTester tester, int ms) async {
  for (var t = 0; t < ms; t += 16) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

/// A swipe across the page: to the next tutor ([left]) or the one before.
Future<void> _swipe(WidgetTester tester, {bool left = true}) async {
  final from = left ? const Offset(380, 400) : const Offset(60, 400);
  await tester.dragFrom(from, Offset(left ? -260 : 260, 0));
  await tester.pump();
}

/// The opening through the first greeting.
Future<void> _greeted(WidgetTester tester) => _frames(tester, 6500);

String _button(Tutor tutor) => 'Mit ${tutor.name} lernen';

void main() {
  final nico = Tutors.nico, emma = Tutors.emma;

  testWidgets('it opens on the first tutor, who greets as the sign-in page '
      'did: the others are there and silent', (tester) async {
    final page = await _open(tester);
    await _frames(tester, 1900);
    expect(page.voices.played, isEmpty, reason: 'he notices the learner first');
    await _frames(tester, 300);
    final hello = nico.lines.greetings.at(DateTime(2026, 12, 14, 14));
    expect(page.voices.played, [hello.aloneClip]);
    await _greeted(tester);
    expect(page.voices.played, [hello.aloneClip], reason: 'Emma stays silent');
    // Both are on the page, each with their own face.
    final faces = tester
        .widgetList<TutorCharacter>(find.byType(TutorCharacter))
        .toList();
    expect(
      faces.map((f) => f.figure),
      unorderedEquals([nico.figure, emma.figure]),
    );
    expect(faces.every((f) => f.travels), isTrue);
    expect(find.text(_button(nico)), findsOneWidget);
    expect(find.text(nico.teaches), findsOneWidget);
    expect(find.text('Learn with Nico'), findsOneWidget);
  });

  testWidgets('his words wait in a faint ink and light up as he says them; '
      'his name is readable from the start', (tester) async {
    await _open(tester);
    await _frames(tester, 1600);
    SpokenText greeting() => tester.widget<SpokenText>(
      find.descendant(
        of: find.byType(GreetingWord).first,
        matching: find.byType(SpokenText),
      ),
    );
    expect(greeting().said!.value, 0);
    final name = find.text('Nico.');
    expect(name, findsOneWidget);
    expect(
      find.ancestor(of: name, matching: find.byType(AnimatedOpacity)),
      findsNothing,
      reason: 'never dimmed',
    );
    await _greeted(tester);
    expect(greeting().said!.value, 4); // "Hallo! Ich bin Nico."
  });

  testWidgets('a swipe brings the next one to the middle: the button, the '
      'dots and the words follow; once the row rests she greets, and it is '
      'felt', (tester) async {
    final felt = _feel(tester);
    final page = await _open(tester);
    await _greeted(tester);
    await _swipe(tester);
    await _frames(tester, 700);
    expect(find.text(_button(emma)), findsOneWidget);
    expect(find.text(emma.teaches), findsOneWidget);
    final dots = tester.widget<ProgressDots>(find.byType(ProgressDots));
    expect(dots.marks, [StepMark.waiting, StepMark.current]);
    expect(felt, ['HapticFeedbackType.lightImpact']);
    await _frames(tester, 400);
    final hers = emma.lines.greetings.at(DateTime(2026, 12, 14, 14));
    expect(page.voices.played.last, hers.aloneClip);
    expect(page.voices.most, 1);
  });

  testWidgets('swiping away from someone speaking fades them out at once; '
      'fast swipes never stack two voices', (tester) async {
    final page = await _open(tester);
    await _frames(tester, 2300); // he has started
    expect(page.voices.sounding, hasLength(1));
    await _swipe(tester);
    expect(page.voices.faded, hasLength(1));
    expect(page.voices.sounding, isEmpty);
    // Back and forth, faster than anyone settles to greet.
    for (final left in [false, true, false, true]) {
      await _frames(tester, 150);
      await _swipe(tester, left: left);
    }
    await _frames(tester, 3000);
    expect(page.voices.most, 1);
    // Only where the row came to rest.
    expect(
      page.voices.played.last,
      emma.lines.greetings.at(DateTime(2026, 12, 14, 14)).aloneClip,
    );
    expect(page.voices.played, hasLength(2));
  });

  testWidgets('a tap on a neighbour brings them over', (tester) async {
    final page = await _open(tester);
    await _greeted(tester);
    await tester.tapAt(const Offset(432, 380));
    await _frames(tester, 1200);
    expect(find.text(_button(emma)), findsOneWidget);
    expect(page.voices.played, hasLength(2));
  });

  group('the nudge', () {
    testWidgets('a moment after the first greeting the next one leans in '
        'once, and back', (tester) async {
      await _open(tester);
      // (The one in the middle is drawn last.)
      final face = find.byType(TutorCharacter).last;
      await _frames(tester, 2500);
      final middle = tester.getCenter(face).dx;
      final leans = <double>[];
      for (var t = 0; t < 9000; t += 50) {
        await tester.pump(const Duration(milliseconds: 50));
        leans.add(tester.getCenter(face).dx - middle);
      }
      final most = leans.reduce((a, b) => a < b ? a : b);
      expect(most, lessThan(-30), reason: 'the row moves toward Emma');
      final at = leans.indexOf(most);
      expect(leans.last, closeTo(0, 0.5));
      // Once: still from a little after it.
      expect(leans.skip(at + 30).every((lean) => lean.abs() < 0.5), isTrue);
    });

    for (final (why, open) in [
      ('after a swipe', (WidgetTester t) => _open(t)),
      (
        'for someone who has chosen before',
        (WidgetTester t) => _open(t, nudges: false),
      ),
      ('with reduce motion', (WidgetTester t) => _open(t, reduceMotion: true)),
      (
        'with a screen reader',
        (WidgetTester t) => _open(t, screenReader: true),
      ),
    ]) {
      testWidgets('none $why', (tester) async {
        await open(tester);
        await _frames(tester, 2500);
        if (why == 'after a swipe') {
          await _swipe(tester);
          await _swipe(tester, left: false);
        }
        await _greeted(tester);
        final before = tester.getCenter(find.byType(TutorCharacter).last);
        for (var i = 0; i < 40; i++) {
          await tester.pump(const Duration(milliseconds: 100));
          expect(
            tester.getCenter(find.byType(TutorCharacter).last),
            before,
            reason: 'at ${i * 100} ms',
          );
        }
      });
    }
  });

  group('choosing', () {
    testWidgets('the button takes whoever is in the middle: it is felt, the '
        'others step out, and the tutor goes on, their greeting and name '
        'exactly where they were', (tester) async {
      final felt = _feel(tester);
      final page = await _open(tester);
      await _greeted(tester);
      final greeting = tester.getRect(find.byType(GreetingWord).last);
      final name = tester.getRect(find.byType(Introduction).last);
      final face = tester.getRect(find.byType(TutorCharacter).last);
      await tester.tap(find.text(_button(nico)));
      await tester.pump();
      expect(felt.last, 'HapticFeedbackType.mediumImpact');
      await _frames(tester, 600);
      expect(page.chosen, [nico]);
      expect(page.tutors.first.handedOverMood, TutorMood.neutral);
      expect(tester.getRect(find.byType(GreetingWord).last), greeting);
      expect(tester.getRect(find.byType(Introduction).last), name);
      expect(tester.getRect(find.byType(TutorCharacter).last), face);
      // Emma has stepped out: drawn, but not to be seen.
      final emmaInk = tester
          .widget<Opacity>(
            find
                .ancestor(
                  of: find.byType(TutorCharacter).first,
                  matching: find.byType(Opacity),
                )
                .first,
          )
          .opacity;
      expect(emmaInk, closeTo(1 / 255, 1e-9));
    });

    testWidgets('chosen mid-swipe: whoever is nearer, brought to the middle', (
      tester,
    ) async {
      final page = await _open(tester);
      await _greeted(tester);
      final gesture = await tester.startGesture(const Offset(380, 400));
      await gesture.moveBy(const Offset(-40, 0));
      await gesture.moveBy(const Offset(-200, 0));
      await tester.pump();
      await gesture.up();
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(find.text(_button(emma)));
      await _frames(tester, 900);
      expect(page.chosen, [emma]);
      final face = tester.getRect(find.byType(TutorCharacter).last);
      expect(face.center.dx, closeTo(220, 0.01));
    });
  });

  testWidgets('screen readers hear who is in the middle, and can go on to '
      'the next and back', (tester) async {
    final semantics = tester.ensureSemantics();
    final page = await _open(tester);
    await _greeted(tester);
    final row = find.byWidgetPredicate(
      (w) => w is Semantics && w.properties.attributedValue != null,
    );
    String value() =>
        tester.widget<Semantics>(row).properties.attributedValue!.string;
    expect(value(), 'Nico, Tutor, 1 von 2');
    tester.widget<Semantics>(row).properties.onIncrease!();
    await _frames(tester, 1300);
    expect(value(), 'Emma, Tutorin, 2 von 2');
    expect(tester.widget<Semantics>(row).properties.onIncrease, isNull);
    tester.widget<Semantics>(row).properties.onDecrease!();
    await _frames(tester, 1300);
    expect(value(), 'Nico, Tutor, 1 von 2');
    expect(page.voices.most, 1);
    semantics.dispose();
  });

  testWidgets('with reduce motion the row doesn\'t slide: one fades out, the '
      'next in, in place; each says hello at once', (tester) async {
    final page = await _open(tester, reduceMotion: true);
    await tester.pump();
    expect(page.voices.played, hasLength(1));
    await _frames(tester, 4000);
    final middle = tester.getCenter(find.byType(TutorCharacter).last);
    await tester.dragFrom(const Offset(380, 400), const Offset(-60, 0));
    for (var i = 0; i < 25; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      // Nobody is anywhere but in their places.
      for (final face in tester.widgetList<TutorCharacter>(
        find.byType(TutorCharacter),
      )) {
        final x = tester.getCenter(find.byWidget(face)).dx;
        expect(
          (x - middle.dx).abs() < 0.5 || (x - middle.dx).abs() > 200,
          isTrue,
        );
      }
    }
    await _frames(tester, 800);
    expect(find.text(_button(emma)), findsOneWidget);
    expect(page.voices.played, hasLength(2));
  });

  group('from another page', () {
    testWidgets('back from the sign-in page: the tutor stays as they are, '
        'their greeting and name there at once, lit; nobody says hello', (
      tester,
    ) async {
      final page = await _open(tester, arrival: ChoiceArrival.back);
      await tester.pump();
      final greeting = find.byType(GreetingWord).first;
      final words = tester.widget<SpokenText>(
        find.descendant(of: greeting, matching: find.byType(SpokenText)),
      );
      expect(words.said!.value, greaterThanOrEqualTo(1));
      expect(tester.getRect(greeting).height, greaterThan(40));
      await _frames(tester, 5000);
      expect(page.voices.played, isEmpty);
    });

    testWidgets('"Tutor wechseln": whoever teaches keeps the learner with '
        '"Bei Nico bleiben"; back goes back once he is in the middle', (
      tester,
    ) async {
      final page = await _open(
        tester,
        arrival: ChoiceArrival.switching,
        current: 0,
        nudges: false,
      );
      await _frames(tester, 1500);
      expect(find.text('Bei Nico bleiben'), findsOneWidget);
      expect(find.text('Stay with Nico'), findsOneWidget);
      await _swipe(tester);
      await _frames(tester, 1200);
      expect(find.text(_button(emma)), findsOneWidget);
      // Back: Nico comes to the middle again first.
      await tester.tap(find.byTooltip('Zurück'));
      await _frames(tester, 900);
      expect(page.back, 1);
      expect(page.chosen, isEmpty);
      expect(
        tester.getCenter(find.byType(TutorCharacter).last).dx,
        closeTo(220, 0.01),
      );
      expect(
        tester.widget<TutorCharacter>(find.byType(TutorCharacter).last).figure,
        nico.figure,
      );
    });

    testWidgets('"Tutor wechseln", then the other one: chosen', (tester) async {
      final page = await _open(
        tester,
        arrival: ChoiceArrival.switching,
        current: 0,
        nudges: false,
      );
      await _frames(tester, 1500);
      await _swipe(tester);
      await _frames(tester, 1500);
      await tester.tap(find.text(_button(emma)));
      await _frames(tester, 900);
      expect(page.chosen, [emma]);
      expect(page.back, 0);
    });
  });

  testWidgets('a third tutor and a fourth are only data: at most three faces '
      'at a time, and each greets with their own lines', (tester) async {
    Tutor madeUp(String id, String name, Tutor like) => Tutor(
      id: id,
      name: name,
      gender: like.gender,
      teaches: 'Ruhig und klar.',
      teachesEn: 'Calm and clear.',
      figure: TutorFigure('assets/rive/$id.riv'),
      outline: like.outline,
      voice: like.voice,
      clips: like.clips,
      lines: like.lines,
    );
    final page = await _open(
      tester,
      tutors: [
        nico,
        emma,
        madeUp('max', 'Max', nico),
        madeUp('lea', 'Lea', emma),
      ],
    );
    await _greeted(tester);
    expect(find.byType(TutorCharacter), findsNWidgets(2));
    await _swipe(tester);
    await _frames(tester, 1500);
    expect(find.byType(TutorCharacter), findsNWidgets(3));
    await _swipe(tester);
    await _frames(tester, 1500);
    expect(find.text('Mit Max lernen'), findsOneWidget);
    expect(find.text('Ich'), findsWidgets);
    expect(find.text('Max.'), findsOneWidget);
    expect(find.byType(TutorCharacter), findsNWidgets(3));
    await _swipe(tester);
    await _frames(tester, 1500);
    expect(find.byType(TutorCharacter), findsNWidgets(2));
    expect(find.text('Mit Lea lernen'), findsOneWidget);
    expect(tester.widget<ProgressDots>(find.byType(ProgressDots)).marks, [
      StepMark.waiting,
      StepMark.waiting,
      StepMark.waiting,
      StepMark.current,
    ]);
    expect(page.voices.most, 1);
    expect(page.voices.played, hasLength(4));
  });

  for (final (name, size, scale) in [
    ('a small phone', const Size(375, 667), 1.0),
    ('a small phone with large text', const Size(375, 667), 1.6),
    ('a large phone with very large text', const Size(440, 956), 2.0),
  ]) {
    testWidgets('on $name everything fits: the button on the page', (
      tester,
    ) async {
      await _open(tester, size: size, textScale: scale);
      await _greeted(tester);
      expect(tester.takeException(), isNull);
      final button = tester.getRect(find.byType(FilledButton));
      expect(button.bottom, lessThanOrEqualTo(size.height - 34));
      expect(
        button.top,
        greaterThan(tester.getRect(find.byType(Introduction).last).bottom),
      );
      // The name keeps the sign-in page's size.
      expect(
        tester.renderObject<RenderBox>(find.text('Nico.')).size.height,
        greaterThan(25 * scale * 0.9),
      );
    });
  }
}
