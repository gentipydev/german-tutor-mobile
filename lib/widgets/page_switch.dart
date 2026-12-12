import 'package:flutter/widgets.dart';

import '../theme/app_tokens.dart';
import '../theme/theme_context.dart';

/// Shows one page at a time, and never two at once: each may hold Nico's
/// face (`TutorPresence.face`), and only one page can.
///
/// When [child] becomes another page (a different key or type):
/// - with [handOver], the new page takes the old one's place in the same
///   frame. The old page has already cleared its own words and buttons away,
///   and both show Nico in the same place (`TutorStage`), so his face moves
///   across untouched and only the new page's controls come in;
/// - otherwise the old page fades out, then the new one fades in. Put the
///   wash under the switch, so the fades never dim the backdrop.
///
/// A page that arrives while the old one is still fading out waits for it;
/// only the newest one comes in.
class PageSwitch extends StatefulWidget {
  const PageSwitch({super.key, required this.child, this.handOver = false});

  final Widget child;

  /// Whether a new [child] takes over at once (see the class doc).
  final bool handOver;

  static const fadeOut = Duration(milliseconds: 250);
  static const fadeIn = Duration(milliseconds: 350);

  @override
  State<PageSwitch> createState() => _PageSwitchState();
}

class _PageSwitchState extends State<PageSwitch>
    with SingleTickerProviderStateMixin {
  late final _opacity = AnimationController(vsync: this, value: 1);
  late Widget _shown = widget.child;
  bool _leaving = false;

  @override
  void didUpdateWidget(PageSwitch oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_leaving) return;
    if (Widget.canUpdate(_shown, widget.child) || widget.handOver) {
      _shown = widget.child;
    } else {
      _leave();
    }
  }

  Future<void> _leave() async {
    _leaving = true;
    await _opacity.animateTo(
      0,
      duration: context.motion(PageSwitch.fadeOut),
      curve: AppMotion.curve,
    );
    if (!mounted) return;
    setState(() {
      _leaving = false;
      _shown = widget.child;
    });
    _opacity.animateTo(
      1,
      duration: context.motion(PageSwitch.fadeIn),
      curve: AppMotion.curveEnter,
    );
  }

  @override
  void dispose() {
    _opacity.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      FadeTransition(opacity: _opacity, child: _shown);
}
