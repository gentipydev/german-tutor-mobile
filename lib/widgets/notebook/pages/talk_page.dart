import 'dart:async';

import 'package:flutter/material.dart';

import '../../../chat/chat_bubbles.dart';
import '../../../notebook/notebook_lines.dart';
import '../../../notebook/notebook_models.dart';
import '../../../notebook/notebook_store.dart';
import '../../../theme/app_tokens.dart';
import '../../../theme/theme_context.dart';
import '../../../tutors/tutor.dart';
import '../../../tutors/tutor_texts.dart';
import '../../../tutors/tutors.dart';
import '../../spoken_language.dart';
import '../marked_text.dart';
import '../notebook_parts.dart';
import 'book_layer.dart';
import 'book_page.dart';
import 'book_parts.dart';
import 'talks_page.dart' show titleOf;

/// A conversation: what it was about, the new words and the corrections worth
/// a word, and then all that was said, in the bubbles of the chat. A tap on a
/// word or a correction goes to its place.
class TalkPage extends StatefulWidget {
  const TalkPage({
    super.key,
    required this.layer,
    required this.stage,
    required this.store,
    required this.help,
    this.name,
    this.now,
  });

  final BookLayer layer;
  final BookStage stage;
  final NotebookStore store;
  final bool help;

  /// The learner's, for a screen reader; "Ich" without one.
  final String? name;
  final DateTime? now;

  static const InBoth words = (de: 'Neue Wörter', en: 'New words');
  static const InBoth better = (de: 'Verbessert', en: 'Corrected');

  /// In place of the lines, once the backend has forgotten them.
  static const InBoth forgotten = (
    de: 'Der genaue Wortlaut ist nicht mehr gespeichert.',
    en: 'The exact words are no longer kept.',
  );

  /// So many words stand on the page at first.
  static const wordsAtFirst = 6;

  @override
  State<TalkPage> createState() => _TalkPageState();
}

