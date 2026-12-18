import 'package:flutter/material.dart';

import '../theme/app_tokens.dart';
import '../theme/theme_context.dart';
import 'pieces.dart';

/// "Quelle": where a piece came from, shown small under its page when its
/// licence asks for it (CC BY, CC BY-SA). The backend sends [source] only
/// for those pieces.
class PieceSourceLine extends StatelessWidget {
  const PieceSourceLine({super.key, required this.source});

  final PieceSource source;

  /// As the page and a screen reader say it.
  String get text => 'Quelle: ${source.attribution} · ${source.licence}';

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
