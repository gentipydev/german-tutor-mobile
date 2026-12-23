import 'dart:async';

import 'package:flutter/material.dart';

import '../../course/read_aloud.dart';
import '../../course/unit_sound.dart';
import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../exercise/said_sentence.dart';
import '../notebook/notebook_parts.dart';
import '../speech_bubble.dart';
import '../spoken_language.dart';

/// The small speaker at the end of a round's header (2026-12-23): with it on,
/// every finished sentence is read out by itself ([ReadAloud]). Tapped, it says
/// for a moment what it does now.
///
/// It lies over the whole page, from the header's top left corner, so that a
/// finger has room for it: the page keeps its corner there free.
class ReadAloudSwitch extends StatefulWidget {
  const ReadAloudSwitch({
    super.key,
    required this.line,
    required this.help,
    this.shown = true,
  });

  /// How tall the header's line is.
  final double line;

  /// English under the German (A0–A1).
  final bool help;

  /// False: there is nothing more to read out.
  final bool shown;

  /// Only where the phone has a German voice.
  static bool get stands => UnitSound.current.canSay;

  /// What the header's line leaves free for it at its end.
  static const room = SentenceSpeaker.icon + Space.sm + Space.xs;

  static const on = ('Sätze vorlesen: an', 'Read sentences aloud: on');
  static const off = ('Sätze vorlesen: aus', 'Read sentences aloud: off');

  /// How long it says what it does.
  static const says = Duration(milliseconds: 1800);

  @override
  State<ReadAloudSwitch> createState() => _ReadAloudSwitchState();
}

class _ReadAloudSwitchState extends State<ReadAloudSwitch> {
  final _aloud = ReadAloud.current;
  Timer? _says;

  void _turn() {
    _aloud.turn(on: !_aloud.value);
    _says?.cancel();
    setState(() {
      _says = Timer(ReadAloudSwitch.says, () => setState(() => _says = null));
    });
  }

  @override
  void didUpdateWidget(ReadAloudSwitch old) {
    super.didUpdateWidget(old);
    if (widget.shown) return;
    _says?.cancel();
    _says = null;
  }

  @override
  void dispose() {
    _says?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: _aloud,
    builder: (context, on, _) {
      final (de, en) = on ? ReadAloudSwitch.on : ReadAloudSwitch.off;
      const touch = OrbSize.minTapTarget, icon = SentenceSpeaker.icon;
      return Stack(
        children: [
          Positioned(
            top: 0,
            right: Space.lg - (touch - icon) / 2,
            child: _fading(
              shown: widget.shown,
              child: CornerButton(
                label: widget.help ? german(de) + english(', $en') : german(de),
                toggled: on,
                onTap: _turn,
                // (In the middle of the header's line; its room goes on under
                // that.)
                alignment: Alignment(0, (widget.line - touch) / (touch - icon)),
                child: Icon(
                  on ? Icons.volume_up_rounded : Icons.volume_off_outlined,
                  size: icon,
                  color: on
                      ? context.colors.primary
                      : context.colors.onSurfaceVariant,
                ),
              ),
            ),
          ),
          Positioned(
            top: widget.line + Space.sm,
            right: Space.md,
            left: Space.md,
            child: Align(
              alignment: Alignment.topRight,
              child: IgnorePointer(
                child: ExcludeSemantics(
                  child: AnimatedOpacity(
                    opacity: _says == null ? 0 : 1,
                    duration: context.motion(AppMotion.quick),
                    child: _bubble(context, de, en),
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    },
  );

  Widget _fading({required bool shown, required Widget child}) => IgnorePointer(
    ignoring: !shown,
    child: ExcludeSemantics(
      excluding: !shown,
      child: AnimatedOpacity(
        opacity: shown ? 1 : 0,
        duration: context.motion(AppMotion.quick),
        child: child,
      ),
    ),
  );

  Widget _bubble(BuildContext context, String de, String en) {
    final scheme = context.colors;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: SpeechBubble.fillFor(scheme),
        borderRadius: const BorderRadius.all(Radii.md),
        boxShadow: SpeechBubble.shadowsFor(scheme),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: Space.md,
          vertical: Space.sm,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            GermanText(
              de,
              style: context.text.labelLarge?.copyWith(color: scheme.onSurface),
            ),
            if (widget.help) HelpLine(en),
          ],
        ),
      ),
    );
  }
}
