import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import '../course/allowance.dart';
import '../course/minutes_reminder.dart';
import '../live/call_request.dart';
import '../places/place.dart';
import '../theme/app_tokens.dart';
import '../theme/theme_context.dart';
import '../widgets/answer_chip.dart';
import '../widgets/continue_button.dart';
import '../widgets/course/course_page.dart';
import '../widgets/notebook/notebook_parts.dart';
import '../widgets/one_after_other.dart';
import '../widgets/spoken_language.dart';
import 'appointment.dart';
import 'appointment_desk.dart';
import 'appointments_words.dart';
import 'practised.dart';

/// "Termin üben": the learner's own appointment. First its day, then where,
/// then in a few words what it is about; then three sentences for it, the
/// checked facts, and the rehearsal with the tutor. Once it is over, the page
/// leads into the conversation in which the tutor asks how it was.
///
/// Or a letter from an office: which kind, on which day they want to phone, and
/// what it is about. The rehearsal is that phone call, and the rest is the same.
class AppointmentsPage extends StatefulWidget {
  const AppointmentsPage({
    super.key,
    required this.host,
    required this.close,
    required this.alerts,
    this.item,
  });

  final PlaceHost host;
  final VoidCallback close;

  /// The notification that asks how it was.
  final AppointmentAlerts alerts;

  /// The appointment, or the call about a letter, it opens at.
  final String? item;

  @override
  State<AppointmentsPage> createState() => _AppointmentsPageState();
}

enum _Step { when, where, matter, writing, appointment }

class _AppointmentsPageState extends State<AppointmentsPage> {
  late final _desk = AppointmentDesk(
    host: () => widget.host,
    alerts: widget.alerts,
  )..addListener(_changed);
  late _Step _step = _any ? _Step.appointment : _Step.when;

  /// The questions are about a letter: which kind, then the day of the call.
  bool _letter = false;

  /// The one that is shown, of an appointment and a call about a letter.
  late String? _shown = widget.item;

  /// The round they picked for it; null: the next one.
  int? _round;

  final _matter = TextEditingController();

  /// The one that is being changed; null: a new one.
  Appointment? _changing;
  DateTime? _day;
  TimeOfDay? _time;
  bool _timeOpen = false;
  OfficePlace? _place;
  Both? _note;
  bool _deleting = false, _calling = false;

  /// They asked for a new one: the page stays with its questions.
  bool _new = false;

  PlaceHost get _host => widget.host;
  bool get _help => _host.help;
  bool get _any => _desk.coming.isNotEmpty || _desk.over != null;

  @override
  void initState() {
    super.initState();
    unawaited(_desk.load());
  }

  @override
  void dispose() {
    _desk
      ..removeListener(_changed)
      ..dispose();
    _matter.dispose();
    super.dispose();
  }

  /// The backend's answer came. While nothing has been picked yet, an
  /// appointment it knows of (from another phone) opens.
  void _changed() {
    if (!mounted) return;
    setState(() {
      if (_step == _Step.when &&
          !_letter &&
          _day == null &&
          _changing == null &&
          !_new &&
          _any) {
        _step = _Step.appointment;
      } else if (_step == _Step.appointment && !_any) {
        _begin(null);
      }
    });
  }

  /// To the first question: for a new one, or to change [a]. A [letter]'s is
  /// which kind it is.
  void _begin(Appointment? a, {bool letter = false}) {
    _letter = a?.letter ?? letter;
    _new = a == null;
    final at = a?.at.toLocal();
    _changing = a;
    _day = at == null ? null : DateUtils.dateOnly(at);
    _timeOpen = a?.dayOnly ?? false;
    _time = at == null || _timeOpen ? null : TimeOfDay.fromDateTime(at);
    _place = a == null ? null : _desk.placeOf(a.place);
    _matter.text = a == null ? '' : _desk.matterOf(a.id);
    _note = null;
    _deleting = false;
    _step = _letter ? _Step.where : _Step.when;
  }

  void _go(_Step step) => setState(() {
    _step = step;
    _note = null;
  });

