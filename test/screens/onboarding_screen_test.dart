import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/live/viseme_track.dart';
import 'package:german_tutor_mobile/live/voice_clip.dart';
import 'package:german_tutor_mobile/screens/onboarding_lines.dart';
import 'package:german_tutor_mobile/screens/onboarding_screen.dart';
import 'package:german_tutor_mobile/screens/spoken_progress.dart';
import 'package:german_tutor_mobile/screens/spoken_words.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/theme/app_tokens.dart';
import 'package:german_tutor_mobile/widgets/answer_chip.dart';
import 'package:german_tutor_mobile/widgets/exam_date.dart';
import 'package:german_tutor_mobile/widgets/progress_dot.dart';
import 'package:german_tutor_mobile/widgets/speech_bubble.dart';
import 'package:german_tutor_mobile/widgets/spoken_text.dart';
import 'package:german_tutor_mobile/widgets/tutor_character.dart';
import 'package:german_tutor_mobile/widgets/tutor_life.dart';
import 'package:german_tutor_mobile/widgets/tutor_orb.dart';
import 'package:german_tutor_mobile/widgets/tutor_presence.dart';
import 'package:german_tutor_mobile/widgets/tutor_stage.dart';

/// Stands in for Nico's recorded voice: silent, it notes what it's asked,
/// and runs the cues it's given on the clock, as if the clip played from
/// the moment it's asked to (unless it [stalls]). It [loads] at once, or when
/// [loading] completes.
class _FakeVoice extends VoiceClip {
  _FakeVoice(
    super.asset,
    super.lipSync, {
    super.track,
    this.loads = true,
    this.stalls = false,
    this.loading,
  });

  final bool loads;
  final bool stalls;
  final Future<bool>? loading;
  final calls = <String>[];
  final _playing = <Timer>[];

  @override
  Future<bool> load() async {
    calls.add('load');
    return await loading ?? loads;
  }

  @override
  Future<void> play({List<ClipCue> cues = const []}) async {
    calls.add('play');
    if (stalls) return;
    for (final cue in cues) {
      _playing.add(Timer(cue.at, cue.run));
    }
  }

  void _quiet() {
    for (final timer in _playing) {
      timer.cancel();
    }
  }

  @override
  Future<void> stop() async {
    calls.add('stop');
    _quiet();
  }

  @override
  Future<void> dispose() async {
    calls.add('dispose');
    _quiet();
  }
}

// The screen's timeline (see _OnboardingScreenState).
const _breathMs = 900; // the bridge, after the hand-over
const _bridgeSpeakMs = 300; // the bridge's line, after its start
const _offersLeadMs = 100; // its answers, before "Darf"
// Both answers coming in.
final _offersInMs = (AppMotion.enter + AppMotion.enterStep).inMilliseconds;
const _speakMs = 450; // its line, after its start
const _clearMs = 400; // words leaving
const _nextMs = 600; // the first question, after the bridge's answer
const _eyesUpMs = 260; // his eyes on the learner, after an answer
const _takeInMs = 420; // his reply, after the answer
const _askHoldMs = 500; // curious a moment after a question, then choosing
const _lookDownMinMs = 4000; // his looks down at the answers, every 4…
const _lookDownMaxMs = 6000; // …to 6 s
const _reactionGapMs = 1500; // a tap's reaction, after the last gesture
const _afterReplyMs = 550; // the page going on, after a reply
const _afterClosingMs = 650; // the same after the closing line
const _settleAfterClosingMs = 200; // he settles this soon after the closing
const _aheadMs = 600; // a tap goes on, after the closing line's words start
const _stallMs = 500;
const _patienceMs = 600; // how long a line may keep the page waiting
const _replyInMs = 200; // his reply's bubble coming in

/// When the bridge's line starts, its answers start coming in and they're
/// all in (and take taps), in ms after the hand-over.
const _bridgeClip = _breathMs + _bridgeSpeakMs;
final _offersFrom =
    _bridgeClip + OnboardingLine.bridge.chipsAt! - _offersLeadMs;
final _offersIn = _offersFrom + _offersInMs;

const _full = 'Klar, gerne!';
const _brief = 'Nur kurz mein Niveau';

/// His reply to the level [label] stands for.
OnboardingLine _replyTo(String label) =>
    OnboardingLine.levelReplies[CefrLevel.values.singleWhere(
      (level) => level.label == label,
    )]!;

/// His reply to the level [label] stands for when it's all he asked: the
/// closing line too.
OnboardingLine _closingTo(String label) =>
    OnboardingLine.levelClosings[CefrLevel.values.singleWhere(
      (level) => level.label == label,
    )]!;

/// His reply to the goals for a learner of the level [label] stands for.
OnboardingLine _goalsReplyTo(String label) =>
    OnboardingLine.goalsReplies[CefrLevel.values.singleWhere(
      (level) => level.label == label,
    )]!;

/// The default learner's: A2.
final _goalsReply = _goalsReplyTo('A2 · Einfache Sätze');

/// The page, a hand-over from the welcome ([presence] arrives smiling), on
/// a phone-sized view; the clips it makes, by asset.
class _Page {
  _Page(this.presence, this.voices, this.done);

  final TutorPresence presence;
  final Map<String, _FakeVoice> voices;
  final List<LearnerProfile> done;

  _FakeVoice voice(OnboardingLine line) => voices[line.clip]!;
}

/// The gestures taps get, as the test lists them, one tap after another; a
/// nod for each once they run out. (The page's own vary at random.)
class _Taps extends TapReactions {
  _Taps(this.script);

  final List<List<TutorGesture>> script;
  int _next = 0;

  @override
  List<TutorGesture> next({bool yes = false}) =>
      _next < script.length ? script[_next++] : TapReactions.nod;
}

Future<_Page> _open(
  WidgetTester tester, {
  List<List<TutorGesture>> taps = const [],
  bool loads = true,
  bool stalls = false,
  Future<bool>? Function(String asset)? loading,
  bool reduceMotion = false,
  bool handedOver = true,
  Size size = const Size(440, 956),
  double textScale = 1,
  ThemeData? theme,
}) async {
  tester.view.physicalSize = size * 3;
  tester.view.devicePixelRatio = 3;
  tester.view.padding = const FakeViewPadding(top: 62 * 3, bottom: 34 * 3);
  addTearDown(tester.view.reset);
  final presence = TutorPresence();
  addTearDown(presence.dispose);
  // The welcome hands him over settled into a friendly, encouraging face.
  if (handedOver) presence.handedOverMood = TutorMood.encouraging;
  final voices = <String, _FakeVoice>{};
  final done = <LearnerProfile>[];
  await tester.pumpWidget(
    MaterialApp(
      theme: theme ?? AppTheme.light,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          disableAnimations: reduceMotion,
          textScaler: TextScaler.linear(textScale),
        ),
        child: child!,
      ),
      home: OnboardingScreen(
        presence: presence,
        onDone: done.add,
        taps: _Taps(taps),
        voice: (asset, lipSync, {VisemeTrack? track}) =>
            voices[asset] = _FakeVoice(
              asset,
              lipSync,
              track: track,
              loads: loads,
              stalls: stalls,
              loading: loading?.call(asset),
            ),
      ),
    ),
  );
  await tester.pump(); // the clips load
  return _Page(presence, voices, done);
}

/// Pumps frame by frame (16 ms) until [ms], given it's [now]: the page
/// moves on from step to step as its animations end, so it needs frames.
Future<int> _until(WidgetTester tester, int now, int ms) async {
  var t = now;
  while (t < ms) {
    final step = math.min(16, ms - t);
    await tester.pump(Duration(milliseconds: step));
    t += step;
  }
  return ms;
}

/// Pumps frame by frame until [text] (a step's words) shows, given it's
/// [now]; returns the time it came, when that step started.
Future<int> _untilShown(WidgetTester tester, int now, String text) async {
  var t = now;
  while (find.text(text).evaluate().isEmpty) {
    await tester.pump(const Duration(milliseconds: 16));
    t += 16;
    if (t - now > 12000) fail('"$text" never came');
  }
  return t;
}

/// How far [finder] has faded in (its least faded-in ancestor).
double _opacity(WidgetTester tester, Finder finder) => tester
    .widgetList<FadeTransition>(
      find.ancestor(of: finder, matching: find.byType(FadeTransition)),
    )
    .map((f) => f.opacity.value)
    .fold(1.0, (a, b) => a < b ? a : b);

TutorCharacter _face(WidgetTester tester) =>
    tester.widget<TutorCharacter>(find.byType(TutorCharacter));

Finder _chip(String label) =>
    find.byWidgetPredicate((w) => w is AnswerChip && w.label == label);

AnswerChip _chipWidget(WidgetTester tester, String label) =>
    tester.widget<AnswerChip>(_chip(label));

final _weiter = find.text('Weiter');

/// Records the face's gestures from now on (all of them: login and intro
/// make no flare).
List<TutorGesture> _gestures(WidgetTester tester) {
  final gestures = <TutorGesture>[];
  final sub = _face(tester).gestures!.listen(gestures.add);
  addTearDown(sub.cancel);
  return gestures;
}

/// Pumps frame by frame until [ms], given it's [now], moving [look] on with
/// the frames as his face does in the app (it doesn't load in these tests):
/// a look's own steps (a look down's return) come with its frames.
Future<int> _untilLooking(
  WidgetTester tester,
  TutorLook look,
  int now,
  int ms,
) async {
  var t = now;
  while (t < ms) {
    final step = math.min(16, ms - t);
    await tester.pump(Duration(milliseconds: step));
    look.advance(Duration(milliseconds: step));
    t += step;
  }
  // (A moment already passed stays passed: the clock never runs back, in
  // whichever order a take puts them.)
  return math.max(now, ms);
}

/// When [look] is down at the answers (the lids follow: a look down).
bool _lookingDown(TutorLook look) =>
    look.activeSource == TutorLookSource.event && look.target.dy < -0.3;

/// Waits, from [now], for the bridge's answers to be in, picks [offer] and
/// waits for the first question to start; returns the time it did.
Future<int> _toLevel(
  WidgetTester tester,
  int now, {
  String offer = _full,
}) async {
  final picked = await _until(tester, now, math.max(now, _offersIn));
  await tester.tap(_chip(offer));
  await tester.pump();
  final start = await _untilShown(tester, picked, OnboardingLine.level.text);
  expect(
    start - picked,
    inInclusiveRange(_nextMs + _clearMs, _nextMs + _clearMs + 50),
  );
  return start;
}

/// The Semantics widgets on screen that speak English.
Iterable<Semantics> _english(WidgetTester tester) => tester
    .widgetList<Semantics>(find.byType(Semantics))
    .where(
      (s) =>
          s.properties.attributedLabel?.attributes.any(
            (a) => a is LocaleStringAttribute && a.locale.languageCode == 'en',
          ) ??
          false,
    );

/// Picks [level] at [now] (its question is up), lets him take it in and
/// reply, and waits for the second question to start; returns the time it
/// did. [late] is how late his reply ends (a voice that stalls).
/// What the page says in English to screen readers, in order: each hint,
/// and each answer's English (an answer says its German first).
List<String> _englishSaid(WidgetTester tester) => [
  for (final semantics in _english(tester))
    for (final a in semantics.properties.attributedLabel!.attributes)
      if (a is LocaleStringAttribute && a.locale.languageCode == 'en')
        semantics.properties.attributedLabel!.string
            .substring(a.range.start, a.range.end)
            .replaceFirst(RegExp(r'^, '), ''),
];

Future<int> _answerLevel(
  WidgetTester tester,
  int now, {
  String level = 'A2 · Einfache Sätze',
  int late = 0,
}) async {
  await tester.tap(_chip(level));
  await tester.pump();
  final start = await _untilShown(tester, now, OnboardingLine.native.text);
  final beats =
      _takeInMs + _replyTo(level).end + late + _afterReplyMs + _clearMs;
  expect(start - now, inInclusiveRange(beats, beats + 60));
  return _answerNative(tester, start);
}

/// Picks the native language once its question, up at [now], has settled, and
/// waits for the goals to start; returns the time they did.
Future<int> _answerNative(
  WidgetTester tester,
  int now, {
  String own = 'Shqip',
}) => _answerWordless(tester, now, own, OnboardingLine.goals.text);

/// Picks [answer] to a question that gets no words of his, up at [now], and
/// waits for [next] to show; returns the time it did.
Future<int> _answerWordless(
  WidgetTester tester,
  int now,
  String answer,
  String next,
) async {
  final picked = await _until(tester, now, now + 1000);
  await tester.tap(_chip(answer));
  await tester.pump();
  final start = await _untilShown(tester, picked, next);
  expect(
    start - picked,
    inInclusiveRange(_nextMs + _clearMs, _nextMs + _clearMs + 50),
  );
  return start;
}

/// Picks [answer] and "Weiter" at [now] (the question takes several), lets
/// him take them in and say [reply], and waits for [next] to show; returns
/// the time it did.
Future<int> _answerSeveral(
  WidgetTester tester,
  int now,
  String answer,
  OnboardingLine reply,
  String next,
) async {
  await tester.tap(_chip(answer));
  var t = await _until(tester, now, now + 400);
  await tester.tap(_weiter);
  await tester.pump();
  final pressed = t;
  t = await _untilShown(tester, t, next);
  final beats = _takeInMs + reply.end + _afterReplyMs + _clearMs;
  expect(t - pressed, inInclusiveRange(beats, beats + 80));
  return t;
}

/// Answers the first two questions from [now] (its question is up) and waits
/// for the third to settle; returns the time it has.
Future<int> _toStyles(WidgetTester tester, int now) async {
  var t = await _answerLevel(tester, now);
  t = await _until(tester, t, t + 800);
  t = await _answerSeveral(
    tester,
    t,
    'Reisen',
    _goalsReply,
    OnboardingLine.style.text,
  );
  return _until(tester, t, t + 4000);
}

/// Taps the page where there's no answer: on Nico's chest.
Future<void> _tapAnywhere(WidgetTester tester) async {
  await tester.tapAt(tester.getCenter(find.byType(TutorCharacter)));
  await tester.pump();
}

/// The speech bubble [text] is in (none if it isn't in one).
Finder _bubbleOf(String text) =>
    find.ancestor(of: find.text(text), matching: find.byType(SpeechBubble));

/// How far in the bubble holding [text] is; null if [text] isn't in one.
double? _shown(WidgetTester tester, String text) {
  final bubble = _bubbleOf(text);
  if (bubble.evaluate().isEmpty) return null;
  return tester.widget<SpeechBubble>(bubble).shown.value;
}

/// How big the bubble holding [text] is drawn, for its laid-out size.
double _bubbleScale(WidgetTester tester, String text) {
  final box = find
      .descendant(of: _bubbleOf(text), matching: find.byType(DecoratedBox))
      .first;
  return tester.getRect(box).width / tester.getSize(box).width;
}

/// One frame of a reply's bubble: when, and how far in it was (null: gone).
typedef _Frame = ({int at, double? shown});

/// Pumps frame by frame from [now] until [over], noting at each frame how
/// far in the bubble holding [reply] is, and that it's the only bubble on
/// the page; returns the time it was over.
Future<int> _watchBubble(
  WidgetTester tester,
  int now,
  String reply,
  bool Function() over,
  List<_Frame> frames,
) async {
  var t = now;
  while (true) {
    final bubbles = find.byType(SpeechBubble).evaluate().length;
    expect(bubbles, _bubbleOf(reply).evaluate().length, reason: 'at $t');
    frames.add((at: t, shown: _shown(tester, reply)));
    if (over()) return t;
    await tester.pump(const Duration(milliseconds: 16));
    t += 16;
    if (t - now > 20000) fail('"$reply" never went');
  }
}

/// A reply's bubble, [frames] from before it came until what follows: it
/// came in, from nothing and from 0.97 at its tail, over [_replyInMs],
/// stayed, and went out over the words' [_clearMs], steadily, without a
/// jump, before what followed; returns when it came.
int _expectInAndOut(WidgetTester tester, List<_Frame> frames) {
  final shown = [
    for (final f in frames)
      if (f.shown != null) f,
  ];
  expect(shown, isNotEmpty);
  final came = shown.first.at;
  expect(shown.first.shown, lessThan(0.25), reason: 'it comes in softly');
  final whole = shown.firstWhere((f) => f.shown == 1).at;
  expect(whole - came, inInclusiveRange(_replyInMs - 32, _replyInMs + 16));
  for (var i = 1; shown[i].at <= whole; i++) {
    expect(shown[i].shown!, greaterThanOrEqualTo(shown[i - 1].shown!));
  }
  // Out: from its last frame whole on, it only fades, a little a frame,
  // to (nearly) nothing, and then it's gone.
  final out = shown.sublist(shown.lastIndexWhere((f) => f.shown == 1));
  expect(out.length, greaterThan(10));
  for (var i = 1; i < out.length; i++) {
    expect(out[i].shown!, lessThanOrEqualTo(out[i - 1].shown!));
    expect(out[i - 1].shown! - out[i].shown!, lessThan(0.2));
  }
  expect(out.last.shown, lessThan(0.05));
  expect(
    out.last.at - out.first.at,
    inInclusiveRange(_clearMs - 32, _clearMs + 16),
  );
  return came;
}

