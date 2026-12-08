import 'package:flutter/material.dart';
import 'package:rive/rive.dart';

import 'config/env.dart';
import 'screens/lesson_screen.dart';
import 'screens/tutor_expression.dart';
import 'theme/app_theme.dart';
import 'theme/theme_mode_scope.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await RiveNative.init();
  await Env.load();
  runApp(const _ExpressionTour());
}

class _ExpressionTour extends StatelessWidget {
  const _ExpressionTour();

  /// REDUCE_MOTION, TOUR_SECONDS and TOUR_START come from `.env` (see [Env]).
  @override
  Widget build(BuildContext context) {
    return ThemeModeScope(
      builder: (context, mode) => MaterialApp(
        title: 'Deutsch mit Nico: expression tour',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        themeMode: mode,
        builder: (context, child) => Env.reduceMotion
            ? MediaQuery(
                data: MediaQuery.of(context).copyWith(disableAnimations: true),
                child: child!,
              )
            : child!,
        home: LessonScreen(
          autoAdvance: Duration(seconds: Env.tourSeconds),
          initialStep: TutorExpression.values.firstWhere(
            (step) => step.name == Env.tourStart,
            orElse: () => TutorExpression.neutral,
          ),
        ),
      ),
    );
  }
}
