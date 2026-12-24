import 'package:flutter/material.dart';

import '../../notebook/german_dates.dart';
import '../../notebook/notebook_models.dart';
import '../../notebook/notebook_store.dart';
import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../../tutors/tutor.dart';
import '../../tutors/tutor_texts.dart';
import '../../tutors/tutors.dart';
import '../spoken_language.dart';
import 'marked_text.dart';
import 'notebook_parts.dart';

/// One conversation opened (NOTEBOOK_HANDOFF.md §1.6): its day, its recap,
/// what was said as compact lines (Nico on the left, the learner on the
/// right), the corrections the review kept marked where they were said, and
/// the words at the end. No picture of Nico.
class ConversationView extends StatelessWidget {
  const ConversationView({
    super.key,
    required this.store,
    required this.id,
    required this.help,
    required this.onBack,
    required this.onLook,
    this.name,
    this.now,
  });

  final NotebookStore store;
  final String id;
  final bool help;
  final VoidCallback onBack;
  final void Function(GlobalKey key) onLook;

  /// How the learner's lines are labelled; "Ich" without one.
  final String? name;
  final DateTime? now;

  static const back = '‹ Zurück';
  static const wordsTitle = 'Neue Wörter in diesem Gespräch';

  /// In place of the lines, once the backend has forgotten them.
  static const forgotten = 'Der genaue Wortlaut ist nicht mehr gespeichert.';
  static const forgottenEn = 'The exact words are no longer kept.';

  /// As Nico's says it ([TutorTexts] for every tutor's).
  static final recast = Tutors.nico.recast;

  @override
  Widget build(BuildContext context) {
    final part = store.detail(id);
    final talk = part.data;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.sm),
            child: TextButton(
              onPressed: onBack,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    attributedLabel: german('Zurück'),
                    excludeSemantics: true,
                    child: const Text(back),
                  ),
                  if (help) const HelpLine('Back'),
                ],
              ),
            ),
          ),
        ),
        Expanded(
          child: talk == null
              ? (part.error != null
                    ? NotebookErrorLine(
                        onRetry: () => store.openConversation(id, reload: true),
                        help: help,
                      )
                    : const NotebookPlaceholders())
              : _Transcript(
                  talk: talk,
                  help: help,
                  name: name,
                  now: now,
                  onLook: onLook,
                ),
        ),
      ],
    );
  }
}

class _Transcript extends StatelessWidget {
  const _Transcript({
    required this.talk,
    required this.help,
    required this.onLook,
    this.name,
    this.now,
  });

  final ConversationDetail talk;
  final bool help;
  final String? name;
  final DateTime? now;
  final void Function(GlobalKey key) onLook;

  @override
  Widget build(BuildContext context) {
    final muted = context.text.bodySmall?.copyWith(
      color: context.colors.onSurfaceVariant,
    );
    final tutor = Tutors.whoTaught(talk.tutor);
    final length = lengthOf(talk.minutes, written: talk.written);
    final seqs = {for (final t in talk.turns) t.seq};
    final byTurn = <int, List<CorrectionMark>>{};
    final elsewhere = <CorrectionMark>[];
    for (final m in talk.marks) {
      if (seqs.contains(m.turnSeq)) {
        byTurn.putIfAbsent(m.turnSeq, () => []).add(m);
      } else {
        elsewhere.add(m);
      }
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.lg),
      children: [
        GermanText(
          '${capitalized(germanDay(talk.startedAt, now: now))} · ${length.de}',
          style: context.text.labelMedium?.copyWith(
            color: context.colors.onSurfaceVariant,
          ),
        ),
        if (help)
          HelpLine(
            '${capitalized(englishDay(talk.startedAt, now: now))} · ${length.en}',
          ),
        const SizedBox(height: Space.xs),
        if (talk.status == ReviewStatus.reviewing) ...[
          GermanText(tutor.stillLooking, style: muted),
          if (help) HelpLine(tutor.stillLookingEn),
        ] else if (talk.recapDe case final recap?) ...[
          GermanText(recap, style: context.text.bodyMedium),
          if (help && talk.recapEn != null) HelpLine(talk.recapEn!),
        ],
        const SizedBox(height: Space.md),
        // A conversation always has lines, until the backend forgets them.
        if (talk.turns.isEmpty) ...[
          GermanText(ConversationView.forgotten, style: muted),
          if (help) const HelpLine(ConversationView.forgottenEn),
          const SizedBox(height: Space.md),
        ],
        for (final turn in talk.turns)
          _Line(
            key: ValueKey('line-${turn.seq}'),
            turn: turn,
            marks: byTurn[turn.seq] ?? const [],
            tutor: tutor,
            name: name,
            help: help,
            onLook: onLook,
          ),
        for (final m in elsewhere)
          Padding(
            padding: const EdgeInsets.only(bottom: Space.sm),
            child: MarkCard(mark: m, tutor: tutor, help: help),
          ),
        if (talk.words.isNotEmpty) ...[
          SectionHeading(
            ConversationView.wordsTitle,
            help: help ? 'New words in this conversation' : null,
          ),
          for (final w in talk.words)
            Padding(
              padding: const EdgeInsets.only(bottom: Space.xs),
              child: Row(
                children: [
                  if (w.article case final article?) ...[
                    ArticleChip(article),
                    const SizedBox(width: Space.sm),
                  ],
                  GermanText(w.lemma, style: context.text.titleMedium),
                  if (w.gloss case final gloss?) ...[
                    const SizedBox(width: Space.sm),
                    Expanded(child: Text(gloss, style: muted)),
                  ],
                ],
              ),
            ),
        ],
      ],
    );
  }
}

