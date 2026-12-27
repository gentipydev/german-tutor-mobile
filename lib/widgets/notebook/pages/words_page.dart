import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../notebook/notebook_lines.dart';
import '../../../notebook/notebook_models.dart';
import '../../../notebook/notebook_store.dart';
import '../../../notebook/word_groups.dart';
import '../../../theme/app_tokens.dart';
import '../../../theme/theme_context.dart';
import '../../../tutors/tutors.dart';
import '../../spoken_language.dart';
import '../../topics/topic_parts.dart';
import '../notebook_parts.dart';
import 'book_layer.dart';
import 'book_page.dart';
import 'book_parts.dart';

/// Wortschatz: every word of the conversations and the topics, under the day
/// or the topic it came with, the newest first. A tap on a word opens the
/// sentence it came in, and the way to that conversation.
///
/// Words that are new since the last visit come in one after the other, once.
class WordsPage extends StatefulWidget {
  const WordsPage({
    super.key,
    required this.layer,
    required this.stage,
    required this.store,
    required this.help,
    required this.onTalk,
    this.onOpened,
    this.now,
  });

  final BookLayer layer;
  final BookStage stage;
  final NotebookStore store;
  final bool help;

  /// To the conversation a word came in; [from]: its row ([BookLayer.row]).
  final void Function(NotebookWord word, BookPlace from) onTalk;

  /// A word opened: they look at it.
  final void Function(GlobalKey row)? onOpened;
  final DateTime? now;

  static const InBoth title = (de: 'Wortschatz', en: 'Vocabulary');
  static const InBoth empty = (
    de: 'Noch keine Wörter. Neue Wörter aus den Gesprächen landen hier.',
    en: 'No words yet. New words from your conversations land here.',
  );

  /// At most so many come in one after the other; more are there at once.
  static const comeAtMost = 8;

  @override
  State<WordsPage> createState() => _WordsPageState();
}

class _WordsPageState extends State<WordsPage>
    with SingleTickerProviderStateMixin {
  late final _come = AnimationController(vsync: this);

  /// The words that come in, in the order they do, and those that did before.
  List<int> _coming = const [];
  final _before = <int>{};
  bool _came = false;

  /// They begin once so much of the page's own way in is behind it: as its
  /// cover lifts.
  static const _from = 0.45;

  NotebookStore get _store => widget.store;

  @override
  void initState() {
    super.initState();
    widget.layer.flight.addListener(_onTheWay);
  }

  void _onTheWay() {
    if (_coming.isNotEmpty && !_came) _look();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _look();
  }

  @override
  void didUpdateWidget(WordsPage old) {
    super.didUpdateWidget(old);
    _look();
  }

  @override
  void dispose() {
    widget.layer.flight.removeListener(_onTheWay);
    _come.dispose();
    super.dispose();
  }

  /// What is new waits until the page is nearly there, and then comes in.
  void _look() {
    if (_come.isAnimating || widget.layer.closing) return;
    final words = _store.words.data;
    if (words == null) return;
    final fresh = [
      for (final group in wordGroups(words, more: _store.moreWords))
        for (final word in group.words)
          if (_store.isFresh(word)) word.id,
    ];
    if (fresh.isEmpty) return;
    if (!context.reduceMotion) {
      if (_came) _before.addAll(_coming);
      _coming = fresh.take(WordsPage.comeAtMost).toList();
      _come
        ..duration = RiseIn.total(_coming.length)
        ..value = 0;
    }
    _came = !widget.layer.moving || widget.layer.flight.value >= _from;
    if (!_came) return;
    // (After this frame: the store tells the screen, which is being built.)
    WidgetsBinding.instance.addPostFrameCallback((_) => _store.wordsSeen());
    if (_coming.isNotEmpty) _come.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final help = widget.help;
    final words = _store.words.data ?? const <NotebookWord>[];
    final more = _store.moreWords;
    final groups = wordGroups(words, more: more);
    final count = more
        ? math.max(_store.overview.data?.stats.words ?? 0, words.length)
        : words.length;
    final away = bookPartAway(
      _store.words,
      isEmpty: (words) => words.isEmpty,
      empty: WordsPage.empty,
      onRetry: _store.retry,
      help: help,
    );
    return BookPage(
      layer: widget.layer,
      stage: widget.stage,
      title: WordsPage.title.de,
      titleEn: help ? WordsPage.title.en : null,
      line: count == 0
          ? null
          : BookLine(NotebookLines.words(count), help: help),
      slivers: [
        if (away != null)
          away
        else ...[
          if (_store.words.error != null)
            SliverToBoxAdapter(
              child: NotebookStaleLine(onRetry: _store.retry, help: help),
            ),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: BookPage.side),
            sliver: SliverList.builder(
              itemCount: groups.length + (more ? 1 : 0),
              itemBuilder: (context, i) {
                // Near the end the next ones are asked for (after this frame:
                // loading tells the screen, which is being built).
                if (more && i >= groups.length - 1) {
                  WidgetsBinding.instance.addPostFrameCallback(
                    (_) => _store.loadMoreWords(),
                  );
                }
                return i == groups.length
                    ? Padding(
                        padding: const EdgeInsets.only(top: Space.md),
                        child: BookMore(
                          failed: _store.words.error != null,
                          onRetry: _store.retry,
                          help: help,
                        ),
                      )
                    : _group(context, groups[i], first: i == 0);
              },
            ),
          ),
        ],
      ],
    );
  }

  Widget _group(BuildContext context, WordGroup group, {required bool first}) {
    final heading = switch (group.topic) {
      final topic? => NotebookLines.from(topic),
      null => NotebookLines.dayWith(
        group.day,
        Tutors.whoTaught(group.tutor).name,
        now: widget.now,
      ),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        BookHeading(heading, help: widget.help, first: first),
        BookSurface(children: [for (final word in group.words) _row(word)]),
      ],
    );
  }

  Widget _row(NotebookWord word) {
    final from = (part: BookPart.talk, id: '${word.talkId}/${word.id}');
    final row = _Entry(
      key: ValueKey(word.id),
      box: widget.layer.row(from).box,
      word: word,
      help: widget.help,
      onOpened: widget.onOpened,
      onTalk: () => widget.onTalk(word, from),
    );
    // (A word that came in stays in its [RiseIn]: so it stays open too.)
    final i = _coming.indexOf(word.id);
    if (i < 0 && !_before.contains(word.id)) return row;
    return RiseIn(
      progress: i < 0 ? kAlwaysCompleteAnimation : _come,
      index: math.max(0, i),
      count: math.max(1, _coming.length),
      child: row,
    );
  }
}

