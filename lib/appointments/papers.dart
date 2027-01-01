import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_tokens.dart';
import '../theme/theme_context.dart';
import '../widgets/notebook/notebook_parts.dart';
import '../widgets/spoken_language.dart';
import 'appointment.dart';
import 'appointment_parts.dart';
import 'appointments_words.dart';

/// What the learner takes along to an appointment, or has ready for a call: which
/// of the checked papers lie ready, and what they added themselves. It is on this
/// phone alone, and goes with the appointment.
@immutable
class Papers {
  const Papers({this.ready = const {}, this.own = const []});

  /// As the phone keeps it; what it can't read is left out.
  factory Papers.fromJson(Object? json) {
    List<T> list<T>(String key) => switch (json is Map ? json[key] : null) {
      final List<Object?> all => [...all.whereType<T>()],
      _ => const [],
    };
    return Papers(
      ready: {...list<String>('ready')},
      own: [
        for (final paper in list<Map<Object?, Object?>>('own'))
          if (paper['text'] case final String text)
            (text: text, ready: paper['ready'] == true),
      ],
    );
  }

  /// The checked ones that lie ready, by their German text: a paper that is worded
  /// anew is to be looked at again.
  final Set<String> ready;
  final List<({String text, bool ready})> own;

  /// The other way round than it is now.
  Papers tick(String paper) => Papers(
    ready: ready.contains(paper)
        ? ({...ready}..remove(paper))
        : {...ready, paper},
    own: own,
  );

  Papers tickOwn(int at) => Papers(
    ready: ready,
    own: [
      for (final (i, paper) in own.indexed)
        i == at ? (text: paper.text, ready: !paper.ready) : paper,
    ],
  );

  Papers add(String text) =>
      Papers(ready: ready, own: [...own, (text: text, ready: false)]);

  Papers without(int at) => Papers(
    ready: ready,
    own: [
      for (final (i, paper) in own.indexed)
        if (i != at) paper,
    ],
  );

  Map<String, dynamic> toJson() => {
    'ready': [...ready],
    'own': [
      for (final paper in own) {'text': paper.text, 'ready': paper.ready},
    ],
  };
}

/// "Das nehme ich mit", before a call "Das lege ich bereit": the list, and that the
/// letter they have counts for more. On the card for the day ([onCard]) without what
/// is to be read and done before; and nothing where there is nothing to tick off.
class TakesAlong extends StatelessWidget {
  const TakesAlong({
    super.key,
    required this.reason,
    required this.letter,
    required this.papers,
    required this.help,
    required this.onChanged,
    this.onCard = false,
  });

  final OfficeReason? reason;
  final bool letter, help, onCard;
  final Papers papers;
  final ValueChanged<Papers> onChanged;

  @override
  Widget build(BuildContext context) {
    final listed = reason?.papers ?? const [];
    final ask = onCard ? null : reason?.askFirst;
    if (onCard && listed.isEmpty && papers.own.isEmpty) {
      return const SizedBox.shrink();
    }
    final title = letter
        ? AppointmentWords.papersCall
        : AppointmentWords.papers;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: Space.md),
        SectionHeading(title.de, help: help ? title.en : null),
        PapersList(
          listed: listed,
          papers: papers,
          help: help,
          onChanged: onChanged,
          mayAdd: !onCard,
        ),
        if (onCard) const SizedBox(height: Space.sm),
        for (final line in [
          if (listed.isNotEmpty || ask != null) AppointmentWords.letterCounts,
          ?ask?.text,
        ])
          Padding(
            padding: const EdgeInsets.only(bottom: Space.xs),
            child: BothLines(line, help: help, quiet: true),
          ),
        if (listed.isNotEmpty && !onCard)
          BothLines(whereFrom(listed), help: false, quiet: true),
      ],
    );
  }
}

/// The checked papers and the learner's own entries, to tick off; with [mayAdd] they
/// can add more, and take their own away again.
class PapersList extends StatefulWidget {
  const PapersList({
    super.key,
    required this.listed,
    required this.papers,
    required this.help,
    required this.onChanged,
    this.mayAdd = true,
  });

  final List<CheckedFact> listed;
  final Papers papers;
  final bool help, mayAdd;
  final ValueChanged<Papers> onChanged;

  @override
  State<PapersList> createState() => _PapersListState();
}

class _PapersListState extends State<PapersList> {
  final _text = TextEditingController();
  bool _adding = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _change(Papers papers) {
    HapticFeedback.selectionClick();
    widget.onChanged(papers);
  }

  void _add() {
    final text = _text.text.trim();
    FocusManager.instance.primaryFocus?.unfocus();
    _text.clear();
    setState(() => _adding = false);
    if (text.isNotEmpty) _change(widget.papers.add(text));
  }

  @override
  Widget build(BuildContext context) {
    final papers = widget.papers;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.listed.isNotEmpty || papers.own.isNotEmpty)
          NotebookCard(
            padding: const EdgeInsets.symmetric(vertical: Space.xs),
            child: Column(
              children: [
                for (final paper in widget.listed)
                  TickRow(
                    paper.text,
                    help: widget.help,
                    ticked: papers.ready.contains(paper.text.de),
                    onTap: () => _change(papers.tick(paper.text.de)),
                  ),
                for (final (at, paper) in papers.own.indexed)
                  TickRow(
                    (de: paper.text, en: paper.text),
                    help: false,
                    ticked: paper.ready,
                    onTap: () => _change(papers.tickOwn(at)),
                    onRemove: widget.mayAdd
                        ? () => _change(papers.without(at))
                        : null,
                  ),
              ],
            ),
          ),
        if (_adding) ...[
          const SizedBox(height: Space.sm),
          Semantics(
            attributedLabel: german(AppointmentWords.addPaper.de),
            child: TextField(
              controller: _text,
              autofocus: true,
              maxLength: 80,
              buildCounter: noCounter,
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.done,
              scrollPadding: const EdgeInsets.fromLTRB(20, 20, 20, 160),
              onSubmitted: (_) => _add(),
              style: context.text.bodyLarge?.copyWith(
                color: context.colors.onSurface,
              ),
              decoration: fieldLook(
                context,
                hint: widget.help
                    ? AppointmentWords.addHint.en
                    : AppointmentWords.addHint.de,
              ),
            ),
          ),
          const SizedBox(height: Space.xs),
          BothLines(AppointmentWords.onlyHere, help: widget.help, quiet: true),
        ],
        if (widget.mayAdd)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: _adding
                ? QuietButton(
                    AppointmentWords.addNow,
                    help: widget.help,
                    onPressed: _add,
                  )
                : QuietButton(
                    AppointmentWords.addPaper,
                    help: widget.help,
                    icon: Icons.add_rounded,
                    onPressed: () => setState(() => _adding = true),
                  ),
          ),
      ],
    );
  }
}