class _TalkPageState extends State<TalkPage>
    with SingleTickerProviderStateMixin {
  static const _out = Duration(milliseconds: 160);
  static const _travels = Duration(milliseconds: 550);

  /// At the line they went to, the others step back for this long.
  static const _steppedBack = Duration(milliseconds: 1100);
  static const _back = 0.35;

  /// How much of the page is seen: it goes and comes back when the review is
  /// done and the page changes.
  late final _seen = AnimationController(
    vsync: this,
    duration: AppMotion.standard,
    value: 1,
  );

  /// What the page shows: the store's, but the change waits for [_seen].
  ConversationDetail? _talk;
  bool _changing = false, _allWords = false;

  /// All the lines are laid out, to go to one of them.
  bool _allLines = false;

  /// The line that was gone to; the others step back a moment.
  int? _reached;
  Timer? _reachedFor;
  final _lines = <int, GlobalKey>{};

  String get _id => widget.layer.place.id!;
  NotebookPart<ConversationDetail> get _part => widget.store.detail(_id);

  @override
  void initState() {
    super.initState();
    _talk = _part.data;
  }

  @override
  void didUpdateWidget(TalkPage old) {
    super.didUpdateWidget(old);
    final next = _part.data;
    if (next == null || identical(next, _talk) || _changing) return;
    if (_talk?.status != ReviewStatus.reviewing ||
        next.status == ReviewStatus.reviewing ||
        context.reduceMotion) {
      _talk = next;
    } else {
      unawaited(_change());
    }
  }

  @override
  void dispose() {
    _reachedFor?.cancel();
    _seen.dispose();
    super.dispose();
  }

  /// The review is done: what was there goes, the clean conversation comes, and
  /// the line that was being read stays where it was.
  Future<void> _change() async {
    _changing = true;
    await _seen.animateTo(0, duration: _out);
    if (!mounted) return;
    final reading = _firstLine();
    setState(() {
      _talk = _part.data;
      _allLines = reading != null;
    });
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    if (reading case (:final seq, :final top)) _putBack(seq, top);
    _changing = false;
    unawaited(_seen.forward());
  }

  /// The first line under the bar, and how far down it is; null: the top of the
  /// page still shows.
  ({int seq, double top})? _firstLine() {
    if (widget.layer.collapse(widget.stage.portrait.slot.height) < 1) {
      return null;
    }
    for (final turn in _talk?.turns ?? const <TranscriptTurn>[]) {
      final top = _topOf(turn.seq);
      if (top != null && top >= 0) return (seq: turn.seq, top: top);
    }
    return null;
  }

  double? _topOf(int seq) {
    final line = _lines[seq]?.currentContext?.findRenderObject();
    final page = context.findRenderObject();
    if (line is! RenderBox || page is! RenderBox || !line.attached) return null;
    return line.localToGlobal(Offset.zero, ancestor: page).dy;
  }

  void _putBack(int seq, double top) {
    // (Lines may have become one: the last that isn't after it.)
    final now = _talk?.turns.lastWhere(
      (turn) => turn.seq <= seq,
      orElse: () => _talk!.turns.first,
    );
    final scroll = widget.layer.scroll;
    if (now case final now? when scroll.hasClients) {
      if (_topOf(now.seq) case final at?) {
        scroll.jumpTo(
          (scroll.offset + at - top).clamp(0, scroll.position.maxScrollExtent),
        );
      }
    }
    setState(() => _allLines = false);
  }

  /// To the line [seq], a third down the screen; there the others step back for
  /// a moment.
  Future<void> _goTo(int seq) async {
    _reachedFor?.cancel();
    setState(() {
      _allLines = true;
      _reached = seq;
    });
    _reachedFor = Timer(_travels + _steppedBack, () {
      if (mounted) setState(() => _reached = null);
    });
    await WidgetsBinding.instance.endOfFrame;
    final line = _lines[seq]?.currentContext;
    if (!mounted || line == null || !line.mounted) return;
    await Scrollable.ensureVisible(
      line,
      alignment: 0.3,
      duration: context.motion(_travels),
      curve: AppMotion.curve,
    );
    if (mounted) setState(() => _allLines = false);
  }

  @override
  Widget build(BuildContext context) {
    final help = widget.help, talk = _talk;
    final head = talk ?? widget.store.headOf(_id);
    final tutor = Tutors.whoTaught(head?.tutor);
    final title = head == null && widget.layer.known != null
        ? (de: widget.layer.known!, en: '')
        : titleOf(head, tutor);
    return BookPage(
      layer: widget.layer,
      stage: widget.stage,
      title: title.de,
      titleEn: help && title.en.isNotEmpty ? title.en : null,
      line: head == null
          ? null
          : BookLine(
              NotebookLines.talk(
                head,
                head.titleDe == null ? null : tutor.name,
                now: widget.now,
              ),
              help: help,
            ),
      fresh: _seen,
      ahead: _allLines ? 100000 : null,
      slivers: [
        if (talk != null)
          SliverFadeTransition(
            opacity: _seen,
            sliver: SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: BookPage.side),
              sliver: SliverMainAxisGroup(
                slivers: [
                  SliverToBoxAdapter(child: _first(context, talk, tutor)),
                  _said(talk, tutor),
                ],
              ),
            ),
          )
        else
          SliverToBoxAdapter(
            child: _part.state((_) => false) == PartState.failed
                ? NotebookErrorLine(
                    onRetry: () =>
                        widget.store.openConversation(_id, reload: true),
                    help: help,
                  )
                : const Padding(
                    padding: EdgeInsets.symmetric(horizontal: BookPage.side),
                    child: NotebookPlaceholders(inList: true),
                  ),
          ),
      ],
    );
  }

  /// What comes before the lines: what it was about, and what it brought.
  Widget _first(BuildContext context, ConversationDetail talk, Tutor tutor) {
    final help = widget.help;
    final there = {for (final turn in talk.turns) turn.seq};
    final words = _allWords || talk.words.length <= TalkPage.wordsAtFirst
        ? talk.words
        : talk.words.sublist(0, TalkPage.wordsAtFirst - 1);
    // Without the lines there is no place to go to: then all of them are here.
    final better = there.isEmpty ? talk.marks : talk.toRemember();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (talk.status == ReviewStatus.reviewing)
          BookLine((
            de: tutor.stillLooking,
            en: tutor.stillLookingEn,
          ), help: help)
        else if (talk.recapDe case final recap?) ...[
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
        if (words.isNotEmpty) ...[
          BookHeading(TalkPage.words, help: help),
          BookSurface(
            children: [
              for (final word in words)
                MergeSemantics(
                  child: BookRow(
                    onTap: there.contains(word.turnSeq)
                        ? () => _goTo(word.turnSeq!)
                        : null,
                    child: WordLine(
                      lemma: word.lemma,
                      article: word.article,
                      gloss: word.gloss,
                    ),
                  ),
                ),
              if (words.length < talk.words.length)
                BookRow(
                  onTap: () => setState(() => _allWords = true),
                  child: BookLine((
                    de: 'noch ${talk.words.length - words.length}',
                    en: '${talk.words.length - words.length} more',
                  ), help: help),
                ),
            ],
          ),
        ],
        if (better.isNotEmpty) ...[
          BookHeading(TalkPage.better, help: help),
          BookSurface(
            children: [
              for (final mark in better)
                _Better(
                  mark: mark,
                  tutor: tutor,
                  help: help,
                  onTap: there.contains(mark.turnSeq)
                      ? () => _goTo(mark.turnSeq)
                      : null,
                ),
            ],
          ),
        ],
        if (talk.turns.isEmpty) ...[
          const SizedBox(height: Space.md),
          BookLine(TalkPage.forgotten, help: help),
        ],
        const SizedBox(height: Space.lg),
      ],
    );
  }

  Widget _said(ConversationDetail talk, Tutor tutor) {
    final marks = <int, List<CorrectionMark>>{};
    for (final mark in talk.marks) {
      (marks[mark.turnSeq] ??= []).add(mark);
    }
    return SliverList.builder(
      itemCount: talk.turns.length,
      itemBuilder: (context, i) {
        final turn = talk.turns[i];
        final learner = turn.speaker == Speaker.learner;
        return Semantics(
          key: _lines[turn.seq] ??= GlobalKey(debugLabel: 'line ${turn.seq}'),
          container: true,
          explicitChildNodes: true,
          attributedLabel: german(learner ? widget.name ?? 'Ich' : tutor.name),
          child: AnimatedOpacity(
            opacity: _reached == null || _reached == turn.seq ? 1 : _back,
            duration: AppMotion.enter,
            curve: AppMotion.curve,
            child: learner
                ? LearnerBubble(
                    text: turn.text,
                    tutor: tutor,
                    marks: marks[turn.seq] ?? const [],
                    help: widget.help,
                    room: (OrbSize.minTapTarget - 22) / 2,
                  )
                : TutorBubble(text: turn.text, tutor: tutor, help: widget.help),
          ),
        );
      },
    );
  }
}

/// A correction: as it was said, and how it is right. A tap goes to its place
/// ([onTap]), or, without one, says what it is about.
class _Better extends StatefulWidget {
  const _Better({
    required this.mark,
    required this.tutor,
    required this.help,
    this.onTap,
  });

  final CorrectionMark mark;
  final Tutor tutor;
  final bool help;
  final VoidCallback? onTap;

  @override
  State<_Better> createState() => _BetterState();
}

class _BetterState extends State<_Better> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final mark = widget.mark;
    return BookRow(
      onTap: widget.onTap ?? () => setState(() => _open = !_open),
      opens: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SaidAndRight(said: mark.said, correct: mark.correct),
          if (_open) ...[
            const SizedBox(height: Space.sm),
            MarkCard(
              mark: mark,
              tutor: widget.tutor,
              help: widget.help,
              why: true,
            ),
          ],
        ],
      ),
    );
  }
}
