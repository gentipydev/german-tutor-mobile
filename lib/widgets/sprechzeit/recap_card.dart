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
import '../notebook/notebook_parts.dart';
import '../page_card.dart';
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
    this.onSayAgain,
  });

  /// "Sprechzeit · Beim Bäcker".
  final String title;
  final Widget body;

  /// The button's text, and what it does.
  final String done;
  final VoidCallback onDone;

  /// Stays on the tutor page.
  final VoidCallback onClose;

  /// The conversation's sentences are ready to be said again
  /// (`SayAgainScreen`): then that is the main way on, and [done] stands
  /// quietly beside it. Null: there are none (yet).
  final VoidCallback? onSayAgain;

  static const sayAgain = 'Noch einmal sagen';

  /// A [body] that would make it taller scrolls.
  final double maxHeight;

  @override
  Widget build(BuildContext context) => PageCard(
    maxHeight: maxHeight,
    head: Row(
      children: [
        Expanded(child: GermanText(title, style: context.text.titleMedium)),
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
    body: body,
    actions: switch (onSayAgain) {
      null => _main(done, onDone),
      // (Under each other where the two don't fit in one row.)
      final again => OverflowBar(
        alignment: MainAxisAlignment.end,
        overflowAlignment: OverflowBarAlignment.end,
        spacing: Space.xs,
        overflowSpacing: Space.xs,
        children: [
          TextButton(onPressed: onDone, child: GermanText(done)),
          _main(sayAgain, again),
        ],
      ),
    },
  );

  static Widget _main(String text, VoidCallback onPressed) => Semantics(
    attributedLabel: german(text),
    excludeSemantics: true,
    button: true,
    child: ContinueButton(text: text, onPressed: onPressed),
  );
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
    this.phrases = const [],
    this.ending,
  });

  /// How the call went, once the backend has said; null while it hasn't.
  final CallRecord? record;

  /// The sentences of a feature's own conversation ([CallRequest.phrases]):
  /// its result has only their numbers.
  final List<({String de, String en})> phrases;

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

  /// The same after a feature's own conversation: its page. `appointments`
  /// rehearses an appointment or a phone call about a letter, and both pages
  /// hold the learner's sentences.
  static String backTo(String play) => switch (play) {
    'appointments' => 'Zu deinen Sätzen',
    _ => 'Zurück',
  };

  @override
  Widget build(BuildContext context) {
    final used = record?.mission?.worked(phrases) ?? const <String>[];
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

/// After a free conversation: how it ended, or a kind word, and when the next
/// one is; under it, once the tutor's notes are there, up to three things to remember, as the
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
    this.next,
    this.late = false,
  });

  /// The conversation, as the backend has it by now.
  final ConversationDetail talk;
  final Tutor tutor;

  /// How it ended; null: the learner ended it.
  final (String, String)? ending;

  /// The next call, agreed on in it or moved since; null: none. It stays for
  /// as long as the card does, and can join it later.
  final (String, String)? next;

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
        _Joining(
          state: next,
          children: [
            if (next case final next?) ...[
              const SizedBox(height: Space.sm),
              ...line(next, quiet: false),
            ],
          ],
        ),
        // What comes with the notes takes the waiting line's place.
        _Joining(
          state: (talk.status, late),
          children: [
            if (talk.status == ReviewStatus.reviewing) ...[
              const SizedBox(height: Space.sm),
              ...line(late ? soon : (tutor.stillWriting, tutor.stillWritingEn)),
            ],
            if (marks.isNotEmpty) ...[
              const SizedBox(height: Space.sm),
              ...line(remember),
              for (final m in marks) ...[
                const SizedBox(height: Space.xs),
                SaidAndCorrect(said: m.said, correct: m.correct, ink: ink),
              ],
            ],
            if (talk.recapDe case final recap?) ...[
              const SizedBox(height: Space.sm),
              ...line((recap, talk.recapEn)),
            ],
          ],
        ),
      ],
    );
  }
}

/// What can join the card while it is up: with a new [state] the card grows
/// for the [children], which fade in where the ones before them were.
class _Joining extends StatelessWidget {
  const _Joining({required this.state, required this.children});

  final Object? state;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Semantics(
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
          key: ValueKey(state),
          crossAxisAlignment: CrossAxisAlignment.start,
          children: children,
        ),
      ),
    ),
  );
}
