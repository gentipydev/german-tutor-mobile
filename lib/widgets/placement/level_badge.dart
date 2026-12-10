import 'package:flutter/material.dart';

import '../../learner/learner_profile.dart';
import '../../theme/theme_context.dart';
import '../spoken_language.dart';

/// Nico's estimate at the end of the placement check: a round glass medal
/// with the level ("A2") and what it means ("Einfache Sätze") under it. It
/// pops in as [shown] runs 0 → 1 (a little past full size, then back).
class LevelBadge extends StatelessWidget {
  const LevelBadge({
    super.key,
    required this.level,
    required this.shown,
    this.size = medal,
  });

  /// The medal's usual size.
  static const medal = 104.0;

  final CefrLevel level;
  final Animation<double> shown;
  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    final dark = scheme.brightness == Brightness.dark;
    final medal = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: dark
              ? [scheme.surfaceContainerHigh, scheme.surfaceContainerHighest]
              : [Colors.white.withValues(alpha: 0.92), const Color(0xFFF1EEFB)],
        ),
        border: Border.all(
          color: const Color(0xFFA5AEE9).withValues(alpha: dark ? 0.6 : 0.9),
          width: 2,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF818CD2)
                .withValues(alpha: dark ? 0.35 : 0.22),
            blurRadius: 24,
            spreadRadius: 2,
          ),
        ],
      ),
      alignment: Alignment.center,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Text(
            level.code,
            style: context.text.displaySmall?.copyWith(
              color: scheme.primary,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ),
    );
    return Semantics(
      container: true,
      liveRegion: true,
      attributedLabel: german('${level.code}, ${level.description}'),
      excludeSemantics: true,
      child: AnimatedBuilder(
        animation: shown,
        builder: (context, child) {
          final t = shown.value;
          // Up to 1.06 at 70 %, then settles at 1.
          final scale = t < 0.7
              ? 0.6 + 0.46 * (t / 0.7)
              : 1.06 - 0.06 * ((t - 0.7) / 0.3);
          return Opacity(
            opacity: (t / 0.4).clamp(0, 1),
            child: Transform.scale(scale: scale, child: child),
          );
        },
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            medal,
            const SizedBox(height: 8),
            Text(
              level.description,
              style: context.text.labelLarge?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
