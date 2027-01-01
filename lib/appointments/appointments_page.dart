import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import '../course/allowance.dart';
import '../course/minutes_reminder.dart';
import '../live/call_request.dart';
import '../places/place.dart';
import '../screens/probe_screen.dart';
import '../theme/app_tokens.dart';
import '../theme/theme_context.dart';
import '../widgets/answer_chip.dart';
import '../widgets/continue_button.dart';
import '../widgets/course/course_page.dart';
import '../widgets/notebook/notebook_parts.dart';
import '../widgets/one_after_other.dart';
import '../widgets/progress_dot.dart';
import '../widgets/spoken_language.dart';
import 'appointment.dart';
import 'appointment_desk.dart';
import 'appointment_parts.dart';
import 'appointments_words.dart';
import 'day_card.dart';
import 'papers.dart';
import 'practised.dart';
import 'say_aloud.dart';

/// "Termin üben": the learner's own appointment. First its day, then where,
/// then in a few words what it is about; then three sentences for it, what they
/// will be asked, the checked facts, the rehearsal with the tutor, and the card for
/// the day. Once it is over, the page leads into the conversation in which the tutor
/// asks how it was.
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

  /// The appointment, or the call about a letter, it opens at; or its card for the
  /// day ([cardOf]).
  final String? item;

  static String cardOf(String id) => '$id$_card';
  static const _card = '/card';

  @override
  State<AppointmentsPage> createState() => _AppointmentsPageState();
}

enum _Step {
  when,
  where,
  matter,
  writing,
  appointment,

  /// Practising aloud, without the tutor ([SayAloud]); and after the last one.
  aloud,
  aloudDone,

  /// Its card for the day ([DayCard]).
  card,
}

class _AppointmentsPageState extends State<AppointmentsPage> {
  late final _desk = AppointmentDesk(
    host: () => widget.host,
    alerts: widget.alerts,
  )..addListener(_changed);
  late _Step _step = switch (widget.item) {
    _ when !_any => _Step.when,
    final item? when item.endsWith(AppointmentsPage._card) && _inHand != null =>
      _Step.card,
    _ => _Step.appointment,
  };

  /// The questions are about a letter: which kind, then the day of the call.
  bool _letter = false;

  /// The one that is shown, of an appointment and a call about a letter.
  late String? _shown = widget.item?.replaceFirst(AppointmentsPage._card, '');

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

  /// What is practised aloud, and where they are in it.
  List<Aloud> _aloud = const [];
  int _aloudAt = 0;

  /// Back from the phone's settings, the app may notify now.
  late final AppLifecycleListener _returns;

  PlaceHost get _host => widget.host;
  bool get _help => _host.help;
  bool get _any => _desk.coming.isNotEmpty || _desk.over != null;

  @override
  void initState() {
    super.initState();
    unawaited(_desk.load());
    _returns = AppLifecycleListener(
      onResume: () => unawaited(_desk.setAlerts()),
    );
  }

