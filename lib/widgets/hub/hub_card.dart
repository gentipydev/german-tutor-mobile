import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../answer_chip.dart';
import '../notebook/notebook_parts.dart';
import '../spoken_language.dart';
import 'hub_drawings.dart';
import 'hub_entries.dart';

/// A place in the menu: the soft glass of the topics' cards with a hairline
/// edge, its drawing (drawn as far as [drawn]), its name and what's there.
class HubCard extends StatefulWidget {
  const HubCard({
    super.key,
    required this.entry,
    required this.help,
    required this.onTap,
    this.drawn = kAlwaysCompleteAnimation,
    this.showWords = true,
  });

  final HubEntry entry;

  /// English under the German (A0–A1).
  final bool help;
  final VoidCallback onTap;
  final Animation<double> drawn;

  /// Its words show (not while it grows into the page).
  final bool showWords;

  static const radius = 16.0;

  /// The drawing's box: the drawings' own shape, this tall.
  static const drawingHeight = 56.0;

  @override
  State<HubCard> createState() => _HubCardState();
}

class _HubCardState extends State<HubCard> {
  bool _down = false;

  void _press(bool down) {
    if (_down != down) setState(() => _down = down);
  }

  @override
  Widget build(BuildContext context) {
    final e = widget.entry;
    final glass = AnswerChip.colorsFor(selected: false, scheme: context.colors);
    return Semantics(
      button: true,
      attributedLabel: german('${e.title}. ${e.line}'),
      excludeSemantics: true,
      onTap: widget.onTap,
      child: Listener(
        onPointerDown: (_) => _press(true),
        onPointerUp: (_) => _press(false),
        onPointerCancel: (_) => _press(false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onTap: () {
            HapticFeedback.selectionClick();
            widget.onTap();
          },
          child: AnimatedScale(
            scale: _down ? 0.98 : 1,
            duration: context.motion(AppMotion.quick),
            curve: Curves.easeOutCubic,
            child: Container(
              // As wide as its column, as the topics' cards are.
              width: double.infinity,
              decoration: BoxDecoration(
                color: glass.fill,
                borderRadius: BorderRadius.circular(HubCard.radius),
              ),
              foregroundDecoration: BoxDecoration(
                borderRadius: BorderRadius.circular(HubCard.radius),
                border: Border.all(color: glass.edge, width: glass.edgeWidth),
              ),
              padding: const EdgeInsets.fromLTRB(
                Space.md,
                Space.md,
                Space.md,
                Space.md - 2,
              ),
              child: Opacity(
                opacity: widget.showWords ? 1 : 0,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      height: HubCard.drawingHeight,
                      width:
                          HubCard.drawingHeight *
                          HubDrawings.box.width /
                          HubDrawings.box.height,
                      child: HubDrawingView(
                        drawing: e.drawing,
                        progress: widget.drawn,
                      ),
                    ),
                    const SizedBox(height: Space.sm),
                    Text(
                      e.title,
                      style: context.text.titleMedium?.copyWith(
                        color: context.colors.onSurface,
                      ),
                    ),
                    if (widget.help) HelpLine(e.titleEn),
                    const SizedBox(height: 2),
                    Text(
                      e.line,
                      style: context.text.bodySmall?.copyWith(
                        color: context.colors.onSurfaceVariant,
                      ),
                    ),
                    if (widget.help) HelpLine(e.lineEn),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
