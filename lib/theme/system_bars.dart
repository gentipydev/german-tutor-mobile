import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'theme_context.dart';

/// What every page asks the system's bars for (2026-12-24).
///
/// The navigation bar is **clear**: transparent, no contrast enforced by the
/// system, dark buttons on the light theme and light ones on the dark. The
/// page runs under it. (Flutter's own `SystemUiOverlayStyle.light` and `.dark`
/// ask for a black bar with white buttons: on a phone with three buttons that
/// was a dark strip over the page's lower edge.)
///
/// The status bar's icons follow the app's theme, which can differ from the
/// system's.
abstract final class SystemBars {
  static const _clear = Color(0x00000000);

  /// The bars for a page in [theme].
  static SystemUiOverlayStyle of(Brightness theme) {
    final dark = theme == Brightness.dark;
    final icons = dark ? Brightness.light : Brightness.dark;
    return SystemUiOverlayStyle(
      statusBarIconBrightness: icons,
      // (iOS: the bar is as bright as the page under it.)
      statusBarBrightness: theme,
      systemNavigationBarColor: _clear,
      systemNavigationBarDividerColor: _clear,
      systemNavigationBarIconBrightness: icons,
      systemNavigationBarContrastEnforced: false,
    );
  }

  /// For `MaterialApp.builder`: whatever is shown asks for these bars, a
  /// sheet or a dialog too.
  static Widget wrap(BuildContext context, Widget? child) =>
      AnnotatedRegion<SystemUiOverlayStyle>(
        value: of(Theme.of(context).brightness),
        child: child ?? const SizedBox.shrink(),
      );

  /// From this height on the bar at the lower edge has buttons (three of
  /// them, 48 high); under it, it is only the line of the gestures.
  static const buttons = 40.0;
}

/// A page under clear bars: it asks for them ([SystemBars.of]), and where the
/// phone has buttons at its lower edge, a short fade to [paper] lies behind
/// them, over the page, so that they can be read while something scrolls
/// under them.
class ClearBars extends StatelessWidget {
  const ClearBars({super.key, required this.paper, required this.child});

  /// The page's colour at its lower edge.
  final Color paper;
  final Widget child;

  /// How much of [paper] there is at the very edge, and how far over the bar
  /// the fade begins.
  static const strength = 0.92, over = 10.0;

  @override
  Widget build(BuildContext context) {
    final bar = MediaQuery.viewPaddingOf(context).bottom;
    final fades =
        defaultTargetPlatform == TargetPlatform.android &&
        bar >= SystemBars.buttons;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemBars.of(context.theme.brightness),
      child: Stack(
        fit: StackFit.passthrough,
        children: [
          child,
          if (fades)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: bar + over,
              child: IgnorePointer(
                child: DecoratedBox(
                  key: const ValueKey('bar-fade'),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        paper.withValues(alpha: 0),
                        paper.withValues(alpha: strength),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
