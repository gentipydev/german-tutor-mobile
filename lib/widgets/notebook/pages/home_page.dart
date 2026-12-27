import 'package:flutter/material.dart';

import '../../../course/course_place.dart';
import '../../../notebook/notebook_lines.dart';
import '../../../notebook/notebook_models.dart';
import '../../../notebook/notebook_store.dart';
import '../../../notebook/word_groups.dart';
import '../../../theme/app_tokens.dart';
import '../../../theme/theme_context.dart';
import '../../../tutors/tutor.dart';
import '../../../tutors/tutor_texts.dart';
import '../../../tutors/tutors.dart';
import '../../grammar/practice_ring.dart';
import '../../hint_button.dart';
import '../../spoken_language.dart';
import '../../topics/topic_card.dart' show TopicCheck;
import '../notebook_parts.dart';
import 'book_layer.dart';
import 'book_page.dart';
import 'book_parts.dart';
import 'book_title.dart';
import 'practice_page.dart';
import 'talks_page.dart';
import 'words_page.dart';

/// Notizbuch, the first page: the last conversation, and a row for each part,
/// which shows something of it: the newest words, a sentence of the learner's
/// that is right now, what the conversations before were about. Each is behind
/// its row as a page of its own.
class HomePage extends StatelessWidget {
  const HomePage({
    super.key,
    required this.layer,
    required this.stage,
    required this.store,
    required this.tutor,
    required this.help,
    required this.onOpen,
    required this.onSpeak,
    this.course,
    this.now,
  });

  final BookLayer layer;
  final BookStage stage;
  final NotebookStore store;

  /// Who teaches now.
  final Tutor tutor;
  final bool help;

  /// To a page; [known]: what it is called.
  final void Function(BookPlace place, {String? known}) onOpen;

  /// To a conversation with the tutor.
  final VoidCallback onSpeak;
  final NotebookCourse? course;
  final DateTime? now;

  static const InBoth title = (de: 'Notizbuch', en: 'Notebook');
  static const BookPlace words = (part: BookPart.words, id: null);
  static const BookPlace practice = (part: BookPart.practice, id: null);
  static const BookPlace talks = (part: BookPart.talks, id: null);

