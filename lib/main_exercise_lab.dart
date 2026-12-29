// The exercise lab: a developer's page, not part of the app.
//
//     flutter run -t lib/main_exercise_lab.dart
//
// Every kind of exercise as a round of a rule has it, with Warum?, Satzbahn and
// Wortbau, which the pieces gallery can't show (the phone makes them itself), a
// whole round and its end (lib/lab/). Switches: who answers, right, wrong or
// "Weiß nicht", and by tapping or by carrying; light and dark; text size; a small
// phone; reduce motion; the English help; whether the gestures are new and show
// themselves; at which stage a round is; slow motion, which slows the timers down,
// too. No sign-in, no backend.
//
// In a debug build Marionette can drive it, and a tool can set the switches at
// once, over the VM service: `ext.flutter.lab?open=gap&answer=wrong&dark=true`
// ([LabControl.told]).
//
// A release build of the app (lib/main.dart) holds nothing of it
// (test/exercise/exercise_lab_test.dart).
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:marionette_flutter/marionette_flutter.dart';

import 'course/unit_clips.dart';
import 'lab/exercise_lab.dart';

void main() => runZoned(
  () async {
    if (kDebugMode) {
      MarionetteBinding.ensureInitialized();
    } else {
      WidgetsFlutterBinding.ensureInitialized();
    }
    // "Hör zu und bau den Satz" is shown only with its recording. (The lab plays
    // nothing: what plays the recordings isn't there.)
    UnitClips.current = await BundledUnitClips.load();
    final control = LabControl();
    if (kDebugMode) {
      registerMarionetteExtension(
        name: 'lab',
        description:
            'Sets the exercise lab\'s switches and opens a kind, a round or the '
            'list: open, answer, drags, dark, scale, small, reduceMotion, help, '
            'shows, slow, stage.',
        callback: (params) async {
          control.told(params);
          return MarionetteExtensionResult.success({'open': control.open});
        },
      );
    }
    runApp(ExerciseLab(control: control));
  },
  // Slow motion slows down what is drawn; so that all of it stays in step, the
  // timers, too.
  zoneSpecification: ZoneSpecification(
    createTimer: (self, parent, zone, d, run) =>
        parent.createTimer(zone, d * timeDilation, run),
    createPeriodicTimer: (self, parent, zone, d, run) =>
        parent.createPeriodicTimer(zone, d * timeDilation, run),
  ),
);