/// One line of the conversation. A learner's line shows the corrections
/// kept for it: its words on the correction colour, a tap opening a small
/// card under the line; one whose words weren't found shows as that card.
class _Line extends StatefulWidget {
  const _Line({
    super.key,
    required this.turn,
    required this.marks,
    required this.tutor,
    required this.help,
    required this.onLook,
    this.name,
  });

  final TranscriptTurn turn;
  final List<CorrectionMark> marks;

  /// Who the conversation was with.
  final Tutor tutor;
  final bool help;
  final String? name;
  final void Function(GlobalKey key) onLook;

  @override
  State<_Line> createState() => _LineState();
}

class _LineState extends State<_Line> {
  final _key = GlobalKey(debugLabel: 'line');
  CorrectionMark? _open;

  /// The marks drawn in the line, each with its tap; the rest go under it.
  late var _marks = _split();

  @override
  void didUpdateWidget(_Line old) {
    super.didUpdateWidget(old);
    if (old.marks != widget.marks || old.turn.text != widget.turn.text) {
      _marks = _split();
    }
  }

  ({List<CorrectionMark> inside, List<CorrectionMark> under}) _split() =>
      MarkedText.split(widget.turn.text, widget.marks);

  void _toggle(CorrectionMark mark) {
    setState(() => _open = identical(_open, mark) ? null : mark);
    if (_open != null) widget.onLook(_key);
  }

  @override
  Widget build(BuildContext context) {
    final learner = widget.turn.speaker == Speaker.learner;
    final label = learner ? (widget.name ?? 'Ich') : widget.tutor.name;
    final open = _open;
    return KeyedSubtree(
      key: _key,
      child: Padding(
        padding: const EdgeInsets.only(bottom: Space.sm),
        child: Column(
          crossAxisAlignment: learner
              ? CrossAxisAlignment.end
              : CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: context.text.labelMedium?.copyWith(
                color: context.colors.onSurfaceVariant,
              ),
            ),
            FractionallySizedBox(
              widthFactor: 0.88,
              alignment: learner ? Alignment.centerRight : Alignment.centerLeft,
              child: MarkedText(
                text: widget.turn.text,
                marks: _marks.inside,
                onTap: _toggle,
                style: context.text.bodyMedium,
                textAlign: learner ? TextAlign.end : TextAlign.start,
              ),
            ),
            if (open != null && _marks.inside.any((m) => identical(m, open)))
              Padding(
                padding: const EdgeInsets.only(top: Space.xs),
                child: MarkCard(
                  mark: open,
                  tutor: widget.tutor,
                  help: widget.help,
                ),
              ),
            for (final m in _marks.under)
              Padding(
                padding: const EdgeInsets.only(top: Space.xs),
                child: MarkCard(
                  mark: m,
                  tutor: widget.tutor,
                  help: widget.help,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
