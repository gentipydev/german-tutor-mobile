import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../speech_bubble.dart';
import '../spoken_language.dart';
import 'grammar_card_view.dart';

/// The foot of a rule's page (2026-12-23): "Üben" in the middle, only an
/// outline while the keys over it are still being found, filled with the
/// accent once they are. It works from the start. Beside it, small and quiet,
/// "Regel lesen".
class ShowcaseFoot extends StatelessWidget {
  const ShowcaseFoot({
    super.key,
    required this.filled,
    required this.help,
    required this.onPractise,
    required this.onRead,
  });

  /// The learner has seen all of it.
  final bool filled;

  /// English for a screen reader, too (A0-A1).
  final bool help;
  final VoidCallback onPractise, onRead;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    // (On a small phone everything stands a little closer.)
    final small = MediaQuery.sizeOf(context).height < 660;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        Space.lg,
        small ? Space.sm : Space.md - 2,
        Space.lg,
        small ? Space.sm : Space.md,
      ),
      child: FootWithLink(
        button: _practise(context, scheme),
        says: GrammarCardView.practise,
        link: FootLink(
          GrammarCardView.read,
          en: help ? GrammarCardView.readEn : null,
          onTap: onRead,
        ),
      ),
    );
  }

  Widget _practise(BuildContext context, ColorScheme scheme) =>
      TweenAnimationBuilder(
        tween: Tween<double>(end: filled ? 1 : 0),
        duration: context.motion(const Duration(milliseconds: 400)),
        curve: Curves.easeOut,
        builder: (context, full, child) => FilledButton(
          onPressed: () {
            HapticFeedback.lightImpact();
            onPractise();
          },
          style: FilledButton.styleFrom(
            backgroundColor: scheme.primary.withValues(alpha: full),
            foregroundColor: Color.lerp(
              scheme.primary,
              SpeechBubble.fillFor(scheme),
              full,
            ),
            elevation: 0,
            side: BorderSide(
              color: scheme.primary.withValues(alpha: 0.7 + 0.3 * full),
              width: Hairline.state,
            ),
          ),
          child: child!,
        ),
        child: Semantics(
          attributedLabel: german(GrammarCardView.practise),
          excludeSemantics: true,
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            spacing: Space.sm,
            children: [
              Flexible(child: Text(GrammarCardView.practise)),
              Icon(Icons.arrow_forward_rounded, size: 20),
            ],
          ),
        ),
      );
}

/// A second way at a page's foot, small and quiet beside the first.
class FootLink extends StatelessWidget {
  const FootLink(this.text, {super.key, this.en, required this.onTap});

  final String text;

  /// Its English for a screen reader; null: none.
  final String? en;
  final VoidCallback onTap;

  static TextStyle styleOf(TextTheme text) => text.bodySmall!;

  @override
  Widget build(BuildContext context) {
    final ink = context.colors.onSurfaceVariant;
    return Semantics(
      container: true,
      button: true,
      attributedLabel: switch (en) {
        final en? => german(text) + english(', $en'),
        null => german(text),
      },
      onTap: onTap,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: FootWithLink.height),
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: Text(
              text,
              textAlign: TextAlign.center,
              textWidthBasis: TextWidthBasis.longestLine,
              style: styleOf(context.text).copyWith(
                color: ink,
                decoration: TextDecoration.underline,
                decorationColor: ink.withValues(alpha: 0.4),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The foot of a rule's page and of its round's end: the [button] in the middle
/// of the page, under the thumb, and the [link] at its right end. Where both don't
/// fit beside each other (large text), they make room for each other, or one
/// stands under the other.
class FootWithLink extends StatelessWidget {
  const FootWithLink({
    super.key,
    required this.button,
    required this.says,
    required this.link,
    this.pinned = false,
  });

  /// The button, and what it [says]: that says how wide it is.
  final Widget button;
  final String says;
  final FootLink link;

  /// The button stays in the middle, where the pages before had it: the link takes
  /// two lines beside it if it has to, and else stands under it.
  final bool pinned;

  static const height = 48.0;

  /// The room for a link of [text] beside a button that [says] that much; null: it
  /// has none there.
  static double? _besideOf(
    BuildContext context,
    String text, {
    required String says,
    required double width,
    required int lines,
  }) {
    T laid<T>(
      String words,
      TextStyle style,
      double width,
      T Function(TextPainter) read,
    ) {
      final painter = TextPainter(
        text: TextSpan(text: words, style: style),
        textDirection: TextDirection.ltr,
        textScaler: MediaQuery.textScalerOf(context),
      )..layout(maxWidth: width);
      final value = read(painter);
      painter.dispose();
      return value;
    }

    // (Its arrow and the room round both.)
    final middle =
        laid(says, context.text.labelLarge!, double.infinity, (p) => p.width) +
        76;
    final room = (width - middle) / 2 - Space.sm;
    if (room <= 0) return null;
    return laid(
          text,
          FootLink.styleOf(context.text),
          room,
          (p) =>
              p.minIntrinsicWidth <= room &&
              p.computeLineMetrics().length <= lines,
        )
        ? room
        : null;
  }

  /// How tall a [pinned] one is, [width] wide.
  static double heightOf(
    BuildContext context, {
    required String says,
    required String link,
    required double width,
  }) => _besideOf(context, link, says: says, width: width, lines: 2) == null
      ? 2 * height
      : height;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final room = _besideOf(
        context,
        link.text,
        says: says,
        width: constraints.maxWidth,
        lines: pinned ? 2 : 1,
      );
      if (room != null) {
        return Stack(
          alignment: Alignment.center,
          children: [
            Center(heightFactor: 1, child: button),
            Align(
              alignment: Alignment.centerRight,
              heightFactor: 1,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: room),
                child: link,
              ),
            ),
          ],
        );
      }
      return pinned
          ? Column(mainAxisSize: MainAxisSize.min, children: [button, link])
          : Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: Space.md,
              children: [button, link],
            );
    },
  );
}
