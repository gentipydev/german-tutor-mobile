import 'package:flutter/material.dart';
import 'package:rive/rive.dart';

import 'screens/lesson_screen.dart';
import 'screens/tutor_expression.dart';
import 'theme/app_theme.dart';
import 'theme/theme_mode_scope.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await RiveNative.init();
  runApp(const _ExpressionTour());
}

class _ExpressionTour extends StatelessWidget {
  const _ExpressionTour();

  static const _reduceMotion = bool.fromEnvironment('REDUCE_MOTION');

  /// Seconds per step; raise it (e.g. `--dart-define=TOUR_SECONDS=10`) to see a mood's whole loop.
  static const _stepSeconds = int.fromEnvironment(
    'TOUR_SECONDS',
    defaultValue: 3,
  );

  /// Step to start on, by enum name, e.g. `--dart-define=TOUR_START=loudness`.
  static const _start = String.fromEnvironment('TOUR_START');

  @override
  Widget build(BuildContext context) {
    return ThemeModeScope(
      builder: (context, mode) => MaterialApp(
        title: 'German Tutor: expression tour',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        themeMode: mode,
        builder: (context, child) => _reduceMotion
            ? MediaQuery(
                data: MediaQuery.of(context).copyWith(disableAnimations: true),
                child: child!,
              )
            : child!,
        home: LessonScreen(
          autoAdvance: const Duration(seconds: _stepSeconds),
          initialStep: TutorExpression.values.firstWhere(
            (step) => step.name == _start,
            orElse: () => TutorExpression.neutral,
          ),
        ),
      ),
    );
  }
}
