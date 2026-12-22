import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../course/allowance.dart';
import '../../notebook/notebook_models.dart';
import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../../tutors/tutor.dart';
import '../../tutors/tutor_texts.dart';
import '../continue_button.dart';
import '../topics/topic_parts.dart' show solidGlass;
import '../notebook/notebook_parts.dart';
import '../notebook/practice_section.dart' show SaidAndCorrect;
import '../spoken_language.dart';

/// After a call, on the tutor page: what it was ([title]), what there is to
/// say about it ([body]: [SprechzeitRecap] or [TalkRecap]), and the way on
/// ([done]). Never a score. The tutor page avoids du and Sie.
class RecapCard extends StatelessWidget {
  const RecapCard({
    super.key,
    required this.title,
    required this.body,
    required this.done,
    required this.onDone,
    required this.onClose,
    this.maxHeight = double.infinity,
  });

  /// "Sprechzeit · Beim Bäcker".
  final String title;
  final Widget body;

  /// The button's text, and what it does.
  final String done;
  final VoidCallback onDone;

  /// Stays on the tutor page.
  final VoidCallback onClose;

  /// A [body] that would make it taller scrolls.
  final double maxHeight;

  @override
  Widget build(BuildContext context) {
    return _RiseIn(
      child: Semantics(
        container: true,
        explicitChildNodes: true,
        child: Material(
          type: MaterialType.transparency,
          child: Container(
            constraints: BoxConstraints(maxHeight: maxHeight),
            decoration: ShapeDecoration(
              color: solidGlass(context),
              shape: RoundedRectangleBorder(
                borderRadius: const BorderRadius.all(Radii.lg),
                side: BorderSide(
                  color: context.colors.outlineVariant,
                  width: 0.75,
                ),
              ),
            ),
            padding: const EdgeInsets.fromLTRB(
              Space.lg,
              Space.md,
              Space.sm,
              Space.md,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: GermanText(title, style: context.text.titleMedium),
                    ),
                    IconButton(
                      tooltip: 'Schließen',
                      onPressed: () {
                        unawaited(HapticFeedback.selectionClick());
                        onClose();
                      },
                      icon: const Icon(Icons.close_rounded, size: 20),
                    ),
                  ],
                ),
                Flexible(child: _Scrolls(child: body)),
                const SizedBox(height: Space.md),
                Padding(
                  padding: const EdgeInsets.only(right: Space.md),
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: Semantics(
                      attributedLabel: german(done),
                      excludeSemantics: true,
                      button: true,
                      child: ContinueButton(text: done, onPressed: onDone),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A long [child] scrolls; while it goes on below, it fades out at the edge.
class _Scrolls extends StatefulWidget {
  const _Scrolls({required this.child});

  final Widget child;

  @override
  State<_Scrolls> createState() => _ScrollsState();
}

class _ScrollsState extends State<_Scrolls> {
  static const _edge = 32.0;
  bool _more = false;

  bool _note(ScrollMetrics metrics) {
    final more = metrics.extentAfter > 1;
    if (more != _more) setState(() => _more = more);
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final card = solidGlass(context);
    return Stack(
      fit: StackFit.passthrough,
      children: [
        NotificationListener<ScrollMetricsNotification>(
          onNotification: (n) => _note(n.metrics),
          child: NotificationListener<ScrollUpdateNotification>(
            onNotification: (n) => _note(n.metrics),
            child: SingleChildScrollView(
              padding: const EdgeInsets.only(right: Space.md),
              child: widget.child,
            ),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          height: _edge,
          child: IgnorePointer(
            child: AnimatedOpacity(
              opacity: _more ? 1 : 0,
              duration: context.motion(AppMotion.standard),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [card.withValues(alpha: 0), card],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// After a unit's Sprechzeit (the course, phase 3): what worked ("Das hat
/// geklappt: Ich hätte gern …", the unit's phrases the learner used, each
/// with a fine check), and the conversation's recap once the review has
/// written it. Never what didn't work: a learner who used none of the
/// phrases hears that it was good practice.
class SprechzeitRecap extends StatelessWidget {
  const SprechzeitRecap({
    super.key,
    required this.record,
    required this.help,
    this.ending,
  });

  /// How the call went, once the backend has said; null while it hasn't.
  final CallRecord? record;

  /// How the call ended, in German and English ("Die Zeit ist um. Gut
  /// gemacht!"); null: the learner ended it.
  final (String, String)? ending;

  /// English help lines (A0–A1).
  final bool help;

  static const worked = 'Das hat geklappt:';
  static const workedEn = 'That worked:';
  static const practised = 'Gut geübt!';
  static const practisedEn = 'Good practice!';

  /// The card's button: the Themen page, where the unit's marks are.
  static const back = 'Zu den Themen';

  @override
  Widget build(BuildContext context) {
    final used = record?.mission?.used ?? const <String>[];
    final muted = context.text.bodyMedium?.copyWith(
      color: context.colors.onSurfaceVariant,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (ending case (final de, final en)?) ...[
          GermanText(de, style: context.text.bodyLarge),
          if (help) HelpLine(en),
          const SizedBox(height: Space.sm),
        ],
        if (used.isNotEmpty) ...[
          GermanText(worked, style: muted),
          if (help) const HelpLine(workedEn),
          const SizedBox(height: Space.xs),
          for (final phrase in used)
            Padding(
              padding: const EdgeInsets.only(bottom: Space.xs),
              child: Row(
                children: [
                  Icon(
                    Icons.check_rounded,
                    size: 18,
                    color: context.tutorColors.success,
                  ),
                  const SizedBox(width: Space.sm),
                  Expanded(
                    child: GermanText(phrase, style: context.text.bodyLarge),
                  ),
                ],
              ),
            ),
        ] else if (record != null && ending == null) ...[
          GermanText(practised, style: context.text.bodyLarge),
          if (help) const HelpLine(practisedEn),
        ],
        if (record?.recapDe case final recap?) ...[
          const SizedBox(height: Space.sm),
          GermanText(recap, style: muted),
        ],
      ],
    );
  }
}

/// After a free conversation: how it ended, or a kind word; under it, once
/// the tutor's notes are there, up to three things to remember, as the
/// notebook shows them (what was said, and how it is right), and what the
/// conversation was about. The review has kept those corrections; nothing
/// calls them mistakes.
class TalkRecap extends StatelessWidget {
  const TalkRecap({
    super.key,
    required this.talk,
    required this.tutor,
    required this.help,
    this.ending,
    this.late = false,
  });

  /// The conversation, as the backend has it by now.
  final ConversationDetail talk;
  final Tutor tutor;

  /// How it ended; null: the learner ended it.
  final (String, String)? ending;

  /// English help lines (A0–A1).
  final bool help;

  /// The card has stopped waiting for the notes.
  final bool late;

  static const praise = ('Schönes Gespräch!', 'Nice conversation!');
  static const soon = (
    'Die Notizen stehen bald im Notizbuch.',
    'The notes will be in the notebook soon.',
  );
  static const remember = ('Zum Merken:', 'To remember:');

  /// The card's button: the notebook, with this conversation open.
  static const more = 'Zum Notizbuch';

  @override
  Widget build(BuildContext context) {
    final ink = context.colors.onSurfaceVariant;
    final marks = talk.toRemember();
    List<Widget> line((String, String?) text, {bool quiet = true}) => [
      GermanText(
        text.$1,
        style: quiet
            ? context.text.bodyMedium?.copyWith(color: ink)
            : context.text.bodyLarge,
      ),
      if (text.$2 case final en? when help) HelpLine(en),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ...line(ending ?? praise, quiet: false),
        // What comes with the notes takes the waiting line's place.
        Semantics(
          liveRegion: true,
          child: AnimatedSize(
            duration: context.motion(AppMotion.standard),
            curve: AppMotion.curve,
            alignment: Alignment.topCenter,
            child: AnimatedSwitcher(
              duration: context.motion(AppMotion.standard),
              layoutBuilder: (current, previous) =>
                  Stack(children: [...previous, ?current]),
              child: Column(
                key: ValueKey((talk.status, late)),
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (talk.status == ReviewStatus.reviewing) ...[
                    const SizedBox(height: Space.sm),
                    ...line(
                      late ? soon : (tutor.stillWriting, tutor.stillWritingEn),
                    ),
                  ],
                  if (marks.isNotEmpty) ...[
                    const SizedBox(height: Space.sm),
                    ...line(remember),
                    for (final m in marks) ...[
                      const SizedBox(height: Space.xs),
                      SaidAndCorrect(
                        said: m.said,
                        correct: m.correct,
                        ink: ink,
                      ),
                    ],
                  ],
                  if (talk.recapDe case final recap?) ...[
                    const SizedBox(height: Space.sm),
                    ...line((recap, talk.recapEn)),
                  ],
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Comes up into its place, once, with the one settling curve.
class _RiseIn extends StatelessWidget {
  const _RiseIn({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: context.reduceMotion ? 1 : 0, end: 1),
    duration: context.motion(AppMotion.enter),
    curve: AppMotion.settle,
    builder: (context, t, child) => Opacity(
      opacity: t.clamp(0.0, 1.0),
      child: Transform.translate(offset: Offset(0, 16 * (1 - t)), child: child),
    ),
    child: child,
  );
}
