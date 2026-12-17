import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../course/allowance.dart';
import '../../course/station.dart';
import '../../course/sprechzeit.dart';
import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../../topics/topic_models.dart';
import '../notebook/notebook_parts.dart';
import '../spoken_language.dart';

/// Fertig as the bridge to the tutor (the course, phase 3): two cards under
/// the score, where a preparation has "Diskutier es live". "Probe mit Emma"
/// (free, offline: the dialogue spoken with the tutor's recordings), where
/// the learner's tutor has recorded the unit's lines; and "Sprechzeit · 4
/// Min." (live, limited), naming the three things to try, so nothing else
/// is needed before the call. A day used up, or no network, is said calmly
/// on the Sprechzeit card, which then leaves the learner to Probe.
class SpeakingCards extends StatelessWidget {
  const SpeakingCards({
    super.key,
    required this.topic,
    required this.bridge,
    required this.help,
    this.now,
  });

  final Topic topic;
  final SpeakingBridge bridge;
  final bool help;

  /// The clock (tests); null: now.
  final DateTime Function()? now;

  static String probeTitle(String tutor) => 'Probe mit $tutor';
  static const probeLine = 'Den Dialog zusammen sprechen. Ohne Internet.';
  static const probeLineEn = 'Speak the dialogue together. Works offline.';
  static String liveLine(String tutor) =>
      'Live mit $tutor. Versuch diese drei:';
  static String liveLineEn(String tutor) =>
      'Live with $tutor. Try these three:';
  static const offlineLine = 'Für die Sprechzeit brauchst du Internet.';
  static const offlineLineEn = 'The speaking time needs the internet.';

  @override
  Widget build(BuildContext context) {
    final mission = topic.course?.mission;
    if (mission == null) return const SizedBox.shrink();
    final at = (now ?? DateTime.now)();
    final allowance = bridge.allowance?.call();
    final usedUp = allowance != null && !allowance.canStartAt(at);
    final offline = bridge.offline?.call() ?? false;
    final minutes = SprechzeitOffer.minutesFor(topic, allowance, at);
    final probe = bridge.probeFor(topic);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (probe) ...[
          _SpeakCard(
            key: const ValueKey('probe-card'),
            icon: Icons.record_voice_over_outlined,
            title: probeTitle(bridge.tutorName),
            line: probeLine,
            lineEn: help ? probeLineEn : null,
            done: topic.reported.contains(Station.probe),
            onTap: () => bridge.onProbe!(topic),
          ),
          const SizedBox(height: Space.sm),
        ],
        _SpeakCard(
          key: const ValueKey('sprechzeit-card'),
          icon: Icons.graphic_eq_rounded,
          title: SprechzeitOffer.label(minutes),
          line: usedUp
              ? LiveAllowance.usedUp
              : offline
              ? offlineLine
              : liveLine(bridge.tutorName),
          lineEn: !help
              ? null
              : usedUp
              ? LiveAllowance.usedUpEn
              : offline
              ? offlineLineEn
              : liveLineEn(bridge.tutorName),
          phrases: usedUp || offline
              ? const []
              : [for (final p in mission.phrases) (de: p.de, en: p.en)],
          help: help,
          done: topic.sprechzeitDone,
          onTap: usedUp || offline ? null : () => bridge.onSprechzeit(topic),
        ),
      ],
    );
  }
}

/// One of the two: soft glass with a hairline edge; the whole card is the
/// button. A card that can't be used now says why and isn't one.
class _SpeakCard extends StatelessWidget {
  const _SpeakCard({
    super.key,
    required this.icon,
    required this.title,
    required this.line,
    this.lineEn,
    this.phrases = const [],
    this.help = false,
    this.done = false,
    this.onTap,
  });

  final IconData icon;
  final String title, line;
  final String? lineEn;
  final List<({String de, String en})> phrases;
  final bool help, done;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    final muted = context.colors.onSurfaceVariant;
    return Semantics(
      button: enabled,
      enabled: enabled,
      child: NotebookCard(
        onTap: onTap == null
            ? null
            : () {
                unawaited(HapticFeedback.lightImpact());
                onTap!();
              },
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Icon(
                done ? Icons.check_circle_outline_rounded : icon,
                size: 22,
                color: done
                    ? context.tutorColors.success
                    : enabled
                    ? context.colors.primary
                    : muted,
              ),
            ),
            const SizedBox(width: Space.sm + 4),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  GermanText(
                    title,
                    style: context.text.titleMedium?.copyWith(
                      color: context.colors.onSurface,
                    ),
                  ),
                  const SizedBox(height: 2),
                  GermanText(
                    line,
                    style: context.text.bodySmall?.copyWith(color: muted),
                  ),
                  if (lineEn case final en?) HelpLine(en),
                  for (final p in phrases)
                    Padding(
                      padding: const EdgeInsets.only(top: Space.xs),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Semantics(
                            attributedLabel: german(p.de),
                            excludeSemantics: true,
                            child: Text(
                              '· ${p.de}',
                              style: context.text.bodyLarge,
                            ),
                          ),
                          if (help && p.en.isNotEmpty) HelpLine('  ${p.en}'),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            if (enabled)
              Padding(
                padding: const EdgeInsets.only(top: 2, left: Space.xs),
                child: Icon(Icons.chevron_right_rounded, color: muted),
              ),
          ],
        ),
      ),
    );
  }
}