  bool _back() {
    switch (_step) {
      // (A letter's kind comes first, then the day.)
      case _Step.where when !_letter:
        _go(_Step.when);
      case _Step.when when _letter:
        _go(_Step.where);
      case _Step.matter:
        FocusManager.instance.primaryFocus?.unfocus();
        _go(_letter ? _Step.when : _Step.where);
      case _Step.when || _Step.where when _any:
        _go(_Step.appointment);
      case _Step.where:
        setState(() => _begin(null));
      case _Step.writing:
        return true; // (some seconds, then it is there)
      case _Step.when || _Step.appointment:
        return false;
    }
    return true;
  }

  // ---- What the learner picks ---------------------------------------------------

  /// Flutter's calendar and clock, in German.
  static Widget _inGerman(BuildContext context, Widget? child) =>
      Localizations.override(
        context: context,
        locale: const Locale('de'),
        delegates: GlobalMaterialLocalizations.delegates,
        child: MediaQuery(
          data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
          child: child!,
        ),
      );

  Future<void> _pickDay() async {
    final today = DateUtils.dateOnly(_host.now);
    final last = DateTime(today.year, today.month, today.day + 365);
    final now = _day;
    final day = await showDatePicker(
      context: context,
      initialDate: now != null && !now.isBefore(today) && !now.isAfter(last)
          ? now
          : today,
      firstDate: today,
      lastDate: last,
      helpText:
          (_letter ? AppointmentWords.whenCall : AppointmentWords.when).de,
      builder: _inGerman,
    );
    if (day != null && mounted) _setDay(day);
  }

  void _setDay(DateTime day) => setState(() {
    _day = DateUtils.dateOnly(day);
    _note = null;
  });

  Future<void> _pickTime() async {
    final time = await showTimePicker(
      context: context,
      initialTime: _time ?? const TimeOfDay(hour: 9, minute: 0),
      helpText: AppointmentWords.time.de,
      builder: _inGerman,
    );
    if (time == null || !mounted) return;
    setState(() {
      _time = time;
      _timeOpen = false;
      _note = null;
    });
  }

  /// When it is; with the day alone known, noon of it.
  DateTime get _at {
    final day = _day!, time = _dayOnly ? null : _time;
    return DateTime(
      day.year,
      day.month,
      day.day,
      time?.hour ?? 12,
      time?.minute ?? 0,
    );
  }

  /// A call has a day and no time.
  bool get _dayOnly => _timeOpen || _letter;

