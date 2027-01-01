import 'dart:async';

import 'package:flutter/material.dart';

import '../course/unit_sound.dart';
import '../live/screen_awake.dart';
import '../theme/app_tokens.dart';
import '../theme/theme_context.dart';
import '../widgets/notebook/notebook_parts.dart';
import 'appointment.dart';
import 'appointment_parts.dart';
import 'appointment_sound.dart';
import 'appointments_words.dart';
import 'papers.dart';

/// The card for the day: what helps there, or during the call, on one page to hold
/// in the hand. All of it is on the phone, so it is there without a connection, and
/// the screen stays on while it is open.
class DayCard extends StatefulWidget {
  const DayCard({
    super.key,
    required this.appointment,
    required this.reason,
    required this.day,
    required this.papers,
    required this.help,
    required this.onPapers,
  });

  final Appointment appointment;

  /// What there is for its reason; null: the phone doesn't have it.
  final OfficeReason? reason;
  final DayWords day;
  final Papers papers;
  final bool help;
  final ValueChanged<Papers> onPapers;

  @override
  State<DayCard> createState() => _DayCardState();
}

class _DayCardState extends State<DayCard> {
  @override
  void initState() {
    super.initState();
    ScreenAwake.hold(this);
  }

  @override
  void dispose() {
    ScreenAwake.release(this);
    unawaited(UnitSound.current.stop());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.appointment, day = widget.day, help = widget.help;
    final numbers = widget.reason?.numbers ?? const [];
    final asks = a.letter ? day.notUnderstoodPhone : day.notUnderstood;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _toShow(context, [if (a.letter) ?day.phoneHello, day.show]),
        if (a.letter) ...[
          const SizedBox(height: Space.sm),
          BothLines(AppointmentWords.loudspeaker, help: help, quiet: true),
        ],
        const SizedBox(height: Space.md),
        ..._sentences(AppointmentWords.sentences, a.said),
        TakesAlong(
          reason: widget.reason,
          letter: a.letter,
          papers: widget.papers,
          help: help,
          onChanged: widget.onPapers,
          onCard: true,
        ),
        if (asks.isNotEmpty) ...[
          const SizedBox(height: Space.md),
          ..._sentences(AppointmentWords.notUnderstood, asks),
        ],
        if (numbers.isNotEmpty) ...[
          const SizedBox(height: Space.md),
          _heading(AppointmentWords.numbers),
          for (final number in numbers) _number(context, number),
          BothLines(
            whereFrom([for (final n in numbers) n.what]),
            help: false,
            quiet: true,
          ),
        ],
      ],
    );
  }

  Widget _heading(Both text) =>
      SectionHeading(text.de, help: widget.help ? text.en : null);

  List<Widget> _sentences(Both title, List<Said> all) => [
    _heading(title),
    for (final said in all) SentenceCard(said, help: widget.help),
  ];

  /// Very large: to hold out to somebody, or to read off on the phone.
  Widget _toShow(BuildContext context, List<Said> lines) => NotebookCard(
    onTap: lines.map(SayIt.onTap).nonNulls.firstOrNull,
    padding: const EdgeInsets.all(Space.md),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (at, said) in lines.indexed)
          Padding(
            padding: EdgeInsets.only(top: at == 0 ? 0 : Space.sm),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                MediaQuery.withClampedTextScaling(
                  maxScaleFactor: 1.3,
                  child: GermanText(
                    said.text.de,
                    style: context.text.displaySmall?.copyWith(
                      color: context.colors.onSurface,
                    ),
                  ),
                ),
                Row(
                  children: [
                    Expanded(
                      child: widget.help
                          ? HelpLine(said.text.en)
                          : const SizedBox.shrink(),
                    ),
                    SayIt(said),
                  ],
                ),
              ],
            ),
          ),
      ],
    ),
  );

  Widget _number(BuildContext context, OfficeNumber number) => Padding(
    padding: const EdgeInsets.only(bottom: Space.sm),
    child: NotebookCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GermanText(
            number.number,
            style: context.text.titleLarge?.copyWith(
              color: context.colors.onSurface,
            ),
          ),
          BothLines(number.what.text, help: widget.help),
        ],
      ),
    ),
  );
}
