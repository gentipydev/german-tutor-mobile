import 'dart:ui' show FrameTiming;

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/grammar/practice.dart';
import 'package:german_tutor_mobile/lab/exercise_kinds.dart';
import 'package:german_tutor_mobile/lab/exercise_lab.dart';
import 'package:german_tutor_mobile/lab/lab_hand.dart';
import 'package:german_tutor_mobile/widgets/exercise/exercise_parts.dart'
    show PageFoot;
import 'package:german_tutor_mobile/widgets/exercise/verdict.dart';
import 'package:german_tutor_mobile/widgets/grammar/grammar_card_view.dart';
import 'package:german_tutor_mobile/widgets/grammar/round_end.dart';
import 'package:integration_test/integration_test.dart';

/// How smooth the grammar exercises are: how long every frame waits for its turn, and
/// takes to be built and to be drawn, while a deck is swiped, a sentence changes or is
/// put right, a page turns and a round ends (2026-12-29).
///
///     flutter drive --profile --keep-app-running -d <phone> \
///       --driver=test_driver/exercise_frames_test.dart \
///       --target=integration_test/exercise_frames_test.dart
///
/// `--keep-app-running` matters: without it Flutter takes the app off the phone when it
/// is done, with everything that is saved in it. With it this test stays there in the
/// app's place, until the app is installed over it again.
///
/// The driver prints a table and keeps every frame in `build/exercise_frames.json`. A
/// frame has 8.3 ms at 120 Hz and 16.7 ms at 60 Hz. Only a real phone in profile mode
/// says how smooth it is: a simulator runs a debug build and draws with the Mac, and
/// shows no more than that this test works.
///
/// The exercises are the lab's (`lib/lab/`), and so is the hand that answers them:
/// always the same ones, touched in the same way.
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  final moments = <String, List<FrameTiming>>{};

  /// The frames from [what]'s first to its last, with those of [moment] so far.
  Future<void> watch(String moment, Future<void> Function() what) async {
    final seen = <FrameTiming>[];
    void sees(List<FrameTiming> some) => seen.addAll(some);
    int now() => binding.platformDispatcher.frameData.frameNumber;
    binding.addTimingsCallback(sees);
    final from = now();
    await what();
    final to = now();
    // (The engine tells of its frames later, several at once.)
    await Future<void>.delayed(const Duration(milliseconds: 1200));
    binding.removeTimingsCallback(sees);
    (moments[moment] ??= []).addAll(
      seen.where((f) => f.frameNumber > from && f.frameNumber <= to),
    );
  }

  testWidgets('swipe deck, sentence change, page turn and round end', (
    tester,
  ) async {
    // Frames as the phone asks for them, and the lab's hand may touch the page.
    binding
      ..framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.benchmarkLive
      ..shouldPropagateDevicePointerEvents = true;
    final control = LabControl();
    await tester.pumpWidget(ExerciseLab(control: control));
    Future<void> wait(int ms) => tester.pump(Duration(milliseconds: ms));

    /// The lab's hand on what is opened now, once that has come in. (The very first
    /// page of an app takes its time.)
    Future<LabHand> open(String what, {Type page = RoundFrame}) async {
      control.show(null);
      await wait(300);
      control.show(what);
      while (find.byType(page).evaluate().isEmpty) {
        await wait(50);
      }
      await wait(page == RoundFrame ? 1500 : 2600);
      final stage = tester.element(find.byType(page));
      return LabHand(() => stage, drags: true);
    }

    void stands(Verdict verdict) => expect(
      tester.widget<VerdictLine>(find.byType(VerdictLine)).verdict,
      verdict,
    );

    var hand = await open('deck');
    await watch('swipe deck', () async {
      await hand.answer(LabAnswer.right);
      await wait(900);
    });
    stands(Verdict.right);

    hand = await open('change');
    await watch('sentence change', () async {
      await hand.answer(LabAnswer.right);
      await wait(1700);
    });
    stands(Verdict.right);

    // (Its words are laid before: what is watched begins with "Prüfen".)
    hand = await open('build');
    await hand.answer(LabAnswer.wrong, checks: false);
    await wait(900);
    await watch('sentence put right', () async {
      await hand.tapText(PageFoot.checks);
      await wait(1900);
    });
    stands(Verdict.missed);

    // A whole round. ("Weiß nicht" everywhere: such a page waits for its "Weiter".)
    hand = await open('round', page: GrammarCardView);
    await hand.tapText(GrammarCardView.practise);
    await wait(1300);
    for (var at = 1; at <= PracticeRound.size; at++) {
      await hand.answer(LabAnswer.unsure);
      await wait(2600);
      final ends = at == PracticeRound.size;
      await watch(ends ? 'round end' : 'page turn', () async {
        await hand.tapText('Weiter');
        await wait(ends ? 1700 : 700);
      });
    }
    expect(find.byType(RoundEnd), findsOneWidget);

    for (final MapEntry(key: moment, value: frames) in moments.entries) {
      expect(frames.length, greaterThan(20), reason: moment);
    }
    binding.shouldPropagateDevicePointerEvents = false;
    binding.reportData = {
      'mode': kProfileMode
          ? 'profile'
          : kReleaseMode
          ? 'release'
          : 'debug',
      'hertz': tester.view.display.refreshRate,
      'moments': {
        for (final MapEntry(key: moment, value: frames) in moments.entries)
          moment: {
            'wait': [for (final f in frames) f.vsyncOverhead.inMicroseconds],
            'build': [for (final f in frames) f.buildDuration.inMicroseconds],
            'draw': [for (final f in frames) f.rasterDuration.inMicroseconds],
          },
      },
    };
    // (Without a screen reader the phone doesn't build what one is told, either.)
  }, semanticsEnabled: false);
}
