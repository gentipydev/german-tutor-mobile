import 'package:flutter/material.dart';

import '../../notebook/notebook_models.dart';
import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../spoken_language.dart';

/// What the notebook's sections hand back to the screen: where the learner
/// tapped (Nico looks), and where they want to go.
class NotebookActions {
  const NotebookActions({
    required this.look,
    required this.talk,
    required this.practise,
    required this.openConversation,
    required this.cardOpened,
  });

  /// Something was tapped: he looks at it.
  final void Function(GlobalKey key) look;

  /// "Mit Nico sprechen": back to the orb.
  final VoidCallback talk;

  /// "Als Nächstes": the practice part, at that pattern.
  final void Function(String key) practise;

  /// A conversation from the list.
  final void Function(String id, GlobalKey key) openConversation;

  /// A practice card opened ([key] is the card).
  final void Function(PracticePattern pattern, GlobalKey key) cardOpened;
}

/// Beside a conversation's day: how long it was, or that it was in writing.
({String de, String en}) lengthOf(int minutes, {required bool written}) =>
    written
    ? (de: 'geschrieben', en: 'in writing')
    : (de: '$minutes Min.', en: '$minutes min');

/// German words for screen readers to say in German.
class GermanText extends StatelessWidget {
  const GermanText(
    this.text, {
    super.key,
    this.style,
    this.maxLines,
    this.textAlign,
  });

  final String text;
  final TextStyle? style;
  final int? maxLines;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) => Semantics(
    attributedLabel: german(text),
    excludeSemantics: true,
    child: Text(
      text,
      style: style,
      maxLines: maxLines,
      textAlign: textAlign,
      overflow: maxLines == null ? null : TextOverflow.ellipsis,
    ),
  );
}

/// The small English line for A0–A1 learners (NOTEBOOK_HANDOFF.md §1.9).
class HelpLine extends StatelessWidget {
  const HelpLine(this.text, {super.key, this.textAlign, this.maxLines});

  final String text;
  final TextAlign? textAlign;

  /// At most this many lines, the rest cut with "…"; null: all of it.
  final int? maxLines;

  @override
  Widget build(BuildContext context) => Semantics(
    attributedLabel: english(text),
    excludeSemantics: true,
    child: Text(
      text,
      textAlign: textAlign,
      maxLines: maxLines,
      overflow: maxLines == null ? null : TextOverflow.ellipsis,
      style: context.text.bodySmall?.copyWith(
        color: context.colors.onSurfaceVariant,
      ),
    ),
  );
}

/// A quiet surface for one thing in the notebook, as the answer chips' glass:
/// translucent over the wash, a hairline edge, no shadow.
class NotebookCard extends StatelessWidget {
  const NotebookCard({
    super.key,
    required this.child,
    this.onTap,
    this.color,
    this.padding = const EdgeInsets.symmetric(
      horizontal: Space.md,
      vertical: Space.sm + Space.xs,
    ),
  });

  final Widget child;
  final VoidCallback? onTap;

  /// A colour of its own (a mastered pattern's); else the glass.
  final Color? color;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final light = context.theme.brightness == Brightness.light;
    final fill =
        color ??
        (light
            ? context.colors.surfaceContainerLowest.withValues(alpha: 0.6)
            : context.colors.surfaceContainerHigh.withValues(alpha: 0.55));
    final shape = RoundedRectangleBorder(
      borderRadius: const BorderRadius.all(Radii.md),
      side: BorderSide(
        color: context.colors.onSurface.withValues(alpha: light ? 0.08 : 0.12),
        width: 0.5,
      ),
    );
    return Material(
      color: fill,
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

/// A heading inside a section, in German, with its English help.
class SectionHeading extends StatelessWidget {
  const SectionHeading(this.german, {super.key, this.help});

  final String german;
  final String? help;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: Space.sm, bottom: Space.xs),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GermanText(
          german,
          style: context.text.labelMedium?.copyWith(
            color: context.colors.onSurfaceVariant,
          ),
        ),
        if (help case final help?) HelpLine(help),
      ],
    ),
  );
}

/// der, die or das, each in its own soft colour (never red).
class ArticleChip extends StatelessWidget {
  const ArticleChip(this.article, {super.key, this.text});

  final String article;

  /// What it says; null: the article itself. (Another form of it, or a word
  /// like it: "den", "dieser".)
  final String? text;