  @override
  void dispose() {
    _returns.dispose();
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
      // (A card that is open stays, whatever the clock says.)
      if (_step == _Step.card) {
        if (_inHand != null) return;
        _step = _Step.appointment;
      }
      if (_step == _Step.when &&
          !_letter &&
          _day == null &&
          _changing == null &&
          !_new &&
          _any) {
        _step = _Step.appointment;
      } else if (_step.index >= _Step.appointment.index && !_any) {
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
      case _Step.aloud || _Step.aloudDone || _Step.card:
        _go(_Step.appointment);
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

  void _sayAloud(List<Aloud> all) => setState(() {
    _aloud = all;
    _aloudAt = 0;
    _step = _Step.aloud;
    _note = null;
  });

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
    // (Practising and the card stand over the appointment: × leads back to it.)
    onCross: () => _step.index > _Step.appointment.index && _back(),
    fromCard: _host.fromCard,
    toEdge: true,
    closeLabel: AppointmentWords.close,
    middle: _step == _Step.aloud ? _dots() : null,
    child: OneAfterOther(
      child: _step == _Step.aloud
          ? SayAloud(
              key: ValueKey(_step),
              all: _aloud,
              help: _help,
              onAt: (at) => setState(() => _aloudAt = at),
              onDone: () => _go(_Step.aloudDone),
              recorder: _host.recorder,
              player: _host.player,
            )
          : SingleChildScrollView(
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
                        child: BothLines(note, help: _help, quiet: true),
                      ),
                    ),
                  ...switch (_step) {
                    _Step.when => _whenIsIt(context),
                    _Step.where => _whereIsIt(context),
                    _Step.matter => _whatIsIt(context),
                    _Step.writing => _writes(context),
                    _Step.appointment => _theirs(context),
                    _Step.aloudDone => _saidAloud(context),
                    _Step.card => _onTheDay(context),
                    _Step.aloud => const [],
                  },
                ],
              ),
            ),
    ),
  );

  Widget _dots() => Semantics(
    attributedLabel: german(
      AppointmentWords.nth(
        _aloudAt + 1,
        _aloud.length,
        question: _aloud[_aloudAt].asks,
      ),
    ),
    child: ProgressDots(
      marks: [
        for (var i = 0; i < _aloud.length; i++)
          i < _aloudAt
              ? StepMark.done
              : i == _aloudAt
              ? StepMark.current
              : StepMark.waiting,
      ],
    ),
  );

  /// [under] it: what the same office is called elsewhere.
  Widget _heading(
    BuildContext context,
    Both text, {
    List<String> under = const [],
  }) => Padding(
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
        if (under.isNotEmpty) _alsoCalled(context, under),
      ],
    ),
  );

  Widget _alsoCalled(BuildContext context, List<String> names) => GermanText(
    AppointmentWords.alsoCalled(names),
    style: context.text.bodySmall?.copyWith(
      color: context.colors.onSurfaceVariant,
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
        BothLines(AppointmentWords.onlyTheDay, help: _help, quiet: true),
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
                BothLines(AppointmentWords.gotLetter, help: _help, large: true),
                const SizedBox(height: Space.xs),
                BothLines(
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
                BothLines(AppointmentWords.noPlaces, help: _help, quiet: true),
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
            child: BothLines(place.name, help: _help, large: true),
          ),
        ),
      ),
  ];

  List<Widget> _whatIsIt(BuildContext context) {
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
          buildCounter: noCounter,
          textCapitalization: TextCapitalization.sentences,
          // (A few words: the return key closes the keyboard, and until then
          // the page keeps what follows, up to "Weiter", in view above it.)
          keyboardType: TextInputType.text,
          scrollPadding: const EdgeInsets.fromLTRB(20, 20, 20, 220),
          onChanged: (_) => setState(() {}),
          style: context.text.bodyLarge?.copyWith(
            color: context.colors.onSurface,
          ),
          decoration: fieldLook(
            context,
            hint: _help
                ? AppointmentWords.matterHint.en
                : AppointmentWords.matterHint.de,
          ),
        ),
      ),
      const SizedBox(height: Space.sm),
      BothLines(AppointmentWords.matterPrivate, help: _help, quiet: true),
      _on(() => unawaited(_save()), AppointmentWords.next),
    ];
  }

  List<Widget> _writes(BuildContext context) => [
    const SizedBox(height: Space.xl),
    Semantics(
      liveRegion: true,
      child: BothLines(AppointmentWords.writing, help: _help, quiet: true),
    ),
    const SizedBox(height: Space.md),
    const NotebookPlaceholders(rows: 3, inList: true),
  ];

  /// The one of those to come that the page shows.
  Appointment? get _theirOne {
    final coming = _desk.coming;
    return coming.where((a) => a.id == _shown).firstOrNull ??
        coming.firstOrNull;
  }

  /// The one whose card is open, for as long as it is: some wait there until the
  /// appointment should long be over.
  Appointment? get _inHand =>
      _desk.all.where((a) => a.id == _shown).firstOrNull;

  List<Widget> _onTheDay(BuildContext context) {
    final a = _inHand;
    if (a == null) return const [];
    final place = _desk.placeOf(a.place);
    return [
      _heading(context, _dayOf(a)),
      if (place != null) ...[
        BothLines(_titleOf(a), help: _help, large: true),
        if (place.otherNames.isNotEmpty) _alsoCalled(context, place.otherNames),
      ],
      const SizedBox(height: Space.md),
      DayCard(
        appointment: a,
        reason: place?.of(a.reason),
        day: _desk.day,
        papers: _desk.papersOf(a.id),
        help: _help,
        onPapers: (papers) => unawaited(_desk.keepPapers(a.id, papers)),
      ),
    ];
  }

  bool _isToday(Appointment a) =>
      DateUtils.isSameDay(a.at.toLocal(), _host.now);

  /// The way to the card for the day.
  Widget _toCard(Appointment a) => Padding(
    padding: const EdgeInsets.only(top: Space.md),
    child: Semantics(
      button: true,
      child: NotebookCard(
        onTap: () => setState(() {
          _shown = a.id;
          _step = _Step.card;
          _note = null;
        }),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            BothLines(
              AppointmentWords.card(letter: a.letter),
              help: _help,
              large: true,
            ),
            BothLines(AppointmentWords.cardLine, help: _help, quiet: true),
          ],
        ),
      ),
    ),
  );

  /// After the last one: the way to the rehearsal, and back to the appointment.
  List<Widget> _saidAloud(BuildContext context) => [
    _heading(context, (de: ProbeScreen.done, en: ProbeScreen.doneEn)),
    if (_theirOne case final a?) ..._rehearsal(context, a, _desk.practised(a)),
    const SizedBox(height: Space.md),
    Align(
      alignment: AlignmentDirectional.centerStart,
      child: _quiet(
        _theirOne?.letter ?? false
            ? AppointmentWords.backToCall
            : AppointmentWords.backToIt,
        () => _go(_Step.appointment),
      ),
    ),
  ];

  List<Widget> _theirs(BuildContext context) {
    final over = _desk.over, coming = _desk.coming, shown = _theirOne;
    return [
      if (over != null) ...[
        _heading(
          context,
          over.letter
              ? AppointmentWords.howWasTheCall
              : AppointmentWords.howWasIt,
        ),
        BothLines(AppointmentWords.tellHim(_host.tutor.name), help: _help),
        _on(() => _host.call(const CallRequest()), AppointmentWords.tell),
        // (Perhaps they still wait there.)
        if (_isToday(over)) _toCard(over),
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
                    BothLines(_titleOf(a), help: _help, large: true),
                    BothLines(_dayOf(a), help: _help, quiet: true),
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
      if (place != null)
        _heading(context, _titleOf(a), under: place.otherNames),
      BothLines(_dayOf(a), help: _help, large: true),
      // (On the day itself it is what they need first.)
      if (_isToday(a)) _toCard(a),
      const SizedBox(height: Space.lg),
      SectionHeading(
        AppointmentWords.sentences.de,
        help: _help ? AppointmentWords.sentences.en : null,
      ),
      for (final (at, said) in a.said.indexed)
        SentenceCard(said, help: _help, worked: done.sentences.contains(at)),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: _quiet(
          AppointmentWords.sentencesAloud,
          () => _sayAloud([for (final said in a.said) Aloud(said)]),
        ),
      ),
      if (a.waiting && !a.personal && _desk.matterOf(a.id).isNotEmpty)
        BothLines(AppointmentWords.waiting, help: _help, quiet: true),
      if ((place?.private ?? false) || a.personal && !a.kept && !a.waiting)
        BothLines(
          a.letter
              ? AppointmentWords.noLetter(_host.tutor.name)
              : AppointmentWords.noReason(_host.tutor.name),
          help: _help,
          quiet: true,
        ),
      if (place?.of(a.reason)?.questions case final questions?
          when questions.isNotEmpty)
        ..._asked(context, questions),
      TakesAlong(
        key: ValueKey('papers ${a.id}'),
        reason: place?.of(a.reason),
        letter: a.letter,
        papers: _desk.papersOf(a.id),
        help: _help,
        onChanged: (papers) => unawaited(_desk.keepPapers(a.id, papers)),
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
              child: BothLines(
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
                  BothLines(fact.text, help: _help),
                  const SizedBox(height: Space.xs),
                  BothLines(
                    AppointmentWords.checked(fact.read, fact.source),
                    help: false,
                    quiet: true,
                  ),
                ],
              ),
            ),
          ),
        BothLines(AppointmentWords.noAdvice, help: _help, quiet: true),
      ],
      if (_desk.remindsAt(a) != null) ..._reminder(a),
      if (!_isToday(a)) _toCard(a),
      const SizedBox(height: Space.lg),
      if (_deleting) ...[
        BothLines(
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

  /// So many of the questions stand on the page itself.
  static const _firstQuestions = 2;

  /// What they will be asked: the first questions, and the way to practise all.
  List<Widget> _asked(BuildContext context, List<OfficeQuestion> questions) => [
    const SizedBox(height: Space.md),
    SectionHeading(
      AppointmentWords.asked.de,
      help: _help ? AppointmentWords.asked.en : null,
    ),
    for (final q in questions.take(_firstQuestions))
      SentenceCard(q.said, help: _help),
    BothLines(
      AppointmentWords.more(questions.length - _firstQuestions),
      help: _help,
      quiet: true,
    ),
    _on(
      () => _sayAloud([for (final q in questions) Aloud.asked(q)]),
      AppointmentWords.answer,
    ),
  ];

  /// The reminder on the evening before, to switch off for this one; and that it
  /// can't come, while the phone lets the app say nothing.
  List<Widget> _reminder(Appointment a) {
    final wanted = _desk.wantsReminder(a), may = _desk.mayNotify;
    return [
      const SizedBox(height: Space.lg),
      NotebookCard(
        padding: const EdgeInsets.symmetric(vertical: Space.xs),
        child: TickRow(
          AppointmentWords.reminder,
          help: _help,
          ticked: wanted && may,
          onTap: () {
            unawaited(HapticFeedback.selectionClick());
            unawaited(_desk.setReminder(a, on: !(wanted && may)));
          },
        ),
      ),
      if (!may)
        Padding(
          padding: const EdgeInsets.only(top: Space.xs),
          child: Semantics(
            liveRegion: true,
            child: BothLines(
              AppointmentWords.remindersOff,
              help: _help,
              quiet: true,
            ),
          ),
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
        BothLines(AppointmentWords.madeUp, help: _help, quiet: true),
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
      BothLines(_minutesLine(minutes), help: _help, quiet: true),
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

  Widget _quiet(Both text, VoidCallback onPressed) =>
      QuietButton(text, help: _help, onPressed: onPressed);
}
