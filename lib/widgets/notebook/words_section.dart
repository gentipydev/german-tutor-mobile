import 'package:flutter/material.dart';

import '../../notebook/german_dates.dart';
import '../../notebook/notebook_models.dart';
import '../../notebook/notebook_store.dart';
import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../../tutors/tutor_texts.dart';
import '../../tutors/tutors.dart';
import '../answer_chip.dart';
import 'notebook_parts.dart';

/// Wörter (NOTEBOOK_HANDOFF.md §1.4): every word Nico taught, was asked
/// about or was asked to keep, newest first, a page at a time.
class WordsSection extends StatelessWidget {
  const WordsSection({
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

  static const empty =
      'Noch keine Wörter. Neue Wörter aus den Gesprächen landen hier.';
  static const emptyEn =
      'No words yet. New words from your conversations land here.';
  static const emptySaved = 'Noch keine gemerkten Wörter.';
  static const emptySavedEn = 'No saved words yet.';

  @override
  Widget build(BuildContext context) {
    final part = store.words;
    final words = part.data;
    final Widget list;
    if (words == null) {
      list = part.error != null
          ? NotebookErrorLine(onRetry: store.retry, help: help)
          : const NotebookPlaceholders();
    } else if (words.isEmpty) {
      list = store.savedOnly
          ? NotebookEmpty(emptySaved, help: help ? emptySavedEn : null)
          : NotebookEmpty(empty, help: help ? emptyEn : null);
    } else {
      list = ListView.builder(
        // Another filter is another list: it starts at the top.
        key: ValueKey(store.savedOnly),
        padding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.lg),
        itemCount: words.length + (store.moreWords ? 1 : 0),
        itemBuilder: (context, i) {
          // Near the end: the next page (after this frame: loading tells
          // the screen, which can't rebuild while it builds).
          if (i >= words.length - 5 && store.moreWords) {
            WidgetsBinding.instance.addPostFrameCallback(
              (_) => store.loadMoreWords(),
            );
          }
          if (i == words.length) {
            return const Padding(
              padding: EdgeInsets.only(top: Space.sm),
              child: SizedBox(height: 44, child: NotebookPlaceholders(rows: 1)),
            );
          }
          return Padding(
            padding: const EdgeInsets.only(bottom: Space.sm),
            child: WordRow(
              key: ValueKey(words[i].id),
              word: words[i],
              help: help,
              now: now,
              onOpened: actions.look,
            ),
          );
        },
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: Space.lg - AnswerChip.margin,
          ),
          child: Wrap(
            children: [
              AnswerChip(
                text: 'Alle',
                selected: !store.savedOnly,
                exclusive: true,
                onPressed: () => store.setSavedOnly(false),
              ),
              AnswerChip(
                text: 'Gemerkt',
                selected: store.savedOnly,
                exclusive: true,
                onPressed: () => store.setSavedOnly(true),
              ),
            ],
          ),
        ),
        if (help)
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: Space.lg),
            child: HelpLine('All · Saved'),
          ),
        if (words != null && part.error != null)
          NotebookErrorLine(onRetry: store.retry, help: help, quiet: true),
        const SizedBox(height: Space.xs),
        Expanded(child: list),
      ],
    );
  }
}

/// One word: its article in its colour, the word, what it means; a tap
/// opens how it came and how often it came up.
class WordRow extends StatefulWidget {
  const WordRow({
    super.key,
    required this.word,
    required this.help,
    required this.onOpened,
    this.now,
  });

  final NotebookWord word;
  final bool help;
  final void Function(GlobalKey key) onOpened;
  final DateTime? now;

  /// "Aus dem Thema: Im Supermarkt": where a word that came with a topic is
  /// from (the topic's own German title), and its English for A0–A1.
  static ({String de, String en}) fromTopic(String? title) => title == null
      ? (de: 'Aus einem Thema', en: 'From a topic')
      : (de: 'Aus dem Thema: $title', en: 'From the topic: $title');

  @override
  State<WordRow> createState() => _WordRowState();
}