  Future<void> _save() async {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _step = _Step.writing;
      _note = null;
    });
    final how = await _desk.save(
      id: _changing?.id,
      place: _place!,
      at: _at,
      dayOnly: _dayOnly,
      matter: _matter.text.trim(),
    );
    if (!mounted) return;
    setState(() {
      switch (how) {
        case Saved.yes || Saved.later:
          _step = _Step.appointment;
          _changing = _round = null;
          _shown = [
            for (final a in _desk.coming)
              if (a.letter == _letter) a.id,
          ].firstOrNull;
        case Saved.badDate:
          _step = _Step.when;
          _note = AppointmentWords.badDate;
        case Saved.no:
          _step = _Step.matter;
          _note = AppointmentWords.failed;
      }
    });
  }

  /// [round]: null with a backend that knows none.
  Future<void> _practise(Appointment a, int? round) async {
    if (_calling) return;
    setState(() => _calling = true);
    final played = await _desk.bring(a);
    if (!mounted) return;
    final name = _desk.placeOf(a.place)?.name ?? AppointmentWords.title;
    _host.call(
      CallRequest(
        play: 'appointments',
        item: a.id,
        round: round,
        title: AppointmentWords.call(name, letter: a.letter),
        phrases: played.phrases,
      ),
    );
  }

  Future<void> _delete(Appointment a) async {
    final gone = await _desk.delete(a);
    if (!mounted) return;
    setState(() {
      _deleting = false;
      _note = gone ? null : AppointmentWords.failed;
    });
  }

  // ---- The page -------------------------------------------------------------------

  @override
  Widget build(BuildContext context) => CoursePageFrame(
    onClose: widget.close,
    onBack: _back,
    fromCard: _host.fromCard,
    toEdge: true,
    closeLabel: AppointmentWords.close,
    child: OneAfterOther(
      child: SingleChildScrollView(
        key: ValueKey(_step),
        padding: EdgeInsets.fromLTRB(
          Space.lg,
          0,
          Space.lg,
          Space.xl + MediaQuery.paddingOf(context).bottom,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_note case final note?)
              Semantics(
                liveRegion: true,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: Space.md),
                  child: _Lines(note, help: _help, quiet: true),
                ),
              ),
            ...switch (_step) {
              _Step.when => _whenIsIt(context),
              _Step.where => _whereIsIt(context),
              _Step.matter => _whatIsIt(context),
              _Step.writing => _writes(context),
              _Step.appointment => _theirs(context),
            },
          ],
        ),
      ),
    ),
  );

  Widget _heading(BuildContext context, Both text) => Padding(
    padding: const EdgeInsets.only(bottom: Space.md),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: GermanText(
            text.de,
            style: context.text.titleLarge?.copyWith(
              color: context.colors.onSurface,
            ),
          ),
        ),
        if (_help && !text.same) HelpLine(text.en),
      ],
    ),
  );

  Widget _chip(Both text, {required bool selected, required VoidCallback on}) =>
      AnswerChip(
        text: text.de,
        hint: _help && !text.same ? text.en : null,
        selected: selected,
        exclusive: true,
        onPressed: on,
      );

  Widget _on(VoidCallback? onPressed, String text) => Padding(
    padding: const EdgeInsets.only(top: Space.lg),
    child: Align(
      alignment: AlignmentDirectional.centerEnd,
      child: AnimatedOpacity(
        opacity: onPressed == null ? 0 : 1,
        duration: context.motion(AppMotion.standard),
        child: IgnorePointer(
          ignoring: onPressed == null,
          child: ExcludeSemantics(
            excluding: onPressed == null,
            child: ContinueButton(text: text, onPressed: onPressed ?? () {}),
          ),
        ),
      ),
    ),
  );

  List<Widget> _whenIsIt(BuildContext context) {
    final letters = _mayBegin(letter: true);
    final today = DateUtils.dateOnly(_host.now);
    final tomorrow = DateTime(today.year, today.month, today.day + 1);
    final day = _day, time = _time;
    final other = day != null && day != today && day != tomorrow;
    return [
      _heading(
        context,
        _letter ? AppointmentWords.whenCall : AppointmentWords.when,
      ),
      Wrap(
        children: [
          // (In the evening nobody at an office answers.)
          if (!_letter || _host.now.hour < _officesClose)
            _chip(
              AppointmentWords.dayToday,
              selected: day == today,
              on: () => _setDay(today),
            ),
          _chip(
            AppointmentWords.dayTomorrow,
            selected: day == tomorrow,
            on: () => _setDay(tomorrow),
          ),
          _chip(
            other ? AppointmentWords.day(day) : AppointmentWords.dayOther,
            selected: other,
            on: () => unawaited(_pickDay()),
          ),
        ],
      ),
      if (_letter) ...[
        const SizedBox(height: Space.sm),
        _Lines(AppointmentWords.onlyTheDay, help: _help, quiet: true),
      ] else if (day != null) ...[
        const SizedBox(height: Space.lg),
        _heading(context, AppointmentWords.time),
        Wrap(
          children: [
            _chip(
              time == null
                  ? AppointmentWords.timePick
                  : AppointmentWords.clock(time.hour, time.minute),
              selected: time != null && !_timeOpen,
              on: () => unawaited(_pickTime()),
            ),
            _chip(
              AppointmentWords.timeOpen,
              selected: _timeOpen,
              on: () => setState(() {
                _timeOpen = true;
                _time = null;
              }),
            ),
          ],
        ),
      ],
      // A new one can be a letter as well: there while nothing is picked.
      if (!_letter && _changing == null && day == null && letters) ...[
        const SizedBox(height: Space.lg),
        Semantics(
          button: true,
          child: NotebookCard(
            onTap: () => setState(() => _begin(null, letter: true)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _Lines(AppointmentWords.gotLetter, help: _help, large: true),
                const SizedBox(height: Space.xs),
                _Lines(
                  AppointmentWords.gotLetterLine,
                  help: _help,
                  quiet: true,
                ),
              ],
            ),
          ),
        ),
      ],
      _on(
        day != null && (time != null || _dayOnly)
            ? () => _go(_letter ? _Step.matter : _Step.where)
            : null,
        AppointmentWords.next,
      ),
    ];
  }

  /// The hour from which nobody is phoned today.
  static const _officesClose = 17;

  List<Widget> _whereIsIt(BuildContext context) => [
    _heading(
      context,
      _letter ? AppointmentWords.whichLetter : AppointmentWords.where,
    ),
    if (_desk.places.isEmpty)
      _desk.failed
          ? Column(
              children: [
                _Lines(AppointmentWords.noPlaces, help: _help, quiet: true),
                TextButton(
                  onPressed: () => unawaited(_desk.load()),
                  child: const Text(AppointmentWords.again),
                ),
              ],
            )
          : const NotebookPlaceholders(inList: true),
    for (final place in _desk.places.where((p) => p.letter == _letter))
      Padding(
        padding: const EdgeInsets.only(bottom: Space.sm),
        child: Semantics(
          button: true,
          child: NotebookCard(
            onTap: () {
              unawaited(HapticFeedback.selectionClick());
              if (place.id != _place?.id && _changing == null) _matter.clear();
              _place = place;
              _go(_letter ? _Step.when : _Step.matter);
            },
            child: _Lines(place.name, help: _help, large: true),
          ),
        ),
      ),
  ];

  List<Widget> _whatIsIt(BuildContext context) {
    final color = context.colors.primary;
    OutlineInputBorder edge(double alpha) => OutlineInputBorder(
      borderRadius: const BorderRadius.all(Radii.md),
      borderSide: BorderSide(
        color: color.withValues(alpha: alpha),
        width: Hairline.state,
      ),
    );
    return [
      _heading(context, AppointmentWords.matter),
      Wrap(
        children: [
          for (final m in _place!.matters)
            _chip(
              m,
              selected: _matter.text == m.de,
              on: () => setState(() => _matter.text = m.de),
            ),
        ],
      ),
      const SizedBox(height: Space.md),
      Semantics(
        attributedLabel: german(AppointmentWords.matter.de),
        child: TextField(
          controller: _matter,
          minLines: 2,
          maxLines: 5,
          maxLength: 300,
          buildCounter: (
            _, {
            required currentLength,
            required isFocused,
            maxLength,
          }) => null,
          textCapitalization: TextCapitalization.sentences,
          // (A few words: the return key closes the keyboard, and until then
          // the page keeps what follows, up to "Weiter", in view above it.)
          keyboardType: TextInputType.text,
          scrollPadding: const EdgeInsets.fromLTRB(20, 20, 20, 220),
          onChanged: (_) => setState(() {}),
          style: context.text.bodyLarge?.copyWith(
            color: context.colors.onSurface,
          ),
          decoration: InputDecoration(
            filled: true,
            fillColor: color.withValues(alpha: 0.06),
            hintText: _help
                ? AppointmentWords.matterHint.en
                : AppointmentWords.matterHint.de,
            hintMaxLines: 2,
            hintStyle: context.text.bodyMedium?.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
            border: edge(0.3),
            enabledBorder: edge(0.3),
            focusedBorder: edge(1),
          ),
        ),
      ),
      const SizedBox(height: Space.sm),
      _Lines(AppointmentWords.matterPrivate, help: _help, quiet: true),
      _on(() => unawaited(_save()), AppointmentWords.next),
    ];
  }

  List<Widget> _writes(BuildContext context) => [
    const SizedBox(height: Space.xl),
    Semantics(
      liveRegion: true,
      child: _Lines(AppointmentWords.writing, help: _help, quiet: true),
    ),
    const SizedBox(height: Space.md),
    const NotebookPlaceholders(rows: 3, inList: true),
  ];

  List<Widget> _theirs(BuildContext context) {
    final over = _desk.over, coming = _desk.coming;
    final shown =
        coming.where((a) => a.id == _shown).firstOrNull ?? coming.firstOrNull;
    return [
      if (over != null) ...[
        _heading(
          context,
          over.letter
              ? AppointmentWords.howWasTheCall
              : AppointmentWords.howWasIt,
        ),
        _Lines(AppointmentWords.tellHim(_host.tutor.name), help: _help),
        _on(() => _host.call(const CallRequest()), AppointmentWords.tell),
        const SizedBox(height: Space.xl),
      ],
      if (shown != null) ..._toCome(context, shown),
      for (final a in coming)
        if (a != shown)
          Padding(
            padding: const EdgeInsets.only(top: Space.sm),
            child: Semantics(
              button: true,
              child: NotebookCard(
                onTap: () => setState(() {
                  _shown = a.id;
                  _round = null;
                  _deleting = false;
                  _note = null;
                }),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _Lines(_titleOf(a), help: _help, large: true),
                    _Lines(_dayOf(a), help: _help, quiet: true),
                  ],
                ),
              ),
            ),
          ),
      Wrap(
        children: [
          if (_mayBegin(letter: false))
            _quiet(
              AppointmentWords.another,
              () => setState(() => _begin(null)),
            ),
          if (_mayBegin(letter: true))
            _quiet(
              AppointmentWords.gotLetter,
              () => setState(() => _begin(null, letter: true)),
            ),
        ],
      ),
    ];
  }

  /// None of its sort is to come, and (for a letter) this backend knows them.
  bool _mayBegin({required bool letter}) =>
      !_desk.coming.any((a) => a.letter == letter) &&
      (!letter || _desk.places.any((p) => p.letter));

  Both _dayOf(Appointment a) =>
      AppointmentWords.at(a.at, _host.now, dayOnly: a.dayOnly);

  Both _titleOf(Appointment a) {
    final name = _desk.placeOf(a.place)?.name;
    if (name == null) return AppointmentWords.title;
    return a.letter ? AppointmentWords.about(name) : name;
  }

  List<Widget> _toCome(BuildContext context, Appointment a) {
    final place = _desk.placeOf(a.place);
    final done = _desk.practised(a);
    final facts = place?.factsOf(a.reason) ?? const [];
    return [
      if (place != null) _heading(context, _titleOf(a)),
      _Lines(_dayOf(a), help: _help, large: true),
      const SizedBox(height: Space.lg),
      SectionHeading(
        AppointmentWords.sentences.de,
        help: _help ? AppointmentWords.sentences.en : null,
      ),
      for (final (at, phrase) in a.phrases.indexed)
        _Sentence(phrase, help: _help, worked: done.sentences.contains(at)),
      if (a.waiting && !a.personal && _desk.matterOf(a.id).isNotEmpty)
        _Lines(AppointmentWords.waiting, help: _help, quiet: true),
      if ((place?.private ?? false) || a.personal && !a.kept && !a.waiting)
        _Lines(
          a.letter
              ? AppointmentWords.noLetter(_host.tutor.name)
              : AppointmentWords.noReason(_host.tutor.name),
          help: _help,
          quiet: true,
        ),
      const SizedBox(height: Space.md),
      ..._rehearsal(context, a, done),
      if (facts.isNotEmpty) ...[
        const SizedBox(height: Space.lg),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.end,
          spacing: Space.md,
          children: [
            SectionHeading(
              AppointmentWords.goodToKnow.de,
              help: _help ? AppointmentWords.goodToKnow.en : null,
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: Space.xs),
              child: _Lines(
                AppointmentWords.inGermany,
                help: _help,
                quiet: true,
              ),
            ),
          ],
        ),
        for (final fact in facts)
          Padding(
            padding: const EdgeInsets.only(bottom: Space.sm),
            child: NotebookCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _Lines(fact.text, help: _help),
                  const SizedBox(height: Space.xs),
                  _Lines(
                    AppointmentWords.checked(fact.read, fact.source),
                    help: false,
                    quiet: true,
                  ),
                ],
              ),
            ),
          ),
        _Lines(AppointmentWords.noAdvice, help: _help, quiet: true),
      ],
      const SizedBox(height: Space.lg),
      if (_deleting) ...[
        _Lines(
          a.letter
              ? AppointmentWords.deleteCallAsk
              : AppointmentWords.deleteAsk,
          help: _help,
        ),
        Wrap(
          children: [
            _quiet(
              AppointmentWords.keep,
              () => setState(() => _deleting = false),
            ),
            _quiet(AppointmentWords.delete, () => unawaited(_delete(a))),
          ],
        ),
      ] else
        Wrap(
          children: [
            _quiet(AppointmentWords.change, () => setState(() => _begin(a))),
            _quiet(
              AppointmentWords.delete,
              () => setState(() => _deleting = true),
            ),
          ],
        ),
    ];
  }

  /// The rehearsal with the tutor: which round, the way into it, and the minutes
  /// it takes. ([a] with what has worked of it so far, [done].)
  List<Widget> _rehearsal(BuildContext context, Appointment a, Practised done) {
    final minutes = _host.allowance;
    final usedUp = minutes != null && minutes.usedUpAt(_host.now);
    final rounds = [for (var n = 1; n <= _desk.rounds; n++) n];
    final next = rounds.where((n) => !done.rounds.contains(n)).firstOrNull;
    final chosen = _round ?? next ?? rounds.lastOrNull;
    final name = AppointmentWords.withTutor(_host.tutor.name);
    return [
      SectionHeading(name.de, help: _help ? name.en : null),
      if (rounds.isNotEmpty) ...[
        Wrap(
          children: [
            for (final n in rounds)
              AnswerChip(
                lead: '$n',
                text: AppointmentWords.rounds[n - 1].de,
                hint: _help ? AppointmentWords.rounds[n - 1].en : null,
                ticked: done.rounds.contains(n) ? AppointmentWords.done : null,
                selected: n == chosen,
                exclusive: true,
                onPressed: () => setState(() => _round = n),
              ),
          ],
        ),
        const SizedBox(height: Space.sm),
        _Lines(AppointmentWords.madeUp, help: _help, quiet: true),
      ],
      _calling || !usedUp
          ? _on(
              _calling ? null : () => unawaited(_practise(a, chosen)),
              AppointmentWords.practise,
            )
          : const Padding(
              padding: EdgeInsets.only(top: Space.lg),
              child: Align(
                alignment: AlignmentDirectional.centerEnd,
                child: ContinueButton(
                  text: AppointmentWords.practise,
                  onPressed: null,
                ),
              ),
            ),
      const SizedBox(height: Space.sm),
      _Lines(_minutesLine(minutes), help: _help, quiet: true),
    ];
  }

  /// A whole round, at the most (the learner's level may give it less).
  static const _wholeRound = 4 * 60;

  /// What a round takes, and what is left of their minutes where these are
  /// counted.
  Both _minutesLine(LiveAllowance? minutes) {
    if (minutes == null || !minutes.limited) return AppointmentWords.roundTakes;
    final now = _host.now;
    if (minutes.usedUpAt(now)) return AppointmentWords.usedUp(minutes.period);
    return AppointmentWords.left(
      minutes.period,
      minutes.minutesLeftAt(now),
      short:
          minutes.leftAt(now) < math.min(_wholeRound, minutes.missionSeconds),
    );
  }

  Widget _quiet(Both text, VoidCallback onPressed) => TextButton(
    onPressed: onPressed,
    child: _Lines(text, help: _help, inherit: true),
  );
}

