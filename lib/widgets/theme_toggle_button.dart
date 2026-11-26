import 'package:flutter/material.dart';

import '../theme/app_tokens.dart';
import '../theme/theme_context.dart';
import '../theme/theme_mode_scope.dart';

/// Switches the app between light and dark. The icon shows the theme it
/// switches to; screen readers hear the tooltip.
class ThemeToggleButton extends StatelessWidget {
  const ThemeToggleButton({super.key});

  @override
  Widget build(BuildContext context) {
    final dark = context.theme.brightness == Brightness.dark;
    return IconButton(
      onPressed: () => ThemeModeScope.toggle(context),
      tooltip: dark ? 'Switch to light theme' : 'Switch to dark theme',
      color: context.colors.onSurfaceVariant,
      icon: AnimatedSwitcher(
        duration: context.motion(AppMotion.standard),
        child: Icon(
          dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
          key: ValueKey(dark),
        ),
      ),
    );
  }
}