/// A word of the vocabulary. A tap opens, where it stands, the sentence it came
/// in and the way to that conversation.
class _Entry extends StatefulWidget {
  const _Entry({
    super.key,
    required this.box,
    required this.word,
    required this.help,
    required this.onTalk,
    this.onOpened,
  });

  final GlobalKey box;
  final NotebookWord word;
  final bool help;
  final VoidCallback onTalk;
  final void Function(GlobalKey row)? onOpened;

  @override
  State<_Entry> createState() => _EntryState();
}

class _EntryState extends State<_Entry> {
  bool _open = false;

  /// (One that came with a topic has no conversation to go to.)
  bool get _opens => widget.word.talkId != null;

  void _tap() {
    setState(() => _open = !_open);
    if (_open) widget.onOpened?.call(widget.box);
  }

  @override
  Widget build(BuildContext context) {
    final word = widget.word;
    return KeyedSubtree(
      key: widget.box,
      child: BookRow(
        onTap: _opens ? _tap : null,
        opens: true,
        endsInWay: _open,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            MergeSemantics(
              child: WordLine(
                lemma: word.lemma,
                article: word.article,
                gloss: word.gloss,
              ),
            ),
            if (_open) _came(context, word),
          ],
        ),
      ),
    );
  }

  Widget _came(BuildContext context, NotebookWord word) => Padding(
    padding: EdgeInsets.only(left: WordLine.column(context)),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (word.sentence case final sentence?) ...[
          const SizedBox(height: Space.xs),
          _Sentence(sentence, word: word.lemma),
        ],
        BookWay(
          word.talkTitle == null
              ? (de: 'Zum Gespräch', en: 'To the conversation')
              : NotebookLines.from(word.talkTitle!),
          help: widget.help,
          onTap: widget.onTalk,
        ),
      ],
    ),
  );
}

/// The sentence a word came in, the word in it bold where it stands there as it
/// is, or as the beginning of a longer form ("Brötchens").
class _Sentence extends StatelessWidget {
  const _Sentence(this.text, {required this.word});

  final String text, word;

  @override
  Widget build(BuildContext context) {
    final at = RegExp(
      '(?<![\\p{L}])${RegExp.escape(word)}[\\p{L}]{0,2}(?![\\p{L}])',
      caseSensitive: false,
      unicode: true,
    ).firstMatch(text);
    return Semantics(
      attributedLabel: german(text),
      excludeSemantics: true,
      child: Text.rich(
        TextSpan(
          children: at == null
              ? [TextSpan(text: text)]
              : [
                  TextSpan(text: text.substring(0, at.start)),
                  TextSpan(
                    text: at[0],
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  TextSpan(text: text.substring(at.end)),
                ],
        ),
        style: context.text.bodyMedium?.copyWith(
          color: context.colors.onSurface,
        ),
      ),
    );
  }
}