/// German, with its English under it for A0–A1.
class _Lines extends StatelessWidget {
  const _Lines(
    this.text, {
    required this.help,
    this.quiet = false,
    this.large = false,
    this.inherit = false,
  });

  final Both text;

  /// [quiet]: small and in the second ink; [large]: a card's title; [inherit]:
  /// a button's own style.
  final bool help, quiet, large, inherit;

  @override
  Widget build(BuildContext context) {
    final style = quiet
        ? context.text.bodySmall
        : large
        ? context.text.titleMedium
        : context.text.bodyMedium;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        GermanText(
          text.de,
          style: inherit
              ? null
              : style?.copyWith(
                  color: quiet
                      ? context.colors.onSurfaceVariant
                      : context.colors.onSurface,
                ),
        ),
        if (help && !text.same) HelpLine(text.en),
      ],
    );
  }
}

/// One of the three sentences, to read (the phone's voice said it until
/// 2026-12-28). A small tick stays on it once it has [worked] in a rehearsal.
class _Sentence extends StatelessWidget {
  const _Sentence(this.phrase, {required this.help, required this.worked});

  final Both phrase;
  final bool help, worked;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: Space.sm),
    child: NotebookCard(
      child: Row(
        children: [
          Expanded(child: _Lines(phrase, help: help, large: true)),
          if (worked)
            Padding(
              padding: const EdgeInsets.only(left: Space.sm),
              child: Semantics(
                attributedLabel: german(AppointmentWords.worked),
                child: Icon(
                  Icons.check_rounded,
                  size: 18,
                  color: context.tutorColors.success,
                ),
              ),
            ),
        ],
      ),
    ),
  );
}
