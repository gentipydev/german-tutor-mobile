import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:marionette_flutter/marionette_flutter.dart';
import 'package:rive/rive.dart';

import 'appointments/appointment_sound.dart';
import 'auth/auth_gate.dart';
import 'auth/auth_service.dart';
import 'backend/backend_wake.dart';
import 'config/env.dart';
import 'course/unit_clips.dart';
import 'course/unit_sound.dart';
import 'data/api_client.dart';
import 'data/app_data.dart';
import 'data/old_settings.dart';
import 'licenses.dart';
import 'places/places.dart';
import 'theme/app_theme.dart';
import 'theme/system_bars.dart';
import 'theme/theme_mode_scope.dart';
import 'tutors/tutor_choice.dart';
import 'widgets/exercise/shows_once.dart';

Future<void> main() async {
  // A debug build lets Marionette in, so an agent can see and drive the
  // running app; a release build never starts it.
  if (kDebugMode) {
    MarionetteBinding.ensureInitialized();
  } else {
    WidgetsFlutterBinding.ensureInitialized();
  }
  addLicenses();
  await RiveNative.init();
  await Env.load();
  // One connection pool for every call to the backend.
  final client = http.Client();
  // First, so a sleeping backend wakes while the learner signs in; calls
  // made meanwhile wait for it.
  final wake = BackendWake(client: client)..start();
  // The phone's database opens behind the first frame.
  final data = AppData.open(
    api: ApiClient(client: client, wake: wake),
    can: featuresOf(places),
  );
  await AuthService.initialize();
  // The units' recordings this app has (a small index per tutor): the
  // course's pages ask it as they're built.
  UnitClips.current = await BundledUnitClips.load();
  AppointmentClips.current = await AppointmentClips.load();
  // What plays them, and the phone's German voice for the grammar exercises'
  // finished sentences (found in the background).
  final sound = AppUnitSound();
  UnitSound.current = sound;
  unawaited(sound.prepare());
  // (No exercise is reached before it is read.)
  unawaited(readPhone(DeviceChoiceStore()));
  runApp(TutorApp(choice: await TutorChoice.load(), data: data));
}

/// What the exercises find on this phone as the app starts: the gestures that have
/// shown themselves there. And what the app no longer has a use for goes.
Future<void> readPhone(ChoiceStore phone) async {
  KnownGestures.current = await KnownGestures.load(phone);
  await clearOldSettings(phone);
}

class TutorApp extends StatelessWidget {
  const TutorApp({super.key, this.choice, this.data});

  /// Who teaches, as this device remembers it.
  final TutorChoice? choice;

  /// The learner's data on the phone.
  final AppData? data;

  @override
  Widget build(BuildContext context) {
    return ThemeModeScope(
      builder: (context, mode) => MaterialApp(
        title: 'Sprechi',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        themeMode: mode,
        // Clear system bars under every page, a sheet or a dialog too.
        builder: SystemBars.wrap,
        home: AuthGate(choice: choice, data: data),
      ),
    );
  }
}