class _WordRowState extends State<WordRow> {
  /// This row, for Nico to look at; its own, so a row coming back while the
  /// last one still fades out never shares it.
  final _key = GlobalKey(debugLabel: 'word');
  bool _open = false;

  void _tap() {
    setState(() => _open = !_open);
    if (_open) widget.onOpened(_key);
  }

  @override
  Widget build(BuildContext context) {
    final w = widget.word;
    final muted = context.text.bodySmall?.copyWith(
      color: context.colors.onSurfaceVariant,
    );
    final tutor = Tutors.whoTaught(w.tutor);
    final fromTopic = WordRow.fromTopic(w.topicTitle);
    final (how, howEn, day) = w.saved
        ? ('Gemerkt', 'Saved', w.savedAt ?? w.firstSeenAt)
        : switch (w.source) {
            WordSource.asked => ('Gefragt', 'You asked', w.firstSeenAt),
            // It came with a topic the learner finished.
            WordSource.topic => (fromTopic.de, fromTopic.en, w.firstSeenAt),
            _ => (tutor.explainedIt, tutor.explainedItEn, w.firstSeenAt),
          };
    // One that came another way and belongs to a topic too says so as well.
    final alsoTopic =
        w.topicTitle != null && (w.saved || w.source != WordSource.topic);
    return KeyedSubtree(
      key: _key,
      child: NotebookCard(
        onTap: _tap,
        child: AnimatedSize(
          duration: context.motion(AppMotion.standard),
          curve: AppMotion.curve,
          alignment: Alignment.topCenter,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  if (w.article case final article?) ...[
                    ArticleChip(article),
                    const SizedBox(width: Space.sm),
                  ],
                  Flexible(
                    child: GermanText(
                      w.lemma,
                      maxLines: _open ? null : 1,
                      style: context.text.titleMedium,
                    ),
                  ),
                  if (w.isNew) ...[
                    const SizedBox(width: Space.sm),
                    _NewBadge(help: widget.help),
                  ],
                  const Spacer(),
                  if (w.saved) ...[
                    const SizedBox(width: Space.xs),
                    Icon(
                      Icons.bookmark_rounded,
                      size: 18,
                      semanticLabel: 'Gemerkt',
                      color: context.colors.primary,
                    ),
                  ],
                ],
              ),
              // What it means, under the word: the word keeps its room.
              if (w.gloss case final gloss?)
                Text(
                  gloss,
                  maxLines: _open ? null : 1,
                  overflow: _open ? null : TextOverflow.ellipsis,
                  style: muted,
                ),
              if (_open) ...[
                const SizedBox(height: Space.xs),
                GermanText(
                  '$how · ${germanDay(day, now: widget.now)}',
                  style: context.text.bodySmall?.copyWith(
                    color: context.colors.onSurfaceVariant,
                  ),
                ),
                if (widget.help)
                  HelpLine('$howEn · ${englishDay(day, now: widget.now)}'),
                if (alsoTopic) ...[
                  GermanText(
                    fromTopic.de,
                    style: context.text.bodySmall?.copyWith(
                      color: context.colors.onSurfaceVariant,
                    ),
                  ),
                  if (widget.help) HelpLine(fromTopic.en),
                ],
                if (w.timesSeen > 1) ...[
                  GermanText(
                    '${w.timesSeen}× begegnet',
                    style: context.text.bodySmall?.copyWith(
                      color: context.colors.onSurfaceVariant,
                    ),
                  ),
                  if (widget.help) HelpLine('met ${w.timesSeen} times'),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _NewBadge extends StatelessWidget {
  const _NewBadge({required this.help});

  final bool help;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: Space.xs + 2,
        vertical: 1,
      ),
      decoration: ShapeDecoration(
        color: context.colors.primaryContainer,
        shape: const StadiumBorder(),
      ),
      child: GermanText(
        help ? 'Neu · New' : 'Neu',
        style: context.text.labelMedium?.copyWith(
          color: context.colors.onPrimaryContainer,
        ),
      ),
    );
  }
}
