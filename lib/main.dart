import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:rive/rive.dart';

import 'auth/auth_gate.dart';
import 'auth/auth_service.dart';
import 'backend/backend_wake.dart';
import 'config/env.dart';
import 'data/api_client.dart';
import 'data/app_data.dart';
import 'theme/app_theme.dart';
import 'theme/theme_mode_scope.dart';
import 'tutors/tutor_choice.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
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
  );
  await AuthService.initialize();
  runApp(TutorApp(choice: await TutorChoice.load(), data: data));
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
        home: AuthGate(choice: choice, data: data),
      ),
    );
  }
}
