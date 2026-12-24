import 'package:flutter/material.dart';

import '../../notebook/german_dates.dart';
import '../../notebook/notebook_models.dart';
import '../../notebook/notebook_store.dart';
import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../../tutors/tutor_texts.dart';
import '../../tutors/tutors.dart';
import 'notebook_parts.dart';

/// Gespräche (NOTEBOOK_HANDOFF.md §1.6): past conversations, newest first,
/// a page at a time; each opens into its transcript.
class ConversationsSection extends StatelessWidget {
  const ConversationsSection({
    super.key,
    required this.store,
    required this.actions,
    required this.help,
    this.now,
  });

  final NotebookStore store;
  final NotebookActions actions;
  final bool help;
  final DateTime? now;

  static const empty = 'Noch keine Gespräche.';
  static const emptyEn = 'No conversations yet.';

  @override
  Widget build(BuildContext context) {
    final part = store.conversations;
    final talks = part.data;
    if (talks == null) {
      return part.error != null
          ? NotebookErrorLine(onRetry: store.retry, help: help)
          : const NotebookPlaceholders();
    }
    if (talks.isEmpty) return NotebookEmpty(empty, help: help ? emptyEn : null);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (part.error != null)
          NotebookErrorLine(onRetry: store.retry, help: help, quiet: true),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.lg),
            itemCount: talks.length + (store.moreConversations ? 1 : 0),
            itemBuilder: (context, i) {
              if (i >= talks.length - 3 && store.moreConversations) {
                WidgetsBinding.instance.addPostFrameCallback(
                  (_) => store.loadMoreConversations(),
                );
              }
              if (i == talks.length) {
                return const SizedBox(
                  height: 60,
                  child: NotebookPlaceholders(rows: 1),
                );
              }
              return Padding(
                padding: const EdgeInsets.only(bottom: Space.sm),
                child: ConversationRow(
                  key: ValueKey(talks[i].id),
                  talk: talks[i],
                  help: help,
                  now: now,
                  onOpen: actions.openConversation,
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

/// "Gestern · 14 Min.", the recap's first sentence, what it brought.
class ConversationRow extends StatefulWidget {
  const ConversationRow({
    super.key,
    required this.talk,
    required this.help,
    required this.onOpen,
    this.now,
  });

  final ConversationSummary talk;
  final bool help;
  final void Function(String id, GlobalKey key) onOpen;
  final DateTime? now;

  @override
  State<ConversationRow> createState() => _ConversationRowState();
}

class _ConversationRowState extends State<ConversationRow> {
  final _key = GlobalKey(debugLabel: 'conversation');

  @override
  Widget build(BuildContext context) {
    final t = widget.talk;
    final tutor = Tutors.whoTaught(t.tutor);
    final help = widget.help;
    final muted = context.text.bodySmall?.copyWith(
      color: context.colors.onSurfaceVariant,
    );
    final first = firstSentence(t.recapDe);
    final length = lengthOf(t.minutes, written: t.written);
    return KeyedSubtree(
      key: _key,
      child: NotebookCard(
        onTap: () => widget.onOpen(t.id, _key),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            GermanText(
              '${capitalized(germanDay(t.startedAt, now: widget.now))} · ${length.de}',
              style: context.text.labelMedium?.copyWith(
                color: context.colors.onSurfaceVariant,
              ),
            ),
            if (help)
              HelpLine(
                '${capitalized(englishDay(t.startedAt, now: widget.now))} · '
                '${length.en}',
              ),
            if (t.status == ReviewStatus.reviewing) ...[
              const SizedBox(height: Space.xs),
              GermanText(tutor.stillLooking, style: muted),
              if (help) HelpLine(tutor.stillLookingEn),
            ] else ...[
              if (first != null) ...[
                const SizedBox(height: Space.xs),
                GermanText(first, maxLines: 1, style: context.text.bodyMedium),
              ],
              if (t.status == ReviewStatus.done &&
                  (t.words > 0 || t.corrections > 0)) ...[
                const SizedBox(height: Space.xs),
                GermanText(counts(t.words, t.corrections), style: muted),
                if (help) HelpLine(countsEn(t.words, t.corrections)),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

/// The recap's first sentence, for a row.
String? firstSentence(String? text) {
  if (text == null || text.trim().isEmpty) return null;
  final end = RegExp(r'[.!?](\s|$)').firstMatch(text);
  return end == null ? text.trim() : text.substring(0, end.start + 1).trim();
}

/// "3 neue Wörter · 2 Korrekturen", with the singulars.
String counts(int words, int corrections) => [
  if (words > 0) words == 1 ? '1 neues Wort' : '$words neue Wörter',
  if (corrections > 0)
    corrections == 1 ? '1 Korrektur' : '$corrections Korrekturen',
].join(' · ');

String countsEn(int words, int corrections) => [
  if (words > 0) words == 1 ? '1 new word' : '$words new words',
  if (corrections > 0)
    corrections == 1 ? '1 correction' : '$corrections corrections',
].join(' · ');
