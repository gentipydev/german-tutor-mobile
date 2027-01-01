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
                  _Row(
                    paper.text,
                    help: widget.help,
                    ready: papers.ready.contains(paper.text.de),
                    onTap: () => _change(papers.tick(paper.text.de)),
                  ),
                for (final (at, paper) in papers.own.indexed)
                  _Row(
                    (de: paper.text, en: paper.text),
                    help: false,
                    ready: paper.ready,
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

/// A paper with its tick; one of their own can be taken away ([onRemove]).
class _Row extends StatelessWidget {
  const _Row(
    this.text, {
    required this.help,
    required this.ready,
    required this.onTap,
    this.onRemove,
  });

  final Both text;
  final bool help, ready;
  final VoidCallback onTap;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: MergeSemantics(
          child: Semantics(
            checked: ready,
            child: InkWell(
              onTap: onTap,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: Space.md,
                    vertical: Space.sm,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        ready
                            ? Icons.check_circle_rounded
                            : Icons.circle_outlined,
                        size: 22,
                        color: ready
                            ? context.tutorColors.success
                            : context.colors.outline,
                      ),
                      const SizedBox(width: Space.md),
                      Expanded(child: BothLines(text, help: help)),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
      if (onRemove != null)
        IconButton(
          tooltip: AppointmentWords.remove(text.de),
          onPressed: onRemove,
          icon: Icon(
            Icons.close_rounded,
            size: 18,
            color: context.colors.onSurfaceVariant,
          ),
        ),
    ],
  );
}