void main() {
  testWidgets('the breath: Nico arrives as the welcome left him, '
      'encouraging, and nothing new comes for a moment; no blink of the '
      'page\'s', (tester) async {
    final page = await _open(tester);
    expect(_face(tester).mood, TutorMood.encouraging);
    expect(_face(tester).calm, isTrue);
    expect(page.presence.look.natural, isTrue);
    expect(page.presence.look.autoGlances, isFalse);
    expect(page.presence.handedOverMood, isNull);
    expect(page.voices, hasLength(OnboardingLine.all.length));
    for (final voice in page.voices.values) {
      expect(voice.calls, ['load']);
    }
    final gestures = _gestures(tester);

    // No mic, no hint about it: the space under him is his words'.
    expect(find.byType(TutorOrb), findsNothing);
    expect(find.textContaining('Tap the mic'), findsNothing);

    const bridge = OnboardingLine.bridge;
    var now = await _until(tester, 0, _breathMs - 10);
    expect(gestures, isEmpty);
    expect(_opacity(tester, find.text(bridge.text)), 0);
    expect(_opacity(tester, find.text(bridge.hint!)), 0);
    expect(_opacity(tester, _chip(_full)), 0);
    expect(find.text(OnboardingLine.level.text), findsNothing);
    expect(_face(tester).mood, TutorMood.encouraging);
    expect(page.presence.look.activeSource, isNull); // on the learner

    // Then the bridge rises, its English under it.
    now = await _until(tester, now, _breathMs + 50);
    expect(_opacity(tester, find.text(bridge.text)), greaterThan(0));
    expect(
      _opacity(tester, find.text(bridge.hint!)),
      lessThan(_opacity(tester, find.text(bridge.text))),
    );
    expect(_opacity(tester, _chip(_full)), 0); // they come with his voice
    expect(page.voice(bridge).calls, ['load']);
    await _until(tester, now, 12000);
  });

  testWidgets('the bridge: he asks it encouraging, his eyes on the learner; '
      'its answers come in on "Darf"; one blink in its colon\'s pause; he '
      'turns curious for "kennenlernen?", then encouraging while the learner '
      'chooses, looking down at the answers every 4 to 6 s', (tester) async {
    final page = await _open(tester);
    final look = page.presence.look;
    var browLifts = 0;
    final sub = look.cues.listen((_) => browLifts++);
    addTearDown(sub.cancel);
    const line = OnboardingLine.bridge;
    final voice = page.voice(line);
    final gestures = _gestures(tester);

    var now = await _until(tester, 0, _bridgeClip + 10);
    expect(voice.calls, ['load', 'play']);
    expect(voice.track, same(line.mouth));
    expect(voice.lipSync, same(page.presence.lipSync));
    expect(_face(tester).mood, TutorMood.encouraging);
    expect(_face(tester).talking, isFalse); // the voice moves the mouth

    // No look down while he asks; one blink in the colon's pause.
    now = await _untilLooking(tester, look, now, _offersFrom - 10);
    expect(look.activeSource, isNot(TutorLookSource.event));
    expect(gestures, [TutorGesture.blink]);
    expect(_opacity(tester, _chip(_full)), 0);
    now = await _untilLooking(tester, look, now, _offersFrom + 50);
    expect(_opacity(tester, _chip(_full)), greaterThan(0));
    expect(
      _opacity(tester, _chip(_brief)),
      lessThan(_opacity(tester, _chip(_full))),
    );
    // Curious so that its tilt lands on "kennenlernen?", as the answers
    // finish coming in.
    final ask = _bridgeClip + line.askAt!;
    now = await _untilLooking(tester, look, now, ask - 10);
    expect(_face(tester).mood, TutorMood.encouraging);
    now = await _untilLooking(tester, look, now, ask + 10);
    expect(_face(tester).mood, TutorMood.asking);
    expect(look.activeSource, isNot(TutorLookSource.event));
    now = await _untilLooking(tester, look, now, _offersIn + 10);
    expect(_opacity(tester, _chip(_full)), 1);
    expect(_opacity(tester, _chip(_brief)), 1);
    expect(_weiter, findsNothing); // one answer: no "Weiter"

    // Asked: curious a moment longer, then encouraging while the learner
    // chooses, and a look down at the answers (no brow lift).
    final end = _bridgeClip + line.end;
    now = await _untilLooking(tester, look, now, end + _askHoldMs - 10);
    expect(_face(tester).mood, TutorMood.asking);
    expect(_lookingDown(look), isFalse);
    now = await _untilLooking(tester, look, now, end + _askHoldMs + 10);
    expect(_face(tester).mood, TutorMood.encouraging);
    expect(_lookingDown(look), isTrue);
    expect(look.headTarget.dy, lessThan(0)); // the head too, a share
    await tester.pump();
    expect(browLifts, 0);
    // Back to the learner after about 1.5 s.
    now = await _untilLooking(tester, look, now, end + _askHoldMs + 1700);
    expect(_lookingDown(look), isFalse);
    expect(look.target, Offset.zero);

    // Again every 4 to 6 s, for as long as it's open; never a gesture, no
    // idle glances.
    final downs = [end + _askHoldMs];
    var down = false;
    for (var t = now; t < end + 30000; t += 16) {
      now = await _untilLooking(tester, look, now, t);
      if (_lookingDown(look) && !down) downs.add(now);
      down = _lookingDown(look);
    }
    expect(downs.length, inInclusiveRange(5, 9));
    for (var k = 1; k < downs.length; k++) {
      expect(
        downs[k] - downs[k - 1],
        inInclusiveRange(_lookDownMinMs - 20, _lookDownMaxMs + 40),
      );
    }
    expect(gestures, [TutorGesture.blink]);
    expect(look.autoGlances, isFalse);
    expect(_face(tester).mood, TutorMood.encouraging);
    expect(find.byType(TutorOrb), findsNothing);
    expect(find.text(OnboardingLine.level.text), findsNothing);
  });

  testWidgets('"Klar, gerne!": he stops and nods (at once), and the first '
      'question comes a beat later; tapping it again does nothing', (
    tester,
  ) async {
    final page = await _open(tester);
    final look = page.presence.look;
    var now = await _until(tester, 0, _offersIn + 10);
    final gestures = _gestures(tester);
    final bridgeVoice = page.voice(OnboardingLine.bridge);
    expect(bridgeVoice.calls, ['load', 'play']); // still asking
    await tester.tap(_chip(_full));
    await tester.pump();
    final picked = now;
    expect(bridgeVoice.calls, ['load', 'play', 'stop']);
    // A glance at it (his eyes only).
    expect(look.activeSource, TutorLookSource.event);
    expect(look.headTarget, Offset.zero);
    expect(look.target, isNot(Offset.zero));
    expect(_chipWidget(tester, _full).selected, isTrue);
    expect(_chipWidget(tester, _brief).selected, isFalse);
    expect(_face(tester).mood, TutorMood.encouraging); // no Welcome beat
    expect(gestures, [TutorGesture.nod]);

    now = await _until(tester, now, picked + 100);
    await tester.tap(_chip(_full));
    await tester.pump();
    expect(gestures, [TutorGesture.nod]);

    // The beat isn't restarted: the bridge leaves on time.
    now = await _until(tester, now, picked + _nextMs - 10);
    expect(_opacity(tester, find.text(OnboardingLine.bridge.text)), 1);
    final start = await _untilShown(tester, now, OnboardingLine.level.text);
    expect(
      start - picked,
      inInclusiveRange(_nextMs + _clearMs, _nextMs + _clearMs + 50),
    );
    expect(find.text(OnboardingLine.bridge.text), findsNothing);

    // The first question: attentive (he settled back as the bridge's words
    // left), and no look down: his eyes come back to the learner once the
    // second tap's touch is over (1.5 s: his eyes follow a finger).
    now = await _until(tester, start, start + 110);
    expect(look.activeSource, isNot(TutorLookSource.event));
    expect(_face(tester).mood, TutorMood.attentive);
    look.advance(const Duration(milliseconds: 1600));
    expect(look.target, Offset.zero);
    final voice = page.voice(OnboardingLine.level);
    expect(voice.calls, ['load']);
    now = await _until(tester, now, start + _speakMs + 10);
    expect(voice.calls, ['load', 'play']);
    expect(voice.track, same(OnboardingLine.level.mouth));
    expect(_face(tester).mood, TutorMood.attentive);
    now = await _until(tester, now, start + 900);
    for (final level in CefrLevel.values) {
      expect(_opacity(tester, _chip(level.label)), 1, reason: level.label);
    }
    expect(find.byType(TutorOrb), findsNothing);
    expect(bridgeVoice.calls, ['load', 'play', 'stop']);
    await _until(tester, now, now + 6000);
  });

  for (final MapEntry(key: level, value: line)
      in OnboardingLine.levelClosings.entries) {
    testWidgets('"Nur kurz mein Niveau", ${level.code}: one line answers it '
        'and wraps up, and he hands over with the level alone; the mic never '
        'showed', (tester) async {
      final page = await _open(tester);
      final look = page.presence.look;
      var now = await _until(tester, 0, _offersIn + 10);
      var gestures = _gestures(tester);
      await tester.tap(_chip(_brief));
      await tester.pump();
      expect(_face(tester).mood, TutorMood.encouraging);
      expect(gestures, [TutorGesture.nod]);
      final picked = now;
      final start = await _untilShown(tester, now, OnboardingLine.level.text);
      expect(
        start - picked,
        inInclusiveRange(_nextMs + _clearMs, _nextMs + _clearMs + 50),
      );
      now = await _until(tester, start, start + 5000);
      expect(find.byType(TutorOrb), findsNothing);

      // He takes it in without a word, as any level: encouraging, and his
      // reaction at once (a brow flash for C1+, whose reply is proud).
      gestures = _gestures(tester);
      await tester.tap(_chip(level.label));
      await tester.pump();
      final answered = now;
      expect(_face(tester).mood, TutorMood.encouraging);
      expect(gestures, [
        level == CefrLevel.c1 ? TutorGesture.browFlash : TutorGesture.nod,
      ]);
      expect(look.activeSource, TutorLookSource.touch);
      now = await _until(tester, now, answered + _eyesUpMs + 10);
      expect(look.activeSource, TutorLookSource.event);
      expect(look.target, Offset.zero);
      final voice = page.voice(line);
      now = await _until(tester, now, answered + _takeInMs - 10);
      expect(voice.calls, ['load']);

      // Then the one line; the answers stay up for his first word.
      final clip = answered + _takeInMs;
      now = await _until(tester, now, clip + 10);
      expect(voice.calls, ['load', 'play']);
      expect(voice.track, same(line.mouth));
      now = await _until(tester, now, clip + line.clearAt! - 10);
      expect(_opacity(tester, find.text(OnboardingLine.level.text)), 1);
      expect(find.text(line.text), findsNothing);
      now = await _untilShown(tester, now, line.text);
      expect(
        now - clip - line.clearAt!,
        inInclusiveRange(_clearMs, _clearMs + 50),
      );
      expect(find.byType(AnswerChip), findsNothing);
      expect(find.byType(TutorOrb), findsNothing);
      // In English too for A0 and A1.
      expect(_englishSaid(tester), [?line.hintFor(level)]);

      // His face follows the score: proud for C1+, else encouraging.
      for (final cue in line.face) {
        if (clip + cue.at < now) continue;
        now = await _until(tester, now, clip + cue.at + 10);
        if (cue.mood case final m?) expect(_face(tester).mood, m);
        if (cue.gesture case final g?) expect(gestures.last, g);
      }
      now = await _until(tester, now, clip + line.end - 10);
      expect(
        _face(tester).mood,
        level == CefrLevel.c1 ? TutorMood.proud : TutorMood.encouraging,
      );
      expect(page.done, isEmpty);

      // He holds it until just after his voice ends, then settles back to
      // attentive, well before his words leave and he's handed on.
      now = await _until(
        tester,
        now,
        clip + line.end + _settleAfterClosingMs - 20,
      );
      expect(
        _face(tester).mood,
        level == CefrLevel.c1 ? TutorMood.proud : TutorMood.encouraging,
      );
      now = await _until(
        tester,
        now,
        clip + line.end + _settleAfterClosingMs + 20,
      );
      expect(_face(tester).mood, TutorMood.attentive);
      now = await _until(tester, now, clip + line.end + _afterClosingMs - 10);
      expect(_face(tester).mood, TutorMood.attentive);
      expect(_face(tester).handingOver, isFalse);
      expect(_opacity(tester, find.text(line.text)), 1);
      now = await _until(tester, now, clip + line.end + _afterClosingMs + 200);
      expect(page.done, isEmpty);
      expect(
        _opacity(tester, find.text(line.text)),
        inExclusiveRange(0.0, 1.0),
      );
      // As his words leave, no blink may land on the switch.
      expect(_face(tester).handingOver, isTrue);
      expect(find.byType(TutorOrb), findsNothing);
      now = await _until(
        tester,
        now,
        clip + line.end + _afterClosingMs + _clearMs + 40,
      );
      expect(page.done, [
        LearnerProfile(
          cefrLevel: level,
          goals: const [],
          learningStyles: const [],
        ),
      ]);
      expect(page.presence.handedOverMood, TutorMood.attentive);
      expect(page.presence.lipSync.viseme, TutorViseme.rest);
      expect(find.byType(TutorOrb), findsNothing);
      await _until(tester, now, now + 3000);
      expect(page.done, hasLength(1));

      // One line on one screen: nothing else was said.
      for (final other in OnboardingLine.all) {
        expect(
          page.voice(other).calls.contains('play'),
          [OnboardingLine.bridge, OnboardingLine.level, line].contains(other),
          reason: other.text,
        );
      }
    });
  }

  // Whenever it's tapped: while he still asks, as he turns curious, as he
  // ends, while he looks down at the answers, or much later (ms after the
  // hand-over, from the bridge's own moments).
  final asks = _bridgeClip + OnboardingLine.bridge.askAt!;
  final ends = _bridgeClip + OnboardingLine.bridge.end;
  for (final offer in const [_full, _brief]) {
    for (final at in [
      _offersFrom + 330,
      asks + 450,
      asks + 610,
      ends - 10,
      ends + 190,
      ends + 2100,
      ends + 6100,
    ]) {
      testWidgets('"$offer" gets its nod at once, whenever it\'s tapped ($at '
          'ms)', (tester) async {
        final page = await _open(tester);
        final look = page.presence.look;
        final now = await _untilLooking(tester, look, 0, at);
        final gestures = _gestures(tester);
        await tester.tap(_chip(offer));
        await tester.pump();
        expect(gestures, [TutorGesture.nod]);
        expect(_face(tester).mood, TutorMood.encouraging);
        // A glance at it, then his eyes are on the learner.
        expect(look.target, isNot(Offset.zero));
        await _until(tester, now, now + _eyesUpMs + 10);
        expect(look.target, Offset.zero);
        expect(look.activeSource, TutorLookSource.event);
        // Encouraging until the page goes on, then attentive for the
        // question; nothing else from him.
        await _until(tester, now + _eyesUpMs + 10, now + _nextMs - 20);
        expect(_face(tester).mood, TutorMood.encouraging);
        await _until(tester, now + _nextMs - 20, now + _nextMs + 20);
        expect(_face(tester).mood, TutorMood.attentive);
        await _until(tester, now + _nextMs + 20, now + 6000);
        expect(gestures, [TutorGesture.nod]);
      });
    }
  }

  testWidgets('rapid taps on the bridge: the last pick counts, the page '
      'leaves once, and taps while it leaves do nothing', (tester) async {
    final page = await _open(tester);
    var now = await _until(tester, 0, _offersIn + 10);
    await tester.tap(_chip(_full));
    await tester.pump();
    now = await _until(tester, now, now + 200);
    await tester.tap(_chip(_brief));
    await tester.pump();
    final picked = now;
    expect(_chipWidget(tester, _full).selected, isFalse);
    expect(_chipWidget(tester, _brief).selected, isTrue);
    expect(_face(tester).mood, TutorMood.encouraging);
    // Stopped once.
    expect(
      page.voice(OnboardingLine.bridge).calls.where((c) => c == 'stop'),
      hasLength(1),
    );

    // The beat restarted with the second pick.
    now = await _until(tester, now, picked + _nextMs - 10);
    expect(_opacity(tester, find.text(OnboardingLine.bridge.text)), 1);
    // Leaving: taps go nowhere.
    now = await _until(tester, now, picked + _nextMs + 100);
    await tester.tap(_chip(_full), warnIfMissed: false);
    await tester.pump();
    expect(_chipWidget(tester, _brief).selected, isTrue);
    final start = await _untilShown(tester, now, OnboardingLine.level.text);
    expect(
      start - picked,
      inInclusiveRange(_nextMs + _clearMs, _nextMs + _clearMs + 50),
    );

    // The brief path it is: the level, and one line.
    now = await _until(tester, start, start + 1000);
    await tester.tap(_chip('A0 · Ganz neu'));
    await tester.pump();
    now = await _untilShown(tester, now, OnboardingLine.closingA0.text);
    now = await _until(tester, now, now + 8000);
    expect(page.done.single.cefrLevel, CefrLevel.a0);
    expect(page.done.single.goals, isEmpty);
  });

  testWidgets('the level question: he asks it attentive, his eyes on the '
      'learner, turns curious so that its tilt lands on "Deutsch?", then '
      'waits encouraging, looking down at the answers every 4 to 6 s', (
    tester,
  ) async {
    final page = await _open(tester);
    final look = page.presence.look;
    const line = OnboardingLine.level;
    final q1 = await _toLevel(tester, 0);
    final clip = q1 + _speakMs;
    final gestures = _gestures(tester);
    var now = await _untilLooking(tester, look, q1, clip + line.askAt! - 10);
    expect(_face(tester).mood, TutorMood.attentive);
    expect(_lookingDown(look), isFalse);
    now = await _untilLooking(tester, look, now, clip + line.askAt! + 10);
    expect(_face(tester).mood, TutorMood.asking);
    now = await _untilLooking(
      tester,
      look,
      now,
      clip + line.end + _askHoldMs - 10,
    );
    expect(_face(tester).mood, TutorMood.asking);
    now = await _untilLooking(
      tester,
      look,
      now,
      clip + line.end + _askHoldMs + 10,
    );
    expect(_face(tester).mood, TutorMood.encouraging);
    expect(_lookingDown(look), isTrue);
    var downs = 1;
    var down = true;
    for (var t = now; t < clip + line.end + 20000; t += 16) {
      now = await _untilLooking(tester, look, now, t);
      if (_lookingDown(look) && !down) downs++;
      down = _lookingDown(look);
    }
    expect(downs, inInclusiveRange(4, 6));
    // No gesture, no idle glances, no Thinking: he waits, encouraging.
    expect(gestures, isEmpty);
    expect(look.autoGlances, isFalse);
    expect(_face(tester).mood, TutorMood.encouraging);
  });

  // A level is a whole answer: he takes it in, replies, and holds his smile.
  for (final MapEntry(key: level, value: reply)
      in OnboardingLine.levelReplies.entries) {
    testWidgets('${level.code}: he takes it in without a word, says '
        '"${reply.text}", and the next question waits for him', (tester) async {
      final page = await _open(tester);
      final look = page.presence.look;
      final q1 = await _toLevel(tester, 0);
      // He has asked; everything has settled.
      var now = await _until(tester, q1, q1 + 5000);
      final gestures = _gestures(tester);
      await tester.tap(_chip(level.label));
      await tester.pump();
      final picked = now;
      final voice = page.voice(reply);
      expect(_chipWidget(tester, level.label).selected, isTrue);
      expect(_face(tester).mood, TutorMood.encouraging);
      // His reaction at once: a brow flash for C1+ (proud nods by itself).
      final reaction = level == CefrLevel.c1
          ? TutorGesture.browFlash
          : TutorGesture.nod;
      expect(gestures, [reaction]);
      // A glance at it...
      expect(look.activeSource, TutorLookSource.touch);
      now = await _until(tester, now, picked + _eyesUpMs - 10);
      expect(look.activeSource, TutorLookSource.touch);
      // ...and his eyes are on the learner, with no blink of the page's.
      now = await _until(tester, now, picked + _eyesUpMs + 10);
      expect(look.activeSource, TutorLookSource.event);
      expect(look.target, Offset.zero);
      expect(gestures, [reaction]);
      now = await _until(tester, now, picked + _takeInMs - 10);
      expect(voice.calls, ['load']);

      // He replies; the question and its answers stay up for his first word.
      final clip = picked + _takeInMs;
      now = await _until(tester, now, clip + 10);
      expect(voice.calls, ['load', 'play']);
      expect(voice.track, same(reply.mouth));
      expect(voice.lipSync, same(page.presence.lipSync));
      expect(_face(tester).talking, isFalse); // the voice moves the mouth
      now = await _until(tester, now, clip + reply.clearAt! - 10);
      expect(_opacity(tester, find.text(OnboardingLine.level.text)), 1);
      expect(find.text(reply.text), findsNothing);
      // In the pause after it they leave, and his words come.
      now = await _until(tester, now, clip + reply.clearAt! + 200);
      expect(
        _opacity(tester, find.text(OnboardingLine.level.text)),
        inExclusiveRange(0.0, 1.0),
      );
      now = await _untilShown(tester, now, reply.text);
      expect(
        now - clip - reply.clearAt!,
        inInclusiveRange(_clearMs, _clearMs + 50),
      );
      expect(find.byType(AnswerChip), findsNothing);
      expect(find.text(OnboardingLine.level.text), findsNothing);
      now = await _until(tester, now, now + 480);
      expect(_opacity(tester, find.text(reply.text)), 1);
      expect(find.byType(TutorOrb), findsNothing);
      expect(look.autoGlances, isFalse);

      // His face follows the score: proud for C1+ (and nothing else),
      // else encouraging with a nod on the key word.
      for (final cue in reply.face) {
        if (clip + cue.at < now) continue;
        now = await _until(tester, now, clip + cue.at + 10);
        if (cue.mood case final m?) expect(_face(tester).mood, m);
        if (cue.gesture case final g?) expect(gestures.last, g);
      }
      final mood = level == CefrLevel.c1
          ? TutorMood.proud
          : TutorMood.encouraging;

      // He holds his face (no blink of the page's) before the page goes on.
      now = await _until(tester, now, clip + reply.end - 10);
      expect(_face(tester).mood, mood);
      final said = [...gestures];
      now = await _until(tester, now, clip + reply.end + _afterReplyMs - 10);
      expect(_face(tester).mood, mood);
      expect(gestures, said);
      expect(_opacity(tester, find.text(reply.text)), 1);
      // He settles back to attentive as his words leave.
      now = await _until(tester, now, clip + reply.end + _afterReplyMs + 200);
      expect(
        _opacity(tester, find.text(reply.text)),
        inExclusiveRange(0.0, 1.0),
      );
      expect(_face(tester).mood, TutorMood.attentive);
      expect(look.activeSource, isNot(TutorLookSource.event));
      now = await _untilShown(tester, now, OnboardingLine.native.text);
      expect(find.text(reply.text), findsNothing);
      expect(voice.calls, ['load', 'play']); // it ended by itself
      for (final other in OnboardingLine.statements) {
        if (other == reply) continue;
        expect(page.voice(other).calls, ['load'], reason: other.text);
      }
      expect(page.done, isEmpty);
      await _until(tester, now, now + 6000);
    });
  }

  // Whenever it's tapped: while he asks, as he turns curious, right after
  // the question's end, while he looks down at the answers, or much later.
  for (final (level, gesture) in const [
    ('A0 · Ganz neu', TutorGesture.nod),
    ('B1 · Alltag & Gespräche', TutorGesture.nod),
    ('C1+ · Fortgeschritten', TutorGesture.browFlash),
  ]) {
    for (final ms in const [700, 1330, 1800, 2300, 2600, 3200, 3600, 9000]) {
      final shown = gesture;
      testWidgets('"$level" gets its ${shown.name} at once, and his eyes, '
          'whenever it\'s tapped ($ms ms)', (tester) async {
        final page = await _open(tester);
        final q1 = await _toLevel(tester, 0);
        final now = await _untilLooking(
          tester,
          page.presence.look,
          q1,
          q1 + ms,
        );
        final gestures = _gestures(tester);
        await tester.tap(_chip(level));
        await tester.pump();
        expect(gestures, [shown]);
        expect(_face(tester).mood, TutorMood.encouraging);
        await _until(tester, now, now + _eyesUpMs + 10);
        expect(page.presence.look.target, Offset.zero);
        expect(page.presence.look.activeSource, TutorLookSource.event);
        await _until(tester, now, now + 15000);
      });
    }
  }

  testWidgets('another level while he takes one in: the first is never '
      'answered, and the beat starts again', (tester) async {
    final page = await _open(tester);
    final q1 = await _toLevel(tester, 0);
    var now = await _until(tester, q1, q1 + 5000);
    const a0 = 'A0 · Ganz neu', c1 = 'C1+ · Fortgeschritten';
    final gestures = _gestures(tester);
    await tester.tap(_chip(a0));
    await tester.pump();
    now = await _until(tester, now, now + 300);
    await tester.tap(_chip(c1));
    await tester.pump();
    final picked = now;
    expect(_chipWidget(tester, a0).selected, isFalse);
    expect(_chipWidget(tester, c1).selected, isTrue);
    expect(_face(tester).mood, TutorMood.encouraging);
    // He has nodded at the first: 0.3 s later the second gets no gesture
    // of its own (one at a time, 1.5 s apart), only his eyes on it.
    expect(gestures, [TutorGesture.nod]);
    expect(page.presence.look.activeSource, TutorLookSource.touch);

    now = await _until(tester, now, picked + _takeInMs - 10);
    expect(page.voice(_replyTo(a0)).calls, ['load']);
    expect(page.voice(_replyTo(c1)).calls, ['load']);
    now = await _until(tester, now, picked + _takeInMs + 10);
    expect(page.voice(_replyTo(c1)).calls, ['load', 'play']);
    now = await _untilShown(tester, now, OnboardingLine.native.text);
    expect(page.voice(_replyTo(a0)).calls, ['load']);
    await _until(tester, now, now + 6000);
  });

  testWidgets('another level while he says his first word: he stops, lips '
      'closing, takes the new one in and replies to that', (tester) async {
    final page = await _open(tester);
    final lips = page.presence.lipSync;
    final q1 = await _toLevel(tester, 0);
    var now = await _until(tester, q1, q1 + 5000);
    const a2 = 'A2 · Einfache Sätze', b2 = 'B2 · Fließend & sicher';
    await tester.tap(_chip(a2));
    await tester.pump();
    now = await _until(tester, now, now + _takeInMs + 250); // "Klas..."
    expect(page.voice(_replyTo(a2)).calls, ['load', 'play']);
    lips.set(viseme: TutorViseme.open, level: 0.7);
    await tester.tap(_chip(b2));
    await tester.pump();
    final picked = now;
    expect(page.voice(_replyTo(a2)).calls, ['load', 'play', 'stop']);
    expect(lips.viseme, TutorViseme.closed);
    expect(_chipWidget(tester, b2).selected, isTrue);
    expect(_face(tester).mood, TutorMood.encouraging);
    now = await _until(tester, now, picked + 200);
    expect(lips.viseme, TutorViseme.rest);

    // The question is still up: nothing of the first reply clears it.
    now = await _until(tester, now, picked + _takeInMs + 10);
    expect(_opacity(tester, find.text(OnboardingLine.level.text)), 1);
    expect(page.voice(_replyTo(b2)).calls, ['load', 'play']);
    now = await _until(
      tester,
      now,
      picked + _takeInMs + _replyTo(b2).clearAt! - 10,
    );
    expect(_opacity(tester, find.text(OnboardingLine.level.text)), 1);
    now = await _untilShown(tester, now, _replyTo(b2).text);
    expect(find.text(_replyTo(a2).text), findsNothing);
    final end = picked + _takeInMs + _replyTo(b2).end;
    now = await _untilShown(tester, now, OnboardingLine.native.text);
    expect(
      now - end,
      inInclusiveRange(_afterReplyMs + _clearMs, _afterReplyMs + _clearMs + 60),
    );
    await _until(tester, now, now + 6000);
  });

  testWidgets('"Nur kurz mein Niveau", another level while he says his first '
      'word: only the second one\'s line wraps up', (tester) async {
    final page = await _open(tester);
    final lips = page.presence.lipSync;
    final q1 = await _toLevel(tester, 0, offer: _brief);
    var now = await _until(tester, q1, q1 + 5000);
    const a0 = 'A0 · Ganz neu', b1 = 'B1 · Alltag & Gespräche';
    await tester.tap(_chip(a0));
    await tester.pump();
    now = await _until(tester, now, now + _takeInMs + 250); // "Per..."
    expect(page.voice(_closingTo(a0)).calls, ['load', 'play']);
    lips.set(viseme: TutorViseme.open, level: 0.7);
    await tester.tap(_chip(b1));
    await tester.pump();
    final picked = now;
    expect(page.voice(_closingTo(a0)).calls, ['load', 'play', 'stop']);
    expect(lips.viseme, TutorViseme.closed);
    expect(_face(tester).mood, TutorMood.encouraging);
    expect(_chipWidget(tester, b1).selected, isTrue);

    final line = _closingTo(b1);
    now = await _until(tester, now, picked + _takeInMs + 10);
    expect(page.voice(line).calls, ['load', 'play']);
    expect(_opacity(tester, find.text(OnboardingLine.level.text)), 1);
    now = await _untilShown(tester, now, line.text);
    expect(find.text(_closingTo(a0).text), findsNothing);
    final end = picked + _takeInMs + line.end + _afterClosingMs + _clearMs;
    now = await _until(tester, now, end - 30);
    expect(page.done, isEmpty);
    now = await _until(tester, now, end + 60);
    expect(page.done.single.cefrLevel, CefrLevel.b1);
    await _until(tester, now, now + 8000);
    expect(page.done, hasLength(1));
    expect(page.voice(_closingTo(a0)).calls, ['load', 'play', 'stop']);
  });

  testWidgets('the same level again, and taps on the answers as they leave, '
      'do nothing', (tester) async {
    final page = await _open(tester);
    final q1 = await _toLevel(tester, 0);
    var now = await _until(tester, q1, q1 + 5000);
    const b1 = 'B1 · Alltag & Gespräche';
    final voice = page.voice(_replyTo(b1));
    await tester.tap(_chip(b1));
    await tester.pump();
    final picked = now;
    for (final ms in [100, 300, _takeInMs + 100]) {
      now = await _until(tester, now, picked + ms);
      await tester.tap(_chip(b1));
      await tester.pump();
    }
    expect(voice.calls, ['load', 'play']); // on time, and once
    now = await _until(
      tester,
      now,
      picked + _takeInMs + _replyTo(b1).clearAt! + 100,
    );
    await tester.tap(_chip('A0 · Ganz neu'), warnIfMissed: false);
    await tester.pump();
    expect(_chipWidget(tester, b1).selected, isTrue);
    expect(voice.calls, ['load', 'play']);
    now = await _untilShown(tester, now, _replyTo(b1).text);
    expect(page.voice(_replyTo('A0 · Ganz neu')).calls, ['load']);
    await _until(tester, now, now + 12000);
  });

  testWidgets('a tap anywhere while he replies goes on: he stops, and the '
      'next question comes; before his words are up it does nothing', (
    tester,
  ) async {
    final page = await _open(tester);
    final q1 = await _toLevel(tester, 0);
    var now = await _until(tester, q1, q1 + 5000);
    await _tapAnywhere(tester); // nothing to go on from
    expect(find.text(OnboardingLine.level.text), findsOneWidget);
    expect(_face(tester).onTapReact, isTrue);
    const a1 = 'A1 · Grundlagen';
    final voice = page.voice(_replyTo(a1));
    await tester.tap(_chip(a1));
    await tester.pump();
    final picked = now;
    for (final ms in [150, _takeInMs + 100]) {
      now = await _until(tester, now, picked + ms);
      await _tapAnywhere(tester);
    }
    expect(voice.calls, ['load', 'play']);
    expect(_face(tester).onTapReact, isFalse); // nor a wink mid-sentence
    now = await _untilShown(tester, now, _replyTo(a1).text);
    now = await _until(tester, now, now + 300);
    expect(_face(tester).onTapReact, isFalse); // no wink at being cut short
    final smile = _face(tester).mood;
    expect(smile, TutorMood.encouraging);
    page.presence.lipSync.set(viseme: TutorViseme.open, level: 0.6);
    await _tapAnywhere(tester);
    expect(voice.calls, ['load', 'play', 'stop']);
    expect(page.presence.lipSync.viseme, TutorViseme.closed);
    final tapped = now;
    // On from here: he settles back to attentive.
    expect(_face(tester).mood, TutorMood.attentive);
    // A second tap while the words leave changes nothing (and gets no wink).
    now = await _until(tester, now, tapped + 150);
    expect(_face(tester).onTapReact, isFalse);
    await _tapAnywhere(tester);
    expect(_face(tester).mood, TutorMood.attentive);
    now = await _untilShown(tester, now, OnboardingLine.native.text);
    expect(now - tapped, inInclusiveRange(_clearMs, _clearMs + 50));
    expect(_face(tester).onTapReact, isTrue);
    // Nothing of the reply is left to come: the next questions run as always.
    now = await _answerNative(tester, now);
    now = await _until(tester, now, now + _speakMs + 10);
    expect(page.voice(OnboardingLine.goals).calls, ['load', 'play']);
    now = await _until(tester, now, now + 5000);
    expect(find.text(OnboardingLine.goals.text), findsOneWidget);
    expect(_opacity(tester, find.text(OnboardingLine.goals.text)), 1);
    expect(voice.calls, ['load', 'play', 'stop']);
  });

  testWidgets('each of several taps gets his glance and one gesture at once, '
      'a nod or a brow flash in turn; a tap within 1.5 s of his last gesture '
      'gets only his glance; unpicking gets one too', (tester) async {
    final page = await _open(
      tester,
      taps: const [
        [TutorGesture.nod], // the bridge's
        [TutorGesture.nod], // the level's
        [TutorGesture.nod], // the native language's
        [TutorGesture.nod],
        [TutorGesture.browFlash], // too soon: left out
        [TutorGesture.browFlash],
        [TutorGesture.nod],
        [TutorGesture.browFlash], // the unpick
      ],
    );
    final look = page.presence.look;
    final q1 = await _toLevel(tester, 0);
    var now = await _until(tester, q1, q1 + 1000);
    now = await _answerLevel(tester, now);
    now = await _until(tester, now, now + 8000); // asked, and settled
    final gestures = _gestures(tester);
    await tester.tap(_chip('Leben & Alltag'));
    await tester.pump();
    expect(gestures, [TutorGesture.nod]);
    expect(_face(tester).mood, TutorMood.encouraging);
    // His eyes went to it with the touch: a glance from here, not a stare.
    expect(look.activeSource, TutorLookSource.event);
    expect(look.target.dy, lessThan(0));
    expect(look.headTarget, Offset.zero);
    now = await _until(tester, now, now + 300);
    await tester.tap(_chip('Reisen')); // 0.3 s after his nod: his glance only
    await tester.pump();
    expect(gestures, [TutorGesture.nod]);
    now = await _until(tester, now, now + _reactionGapMs);
    await tester.tap(_chip('Beruf & Karriere'));
    await tester.pump();
    expect(gestures, [TutorGesture.nod, TutorGesture.browFlash]);
    now = await _until(tester, now, now + 2000);
    await tester.tap(_chip('Einfach aus Neugier'));
    await tester.pump();
    expect(gestures.last, TutorGesture.nod);
    // Unpicked: noticed the same way.
    now = await _until(tester, now, now + 2000);
    await tester.tap(_chip('Reisen'));
    await tester.pump();
    expect(_chipWidget(tester, 'Reisen').selected, isFalse);
    expect(gestures, [
      TutorGesture.nod,
      TutorGesture.browFlash,
      TutorGesture.nod,
      TutorGesture.browFlash,
    ]);
    expect(_face(tester).mood, TutorMood.encouraging);
    await _until(tester, now, now + 6000);
  });

  testWidgets('a touch while he looks down at the answers lets go of that '
      'look (his eyes go to it), and the next look down waits its turn '
      'again', (tester) async {
    final page = await _open(tester);
    final look = page.presence.look;
    final q1 = await _toLevel(tester, 0);
    var now = await _until(tester, q1, q1 + 1000);
    final start = await _answerLevel(tester, now);
    const line = OnboardingLine.goals;
    final clip = start + _speakMs;
    now = await _untilLooking(
      tester,
      look,
      start,
      clip + line.end + _askHoldMs + 300,
    );
    expect(_lookingDown(look), isTrue);
    await tester.tap(_chip('Reisen'));
    await tester.pump();
    final tapped = now;
    // His eyes on what was tapped (a glance: the head stays), not his look
    // down at the answers (the head follows that).
    expect(look.activeSource, TutorLookSource.event);
    expect(look.headTarget, Offset.zero);
    now = await _untilLooking(tester, look, now, tapped + 1000);
    expect(look.target, Offset.zero);
    // Not down again before 4 s from the tap.
    var next = 0;
    for (var t = now; t < tapped + 7000 && next == 0; t += 16) {
      now = await _untilLooking(tester, look, now, t);
      if (_lookingDown(look)) next = now;
    }
    expect(
      next - tapped,
      inInclusiveRange(_lookDownMinMs - 20, _lookDownMaxMs + 40),
    );
    await _until(tester, now, now + 2000);
  });

  testWidgets('answering while he asks stops him, and his eyes go to the '
      'answer', (tester) async {
    final page = await _open(tester);
    final look = page.presence.look;
    final voice = page.voice(OnboardingLine.level);
    final q1 = await _toLevel(tester, 0);
    final now = await _until(tester, q1, q1 + _speakMs + 300);
    await tester.tap(_chip('A0 · Ganz neu'));
    await tester.pump();
    expect(voice.calls.last, 'stop');
    // He glances at what was tapped instead.
    expect(look.activeSource, TutorLookSource.touch);
    expect(_face(tester).mood, TutorMood.encouraging);
    await _until(tester, now, now + 7000);
  });

  testWidgets('answering before he asks: he doesn\'t ask', (tester) async {
    final page = await _open(tester);
    final q1 = await _toLevel(tester, 0);
    // The first answer is in (and takes taps) before he starts to ask.
    final now = await _until(tester, q1, q1 + 400);
    await tester.tap(_chip('A0 · Ganz neu'));
    await tester.pump();
    expect(_chipWidget(tester, 'A0 · Ganz neu').selected, isTrue);
    expect(_face(tester).mood, TutorMood.encouraging);
    await _until(tester, now, now + 200);
    expect(page.voice(OnboardingLine.level).calls, ['load']);
    await _until(tester, now, now + 7000);
  });

  testWidgets('the goals: he asks attentive, curious toward "nutzen?", with '
      'no gesture; "Weiter" only while something is picked; picking keeps '
      'him encouraging', (tester) async {
    final page = await _open(tester);
    final q1 = await _toLevel(tester, 0);
    var now = await _until(tester, q1, q1 + 1000);
    now = await _answerLevel(tester, now);
    final start = now; // the second question started
    const line = OnboardingLine.goals;
    final clip = start + _speakMs;
    final gestures = _gestures(tester);

    now = await _until(tester, now, clip + 10);
    expect(page.voice(line).calls, ['load', 'play']);
    expect(page.voice(line).track, same(line.mouth));
    expect(_face(tester).mood, TutorMood.attentive);
    now = await _until(tester, now, clip + line.askAt! - 10);
    expect(_face(tester).mood, TutorMood.attentive);
    now = await _until(tester, now, clip + line.askAt! + 10);
    expect(_face(tester).mood, TutorMood.asking);
    now = await _until(tester, now, clip + line.end + 10);
    expect(gestures, isEmpty);

    // "Weiter" has its room from the start, but only shows with a pick.
    final room = tester.getRect(_chip('Reisen'));
    expect(_opacity(tester, _weiter), 0);
    await tester.tap(_chip('Reisen'));
    await tester.pump();
    now = await _until(tester, now, now + 400);
    expect(_opacity(tester, _weiter), 1);
    expect(tester.getRect(_chip('Reisen')), room); // nothing moved
    expect(_face(tester).mood, TutorMood.encouraging);
    await tester.tap(_chip('Reisen'));
    await tester.pump();
    now = await _until(tester, now, now + 400);
    expect(_opacity(tester, _weiter), 0);
    expect(_face(tester).mood, TutorMood.encouraging);
    expect(_chipWidget(tester, 'Reisen').selected, isFalse);
    await _until(tester, now, now + 6000);
  });

  testWidgets('picking among several doesn\'t interrupt him: each tap gets '
      'a silent reaction while he goes on asking', (tester) async {
    final page = await _open(tester);
    final q1 = await _toLevel(tester, 0);
    var now = await _until(tester, q1, q1 + 1000);
    final start = await _answerLevel(tester, now);
    const line = OnboardingLine.goals;
    final voice = page.voice(line);
    final clip = start + _speakMs;

    // One before he has started: he asks all the same. (Only his glance: his
    // nod to the last answer was less than 1.5 s ago.)
    now = await _until(tester, start, start + 400);
    final gestures = _gestures(tester);
    await tester.tap(_chip('Leben & Alltag'));
    await tester.pump();
    expect(_chipWidget(tester, 'Leben & Alltag').selected, isTrue);
    expect(_face(tester).mood, TutorMood.encouraging);
    expect(gestures, isEmpty);
    now = await _until(tester, now, clip + 10);
    expect(voice.calls, ['load', 'play']);

    // And as he asks: his voice and his mouth go on.
    now = await _until(tester, now, clip + 900);
    page.presence.lipSync.set(viseme: TutorViseme.open, level: 0.6);
    await tester.tap(_chip('Reisen'));
    await tester.pump();
    expect(voice.calls, ['load', 'play']);
    expect(page.presence.lipSync.viseme, TutorViseme.open);
    expect(_face(tester).mood, TutorMood.encouraging);
    expect(gestures, [TutorGesture.nod]);
    // Unpicking is noticed too, the same way; picked, it isn't asked.
    now = await _until(tester, now, clip + 900 + _reactionGapMs + 50);
    await tester.tap(_chip('Reisen'));
    await tester.pump();
    expect(_chipWidget(tester, 'Reisen').selected, isFalse);
    expect(_face(tester).mood, TutorMood.encouraging);
    expect(gestures, [TutorGesture.nod, TutorGesture.nod]);
    now = await _until(tester, now, clip + line.end + 50);
    expect(voice.calls, ['load', 'play']);
    expect(find.text(line.text), findsOneWidget);
    await _until(tester, now, now + 7000);
  });

  testWidgets('"Weiter": he stops if he\'s still asking, takes the answers '
      'in with no gesture of its own (the user\'s choice), and replies as '
      'his words take the question\'s place, his brows on "klar"; a second '
      'tap does nothing', (tester) async {
    final page = await _open(tester);
    final look = page.presence.look;
    final q1 = await _toLevel(tester, 0);
    var now = await _until(tester, q1, q1 + 1000);
    const b1 = 'B1 · Alltag & Gespräche';
    final start = await _answerLevel(tester, now, level: b1);
    now = await _until(tester, start, start + _speakMs + 500);
    await tester.tap(_chip('Beruf & Karriere'));
    now = await _until(tester, now, now + 400);
    final voice = page.voice(OnboardingLine.goals);
    expect(voice.calls, ['load', 'play']); // still asking
    final gestures = _gestures(tester);
    final weiter = tester.getCenter(_weiter);
    await tester.tap(_weiter);
    await tester.pump();
    final pressed = now;
    final reply = _goalsReplyTo(b1);
    final replyVoice = page.voice(reply);
    expect(voice.calls, ['load', 'play', 'stop']);
    expect(_face(tester).mood, TutorMood.encouraging);
    expect(gestures, isEmpty);
    expect(replyVoice.calls, ['load']);
    expect(look.activeSource, TutorLookSource.touch);

    // The question leaves at once; its taps go nowhere.
    now = await _until(tester, now, pressed + 150);
    await tester.tapAt(weiter);
    await tester.tap(_chip('Reisen'), warnIfMissed: false);
    await tester.pump();
    expect(_chipWidget(tester, 'Reisen').selected, isFalse);
    expect(gestures, isEmpty);
    now = await _until(tester, now, pressed + _eyesUpMs + 10);
    expect(look.target, Offset.zero);

    // He speaks a beat after the tap, his words coming in with his voice.
    now = await _until(tester, now, pressed + _takeInMs - 10);
    expect(replyVoice.calls, ['load']);
    now = await _until(tester, now, pressed + _takeInMs + 10);
    expect(replyVoice.calls, ['load', 'play']);
    now = await _untilShown(tester, now, reply.text);
    expect(now - pressed, inInclusiveRange(_clearMs, _clearMs + 50));
    expect(find.text(OnboardingLine.goals.text), findsNothing);
    expect(find.byType(AnswerChip), findsNothing);

    // His brows on "klar", and only that (and his pause blinks).
    final clip = pressed + _takeInMs;
    now = await _until(tester, now, clip + 480);
    expect(gestures, [TutorGesture.browFlash]);
    now = await _until(tester, now, clip + reply.end + _afterReplyMs - 10);
    expect(gestures.where((g) => g != TutorGesture.blink), [
      TutorGesture.browFlash,
    ]);
    expect(_opacity(tester, find.text(reply.text)), 1);
    expect(_face(tester).mood, TutorMood.encouraging);
    now = await _untilShown(tester, now, OnboardingLine.style.text);
    expect(replyVoice.calls, ['load', 'play']);
    await _until(tester, now, now + 6000);
  });

  testWidgets('"Weiter" when a voice stalled: it\'s let go before he replies', (
    tester,
  ) async {
    final page = await _open(tester, stalls: true);
    var now = await _until(tester, 0, _offersIn + _stallMs + 600);
    final q1 = await _toLevel(tester, now);
    now = await _until(tester, q1, q1 + 1000);
    const a2 = 'A2 · Einfache Sätze';
    now = await _answerLevel(tester, now, late: _stallMs);
    // A reply that stalled is let go as the page goes on.
    expect(page.voice(_replyTo(a2)).calls, ['load', 'play', 'stop']);
    await tester.pump(const Duration(milliseconds: 1000));
    now += 1000;
    await tester.tap(_chip('Reisen'));
    now = await _until(tester, now, now + 400);
    await tester.tap(_weiter);
    await tester.pump();
    expect(page.voice(OnboardingLine.goals).calls, ['load', 'play', 'stop']);
    now = await _until(tester, now, now + _takeInMs + 10);
    final reply = _goalsReply;
    expect(page.voice(reply).calls, ['load', 'play']);
    now = await _untilShown(tester, now, OnboardingLine.style.text);
    expect(page.voice(reply).calls, ['load', 'play', 'stop']);
    await _until(tester, now, now + 7000);
  });

  for (final label in const [
    'B1 · Alltag & Gespräche',
    'C1+ · Fortgeschritten', // proud: its own sequence plays out first
    'A0 · Ganz neu',
  ]) {
    testWidgets('a closing line whose voice stalled ($label): the page goes on '
        'without it, attentive, and it can\'t start over the mic', (
      tester,
    ) async {
      final page = await _open(tester, stalls: true);
      var now = await _until(tester, 0, _offersIn + _stallMs + 600);
      final q1 = await _toLevel(tester, now, offer: _brief);
      now = await _until(tester, q1, q1 + 1000);
      await tester.tap(_chip(label));
      await tester.pump();
      final clip = now + _takeInMs;
      final line = _closingTo(label);
      now = await _untilShown(tester, now, line.text);
      expect(
        now - clip - line.clearAt! - _stallMs,
        inInclusiveRange(_clearMs, _clearMs + 50),
      );
      final end = clip + line.end + _stallMs;
      now = await _until(tester, now, end + _afterClosingMs - 20);
      expect(page.voice(line).calls, ['load', 'play']);
      expect(page.done, isEmpty);
      now = await _until(tester, now, end + _afterClosingMs + 20);
      expect(page.voice(line).calls, ['load', 'play', 'stop']);
      expect(page.presence.lipSync.viseme, TutorViseme.closed);
      now = await _until(tester, now, end + _afterClosingMs + _clearMs + 40);
      expect(page.done, hasLength(1));
      expect(page.presence.handedOverMood, TutorMood.attentive);
      expect(page.presence.lipSync.viseme, TutorViseme.rest);
      await _until(tester, now, now + 3000);
    });
  }

  for (final slow in [false, true]) {
    final what = slow ? 'that is too slow' : "that can't load";
    testWidgets('a closing line $what goes by without his voice, its face and '
        'its words on the page\'s clock, and still hands him on', (
      tester,
    ) async {
      const line = OnboardingLine.closing;
      final loading = slow ? Completer<bool>().future : Future.value(false);
      final page = await _open(
        tester,
        loading: (asset) => asset == line.clip ? loading : null,
      );
      final q1 = await _toLevel(tester, 0);
      var now = await _until(tester, q1, q1 + 1000);
      now = await _toStyles(tester, now);
      await tester.tap(_chip('Frei sprechen'));
      now = await _until(tester, now, now + 400);
      await tester.tap(_weiter);
      await tester.pump();
      final clip = now + _takeInMs + (slow ? _patienceMs : 0);
      now = await _untilShown(tester, now, line.text);
      for (final cue in line.face) {
        if (clip + cue.at < now) continue;
        now = await _until(tester, now, clip + cue.at + 20);
        if (cue.mood case final m?) expect(_face(tester).mood, m);
      }
      now = await _until(
        tester,
        now,
        clip + line.end + _afterClosingMs + _clearMs + 60,
      );
      expect(page.voice(line).calls, ['load']);
      expect(page.done.single.learningStyles, [LearningStyle.freeSpeaking]);
      expect(page.presence.handedOverMood, TutorMood.attentive);
      await _until(tester, now, now + 3000);
    });
  }

  testWidgets('the third question: curious a moment after it, then '
      'encouraging while the learner chooses (no happy beat, no idle '
      'glances); picked early, he is encouraging at once', (tester) async {
    for (final early in [false, true]) {
      final page = await _open(tester);
      final look = page.presence.look;
      final q1 = await _toLevel(tester, 0);
      var now = await _until(tester, q1, q1 + 1000);
      now = await _answerLevel(tester, now);
      now = await _until(tester, now, now + 3500);
      now = await _answerSeveral(
        tester,
        now,
        'Reisen',
        _goalsReply,
        OnboardingLine.style.text,
      );
      expect(look.autoGlances, isFalse); // not while he replied, nor now
      const line = OnboardingLine.style;
      final clip = now + _speakMs;
      expect(_face(tester).mood, TutorMood.attentive);
      if (early) {
        now = await _until(tester, now, clip + 300);
        await tester.tap(_chip('Sanfte Korrekturen'));
        await tester.pump();
        expect(_face(tester).mood, TutorMood.encouraging);
        now = await _until(tester, now, clip + line.end + 700);
        expect(_face(tester).mood, TutorMood.encouraging);
      } else {
        now = await _until(tester, now, clip + line.end + 20);
        expect(_face(tester).mood, TutorMood.asking);
        now = await _until(tester, now, clip + line.end + _askHoldMs + 20);
        expect(_face(tester).mood, TutorMood.encouraging);
      }
      now = await _until(tester, now, clip + line.end + 6000);
      expect(look.autoGlances, isFalse);
      expect(_face(tester).mood, TutorMood.encouraging);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('all the way through: the answers in the order picked, a reply '
      'to each, the closing line (attentive, a closing nod on "loslegen"), '
      'and the page hands him on attentive, his words gone', (tester) async {
    final page = await _open(tester);
    final q1 = await _toLevel(tester, 0);
    var now = await _until(tester, q1, q1 + 1000);
    now = await _answerLevel(tester, now, level: 'A0 · Ganz neu');

    // Two goals, in tap order (the first is the main one).
    now = await _until(tester, now, now + 800);
    await tester.tap(_chip('Reisen'));
    now = await _until(tester, now, now + 100);
    now = await _answerSeveral(
      tester,
      now,
      'Beruf & Karriere',
      _goalsReplyTo('A0 · Ganz neu'),
      OnboardingLine.style.text,
    );

    // The third question: his reply to it is the closing line. Nothing else
    // comes between "Weiter" and the mic.
    now = await _until(tester, now, now + 800);
    await tester.tap(_chip('Wortschatz im Kontext'));
    now = await _until(tester, now, now + 100);
    await tester.tap(_chip('Frei sprechen'));
    now = await _until(tester, now, now + 2000);
    final gestures = _gestures(tester);
    const line = OnboardingLine.closing;
    final voice = page.voice(line);
    await tester.tap(_weiter);
    await tester.pump();
    final pressed = now;
    final clip = pressed + _takeInMs;
    // He takes it in without a gesture of its own, his eyes coming up.
    expect(_face(tester).mood, TutorMood.encouraging);
    expect(gestures, isEmpty);
    now = await _until(tester, now, pressed + _eyesUpMs + 10);
    expect(page.presence.look.target, Offset.zero);
    now = await _until(tester, now, clip - 10);
    expect(voice.calls, ['load']);
    now = await _until(tester, now, clip + 10);
    expect(voice.calls, ['load', 'play']);
    expect(voice.track, same(line.mouth));
    expect(_face(tester).mood, TutorMood.attentive);
    now = await _untilShown(tester, now, line.text);
    expect(now - pressed, inInclusiveRange(_clearMs, _clearMs + 50));
    expect(find.text(OnboardingLine.style.text), findsNothing);
    expect(find.byType(AnswerChip), findsNothing);
    expect(_englishSaid(tester), [line.hint]); // an A0 learner
    // Attentive throughout, a blink in the pause after "an", the closing
    // nod on "loslegen".
    for (final cue in line.face) {
      if (clip + cue.at < now) continue;
      now = await _until(tester, now, clip + cue.at + 10);
      if (cue.mood case final m?) expect(_face(tester).mood, m);
      if (cue.gesture case final g?) expect(gestures.last, g);
    }
    expect(_face(tester).mood, TutorMood.attentive);
    expect(gestures, [TutorGesture.blink, TutorGesture.nod]);

    // A beat after it (no blink of the page's) his words leave, he settles
    // back to attentive, and he's handed on.
    now = await _until(tester, now, clip + line.end + _afterClosingMs - 10);
    expect(gestures, [TutorGesture.blink, TutorGesture.nod]);
    expect(_opacity(tester, find.text(line.text)), 1);
    now = await _until(tester, now, clip + line.end + _afterClosingMs + 200);
    expect(page.done, isEmpty);
    expect(_opacity(tester, find.text(line.text)), inExclusiveRange(0.0, 1.0));
    page.presence.lipSync.set(viseme: TutorViseme.wide, level: 0.4);
    now = await _until(tester, now, clip + line.end + _afterClosingMs + 430);
    expect(page.done, [
      LearnerProfile(
        cefrLevel: CefrLevel.a0,
        goals: [LearningGoal.travel, LearningGoal.work],
        learningStyles: [
          LearningStyle.vocabInContext,
          LearningStyle.freeSpeaking,
        ],
        nativeLanguage: 'sq',
      ),
    ]);
    expect(page.presence.handedOverMood, TutorMood.attentive);
    expect(page.presence.lipSync.viseme, TutorViseme.rest);
    expect(page.presence.lipSync.level, 0);
    await _until(tester, now, now + 3000);
    expect(page.done, hasLength(1));
    expect(voice.calls, ['load', 'play']); // it ended by itself
    expect(
      [
        for (final line in OnboardingLine.closings)
          if (page.voice(line).calls.contains('play')) line,
      ],
      [line],
    );
  });

  testWidgets('tapping ahead of everything: each reply and the closing line '
      'make way, and nothing is said twice or late', (tester) async {
    final page = await _open(tester);
    final q1 = await _toLevel(tester, 0);
    var now = await _until(tester, q1, q1 + 1000);
    const a0 = 'A0 · Ganz neu';
    await tester.tap(_chip(a0));
    await tester.pump();
    now = await _untilShown(tester, now, _replyTo(a0).text);
    now = await _until(tester, now, now + 50);
    await _tapAnywhere(tester);
    now = await _untilShown(tester, now, OnboardingLine.native.text);
    now = await _answerNative(tester, now);
    now = await _until(tester, now, now + 800);
    await tester.tap(_chip('Reisen'));
    now = await _until(tester, now, now + 400);
    await tester.tap(_weiter);
    await tester.pump();
    now = await _untilShown(tester, now, _goalsReplyTo(a0).text);
    await _tapAnywhere(tester);
    now = await _untilShown(tester, now, OnboardingLine.style.text);
    now = await _until(tester, now, now + 800);
    await tester.tap(_chip('Frei sprechen'));
    now = await _until(tester, now, now + 400);
    await tester.tap(_weiter);
    await tester.pump();
    now = await _untilShown(tester, now, OnboardingLine.closing.text);
    final shown = now;
    // Nothing comes after it to catch a tap too many, so one at once does
    // nothing: it may have been meant for the answer.
    final voice = page.voice(OnboardingLine.closing);
    for (final ms in [10, 250, _aheadMs - 60]) {
      now = await _until(tester, now, shown + ms);
      expect(_face(tester).onTapReact, isFalse); // no wink mid-sentence
      await _tapAnywhere(tester);
      expect(voice.calls, ['load', 'play']);
    }
    now = await _until(tester, now, shown + _aheadMs + 50);
    expect(_face(tester).mood, TutorMood.attentive);
    expect(_face(tester).onTapReact, isFalse); // no gesture at being cut short
    page.presence.lipSync.set(viseme: TutorViseme.open, level: 0.6);
    await _tapAnywhere(tester);
    expect(voice.calls, ['load', 'play', 'stop']);
    expect(page.presence.lipSync.viseme, TutorViseme.closed);
    expect(_face(tester).mood, TutorMood.attentive); // settled back
    final tapped = now;
    now = await _until(tester, now, tapped + _clearMs - 20);
    expect(page.done, isEmpty);
    now = await _until(tester, now, tapped + _clearMs + 40);
    expect(page.done.single.cefrLevel, CefrLevel.a0);
    expect(page.done.single.goals, [LearningGoal.travel]);
    expect(page.done.single.learningStyles, [LearningStyle.freeSpeaking]);
    expect(page.presence.handedOverMood, TutorMood.attentive);
    expect(page.presence.lipSync.viseme, TutorViseme.rest);
    await _until(tester, now, now + 15000);
    expect(page.done, hasLength(1));
    for (final line in OnboardingLine.statements) {
      final calls = page.voice(line).calls;
      expect(calls.where((c) => c == 'play').length, lessThan(2));
    }
  });

  testWidgets('a double tap on "Weiter" answers the last question; it '
      'doesn\'t skip what he says to it', (tester) async {
    final page = await _open(tester);
    final q1 = await _toLevel(tester, 0);
    var now = await _until(tester, q1, q1 + 1000);
    now = await _toStyles(tester, now);
    await tester.tap(_chip('Frei sprechen'));
    now = await _until(tester, now, now + 400);
    final weiter = tester.getCenter(_weiter);
    await tester.tap(_weiter);
    await tester.pump();
    final pressed = now;
    const line = OnboardingLine.closing;
    for (final ms in [90, 200, 330, 460, 700, 950]) {
      now = await _until(tester, now, pressed + ms);
      await tester.tapAt(weiter);
      await tester.pump();
    }
    expect(page.voice(line).calls, ['load', 'play']);
    expect(find.text(line.text), findsOneWidget);
    now = await _until(
      tester,
      now,
      pressed + _takeInMs + line.end + _afterClosingMs - 20,
    );
    expect(page.done, isEmpty);
    expect(_opacity(tester, find.text(line.text)), 1);
    now = await _until(tester, now, now + _clearMs + 80);
    expect(page.done, hasLength(1));
    await _until(tester, now, now + 3000);
    expect(page.done, hasLength(1));
  });

  testWidgets('tapping ahead of the closing line drops what was still to come '
      'of it, also on the page\'s own clock', (tester) async {
    const line = OnboardingLine.closing;
    final page = await _open(
      tester,
      loading: (asset) => asset == line.clip ? Future.value(false) : null,
    );
    final q1 = await _toLevel(tester, 0);
    var now = await _until(tester, q1, q1 + 1000);
    now = await _toStyles(tester, now);
    await tester.tap(_chip('Frei sprechen'));
    now = await _until(tester, now, now + 400);
    await tester.tap(_weiter);
    await tester.pump();
    final clip = now + _takeInMs;
    // Right before his closing nod on "loslegen".
    final nod = line.face.firstWhere((c) => c.gesture == TutorGesture.nod);
    now = await _until(tester, now, clip + nod.at - 60);
    final gestures = _gestures(tester);
    await _tapAnywhere(tester);
    expect(_face(tester).mood, TutorMood.attentive);
    now = await _until(tester, now, now + _clearMs + 40);
    expect(page.done, hasLength(1));
    await _until(tester, now, now + 12000);
    expect(gestures, isEmpty);
    expect(page.done, hasLength(1));
  });

  testWidgets('"Nur kurz mein Niveau", tapping ahead of the closing line: not '
      'before its words have been up a moment, then straight on, smiling', (
    tester,
  ) async {
    final page = await _open(tester);
    final q1 = await _toLevel(tester, 0, offer: _brief);
    var now = await _until(tester, q1, q1 + 5000);
    const label = 'C1+ · Fortgeschritten';
    final line = _closingTo(label);
    await tester.tap(_chip(label));
    await tester.pump();
    now = await _untilShown(tester, now, line.text);
    final shown = now;
    now = await _until(tester, now, shown + _aheadMs - 60);
    await _tapAnywhere(tester);
    expect(page.voice(line).calls, ['load', 'play']);
    now = await _until(tester, now, shown + _aheadMs + 40);
    expect(_face(tester).mood, TutorMood.proud);
    await _tapAnywhere(tester);
    final tapped = now;
    expect(page.voice(line).calls, ['load', 'play', 'stop']);
    // The page settles him back to attentive (his face lets Proud's own
    // sequence end first, if it still plays: not in these tests, no face).
    expect(_face(tester).mood, TutorMood.attentive);
    // A second one while the words leave changes nothing: no wink as he's
    // handed on.
    now = await _until(tester, now, tapped + 150);
    expect(_face(tester).onTapReact, isFalse);
    await _tapAnywhere(tester);
    now = await _until(tester, now, tapped + _clearMs - 20);
    expect(page.done, isEmpty);
    now = await _until(tester, now, tapped + _clearMs + 40);
    expect(page.done.single.cefrLevel, CefrLevel.c1);
    expect(page.presence.handedOverMood, TutorMood.attentive);
    await _until(tester, now, now + 12000);
    expect(page.done, hasLength(1));
    expect(page.voice(line).calls, ['load', 'play', 'stop']);
  });

  testWidgets('with reduce motion the closing line swaps in at once, he says '
      'it without a gesture, and the page ends as it would', (tester) async {
    final page = await _open(tester, reduceMotion: true);
    final gestures = _gestures(tester);
    var now = await _until(tester, 0, _breathMs + 3500);
    await tester.tap(_chip(_brief));
    await tester.pump();
    now = await _until(tester, now, now + _nextMs + 50);
    now = await _until(tester, now, now + 3000);
    const label = 'B2 · Fließend & sicher';
    final line = _closingTo(label);
    await tester.tap(_chip(label));
    await tester.pump();
    final clip = now + _takeInMs;
    now = await _until(tester, now, clip + 10);
    expect(page.voice(line).calls, ['load', 'play']);
    expect(_face(tester).mood, TutorMood.encouraging); // B2's
    now = await _until(tester, now, clip + line.clearAt! + 20);
    expect(_opacity(tester, find.text(line.text)), 1);
    now = await _until(
      tester,
      now,
      clip + line.end + _settleAfterClosingMs - 20,
    );
    expect(_face(tester).mood, TutorMood.encouraging);
    now = await _until(tester, now, clip + line.end + _afterClosingMs - 20);
    expect(_opacity(tester, find.text(line.text)), 1);
    // Settled just after his voice ended, before his words leave.
    expect(_face(tester).mood, TutorMood.attentive);
    expect(page.done, isEmpty);
    now = await _until(tester, now, clip + line.end + _afterClosingMs + 40);
    expect(page.done, hasLength(1));
    expect(gestures, isEmpty);
    expect(page.presence.look.activeSource, isNot(TutorLookSource.event));
    await _until(tester, now, now + 3000);
  });

  testWidgets('the lines load one after another, in the order they may be '
      'needed', (tester) async {
    final loads = {
      for (final line in OnboardingLine.all) line.clip: Completer<bool>(),
    };
    final page = await _open(tester, loading: (asset) => loads[asset]!.future);
    for (var i = 0; i < OnboardingLine.all.length; i++) {
      for (final (k, line) in OnboardingLine.all.indexed) {
        expect(
          page.voice(line).calls,
          k <= i ? ['load'] : isEmpty,
          reason: '$i: ${line.text}',
        );
      }
      loads[OnboardingLine.all[i].clip]!.complete(true);
      await tester.pump();
    }
    await _until(tester, 0, 12000);
  });

  testWidgets('a line that isn\'t ready jumps the queue, and goes by without '
      'his voice if it takes too long; it never comes late', (tester) async {
    final slow = Completer<bool>();
    const reply = OnboardingLine.levelB1;
    final page = await _open(
      tester,
      loading: (asset) => asset == reply.clip ? slow.future : null,
    );
    final q1 = await _toLevel(tester, 0);
    var now = await _until(tester, q1, q1 + 5000);
    await tester.tap(_chip('B1 · Alltag & Gespräche'));
    await tester.pump();
    final picked = now;
    // He has taken it in, and waits a little for his voice.
    now = await _until(tester, now, picked + _takeInMs + _patienceMs - 10);
    expect(_opacity(tester, find.text(OnboardingLine.level.text)), 1);
    expect(_face(tester).mood, TutorMood.encouraging);
    // Then the line goes by without it, at the same pace.
    final clip = picked + _takeInMs + _patienceMs;
    now = await _untilShown(tester, now, reply.text);
    expect(
      now - clip - reply.clearAt!,
      inInclusiveRange(_clearMs, _clearMs + 50),
    );
    slow.complete(true); // too late
    await tester.pump();
    now = await _untilShown(tester, now, OnboardingLine.native.text);
    final beats = reply.end + _afterReplyMs + _clearMs;
    expect(now - clip, inInclusiveRange(beats, beats + 60));
    expect(page.voice(reply).calls, ['load']);
    await _until(tester, now, now + 7000);
  });

  testWidgets('a level picked before the replies are loaded: its own is '
      'loaded next, and said as soon as it is', (tester) async {
    final loads = {
      for (final line in OnboardingLine.all) line.clip: Completer<bool>(),
    };
    void load(OnboardingLine line) => loads[line.clip]!.complete(true);
    final page = await _open(tester, loading: (asset) => loads[asset]!.future);
    load(OnboardingLine.bridge);
    await tester.pump();
    load(OnboardingLine.level);
    await tester.pump();
    const reply = OnboardingLine.levelC1;
    final q1 = await _toLevel(tester, 0);
    var now = await _until(tester, q1, q1 + 1000);
    await tester.tap(_chip('C1+ · Fortgeschritten'));
    await tester.pump();
    final picked = now;
    now = await _until(tester, now, picked + _takeInMs + 10);
    expect(page.voice(reply).calls, ['load']);
    now = await _until(tester, now, picked + _takeInMs + 300);
    load(reply);
    await tester.pump();
    expect(page.voice(reply).calls, ['load', 'play']);
    for (final line in OnboardingLine.all) {
      if (!loads[line.clip]!.isCompleted) load(line);
    }
    now = await _untilShown(tester, now, OnboardingLine.native.text);
    await _until(tester, now, now + 7000);
  });

  testWidgets('a line that hangs doesn\'t keep the others from loading', (
    tester,
  ) async {
    final hangs = Completer<bool>();
    final page = await _open(
      tester,
      loading: (asset) =>
          asset == OnboardingLine.levelA0.clip ? hangs.future : null,
    );
    expect(page.voice(OnboardingLine.levelA0).calls, ['load']);
    expect(page.voice(OnboardingLine.levelA1).calls, isEmpty);
    await _until(tester, 0, 2020);
    expect(page.voice(OnboardingLine.closing).calls, ['load']);
    hangs.complete(false);
    await _until(tester, 2020, 12000);
  });

  for (final level in CefrLevel.values) {
    testWidgets('a ${level.code} learner hears the goals reply of their level, '
        'in English too only if they may need it', (tester) async {
      final page = await _open(tester);
      final q1 = await _toLevel(tester, 0);
      var now = await _until(tester, q1, q1 + 1000);
      now = await _answerLevel(tester, now, level: level.label);
      now = await _until(tester, now, now + 800);
      await tester.tap(_chip('Reisen'));
      now = await _until(tester, now, now + 100);
      await tester.tap(_chip('Beruf & Karriere')); // any number of them
      now = await _until(tester, now, now + 400);
      await tester.tap(_weiter);
      await tester.pump();

      final reply = OnboardingLine.goalsReplies[level]!;
      now = await _untilShown(tester, now, reply.text);
      now = await _until(tester, now, now + 600); // he's saying it
      for (final other in OnboardingLine.goalsReplies.values.toSet()) {
        expect(
          page.voice(other).calls.contains('play'),
          identical(other, reply),
          reason: other.text,
        );
      }
      final needsIt = level == CefrLevel.a0 || level == CefrLevel.a1;
      final hint = OnboardingLine.goalsReplyA.hint!;
      if (needsIt) {
        expect(_opacity(tester, find.text(hint)), 1);
        expect(_english(tester), hasLength(1));
      } else {
        expect(find.text(hint), findsNothing);
        expect(_english(tester), isEmpty);
      }
      // He says it all, and the page goes on to the third question.
      now = await _untilShown(tester, now, OnboardingLine.style.text);
      expect(page.voice(reply).calls, ['load', 'play']);
      expect(find.text(hint), findsNothing);
      await _until(tester, now, now + 6000);
    });
  }

  for (final (level, beginner) in const [
    (CefrLevel.a1, true),
    (CefrLevel.b1, false),
  ]) {
    testWidgets('the goals and the styles: in English too, the question and '
        'each answer, only for A0 and A1 (${level.code})', (tester) async {
      final handle = tester.ensureSemantics();
      await _open(tester);
      final q1 = await _toLevel(tester, 0);
      var now = await _until(tester, q1, q1 + 1000);
      now = await _answerLevel(tester, now, level: level.label);
      now = await _until(tester, now, now + 2000); // its answers are in
      expect(
        _englishSaid(tester),
        beginner
            ? [
                OnboardingLine.goals.hint,
                for (final goal in LearningGoal.values) goal.english,
              ]
            : isEmpty,
      );
      for (final goal in LearningGoal.values) {
        expect(
          find.text(goal.english),
          beginner ? findsOneWidget : findsNothing,
        );
      }
      now = await _answerSeveral(
        tester,
        now,
        'Reisen',
        OnboardingLine.goalsReplies[level]!,
        OnboardingLine.style.text,
      );
      now = await _until(tester, now, now + 2000);
      expect(
        _englishSaid(tester),
        beginner
            ? [
                OnboardingLine.style.hint,
                for (final style in LearningStyle.values) style.english,
              ]
            : isEmpty,
      );
      await _until(tester, now, now + 6000);
      handle.dispose();
    });
  }

  testWidgets('with large text the answers keep to German (with their '
      'English the questions had to shrink well under the size chosen); '
      'the questions keep theirs', (tester) async {
    await _open(tester, textScale: 1.3);
    var now = await _until(tester, 0, _offersIn + 10);
    expect(find.text(OnboardingLine.bridge.hint!), findsOneWidget);
    final q1 = await _toLevel(tester, now);
    now = await _until(tester, q1, q1 + 1000);
    expect(find.text(OnboardingLine.level.hint!), findsOneWidget);
    now = await _answerLevel(tester, now, level: 'A0 · Ganz neu');
    now = await _until(tester, now, now + 1000);
    expect(find.text(OnboardingLine.goals.hint!), findsOneWidget);
    for (final goal in LearningGoal.values) {
      expect(find.text(goal.english), findsNothing);
    }
    await _until(tester, now, now + 6000);
  });

  testWidgets('skipping a reply that is still loading: it never starts', (
    tester,
  ) async {
    final slow = Completer<bool>();
    final reply = _goalsReply;
    final page = await _open(
      tester,
      loading: (asset) => asset == reply.clip ? slow.future : null,
    );
    final q1 = await _toLevel(tester, 0);
    var now = await _until(tester, q1, q1 + 1000);
    now = await _answerLevel(tester, now);
    now = await _until(tester, now, now + 800);
    await tester.tap(_chip('Reisen'));
    now = await _until(tester, now, now + 400);
    await tester.tap(_weiter);
    await tester.pump();
    final pressed = now;
    now = await _untilShown(tester, now, reply.text);
    now = await _until(tester, now, pressed + _takeInMs + 100);
    await _tapAnywhere(tester);
    now = await _until(tester, now, now + 100);
    slow.complete(true);
    now = await _untilShown(tester, now, OnboardingLine.style.text);
    now = await _until(tester, now, now + 3000);
    expect(page.voice(reply).calls, ['load']);
    expect(find.text(OnboardingLine.style.text), findsOneWidget);
    await _until(tester, now, now + 6000);
  });

  testWidgets('without his voice the page keeps the same moments', (
    tester,
  ) async {
    final page = await _open(tester, loads: false);
    final look = page.presence.look;
    const bridge = OnboardingLine.bridge;
    var now = await _until(tester, 0, _offersFrom - 10);
    expect(_opacity(tester, _chip(_full)), 0);
    now = await _until(tester, now, _offersFrom + 50);
    expect(_opacity(tester, _chip(_full)), greaterThan(0));
    now = await _until(tester, now, _bridgeClip + bridge.askAt! + 10);
    expect(_face(tester).mood, TutorMood.asking);
    now = await _untilLooking(
      tester,
      look,
      now,
      _bridgeClip + bridge.end + _askHoldMs + 10,
    );
    expect(_face(tester).mood, TutorMood.encouraging);
    expect(_lookingDown(look), isTrue);

    const line = OnboardingLine.level;
    final q1 = await _toLevel(tester, now);
    final clip = q1 + _speakMs;
    now = await _until(tester, q1, clip + line.askAt! - 10);
    expect(_face(tester).mood, TutorMood.attentive);
    now = await _until(tester, now, clip + line.askAt! + 10);
    expect(_face(tester).mood, TutorMood.asking);
    now = await _until(tester, now, clip + line.end + _askHoldMs + 10);
    expect(_face(tester).mood, TutorMood.encouraging);
    expect(look.autoGlances, isFalse);
    // His reply too: its words, its face and the beat after it.
    now = await _answerLevel(tester, now);
    expect(find.text(OnboardingLine.goals.text), findsOneWidget);
    for (final voice in page.voices.values) {
      expect(voice.calls, isNot(contains('play')));
    }
    await _until(tester, now, now + 7000);
  });

  testWidgets('if his voice stalls, what it times comes anyway, a little '
      'late', (tester) async {
    final page = await _open(tester, stalls: true);
    const bridge = OnboardingLine.bridge;
    // The bridge's answers come half a second late.
    var now = await _until(tester, 0, _offersFrom + _stallMs - 10);
    expect(page.voice(bridge).calls, ['load', 'play']);
    expect(_opacity(tester, _chip(_full)), 0);
    now = await _until(tester, now, _offersFrom + _stallMs + 50);
    expect(_opacity(tester, _chip(_full)), greaterThan(0));
    now = await _until(
      tester,
      now,
      _bridgeClip + bridge.end + _stallMs + _askHoldMs + 10,
    );
    expect(_face(tester).mood, TutorMood.encouraging);

    const line = OnboardingLine.level;
    final q1 = await _toLevel(tester, now);
    final clip = q1 + _speakMs;
    now = await _until(tester, q1, clip + line.askAt! + _stallMs - 10);
    expect(page.voice(line).calls, ['load', 'play']);
    expect(_face(tester).mood, TutorMood.attentive);
    now = await _until(tester, now, clip + line.askAt! + _stallMs + 10);
    expect(_face(tester).mood, TutorMood.asking);
    now = await _until(
      tester,
      now,
      clip + line.end + _stallMs + _askHoldMs + 10,
    );
    expect(_face(tester).mood, TutorMood.encouraging);
    expect(page.presence.look.autoGlances, isFalse);
    await _until(tester, now, now + 7000);
  });

  testWidgets('a voice that stalled and was given up on is still stopped by '
      'the answer, so it can\'t come back over the next question', (
    tester,
  ) async {
    final page = await _open(tester, stalls: true);
    const bridge = OnboardingLine.bridge;
    var now = await _until(tester, 0, _bridgeClip + bridge.end + _stallMs + 50);
    expect(page.voice(bridge).calls, ['load', 'play']);
    final q1 = await _toLevel(tester, now);
    expect(page.voice(bridge).calls, ['load', 'play', 'stop']);

    const line = OnboardingLine.level;
    now = await _until(tester, q1, q1 + _speakMs + line.end + _stallMs + 50);
    expect(page.voice(line).calls, ['load', 'play']);
    now = await _answerLevel(tester, now, late: _stallMs);
    expect(page.voice(line).calls, ['load', 'play', 'stop']);

    const goals = OnboardingLine.goals;
    now = await _until(tester, now, now + _speakMs + goals.end + _stallMs + 50);
    await tester.tap(_chip('Reisen'));
    await tester.pump();
    expect(page.voice(goals).calls, ['load', 'play', 'stop']);
    await _until(tester, now, now + 7000);
  });

  testWidgets('cut off mid-word, his lips close before his voice lets go of '
      'his mouth: no open mouth held while he\'s silent', (tester) async {
    final page = await _open(tester);
    final lips = page.presence.lipSync;
    var now = await _until(tester, 0, _offersIn + 20);
    lips.set(viseme: TutorViseme.wide, level: 0.7); // mid-word
    await tester.tap(_chip(_full));
    await tester.pump();
    expect(lips.viseme, TutorViseme.closed);
    expect(lips.level, 0);
    now = await _until(tester, now, now + 110);
    expect(lips.viseme, TutorViseme.closed);
    now = await _until(tester, now, now + 60);
    expect(lips.viseme, TutorViseme.rest); // his reaction's own mouth
    await _until(tester, now, now + 7000);
  });

  testWidgets('a voice that has finished is left alone: stopping it would '
      'take his mouth from the next line', (tester) async {
    final page = await _open(tester);
    const bridge = OnboardingLine.bridge;
    final now = await _until(tester, 0, _bridgeClip + bridge.end + 50);
    final q1 = await _toLevel(tester, now);
    expect(page.voice(bridge).calls, ['load', 'play']);
    await _until(tester, q1, q1 + 7000);
  });

  testWidgets('the bridge\'s answers take no taps before they\'re in', (
    tester,
  ) async {
    final page = await _open(tester);
    var now = 0;
    for (final at in [100, _breathMs + 100, _offersFrom + 60]) {
      now = await _until(tester, now, at);
      await tester.tap(_chip(_full), warnIfMissed: false);
      await tester.pump();
      expect(_chipWidget(tester, _full).selected, isFalse, reason: '$at ms');
    }
    expect(page.voice(OnboardingLine.bridge).calls, ['load', 'play']);
    await _until(tester, now, now + 12000);
  });

  testWidgets('with reduce motion the breath stays, then everything is in '
      'place at once; he says it straight away and doesn\'t look down or '
      'gesture', (tester) async {
    final page = await _open(tester, reduceMotion: true);
    final look = page.presence.look;
    final gestures = _gestures(tester);
    const bridge = OnboardingLine.bridge;
    var now = await _until(tester, 0, _breathMs - 10);
    expect(_opacity(tester, find.text(bridge.text)), 0);
    expect(page.voice(bridge).calls, ['load']);
    now = await _until(tester, now, _breathMs + 10);
    expect(_opacity(tester, find.text(bridge.text)), 1);
    expect(_opacity(tester, _chip(_full)), 1);
    expect(_opacity(tester, _chip(_brief)), 1);
    expect(page.voice(bridge).calls, ['load', 'play']);
    now = await _until(tester, now, _breathMs + 3500);
    expect(look.activeSource, isNull);
    expect(gestures, isEmpty);

    await tester.tap(_chip(_full));
    await tester.pump();
    expect(gestures, isEmpty);
    now = await _until(tester, now, now + _nextMs + 50);
    expect(_opacity(tester, find.text(OnboardingLine.level.text)), 1);
    expect(_opacity(tester, _chip('A0 · Ganz neu')), 1);
    expect(page.voice(OnboardingLine.level).calls, ['load', 'play']);
    now = await _until(tester, now, now + 3500);
    // No look down (the tap aimed him at the chip, as always).
    expect(look.activeSource, isNot(TutorLookSource.event));
    const b2 = 'B2 · Fließend & sicher';
    await tester.tap(_chip(b2));
    await tester.pump();
    // The pauses stay; the words swap at once, and he holds each mood still.
    final picked = now;
    now = await _until(tester, now, picked + _takeInMs - 10);
    expect(page.voice(_replyTo(b2)).calls, ['load']);
    now = await _until(tester, now, picked + _takeInMs + 10);
    expect(page.voice(_replyTo(b2)).calls, ['load', 'play']);
    expect(_face(tester).mood, TutorMood.encouraging);
    final clip = picked + _takeInMs;
    now = await _until(tester, now, clip + _replyTo(b2).clearAt! - 10);
    expect(_opacity(tester, find.text(OnboardingLine.level.text)), 1);
    now = await _until(tester, now, clip + _replyTo(b2).clearAt! + 20);
    expect(_opacity(tester, find.text(_replyTo(b2).text)), 1);
    now = await _until(
      tester,
      now,
      clip + _replyTo(b2).end + _afterReplyMs - 10,
    );
    expect(_opacity(tester, find.text(_replyTo(b2).text)), 1);
    now = await _until(
      tester,
      now,
      clip + _replyTo(b2).end + _afterReplyMs + 40,
    );
    expect(find.text(OnboardingLine.native.text), findsOneWidget);
    expect(_opacity(tester, find.text(OnboardingLine.native.text)), 1);
    expect(_opacity(tester, _chip('Andere Sprache')), 1);
    await tester.tap(_chip('Andere Sprache'));
    now = await _until(tester, now, now + _nextMs + 50);
    expect(_opacity(tester, find.text(OnboardingLine.goals.text)), 1);
    // "Weiter" and a tap ahead work the same.
    await tester.tap(_chip('Reisen'));
    now = await _until(tester, now, now + 50);
    await tester.tap(_weiter);
    now = await _until(tester, now, now + _takeInMs + 20);
    expect(_opacity(tester, find.text(_goalsReplyTo(b2).text)), 1);
    expect(page.voice(_goalsReplyTo(b2)).calls, ['load', 'play']);
    await _tapAnywhere(tester);
    now = await _until(tester, now, now + 40);
    expect(find.text(OnboardingLine.style.text), findsOneWidget);
    expect(look.activeSource, isNot(TutorLookSource.event));
    expect(gestures, isEmpty);
    await _until(tester, now, now + 7000);
  });

  testWidgets('opened on its own (a saved session), he starts afresh', (
    tester,
  ) async {
    final page = await _open(tester, handedOver: false);
    expect(_face(tester).mood, TutorMood.neutral);
    expect(page.presence.look.autoGlances, isFalse);
    final gestures = _gestures(tester);
    var now = await _until(tester, 0, 850);
    expect(_opacity(tester, find.text(OnboardingLine.bridge.text)), 0);
    expect(gestures, isEmpty); // no breath to take
    now = await _until(tester, now, 1400);
    expect(
      _opacity(tester, find.text(OnboardingLine.bridge.text)),
      greaterThan(0),
    );
    await _until(tester, now, 12000);
  });

  testWidgets('leaving the page mid-way stops and releases his voices', (
    tester,
  ) async {
    final page = await _open(tester);
    await tester.pump(const Duration(milliseconds: _bridgeClip + 500));
    expect(page.voice(OnboardingLine.bridge).calls, ['load', 'play']);
    page.presence.lipSync.set(viseme: TutorViseme.open, level: 0.6);
    await tester.pumpWidget(const SizedBox());
    expect(page.voices, hasLength(OnboardingLine.all.length));
    for (final voice in page.voices.values) {
      expect(voice.calls.last, 'dispose');
    }
    expect(page.presence.lipSync.viseme, TutorViseme.rest);
    // The shared Nico lives on.
    expect(() => page.presence.look.addListener(() {}), returnsNormally);
  });

  for (final (what, ms) in const [
    ('taking an answer in', 200),
    ('saying his first word', _takeInMs + 200),
    ('his words coming in', _takeInMs + 1000),
    ('replying', _takeInMs + 2500),
    ('holding his smile', _takeInMs + 3410 + 300),
    ('leaving', _takeInMs + 3410 + _afterReplyMs + 100),
  ]) {
    testWidgets('leaving the page while he\'s $what leaves nothing behind', (
      tester,
    ) async {
      final page = await _open(tester);
      final q1 = await _toLevel(tester, 0);
      var now = await _until(tester, q1, q1 + 5000);
      await tester.tap(_chip('A2 · Einfache Sätze'));
      await tester.pump();
      now = await _until(tester, now, now + ms);
      page.presence.lipSync.set(viseme: TutorViseme.open, level: 0.6);
      await tester.pumpWidget(const SizedBox());
      for (final voice in page.voices.values) {
        expect(voice.calls.last, 'dispose');
      }
      expect(page.presence.lipSync.viseme, TutorViseme.rest);
      await tester.pump(const Duration(seconds: 10)); // no late surprises
      expect(tester.takeException(), isNull);
      expect(page.done, isEmpty);
    });
  }

  for (final (what, ms) in [
    ('taking the level in', 200),
    ('wrapping up', _takeInMs + 2500),
    ('holding his smile', _takeInMs + OnboardingLine.closingA2.end + 300),
    (
      'clearing his last words',
      _takeInMs + OnboardingLine.closingA2.end + _afterClosingMs + 100,
    ),
  ]) {
    testWidgets('"Nur kurz mein Niveau", leaving the page while he\'s $what '
        'leaves nothing behind', (tester) async {
      final page = await _open(tester);
      final q1 = await _toLevel(tester, 0, offer: _brief);
      var now = await _until(tester, q1, q1 + 5000);
      await tester.tap(_chip('A2 · Einfache Sätze'));
      await tester.pump();
      now = await _until(tester, now, now + ms);
      page.presence.lipSync.set(viseme: TutorViseme.open, level: 0.6);
      await tester.pumpWidget(const SizedBox());
      for (final voice in page.voices.values) {
        expect(voice.calls.last, 'dispose');
      }
      expect(page.presence.lipSync.viseme, TutorViseme.rest);
      await tester.pump(const Duration(seconds: 10)); // no late surprises
      expect(tester.takeException(), isNull);
      expect(page.done, isEmpty);
    });
  }

  testWidgets('screen readers hear the closing line in German, and can go on '
      'from it once it has been up a moment', (tester) async {
    final handle = tester.ensureSemantics();
    final page = await _open(tester);
    final q1 = await _toLevel(tester, 0, offer: _brief);
    var now = await _until(tester, q1, q1 + 1000);
    const a1 = 'A1 · Grundlagen';
    final line = _closingTo(a1);
    await tester.tap(_chip(a1));
    await tester.pump();
    now = await _untilShown(tester, now, line.text);
    now = await _until(tester, now, now + 500);
    var words = tester.getSemantics(find.text(line.text));
    expect(words.attributedLabel.string, line.text);
    expect(
      (words.attributedLabel.attributes.single as LocaleStringAttribute).locale,
      const Locale('de'),
    );
    expect(words.flagsCollection.isLiveRegion, isTrue);
    expect(words.getSemanticsData().hasAction(SemanticsAction.tap), isFalse);
    expect(_englishSaid(tester), [line.hint]); // an A1 learner
    now = await _until(tester, now, now + 200);
    words = tester.getSemantics(find.text(line.text));
    expect(words.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
    tester.semantics.tap(find.semantics.byLabel(line.text));
    await tester.pump();
    expect(page.voice(line).calls, ['load', 'play', 'stop']);
    now = await _until(tester, now, now + _clearMs + 40);
    expect(page.done.single.cefrLevel, CefrLevel.a1);
    await _until(tester, now, now + 3000);
    handle.dispose();
  });

  testWidgets('screen readers hear his reply in German, and can go on from '
      'it', (tester) async {
    final handle = tester.ensureSemantics();
    final page = await _open(tester);
    final q1 = await _toLevel(tester, 0);
    var now = await _until(tester, q1, q1 + 1000);
    const a0 = 'A0 · Ganz neu';
    await tester.tap(_chip(a0));
    await tester.pump();
    now = await _untilShown(tester, now, _replyTo(a0).text);
    now = await _until(tester, now, now + 500);
    final words = tester.getSemantics(find.text(_replyTo(a0).text));
    expect(words.attributedLabel.string, _replyTo(a0).text);
    expect(
      (words.attributedLabel.attributes.single as LocaleStringAttribute).locale,
      const Locale('de'),
    );
    expect(words.flagsCollection.isLiveRegion, isTrue);
    expect(words.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
    expect(_englishSaid(tester), [_replyTo(a0).hint]); // an A0 learner
    tester.semantics.tap(find.semantics.byLabel(_replyTo(a0).text));
    await tester.pump();
    expect(page.voice(_replyTo(a0)).calls, ['load', 'play', 'stop']);
    now = await _untilShown(tester, now, OnboardingLine.native.text);
    await _until(tester, now, now + 7000);
    handle.dispose();
  });

  testWidgets('screen readers hear the bridge and the level question in '
      'German with their English (he doesn\'t know the level yet), and each '
      'of their answers, German only, as a button with its state', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await _open(tester);
    var now = await _until(tester, 0, _offersIn + 10);
    const bridge = OnboardingLine.bridge;
    final ask = tester.getSemantics(find.text(bridge.text));
    expect(ask.attributedLabel.string, bridge.text);
    expect(
      (ask.attributedLabel.attributes.single as LocaleStringAttribute).locale,
      const Locale('de'),
    );
    expect(ask.flagsCollection.isLiveRegion, isTrue);
    final hint = tester.getSemantics(find.text(bridge.hint!));
    expect(
      (hint.attributedLabel.attributes.single as LocaleStringAttribute).locale,
      const Locale('en'),
    );
    expect(_englishSaid(tester), [bridge.hint]);
    expect(
      tester.getSemantics(_chip(_brief)),
      isSemantics(
        label: _brief,
        isButton: true,
        hasSelectedState: true,
        isSelected: false,
        isInMutuallyExclusiveGroup: true,
        hasTapAction: true,
        isEnabled: true,
        hasEnabledState: true,
      ),
    );

    final q1 = await _toLevel(tester, now);
    now = await _until(tester, q1, q1 + 1000);
    final question = tester.getSemantics(find.text(OnboardingLine.level.text));
    expect(question.attributedLabel.string, OnboardingLine.level.text);
    expect(
      (question.attributedLabel.attributes.single as LocaleStringAttribute)
          .locale,
      const Locale('de'),
    );
    expect(question.flagsCollection.isLiveRegion, isTrue);
    expect(_englishSaid(tester), [OnboardingLine.level.hint]);
    expect(
      tester.getSemantics(_chip('A1 · Grundlagen')),
      isSemantics(
        label: 'A1 · Grundlagen',
        isButton: true,
        hasSelectedState: true,
        isSelected: false,
        isInMutuallyExclusiveGroup: true,
        hasTapAction: true,
        isEnabled: true,
        hasEnabledState: true,
      ),
    );
    await tester.tap(_chip('A1 · Grundlagen'));
    await tester.pump();
    expect(
      tester.getSemantics(_chip('A1 · Grundlagen')),
      isSemantics(
        label: 'A1 · Grundlagen',
        isButton: true,
        hasSelectedState: true,
        isSelected: true,
        isInMutuallyExclusiveGroup: true,
        hasTapAction: true,
        isEnabled: true,
        hasEnabledState: true,
      ),
    );
    now = await _until(tester, now, now + 12000);
    handle.dispose();
  });

  testWidgets('in dark mode too, the chips stay light and flat', (
    tester,
  ) async {
    await _open(tester, theme: AppTheme.dark);
    var now = await _until(tester, 0, _offersIn + 10);
    expect(tester.takeException(), isNull);
    Finder material(String chip) =>
        find.descendant(of: _chip(chip), matching: find.byType(Material));
    expect(material(_full), findsNothing); // no elevation anywhere on a chip
    final q1 = await _toLevel(tester, now);
    now = await _until(tester, q1, q1 + 1000);
    expect(material('A0 · Ganz neu'), findsNothing);
    await _until(tester, now, now + 8000);
  });

  for (final label in const [
    'A0 · Ganz neu', // with the English under his reply to the goals
    'B2 · Fließend & sicher',
    'C1+ · Fortgeschritten', // the longest lines
  ]) {
    testWidgets('his three replies, and only they, are in his speech bubble: '
        'it fades in from 0.97 over 200 ms as his words come, and out, '
        'steadily, as the next question comes ($label)', (tester) async {
      final page = await _open(tester);
      // The bridge and the questions: no bubble.
      var now = await _until(tester, 0, _offersIn + 10);
      expect(find.byType(SpeechBubble), findsNothing);
      final q1 = await _toLevel(tester, now);
      now = await _until(tester, q1, q1 + 1000);
      expect(find.byType(SpeechBubble), findsNothing);

      // The level: the bubble comes where the reply's words always did,
      // after his first word.
      final levelReply = _replyTo(label);
      await tester.tap(_chip(label));
      await tester.pump();
      final levelClip = now + _takeInMs;
      var frames = <_Frame>[];
      final q2 = await _watchBubble(
        tester,
        now,
        levelReply.text,
        () => find.text(OnboardingLine.native.text).evaluate().isNotEmpty,
        frames,
      );
      var came = _expectInAndOut(tester, frames);
      expect(
        came - levelClip - levelReply.clearAt!,
        inInclusiveRange(_clearMs, _clearMs + 50),
      );
      final levelBeats = _takeInMs + levelReply.end + _afterReplyMs + _clearMs;
      expect(q2 - now, inInclusiveRange(levelBeats, levelBeats + 60));
      expect(find.byType(SpeechBubble), findsNothing);

      // The goals: it comes as he starts to speak.
      now = await _answerNative(tester, q2);
      now = await _until(tester, now, now + 800);
      await tester.tap(_chip('Reisen'));
      now = await _until(tester, now, now + 400);
      final goalsReply = _goalsReplyTo(label);
      await tester.tap(_weiter);
      await tester.pump();
      var pressed = now;
      frames = [];
      var scaleChecked = false;
      final q3 = await _watchBubble(tester, now, goalsReply.text, () {
        // On its first frame it's drawn a little small, growing.
        if (!scaleChecked && _shown(tester, goalsReply.text) != null) {
          scaleChecked = true;
          final s = _shown(tester, goalsReply.text)!;
          expect(
            _bubbleScale(tester, goalsReply.text),
            moreOrLessEquals(0.97 + 0.03 * s, epsilon: 0.002),
          );
          // Its English, for a beginner, is in it, under his words.
          if (goalsReply.hintFor(CefrLevel.a0) case final hint?
              when label.startsWith('A0')) {
            expect(_bubbleOf(hint), findsOneWidget);
            expect(
              tester.getRect(find.text(hint)).top,
              greaterThan(tester.getRect(find.text(goalsReply.text)).bottom),
            );
          }
        }
        return find.text(OnboardingLine.style.text).evaluate().isNotEmpty;
      }, frames);
      expect(scaleChecked, isTrue);
      came = _expectInAndOut(tester, frames);
      expect((came - (pressed + _takeInMs)).abs(), lessThanOrEqualTo(40));
      final goalsBeats = _takeInMs + goalsReply.end + _afterReplyMs + _clearMs;
      expect(q3 - pressed, inInclusiveRange(goalsBeats, goalsBeats + 80));
      expect(find.byType(SpeechBubble), findsNothing);

      // The styles: the closing line, in its bubble as he starts; it fades
      // out before he's handed on.
      now = await _until(tester, q3, q3 + 800);
      await tester.tap(_chip('Frei sprechen'));
      now = await _until(tester, now, now + 400);
      await tester.tap(_weiter);
      await tester.pump();
      pressed = now;
      const closing = OnboardingLine.closing;
      frames = [];
      final done = await _watchBubble(
        tester,
        now,
        closing.text,
        () => page.done.isNotEmpty,
        frames,
      );
      came = _expectInAndOut(tester, frames);
      expect((came - (pressed + _takeInMs)).abs(), lessThanOrEqualTo(40));
      final closingBeats = _takeInMs + closing.end + _afterClosingMs + _clearMs;
      expect(done - pressed, inInclusiveRange(closingBeats, closingBeats + 80));
      await _until(tester, done, done + 3000);
    });
  }

  testWidgets('"Nur kurz mein Niveau": his reply to the level, the closing '
      'line, is in his bubble too, in and out the same way', (tester) async {
    final page = await _open(tester);
    final q1 = await _toLevel(tester, 0, offer: _brief);
    var now = await _until(tester, q1, q1 + 1000);
    const label = 'B1 · Alltag & Gespräche';
    final line = _closingTo(label);
    await tester.tap(_chip(label));
    await tester.pump();
    final clip = now + _takeInMs;
    final frames = <_Frame>[];
    now = await _watchBubble(
      tester,
      now,
      line.text,
      () => page.done.isNotEmpty,
      frames,
    );
    final came = _expectInAndOut(tester, frames);
    expect(
      came - clip - line.clearAt!,
      inInclusiveRange(_clearMs, _clearMs + 50),
    );
    await _until(tester, now, now + 3000);
  });

  testWidgets('a tap ahead while the bubble is still coming in: it turns '
      'and fades out from where it was, without a jump', (tester) async {
    await _open(tester);
    final q1 = await _toLevel(tester, 0);
    var now = await _until(tester, q1, q1 + 1000);
    now = await _answerLevel(tester, now);
    now = await _until(tester, now, now + 800);
    await tester.tap(_chip('Reisen'));
    now = await _until(tester, now, now + 400);
    await tester.tap(_weiter);
    await tester.pump();
    now = await _untilShown(tester, now, _goalsReply.text);
    now = await _until(tester, now, now + 80); // half-way in
    final from = _shown(tester, _goalsReply.text)!;
    expect(from, inExclusiveRange(0.2, 1.0));
    await _tapAnywhere(tester);
    var last = from;
    while (find.text(OnboardingLine.style.text).evaluate().isEmpty) {
      now = await _until(tester, now, now + 16);
      final shown = _shown(tester, _goalsReply.text);
      if (shown == null) break;
      expect(last - shown, lessThan(0.2));
      expect(shown, lessThanOrEqualTo(last + 0.15)); // at most a frame more
      last = shown;
    }
    expect(last, lessThan(0.05));
    await _until(tester, now, now + 6000);
  });

  testWidgets('with reduce motion his reply\'s bubble is simply there', (
    tester,
  ) async {
    await _open(tester, reduceMotion: true);
    var now = await _until(tester, 0, _breathMs + 3500);
    await tester.tap(_chip(_full));
    await tester.pump();
    now = await _until(tester, now, now + _nextMs + 50);
    now = await _until(tester, now, now + 3000);
    const label = 'A2 · Einfache Sätze';
    await tester.tap(_chip(label));
    await tester.pump();
    now = await _untilShown(tester, now, _replyTo(label).text);
    expect(_shown(tester, _replyTo(label).text), 1);
    expect(_bubbleScale(tester, _replyTo(label).text), 1);
    await _until(tester, now, now + 8000);
  });

  for (final size in const [Size(440, 956), Size(375, 667), Size(390, 844)]) {
    for (final textScale in const [1.0, 1.3, 2.0]) {
      testWidgets('the bridge and every question fit under Nico, never over '
          'him (${size.width.toInt()}×${size.height.toInt()}, text '
          '×$textScale)', (tester) async {
        await _open(tester, size: size, textScale: textScale);
        var now = await _until(tester, 0, _offersIn + 10);
        final nico = tester.getRect(find.byType(TutorCharacter));
        // His figure: the artboard drawn to fit his box, centred.
        const art = TutorCharacter.artboard;
        final drawn =
            art.height *
            math.min(nico.width / art.width, nico.height / art.height);
        final figureBottom = nico.center.dy + drawn / 2;
        Future<void> fits(String question) async {
          expect(tester.takeException(), isNull);
          final words = tester.getRect(find.text(question));
          expect(words.top, greaterThanOrEqualTo(figureBottom));
          final chips = find.byType(AnswerChip);
          for (final chip in tester.widgetList<AnswerChip>(chips)) {
            final rect = tester.getRect(find.byWidget(chip));
            expect(rect.bottom, lessThanOrEqualTo(size.height - 34));
            expect(rect.left, greaterThanOrEqualTo(0));
            expect(rect.right, lessThanOrEqualTo(size.width));
          }
          // How much the words had to shrink to fit, if at all.
          final scale =
              words.height / tester.getSize(find.text(question)).height;
          debugPrint(
            'onboarding ${size.width.toInt()}×${size.height.toInt()} '
            '×$textScale: "${question.substring(0, 12)}…" at '
            '${scale.toStringAsFixed(2)}',
          );
          // At the usual text size it all fits as designed on a big phone
          // (the iPhone 17 Pro Max), and nearly so on a 6.1" one.
          if (textScale == 1 && size.width >= 440) {
            expect(scale, moreOrLessEquals(1, epsilon: 0.001));
          } else if (textScale == 1 && size.width >= 390) {
            expect(scale, greaterThan(0.95));
          }
        }

        await fits(OnboardingLine.bridge.text);
        final q1 = await _toLevel(tester, now);
        now = await _until(tester, q1, q1 + 1000);
        await fits(OnboardingLine.level.text);
        // An A1 learner: English under the questions and every answer, the
        // tallest they get.
        await tester.tap(_chip('A1 · Grundlagen'));
        await tester.pump();
        now = await _untilShown(tester, now, OnboardingLine.native.text);
        now = await _until(tester, now, now + 1000);
        await fits(OnboardingLine.native.text);
        now = await _answerNative(tester, now);
        now = await _until(tester, now, now + 1000);
        await fits(OnboardingLine.goals.text);
        await tester.tap(_chip('Prüfung (DTZ / Goethe / telc)'));
        await tester.tap(_chip('Reisen'));
        now = await _until(tester, now, now + 400);
        final weiter = tester.getRect(_weiter);
        expect(weiter.bottom, lessThanOrEqualTo(size.height - 34));
        expect(tester.getRect(find.byType(TutorCharacter)), nico);
        await tester.tap(_weiter);
        await tester.pump();
        now = await _untilShown(tester, now, OnboardingLine.exam.text);
        now = await _until(tester, now, now + 1000);
        await fits(OnboardingLine.exam.text);
        now = await _answerWordless(
          tester,
          now,
          'DTZ',
          OnboardingLine.examDate.text,
        );
        now = await _until(tester, now, now + 1000);
        await fits(OnboardingLine.examDate.text);
        now = await _answerWordless(
          tester,
          now,
          'Weiß noch nicht',
          OnboardingLine.style.text,
        );
        now = await _until(tester, now, now + 1000);
        await fits(OnboardingLine.style.text);
        await tester.tap(_chip('Frei sprechen'));
        now = await _until(tester, now, now + 400);
        expect(
          tester.getRect(_weiter).bottom,
          lessThanOrEqualTo(size.height - 34),
        );
        await _until(tester, now, now + 6000);
      });
    }
  }

  for (final size in const [Size(440, 956), Size(375, 667), Size(390, 844)]) {
    for (final textScale in const [1.0, 1.3, 2.0]) {
      for (final label in const [
        'A0 · Ganz neu', // with the English under his reply to the goals
        'B1 · Alltag & Gespräche',
        'C1+ · Fortgeschritten', // the longest
      ]) {
        testWidgets('his replies, the closing line too, fit under him '
            '(${size.width.toInt()}×${size.height.toInt()}, text ×$textScale, '
            '$label)', (tester) async {
          await _open(tester, size: size, textScale: textScale);
          final nico = tester.getRect(find.byType(TutorCharacter));
          const art = TutorCharacter.artboard;
          final drawn =
              art.height *
              math.min(nico.width / art.width, nico.height / art.height);
          final figureBottom = nico.center.dy + drawn / 2;
          void fits(OnboardingLine line) {
            expect(tester.takeException(), isNull);
            final words = tester.getRect(find.text(line.text));
            expect(words.top, greaterThanOrEqualTo(figureBottom));
            // His bubble, tail and all: right under him, never over him.
            final bubble = tester.getRect(_bubbleOf(line.text));
            expect(bubble.top, greaterThanOrEqualTo(figureBottom));
            expect(
              bubble.top - figureBottom,
              lessThanOrEqualTo(TutorStage.figureGap + 0.5),
            );
            expect(bubble.bottom, lessThanOrEqualTo(size.height - 34));
            expect(bubble.left, greaterThanOrEqualTo(0));
            expect(bubble.right, lessThanOrEqualTo(size.width));
            expect(words.bottom, lessThanOrEqualTo(size.height - 34));
            expect(words.left, greaterThanOrEqualTo(0));
            expect(words.right, lessThanOrEqualTo(size.width));
            expect(tester.getRect(find.byType(TutorCharacter)), nico);
            final scale =
                words.height / tester.getSize(find.text(line.text)).height;
            debugPrint(
              'statement ${size.width.toInt()}×${size.height.toInt()} '
              '×$textScale: "${line.text.substring(0, 12)}…" at '
              '${scale.toStringAsFixed(2)}',
            );
            if (find.text(line.hint ?? '').evaluate().isNotEmpty) {
              expect(_bubbleOf(line.hint!), findsOneWidget);
              final hint = tester.getRect(find.text(line.hint!));
              expect(hint.top, greaterThanOrEqualTo(words.bottom));
              expect(hint.bottom, lessThanOrEqualTo(size.height - 34));
              expect(hint.left, greaterThanOrEqualTo(0));
              expect(hint.right, lessThanOrEqualTo(size.width));
            }
            // At the usual text size, as designed on every phone.
            if (textScale <= 1.3) {
              expect(scale, moreOrLessEquals(1, epsilon: 0.001));
            }
          }

          final q1 = await _toLevel(tester, 0);
          var now = await _until(tester, q1, q1 + 1000);
          await tester.tap(_chip(label));
          await tester.pump();
          now = await _untilShown(tester, now, _replyTo(label).text);
          now = await _until(tester, now, now + 500);
          fits(_replyTo(label));
          await _tapAnywhere(tester);
          now = await _untilShown(tester, now, OnboardingLine.native.text);
          now = await _answerNative(tester, now);
          now = await _until(tester, now, now + 800);
          await tester.tap(_chip('Reisen'));
          now = await _until(tester, now, now + 400);
          await tester.tap(_weiter);
          now = await _untilShown(tester, now, _goalsReplyTo(label).text);
          now = await _until(tester, now, now + 500);
          fits(_goalsReplyTo(label));
          await _tapAnywhere(tester);
          now = await _untilShown(tester, now, OnboardingLine.style.text);
          now = await _until(tester, now, now + 800);
          await tester.tap(_chip('Frei sprechen'));
          now = await _until(tester, now, now + 400);
          await tester.tap(_weiter);
          now = await _untilShown(tester, now, OnboardingLine.closing.text);
          now = await _until(tester, now, now + 500);
          fits(OnboardingLine.closing);
          await _until(tester, now, now + 12000);
        });
      }

      for (final level in CefrLevel.values) {
        testWidgets('"Nur kurz mein Niveau": the closing line to ${level.code} '
            'fits under him (${size.width.toInt()}×${size.height.toInt()}, '
            'text ×$textScale)', (tester) async {
          await _open(tester, size: size, textScale: textScale);
          final nico = tester.getRect(find.byType(TutorCharacter));
          const art = TutorCharacter.artboard;
          final drawn =
              art.height *
              math.min(nico.width / art.width, nico.height / art.height);
          final line = OnboardingLine.levelClosings[level]!;
          final q1 = await _toLevel(tester, 0, offer: _brief);
          var now = await _until(tester, q1, q1 + 1000);
          await tester.tap(_chip(level.label));
          await tester.pump();
          now = await _untilShown(tester, now, line.text);
          now = await _until(tester, now, now + 500);
          expect(tester.takeException(), isNull);
          final words = tester.getRect(find.text(line.text));
          expect(words.top, greaterThanOrEqualTo(nico.center.dy + drawn / 2));
          final bubble = tester.getRect(_bubbleOf(line.text));
          expect(bubble.top, greaterThanOrEqualTo(nico.center.dy + drawn / 2));
          expect(bubble.bottom, lessThanOrEqualTo(size.height - 34));
          expect(bubble.left, greaterThanOrEqualTo(0));
          expect(bubble.right, lessThanOrEqualTo(size.width));
          expect(words.bottom, lessThanOrEqualTo(size.height - 34));
          expect(words.left, greaterThanOrEqualTo(0));
          expect(words.right, lessThanOrEqualTo(size.width));
          expect(tester.getRect(find.byType(TutorCharacter)), nico);
          final scale =
              words.height / tester.getSize(find.text(line.text)).height;
          debugPrint(
            'closing ${size.width.toInt()}×${size.height.toInt()} '
            '×$textScale: ${level.code} at ${scale.toStringAsFixed(2)}',
          );
          if (textScale <= 1.3) {
            expect(scale, moreOrLessEquals(1, epsilon: 0.001));
          }
          await _until(tester, now, now + 12000);
        });
      }
    }
  }

  testWidgets('login and intro make no nostril flare (not one of the Lesson '
      'demo\'s gestures), with motion or without', (tester) async {
    for (final reduceMotion in [false, true]) {
      await _open(tester, reduceMotion: reduceMotion);
      final gestures = _gestures(tester);
      var now = 0;
      if (reduceMotion) {
        now = await _until(tester, now, 12000);
      } else {
        final q1 = await _toLevel(tester, 0);
        now = await _until(tester, q1, q1 + 1000);
        now = await _answerLevel(tester, now);
        now = await _until(tester, now, now + 6000);
      }
      expect(gestures, isNot(contains(TutorGesture.flare)));
      expect(
        gestures,
        everyElement(
          isIn([TutorGesture.nod, TutorGesture.browFlash, TutorGesture.blink]),
        ),
      );
      if (reduceMotion) expect(gestures, isEmpty);
      await _until(tester, now, now + 3000);
      await tester.pumpWidget(const SizedBox());
    }
  });

  group('his words, lit as he says them (2026-12-12)', () {
    /// How many words of the line [text] shows as said.
    int said(WidgetTester tester, String text) => tester
        .widget<SpokenText>(
          find.byWidgetPredicate((w) => w is SpokenText && w.text == text),
        )
        .said!
        .value;

    testWidgets('a question waits unlit and each word lights up as his voice '
        'gets to it; the English under it is never dimmed', (tester) async {
      await _open(tester);
      const line = OnboardingLine.bridge;
      final shown = await _untilShown(tester, 0, line.text);
      expect(said(tester, line.text), 0);
      expect(find.text(line.hint!), findsOneWidget);
      expect(
        find.byWidgetPredicate((w) => w is SpokenText && w.text == line.hint),
        findsNothing,
      );
      // (Its words are laid out, unseen, from the start; they come in after
      // the breath.) His voice starts _bridgeSpeakMs after they do; word i
      // lights at its start, a hair ahead.
      const voice = _bridgeClip;
      final starts = spokenWordStarts[line.clip]!;
      var now = shown;
      for (final i in [1, 4, starts.length - 1]) {
        final lit =
            voice + math.max(0, starts[i] - SpokenProgress.leadMs).toInt();
        now = await _until(tester, now, lit - 24);
        expect(said(tester, line.text), lessThanOrEqualTo(i), reason: '$i');
        now = await _until(tester, now, lit + 24);
        expect(
          said(tester, line.text),
          greaterThanOrEqualTo(i + 1),
          reason: 'word $i',
        );
      }
      await _until(tester, now, voice + line.end + 40);
      expect(said(tester, line.text), SpokenText.words(line.text).length);
    });

    testWidgets('answered while he asks: the rest of the question lights at '
        'once (he stops; it stays readable)', (tester) async {
      await _open(tester);
      final start = await _toLevel(tester, 0);
      const line = OnboardingLine.level;
      await _until(tester, start, start + _speakMs + 500);
      expect(
        said(tester, line.text),
        lessThan(SpokenText.words(line.text).length),
      );
      await tester.tap(_chip('A2 · Einfache Sätze'));
      await tester.pump();
      expect(said(tester, line.text), SpokenText.words(line.text).length);
    });

    testWidgets(
      'without his voice his words are read, not heard: lit at once',
      (tester) async {
        await _open(tester, loads: false);
        const line = OnboardingLine.bridge;
        final shown = await _untilShown(tester, 0, line.text);
        await _until(tester, shown, _bridgeClip + _patienceMs + 50);
        expect(said(tester, line.text), SpokenText.words(line.text).length);
      },
    );
  });

  group('native language and exam (2026-12-22)', () {
    const examGoal = 'Prüfung (DTZ / Goethe / telc)';

    /// To "Welche Prüfung?", up and settled.
    Future<int> toExam(WidgetTester tester, {String own = 'Українська'}) async {
      final q1 = await _toLevel(tester, 0);
      var now = await _until(tester, q1, q1 + 1000);
      await tester.tap(_chip('A2 · Einfache Sätze'));
      await tester.pump();
      now = await _untilShown(tester, now, OnboardingLine.native.text);
      now = await _answerNative(tester, now, own: own);
      now = await _until(tester, now, now + 800);
      return _answerSeveral(
        tester,
        now,
        examGoal,
        _goalsReply,
        OnboardingLine.exam.text,
      );
    }

    /// The last question answered, from [now] on; who the learner is.
    Future<LearnerProfile> finish(
      WidgetTester tester,
      _Page page,
      int now,
    ) async {
      now = await _until(tester, now, now + 800);
      await tester.tap(_chip('Frei sprechen'));
      now = await _until(tester, now, now + 400);
      await tester.tap(_weiter);
      await _until(tester, now, now + 9000);
      return page.done.single;
    }

    testWidgets('an exam and its day: asked after the goals, without a word, '
        'the day from a German calendar; one dot for both', (tester) async {
      final page = await _open(tester);
      List<StepMark> marks() =>
          tester.widget<ProgressDots>(find.byType(ProgressDots)).marks;
      var now = await toExam(tester);
      expect(marks(), hasLength(5));
      expect(marks()[3], StepMark.current);
      now = await _answerWordless(
        tester,
        now,
        'telc B1',
        OnboardingLine.examDate.text,
      );
      expect(marks()[3], StepMark.current);
      now = await _until(tester, now, now + 1000);

      // Closed again, nothing is answered.
      await tester.tap(_chip('Datum wählen'));
      now = await _until(tester, now, now + 500);
      expect(find.text('Prüfungstermin'), findsOneWidget);
      await tester.tap(find.text('Abbrechen'));
      now = await _until(tester, now, now + 3000);
      expect(find.text(OnboardingLine.examDate.text), findsOneWidget);
      expect(_chipWidget(tester, 'Datum wählen').selected, isFalse);

      // The first day of the next month.
      await tester.tap(_chip('Datum wählen'));
      now = await _until(tester, now, now + 500);
      await tester.tap(find.byTooltip('Nächster Monat'));
      now = await _until(tester, now, now + 500);
      await tester.tap(find.text('1'));
      now = await _until(tester, now, now + 100);
      await tester.tap(find.text('OK'));
      await tester.pump();
      final today = DateTime.now();
      final day = DateTime(today.year, today.month + 1);
      now = await _until(tester, now, now + 400);
      expect(_chipWidget(tester, ExamDate.label(day)).selected, isTrue);
      now = await _untilShown(tester, now, OnboardingLine.style.text);
      expect(marks()[4], StepMark.current);

      final learner = await finish(tester, page, now);
      expect(learner.nativeLanguage, 'uk');
      expect(learner.exam, TargetExam.telcB1);
      expect(learner.examDate, day);
    });

    testWidgets('closing the calendar after "Weiß noch nicht": that holds', (
      tester,
    ) async {
      final page = await _open(tester);
      var now = await toExam(tester);
      now = await _answerWordless(
        tester,
        now,
        'DTZ',
        OnboardingLine.examDate.text,
      );
      now = await _until(tester, now, now + 1000);
      await tester.tap(_chip('Weiß noch nicht'));
      now = await _until(tester, now, now + 200);
      await tester.tap(_chip('Datum wählen'));
      now = await _until(tester, now, now + 1500);
      expect(find.text('Prüfungstermin'), findsOneWidget);
      await tester.tap(find.text('Abbrechen'));
      await tester.pump();
      now = await _untilShown(tester, now, OnboardingLine.style.text);
      final learner = await finish(tester, page, now);
      expect(learner.exam, TargetExam.dtz);
      expect(learner.examDate, isNull);
    });

    testWidgets('no exam known yet: no question about its day; another '
        'language: none is kept', (tester) async {
      final page = await _open(tester);
      var now = await toExam(tester, own: 'Andere Sprache');
      now = await _answerWordless(
        tester,
        now,
        'Weiß noch nicht',
        OnboardingLine.style.text,
      );
      final learner = await finish(tester, page, now);
      expect(learner.goals, [LearningGoal.exam]);
      expect(learner.exam, isNull);
      expect(learner.examDate, isNull);
      expect(learner.nativeLanguage, isNull);
    });
  });

  group('progress dots (2026-12-12)', () {
    List<StepMark> marks(WidgetTester tester) =>
        tester.widget<ProgressDots>(find.byType(ProgressDots)).marks;

    testWidgets('the full path: four, the question the learner is on a '
        'pill, which slides on as they answer', (tester) async {
      await _open(tester);
      var t = await _toLevel(tester, 0);
      expect(marks(tester), [
        StepMark.current,
        StepMark.waiting,
        StepMark.waiting,
        StepMark.waiting,
      ]);
      t = await _until(tester, t, t + 800);
      await tester.tap(_chip('A2 · Einfache Sätze'));
      await tester.pump();
      for (final _ in [0, 1]) {
        // At once, and still there as he asks the next.
        expect(marks(tester), [
          StepMark.done,
          StepMark.current,
          StepMark.waiting,
          StepMark.waiting,
        ]);
        t = await _untilShown(tester, t, OnboardingLine.native.text);
      }
      // At the top of the page, above his hair (the top of his box is empty:
      // his artboard is fitted in it, and his hair starts 16 units down).
      final box = tester.getRect(find.byType(TutorCharacter));
      const art = TutorCharacter.artboard;
      final unit = math.min(box.width / art.width, box.height / art.height);
      final hair = box.center.dy - (art.height / 2 - 16) * unit;
      expect(
        tester.getRect(find.byType(ProgressDots)).bottom,
        lessThan(hair - 16),
      );
    });

    testWidgets('the brief path (one question) has none', (tester) async {
      await _open(tester);
      await _toLevel(tester, 0, offer: _brief);
      expect(find.byType(ProgressDots), findsNothing);
    });

    testWidgets('none before the learner has said yes', (tester) async {
      await _open(tester);
      await _untilShown(tester, 0, OnboardingLine.bridge.text);
      expect(find.byType(ProgressDots), findsNothing);
    });
  });
}
