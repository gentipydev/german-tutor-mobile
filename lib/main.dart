import 'package:flutter/material.dart';
import 'package:rive/rive.dart';

import 'screens/lesson_screen.dart';
import 'theme/app_theme.dart';
import 'theme/theme_mode_scope.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await RiveNative.init();
  runApp(const TutorApp());
}

class TutorApp extends StatelessWidget {
  const TutorApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ThemeModeScope(
      builder: (context, mode) => MaterialApp(
        title: 'German Tutor',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        themeMode: mode,
        home: const LessonScreen(),
      ),
    );
  }
}
