import 'package:flutter/material.dart';

import 'tutor_colors.dart';

/// Short, readable access to the theme from any widget:
///   context.colors.primary, context.text.bodyLarge, context.tutorColors.correction
extension ThemeContext on BuildContext {
  ThemeData get theme => Theme.of(this);
  ColorScheme get colors => Theme.of(this).colorScheme;
  TextTheme get text => Theme.of(this).textTheme;
  TutorColors get tutorColors => Theme.of(this).extension<TutorColors>()!;

  /// True when the user asked the OS to reduce motion.
  bool get reduceMotion => MediaQuery.disableAnimationsOf(this);

  /// Returns [d], or zero when motion should be reduced.
  Duration motion(Duration d) => reduceMotion ? Duration.zero : d;
}