  @override
  Widget build(BuildContext context) {
    final overview = store.overview.data;
    final state = store.overview.state((o) => o.isEmpty);
    return BookPage(
      layer: layer,
      stage: stage,
      title: title.de,
      titleEn: help ? title.en : null,
      foot: state == PartState.empty
          ? HintButton(
              text: tutor.talk,
              hint: help ? tutor.talkEn : null,
              primary: true,
              onPressed: onSpeak,
            )
          : null,
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: BookPage.side),
          sliver: SliverList.list(
            children: switch (state) {
              PartState.loading => const [
                NotebookPlaceholders(rows: 5, inList: true),
              ],
              PartState.failed => [
                NotebookErrorLine(onRetry: store.retry, help: help),
              ],
              PartState.empty => _nothing(context),
              PartState.there => [
                if (store.overview.error != null)
                  NotebookStaleLine(onRetry: store.retry, help: help),
                for (final row in _rows(context, overview!))
                  Padding(
                    padding: const EdgeInsets.only(bottom: Space.sm + 4),
                    child: row,
                  ),
              ],
            },
          ),
        ),
      ],
    );
  }

  /// Before the first conversation: what will be here (and at the page's lower
  /// edge the way to it).
  List<Widget> _nothing(BuildContext context) => [
    const SizedBox(height: Space.sm),
    GermanText(
      tutor.notesHere,
      style: context.text.bodyLarge?.copyWith(color: context.colors.onSurface),
    ),
    if (help) ...[
      const SizedBox(height: Space.xs),
      HelpLine(tutor.notesHereEn),
    ],
  ];

  List<Widget> _rows(BuildContext context, NotebookOverview overview) => [
    if (overview.latest case final latest?) _latest(latest),
    ?_words(context, overview.stats),
    ?_practice(context, overview),
    ?_talks(context, overview),
  ];

  Widget _latest(LatestConversation latest) {
    final place = (part: BookPart.talk, id: latest.id);
    return _Latest(
      talk: latest,
      row: layer.row(place),
      away: layer.rowAway(place),
      help: help,
      now: now,
      onTap: () => onOpen(
        place,
        known: titleOf(latest, Tutors.whoTaught(latest.tutor)).de,
      ),
    );
  }

  Widget _row(
    BookPlace place,
    InBoth name, {
    Widget? shows,
    InBoth? line,
    Widget? beside,
  }) => _Row(
    row: layer.row(place),
    away: layer.rowAway(place),
    name: name,
    help: help,
    shows: shows,
    line: line,
    beside: beside,
    onTap: () => onOpen(place, known: name.de),
  );

  /// The three newest words.
  Widget? _words(BuildContext context, NotebookStats stats) {
    if (stats.words == 0) return null;
    final newest = wordGroups(store.words.data ?? const [])
        .expand((group) => group.words)
        .take(3)
        .toList();
    return _row(
      words,
      WordsPage.title,
      shows: newest.isEmpty ? null : _Words(newest),
      line: NotebookLines.words(stats.words),
    );
  }

  /// What was just mastered, or a sentence of the learner's as it is right.
  Widget? _practice(BuildContext context, NotebookOverview overview) {
    final all = store.practice.data ?? const Practice();
    final now = PracticePage.inOrder(all)
        .where((pattern) => pattern.examples.isNotEmpty)
        .firstOrNull;
    final reviews = course != null && !course!.review().isEmpty;
    final done = overview.justMastered.firstOrNull;
    if (all.isEmpty && done == null && !reviews) return null;
    return _row(
      practice,
      PracticePage.title,
      shows: done != null
          ? _Done(done.labelDe)
          : now != null
          ? RightText(
              said: now.examples.first.said,
              correct: now.examples.first.correct,
              style: context.text.bodyLarge,
            )
          : null,
      line: all.isEmpty
          ? reviews
                ? PracticePage.cards
                : null
          : NotebookLines.practice(
              all.practising.length,
              all.improving.length,
              all.mastered.length,
            ),
      beside: done == null && now != null
          ? PracticeRing(share: now.share)
          : null,
    );
  }

  /// What the conversations before the last one were about; nothing while there
  /// is only that one, which is above.
  Widget? _talks(BuildContext context, NotebookOverview overview) {
    if (overview.stats.conversations < 2) return null;
    final before = [
      for (final talk in store.conversations.data ?? const [])
        if (talk.id != overview.latest?.id) talk,
    ];
    final titles = [for (final talk in before) ?talk.titleDe].take(3);
    final about = titles.isNotEmpty
        ? titles.join(', ')
        : before
              .map((talk) => firstSentence(talk.recapDe))
              .nonNulls
              .firstOrNull;
    return _row(
      talks,
      TalksPage.title,
      shows: about == null
          ? null
          : GermanText(
              about,
              maxLines: 2,
              style: context.text.bodyLarge?.copyWith(
                color: context.colors.onSurface,
              ),
            ),
      line: NotebookLines.talks(
        overview.stats.conversations,
        overview.stats.minutes,
      ),
    );
  }
}

/// The last conversation: what it was about, large, and all of its recap.
class _Latest extends StatelessWidget {
  const _Latest({
    required this.talk,
    required this.row,
    required this.away,
    required this.help,
    required this.onTap,
    this.now,
  });

