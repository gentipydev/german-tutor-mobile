import 'package:flutter/gestures.dart';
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
          '${capitalized(germanDay(talk.startedAt, now: now))} · ${talk.minutes} Min.',
          style: context.text.labelMedium?.copyWith(
            color: context.colors.onSurfaceVariant,
          ),
        ),
        if (help)
          HelpLine(
            '${capitalized(englishDay(talk.startedAt, now: now))} · ${talk.minutes} min',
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
            child: _MarkCard(mark: m, tutor: tutor, help: help),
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

  /// The marks drawn in the line, in order and none overlapping (the
  /// backend already keeps them apart), each with its tap; the rest go
  /// under the line.
  var _placed = <(CorrectionMark, TapGestureRecognizer)>[];
  var _under = <CorrectionMark>[];

  @override
  void initState() {
    super.initState();
    _split();
  }

  @override
  void didUpdateWidget(_Line old) {
    super.didUpdateWidget(old);
    if (old.marks != widget.marks || old.turn.text != widget.turn.text) {
      _dropTaps();
      _split();
    }
  }

  @override
  void dispose() {
    _dropTaps();
    super.dispose();
  }

  void _dropTaps() {
    for (final (_, tap) in _placed) {
      tap.dispose();
    }
    _placed = [];
  }

  void _split() {
    final length = widget.turn.text.length;
    final sorted = [...widget.marks]
      ..sort((a, b) => (a.start ?? 0).compareTo(b.start ?? 0));
    final placed = <(CorrectionMark, TapGestureRecognizer)>[];
    final under = <CorrectionMark>[];
    var end = 0;
    for (final m in sorted) {
      if (m.placed && m.start! >= end && m.end! <= length) {
        placed.add((m, TapGestureRecognizer()..onTap = () => _toggle(m)));
        end = m.end!;
      } else {
        under.add(m);
      }
    }
    _placed = placed;
    _under = under;
  }

  void _toggle(CorrectionMark mark) {
    setState(() => _open = identical(_open, mark) ? null : mark);
    if (_open != null) widget.onLook(_key);
  }

  @override
  Widget build(BuildContext context) {
    final learner = widget.turn.speaker == Speaker.learner;
    final text = widget.turn.text;
    final c = context.tutorColors;
    final style = context.text.bodyMedium;
    final spans = <InlineSpan>[];
    var at = 0;
    for (final (m, tap) in _placed) {
      if (m.start! > at) {
        spans.add(TextSpan(text: text.substring(at, m.start!)));
      }
      spans.add(
        TextSpan(
          text: text.substring(m.start!, m.end!),
          recognizer: tap,
          style: TextStyle(
            backgroundColor: c.correctionContainer,
            color: c.onCorrectionContainer,
          ),
        ),
      );
      at = m.end!;
    }
    if (at < text.length) spans.add(TextSpan(text: text.substring(at)));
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
              child: Semantics(
                attributedLabel: german(text),
                excludeSemantics: _placed.isEmpty,
                child: Text.rich(
                  TextSpan(style: style, children: spans),
                  textAlign: learner ? TextAlign.end : TextAlign.start,
                ),
              ),
            ),
            if (open != null && _placed.any((p) => identical(p.$1, open)))
              Padding(
                padding: const EdgeInsets.only(top: Space.xs),
                child: _MarkCard(
                  mark: open,
                  tutor: widget.tutor,
                  help: widget.help,
                ),
              ),
            for (final m in _under)
              Padding(
                padding: const EdgeInsets.only(top: Space.xs),
                child: _MarkCard(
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

/// A correction: the correct form on the correction colour, its name and
/// what it is about; whether Nico recast it himself.
class _MarkCard extends StatelessWidget {
  const _MarkCard({
    required this.mark,
    required this.tutor,
    required this.help,
  });

  final CorrectionMark mark;
  final Tutor tutor;
  final bool help;

  @override
  Widget build(BuildContext context) {
    final c = context.tutorColors;
    final muted = context.text.bodySmall?.copyWith(
      color: context.colors.onSurfaceVariant,
    );
    return NotebookCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!mark.placed) ...[
            GermanText(mark.said, style: context.text.bodyMedium),
            const SizedBox(height: 2),
          ],
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: Space.xs + 2,
              vertical: 1,
            ),
            decoration: BoxDecoration(
              color: c.correctionContainer,
              borderRadius: const BorderRadius.all(Radii.sm),
            ),
            child: GermanText(
              mark.correct,
              style: context.text.bodyMedium?.copyWith(
                color: c.onCorrectionContainer,
              ),
            ),
          ),
          const SizedBox(height: Space.xs),
          GermanText(mark.labelDe, style: context.text.titleMedium),
          if (mark.descriptionDe.isNotEmpty)
            GermanText(mark.descriptionDe, style: context.text.bodySmall),
          if (help && mark.descriptionEn.isNotEmpty)
            HelpLine(mark.descriptionEn),
          if (mark.tutorCorrected) ...[
            const SizedBox(height: Space.xs),
            GermanText(tutor.recast, style: muted),
            if (help) HelpLine(tutor.recastEn),
          ],
        ],
      ),
    );
  }
}
