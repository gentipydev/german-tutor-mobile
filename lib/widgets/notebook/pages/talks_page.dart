import 'package:flutter/material.dart';

import '../../../notebook/notebook_lines.dart';
import '../../../notebook/notebook_models.dart';
import '../../../notebook/notebook_store.dart';
import '../../../theme/app_tokens.dart';
import '../../../theme/theme_context.dart';
import '../../../tutors/tutor.dart';
import '../../../tutors/tutor_texts.dart';
import '../../../tutors/tutors.dart';
import '../notebook_parts.dart';
import 'book_layer.dart';
import 'book_page.dart';
import 'book_parts.dart';
import 'book_title.dart';

/// What a conversation is called: its title, or "Gespräch mit Emma".
InBoth titleOf(TalkHead? talk, Tutor tutor) => switch (talk?.titleDe) {
  final title? => (de: title, en: talk?.titleEn ?? ''),
  null => (de: tutor.talkWith, en: tutor.talkWithEn),
};

/// Gespräche: every conversation by what it was about, the newest first.
class TalksPage extends StatelessWidget {
  const TalksPage({
    super.key,
    required this.layer,
    required this.stage,
    required this.store,
    required this.help,
    required this.onTalk,
    this.now,
  });

  final BookLayer layer;
  final BookStage stage;
  final NotebookStore store;
  final bool help;
  final void Function(ConversationSummary talk) onTalk;
  final DateTime? now;

  static const InBoth title = (de: 'Gespräche', en: 'Conversations');
  static const InBoth empty = (
    de: 'Noch keine Gespräche.',
    en: 'No conversations yet.',
  );

  @override
  Widget build(BuildContext context) {
    final talks = store.conversations.data ?? const <ConversationSummary>[];
    final more = store.moreConversations;
    final stats = store.overview.data?.stats;
    final away = bookPartAway(
      store.conversations,
      isEmpty: (talks) => talks.isEmpty,
      empty: empty,
      onRetry: store.retry,
      help: help,
    );
    return BookPage(
      layer: layer,
      stage: stage,
      title: title.de,
      titleEn: help ? title.en : null,
      line: stats == null || stats.conversations == 0
          ? null
          : BookLine(
              NotebookLines.talks(stats.conversations, stats.minutes),
              help: help,
            ),
      slivers: [
        if (away != null)
          away
        else ...[
          if (store.conversations.error != null)
            SliverToBoxAdapter(
              child: NotebookStaleLine(onRetry: store.retry, help: help),
            ),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: BookPage.side),
            sliver: SliverList.builder(
              itemCount: talks.length + (more ? 1 : 0),
              itemBuilder: (context, i) {
                if (more && i >= talks.length - 2) {
                  WidgetsBinding.instance.addPostFrameCallback(
                    (_) => store.loadMoreConversations(),
                  );
                }
                if (i == talks.length) {
                  return BookMore(
                    failed: store.conversations.error != null,
                    onRetry: store.retry,
                    help: help,
                  );
                }
                final talk = talks[i];
                final place = (part: BookPart.talk, id: talk.id);
                return Padding(
                  padding: const EdgeInsets.only(bottom: Space.sm),
                  child: _Talk(
                    key: ValueKey(talk.id),
                    talk: talk,
                    row: layer.row(place),
                    away: layer.rowAway(place),
                    help: help,
                    now: now,
                    onTap: () => onTalk(talk),
                  ),
                );
              },
            ),
          ),
        ],
      ],
    );
  }
}

/// A conversation in the list: its title and its day. One without a title (from
/// before 2026-12-26) has the first sentence of its recap in its place.
class _Talk extends StatelessWidget {
  const _Talk({
    super.key,
    required this.talk,
    required this.row,
    required this.away,
    required this.help,
    required this.onTap,
    this.now,
  });

  final ConversationSummary talk;
  final RowKeys row;
  final bool away, help;
  final VoidCallback onTap;
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final tutor = Tutors.whoTaught(talk.tutor);
    final recap = talk.titleDe == null ? firstSentence(talk.recapDe) : null;
    final named = talk.titleDe != null || recap != null;
    return Semantics(
      container: true,
      button: true,
      child: NotebookCard(
        key: row.box,
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (recap != null)
              GermanText(
                recap,
                maxLines: 2,
                style: context.text.bodyMedium?.copyWith(
                  color: context.colors.onSurface,
                ),
              )
            else
              BookTitle(
                titleOf(talk, tutor).de,
                words: row.title,
                away: away,
                style: context.text.titleMedium?.copyWith(
                  color: context.colors.onSurface,
                ),
              ),
            const SizedBox(height: 2),
            BookLine(
              talk.status == ReviewStatus.reviewing
                  ? (de: tutor.stillLooking, en: tutor.stillLookingEn)
                  : NotebookLines.talk(
                      talk,
                      named ? tutor.name : null,
                      now: now,
                    ),
              help: help,
            ),
          ],
        ),
      ),
    );
  }
}