  final LatestConversation talk;
  final RowKeys row;
  final bool away, help;
  final VoidCallback onTap;
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final tutor = Tutors.whoTaught(talk.tutor);
    final title = titleOf(talk, tutor);
    return Semantics(
      container: true,
      button: true,
      child: NotebookCard(
        key: row.box,
        onTap: onTap,
        padding: const EdgeInsets.all(Space.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            BookLine(
              NotebookLines.talk(
                talk,
                talk.titleDe == null ? null : tutor.name,
                now: now,
              ),
              help: help,
            ),
            const SizedBox(height: Space.xs),
            BookTitle(
              title.de,
              words: row.title,
              away: away,
              style: context.text.headlineSmall?.copyWith(
                color: context.colors.onSurface,
              ),
            ),
            // The recap comes when the review is done: the card grows for it.
            AnimatedSize(
              duration: context.motion(AppMotion.standard),
              curve: AppMotion.curve,
              alignment: Alignment.topCenter,
              child: AnimatedSwitcher(
                duration: AppMotion.enter,
                layoutBuilder: (current, _) => current ?? const SizedBox(),
                child: _said(context, tutor),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _said(BuildContext context, Tutor tutor) => Column(
    key: ValueKey((talk.status, talk.recapDe)),
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (talk.status == ReviewStatus.reviewing) ...[
        const SizedBox(height: Space.xs),
        BookLine((
          de: tutor.stillLooking,
          en: tutor.stillLookingEn,
        ), help: help),
      ] else if (talk.recapDe case final recap?) ...[
        const SizedBox(height: Space.sm),
        GermanText(
          recap,
          style: context.text.bodyMedium?.copyWith(
            color: context.colors.onSurface,
          ),
        ),
        if (talk.recapEn case final recap? when help) ...[
          const SizedBox(height: Space.xs),
          HelpLine(recap),
        ],
      ],
    ],
  );
}

/// A part of the notebook: its name, something of it, and how much there is.
class _Row extends StatelessWidget {
  const _Row({
    required this.row,
    required this.away,
    required this.name,
    required this.help,
    required this.onTap,
    this.shows,
    this.line,
    this.beside,
  });

  final RowKeys row;
  final bool away, help;
  final InBoth name;
  final Widget? shows, beside;
  final InBoth? line;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    button: true,
    child: NotebookCard(
      key: row.box,
      onTap: onTap,
      padding: const EdgeInsets.all(Space.md),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Flexible(
                      child: BookTitle(
                        name.de,
                        words: row.title,
                        away: away,
                        style: context.text.titleMedium?.copyWith(
                          color: context.colors.onSurface,
                        ),
                      ),
                    ),
                    if (help) ...[
                      const SizedBox(width: Space.sm),
                      Flexible(child: HelpLine(name.en)),
                    ],
                  ],
                ),
                if (shows case final shows?) ...[
                  const SizedBox(height: Space.xs),
                  shows,
                ],
                if (line case final line?) ...[
                  const SizedBox(height: Space.xs),
                  BookLine(line, help: help),
                ],
              ],
            ),
          ),
          if (beside case final beside?) ...[
            const SizedBox(width: Space.md),
            beside,
          ],
        ],
      ),
    ),
  );
}

/// "der Backofen, süß, der Weihnachtsbaum", each article in its colour.
class _Words extends StatelessWidget {
  const _Words(this.words);

  final List<NotebookWord> words;

  @override
  Widget build(BuildContext context) {
    final style = context.text.bodyLarge?.copyWith(
      color: context.colors.onSurface,
    );
    return Semantics(
      attributedLabel: german(
        words.map((w) => [?w.article, w.lemma].join(' ')).join(', '),
      ),
      excludeSemantics: true,
      child: Text.rich(
        TextSpan(
          style: style,
          children: [
            for (final (i, word) in words.indexed) ...[
              if (i > 0) const TextSpan(text: ', '),
              if (word.article case final article?)
                TextSpan(
                  text: '$article\u00a0',
                  style: TextStyle(
                    color: context.tutorColors.ofArticle(article).edge,
                  ),
                ),
              TextSpan(text: word.lemma),
            ],
          ],
        ),
      ),
    );
  }
}

/// "Geschafft: Verb an Position 2", with a green check.
class _Done extends StatelessWidget {
  const _Done(this.label);

  final String label;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      const ExcludeSemantics(
        child: TopicCheck(progress: kAlwaysCompleteAnimation, size: 18),
      ),
      const SizedBox(width: Space.sm),
      Flexible(
        child: GermanText(
          'Geschafft: $label',
          style: context.text.bodyLarge?.copyWith(
            color: context.colors.onSurface,
          ),
        ),
      ),
    ],
  );
}