  @override
  Widget build(BuildContext context) {
    final (:fill, :ink, :edge) = context.tutorColors.ofArticle(article);
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: Space.sm + 1,
        vertical: 3,
      ),
      decoration: ShapeDecoration(color: fill, shape: const StadiumBorder()),
      // On top: as the decoration it would pad the chip by its width.
      foregroundDecoration: ShapeDecoration(
        shape: StadiumBorder(
          side: BorderSide(color: edge, width: Hairline.state),
        ),
      ),
      child: GermanText(
        text ?? article,
        style: context.text.labelMedium?.copyWith(color: ink),
      ),
    );
  }
}

/// Quiet blocks where the content will be, breathing slowly while it loads
/// (still with reduce motion). Never a picture of Nico, never a spinner.
class NotebookPlaceholders extends StatefulWidget {
  const NotebookPlaceholders({super.key, this.rows = 4, this.inList = false});

  final int rows;

  /// Inside a list of its own (the settings'): as tall as its blocks, with
  /// the list's padding.
  final bool inList;

  static const breath = Duration(milliseconds: 1200);

  @override
  State<NotebookPlaceholders> createState() => _NotebookPlaceholdersState();
}

class _NotebookPlaceholdersState extends State<NotebookPlaceholders>
    with SingleTickerProviderStateMixin {
  late final _breath = AnimationController(
    vsync: this,
    duration: NotebookPlaceholders.breath,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (context.reduceMotion) {
      _breath
        ..stop()
        ..value = 0.5;
    } else if (!_breath.isAnimating) {
      _breath.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _breath.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final block = context.colors.onSurface.withValues(alpha: 0.06);
    return Semantics(
      label: 'Loading',
      child: ExcludeSemantics(
        child: FadeTransition(
          opacity: Tween(
            begin: 0.55,
            end: 1.0,
          ).animate(CurvedAnimation(parent: _breath, curve: Curves.easeInOut)),
          child: ListView(
            physics: const NeverScrollableScrollPhysics(),
            shrinkWrap: widget.inList,
            padding: widget.inList
                ? EdgeInsets.zero
                : const EdgeInsets.symmetric(horizontal: Space.lg),
            children: [
              for (var i = 0; i < widget.rows; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: Space.sm),
                  child: Container(
                    height: i == 0 ? 72 : 44,
                    decoration: BoxDecoration(
                      color: block,
                      borderRadius: const BorderRadius.all(Radii.md),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The notebook couldn't be read: a line in the band, not a toast, not red.
/// With what was loaded before still showing, only a quiet line.
class NotebookErrorLine extends StatelessWidget {
  const NotebookErrorLine({
    super.key,
    required this.onRetry,
    this.help = false,
    this.quiet = false,
  });

  final VoidCallback onRetry;
  final bool help;

  /// Over content loaded before: a line, no button.
  final bool quiet;

  static const text = 'Das Notizbuch lässt sich gerade nicht laden.';
  static const textEn = "The notebook can't be loaded right now.";
  static const retry = 'Nochmal versuchen';

  @override
  Widget build(BuildContext context) {
    final words = Column(
      crossAxisAlignment: quiet
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.center,
      children: [
        GermanText(
          text,
          textAlign: quiet ? TextAlign.start : TextAlign.center,
          style: (quiet ? context.text.bodySmall : context.text.bodyMedium)
              ?.copyWith(color: context.colors.onSurfaceVariant),
        ),
        if (help) HelpLine(textEn, textAlign: quiet ? null : TextAlign.center),
      ],
    );
    if (quiet) {
      return Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: Space.lg,
          vertical: Space.xs,
        ),
        child: words,
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.lg),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: Space.md),
          words,
          const SizedBox(height: Space.sm),
          TextButton(
            onPressed: onRetry,
            child: Semantics(
              attributedLabel: german(retry),
              excludeSemantics: true,
              child: const Text(retry),
            ),
          ),
        ],
      ),
    );
  }
}

/// Nothing here yet: a line saying what will come, with its English help.
class NotebookEmpty extends StatelessWidget {
  const NotebookEmpty(this.text, {super.key, this.help, this.action});

  final String text;
  final String? help;
  final Widget? action;

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.symmetric(
      horizontal: Space.lg,
      vertical: Space.md,
    ),
    children: [
      GermanText(
        text,
        textAlign: TextAlign.center,
        style: context.text.bodyMedium?.copyWith(
          color: context.colors.onSurfaceVariant,
        ),
      ),
      if (help case final help?) HelpLine(help, textAlign: TextAlign.center),
      if (action case final action?) ...[
        const SizedBox(height: Space.md),
        Center(child: action),
      ],
    ],
  );
}
