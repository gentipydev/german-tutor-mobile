import 'package:flutter/material.dart';

/// Holds the app's light/dark choice. Goes above [MaterialApp]:
///
///   ThemeModeScope(
///     builder: (context, mode) => MaterialApp(themeMode: mode, ...),
///   )
///
/// Starts in light mode whatever the system uses. [toggle] switches to the
/// opposite of what is on screen, [choose] to one (the settings' "Hell" and
/// "Dunkel"); the choice lasts until the app closes.
class ThemeModeScope extends StatefulWidget {
  const ThemeModeScope({super.key, required this.builder});

  final Widget Function(BuildContext context, ThemeMode mode) builder;

  /// Switches the app to the opposite of the brightness [context] shows.
  static void toggle(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<_Toggle>();
    assert(scope != null, 'No ThemeModeScope above this widget.');
    scope?.toggle(Theme.of(context).brightness);
  }

  /// Switches the app to [brightness], whatever shows now.
  static void choose(BuildContext context, Brightness brightness) {
    final scope = context.getInheritedWidgetOfExactType<_Toggle>();
    assert(scope != null, 'No ThemeModeScope above this widget.');
    // The toggle flips what shows: say the opposite shows.
    scope?.toggle(
      brightness == Brightness.dark ? Brightness.light : Brightness.dark,
    );
  }

  @override
  State<ThemeModeScope> createState() => _ThemeModeScopeState();
}

class _ThemeModeScopeState extends State<ThemeModeScope> {
  ThemeMode _mode = ThemeMode.light;

  // Flips what's showing.
  void _toggle(Brightness showing) => setState(() {
    _mode = showing == Brightness.dark ? ThemeMode.light : ThemeMode.dark;
  });

  @override
  Widget build(BuildContext context) =>
      _Toggle(toggle: _toggle, child: widget.builder(context, _mode));
}

class _Toggle extends InheritedWidget {
  const _Toggle({required this.toggle, required super.child});

  final ValueChanged<Brightness> toggle;

  // Read without a dependency (see [ThemeModeScope.toggle]): nothing below
  // rebuilds from this widget; they rebuild from the Theme it changes.
  @override
  bool updateShouldNotify(_Toggle oldWidget) => false;
}
