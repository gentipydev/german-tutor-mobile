import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../theme/app_tokens.dart';
import '../theme/theme_context.dart';
import 'light.dart';
import 'rise.dart';
import 'spoken_language.dart';
import 'spoken_text.dart';

/// The greeting, big and in the accent colour: on the sign-in page and, in
/// the same place, in the carousel before it.
///
/// When it changes to the welcome, the new words roll in like an odometer:
/// the old word up and out, the new one up from below; and they catch his
/// [wave] of light as it passes ([CatchesLight]).
class GreetingWord extends StatelessWidget {
  const GreetingWord({
    super.key,
    required this.text,
    this.wave,
    this.source,
    this.said,
  }) : assert((wave == null) == (source == null));

  final String text;

  /// His light passing over it; null: none.
  final Animation<double>? wave;

  /// The box his light leaves from.
  final GlobalKey? source;

  /// How many of its words he has said, lit as he says them ([SpokenText]);
  /// null shows them all.
  final ValueListenable<int>? said;

  static const roll = Duration(milliseconds: 380);

  @override
  Widget build(BuildContext context) {
    final ink = context.colors.primary;
    final style = context.text.displaySmall?.copyWith(color: ink);
    final Widget words = said == null
        ? Text(text, maxLines: 1, softWrap: false, style: style)
        : SpokenText(text, said: said, style: style);
    return Semantics(
      attributedLabel: german(text),
      excludeSemantics: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minWidth: double.infinity,
          minHeight: OrbSize.minTapTarget,
        ),
        child: ClipRect(
          child: AnimatedSwitcher(
            duration: context.motion(roll),
            switchInCurve: AppMotion.curve,
            switchOutCurve: AppMotion.curve,
            // A new builder each build, so the outgoing word is rebuilt with
            // it and leaves upward.
            transitionBuilder: (child, animation) {
              final incoming = child.key == ValueKey(text);
              return SlideTransition(
                position: animation.drive(
                  Tween(
                    begin: Offset(0, incoming ? 0.7 : -0.7),
                    end: Offset.zero,
                  ),
                ),
                child: FadeTransition(opacity: animation, child: child),
              );
            },
            child: FittedBox(
              key: ValueKey(text),
              fit: BoxFit.scaleDown,
              child: switch ((wave, source)) {
                (final wave?, final source?) => CatchesLight(
                  wave: wave,
                  source: source,
                  ink: ink,
                  light: LightWave.onWords(ink, context.theme.brightness),
                  child: words,
                ),
                _ => words,
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// "Ich bin Nico.", under the greeting: arriving word by word like a caption
/// ([words]), or in place and lit as he says it ([said]), the name readable
/// from the start.
class Introduction extends StatelessWidget {
  const Introduction({super.key, required this.name, this.words, this.said});

  final String name;

  /// Each word's way in; null: they're in place.
  final List<Animation<double>>? words;

  /// How many of these three words he has said; null: all.
  final ValueListenable<int>? said;

  @override
  Widget build(BuildContext context) {
    final text = ['Ich', 'bin', '$name.'];
    final style = context.text.headlineMedium;
    final space =
        MediaQuery.textScalerOf(context).scale(style?.fontSize ?? 28) * 0.27;
    final words = this.words, said = this.said;
    Widget word(int i) {
      final word = Text(text[i], style: style);
      if (words != null) {
        return Rise(progress: words[i], rise: 6, child: word);
      }
      // (The name is who this is: never dimmed.)
      if (said == null || i == text.length - 1) return word;
      return ValueListenableBuilder(
        valueListenable: said,
        child: word,
        builder: (context, n, word) => AnimatedOpacity(
          opacity: n > i ? 1 : SpokenText.waiting,
          duration: context.motion(AppMotion.quick),
          child: word,
        ),
      );
    }

    return Semantics(
      attributedLabel: german(text.join(' ')),
      excludeSemantics: true,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: space,
          children: [for (var i = 0; i < text.length; i++) word(i)],
        ),
      ),
    );
  }
}
