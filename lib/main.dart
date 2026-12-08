import 'package:flutter/material.dart';
import 'package:rive/rive.dart';

import 'auth/auth_gate.dart';
import 'auth/auth_service.dart';
import 'config/env.dart';
import 'theme/app_theme.dart';
import 'theme/theme_mode_scope.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await RiveNative.init();
  await Env.load();
  await AuthService.initialize();
  runApp(const TutorApp());
}

class TutorApp extends StatelessWidget {
  const TutorApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ThemeModeScope(
      builder: (context, mode) => MaterialApp(
        title: 'Deutsch mit Nico',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        themeMode: mode,
        home: const AuthGate(),
      ),
    );
  }
}
