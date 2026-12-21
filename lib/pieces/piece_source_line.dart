import 'package:flutter/material.dart';

import '../theme/app_tokens.dart';
import '../theme/theme_context.dart';
import 'pieces.dart';

/// "Quelle": where a piece came from, shown small under its page when its
/// licence asks for it (CC BY, CC BY-SA). The backend sends [source] only
/// for those pieces.
class PieceSourceLine extends StatelessWidget {
  const PieceSourceLine({super.key, required this.source, this.short = false});

  final PieceSource source;

  /// In fewer words, for a page that shows one under every exercise (a
  /// grammar card's): the sites alone for the names they go by, and the
  /// licence as people write it.
  final bool short;

  static final _site = RegExp(r'\b(?:Tatoeba|Wiktionary) \(([^,)]+)[^)]*\)');

  /// As the page and a screen reader say it.
  String get text {
    final (:attribution, :licence) = source;
    if (!short) return 'Quelle: $attribution · $licence';
    final who = attribution.replaceAllMapped(_site, (m) => m.group(1)!);
    // ("CC-BY-SA-4.0", "CC-BY-2.0-FR": the dash belongs to BY-SA alone.)
    final under = licence
        .replaceFirst('CC-', 'CC ')
        .replaceFirstMapped(RegExp(r'-(\d)'), (m) => ' ${m.group(1)}')
        .replaceFirstMapped(RegExp(r'(\d)-(?=[A-Z])'), (m) => '${m.group(1)} ')
        // (Never broken over two lines.)
        .replaceAll(' ', '\u00A0');
    return 'Quelle: $who · $under';
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(Space.lg, Space.xs, Space.lg, Space.sm),
    child: Text(
      text,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      textAlign: TextAlign.center,
      style: context.text.bodySmall?.copyWith(
        color: context.colors.onSurfaceVariant,
        height: 1.35,
      ),
    ),
  );
}
