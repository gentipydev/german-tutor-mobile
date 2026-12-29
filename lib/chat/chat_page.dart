import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../notebook/german_dates.dart';
import '../places/place.dart';
import '../theme/app_tokens.dart';
import '../theme/theme_context.dart';
import '../widgets/course/course_page.dart';
import '../widgets/hint_button.dart';
import '../widgets/notebook/notebook_parts.dart';
import '../widgets/spoken_language.dart';
import 'chat_bubbles.dart';
import 'chat_desk.dart';
import 'chat_face.dart';
import 'chat_portrait.dart';
import 'chat_words.dart';
import 'writing_consent.dart';

/// "Schreiben": the learner writes with the tutor they talk with. His face
/// is above the messages and goes with them; his answer appears as he writes
/// it; what wasn't right is marked in the learner's message a moment later.
///
/// Before the first message it asks whether messages may go to OpenAI
/// ([WritingConsent]); without a yes there is no field, and nothing is sent.
class ChatPage extends StatefulWidget {
  const ChatPage({super.key, required this.host, required this.close});

  final PlaceHost host;
  final VoidCallback close;

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> with WidgetsBindingObserver {
  final _face = ChatFace();
  late ChatDesk _desk = _newDesk();
  late final _field = TextEditingController(text: _desk.draft);
  final _focus = FocusNode();
  final _scroll = ScrollController();
  late bool _allowed = WritingConsent.of(widget.host) ?? false;

  PlaceHost get _host => widget.host;
  bool get _help => _host.help;

  ChatDesk _newDesk() =>
      ChatDesk(host: () => widget.host, allowed: () => _allowed, face: _face)
        ..addListener(_changed);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _field.addListener(_typed);
    unawaited(_desk.open());
  }

  @override
  void didUpdateWidget(ChatPage old) {
    super.didUpdateWidget(old);
    // Another tutor: another page.
    if (old.host.tutor.id != widget.host.tutor.id) {
      _desk
        ..removeListener(_changed)
        ..dispose();
      _desk = _newDesk();
      unawaited(_desk.open());
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) _desk.keepDraft(_field.text);
    if (state == AppLifecycleState.resumed) unawaited(_desk.open());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _desk
      ..keepDraft(_field.text)
      ..removeListener(_changed)
      ..dispose();
    _face.dispose();
    _field.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _changed() {
    if (!mounted) return;
    if (_desk.handedBack case final text?) {
      _desk.handedBack = null;
      _putBack(text);
    }
    setState(() {});
  }

  String _before = '';

  void _typed() {
    final text = _field.text;
    if (text == _before) return;
    // (The button wakes with the first letter, and its limit counts.)
    setState(() => _before = text);
    if (text.isNotEmpty) _face.typing();
  }

  /// A message that wasn't sent, before what they have written since.
  void _putBack(String text) {
    final since = _field.text.trim();
    _field.text = since.isEmpty ? text : '$text\n$since';
    _field.selection = TextSelection.collapsed(offset: _field.text.length);
  }

  int get _most => _desk.data?.maxChars ?? 1000;
  bool get _tooLong => _field.text.trim().length > _most;
  bool get _canSend =>
      _desk.data != null &&
      _desk.sending == Sending.no &&
      _field.text.trim().isNotEmpty &&
      !_tooLong;

  void _send() {
    if (!_canSend) return;
    unawaited(HapticFeedback.selectionClick());
    final text = _field.text;
    _field.clear();
    _desk
      ..keepDraft('')
      ..send(text);
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _agree() {
    setState(() => _allowed = true);
    unawaited(WritingConsent.say(_host, given: true));
    _focus.requestFocus();
  }

  // ---- The page -----------------------------------------------------------------

  @override
  Widget build(BuildContext context) => CoursePageFrame(
    onClose: widget.close,
    fromCard: _host.fromCard,
    closeLabel: ChatWords.close,
    leading: _Head(face: _face, host: _host),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: _messages(context)),
        _foot(context),
      ],
    ),
  );

  Widget _messages(BuildContext context) {
    final page = _desk.data;
    if (page == null) {
      if (!_desk.failed) return const NotebookPlaceholders();
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ChatNote(ChatWords.notLoaded, help: _help, centred: true),
            HintButton(
              text: ChatWords.retry.de,
              hint: _help ? ChatWords.retry.en : null,
              onPressed: () => unawaited(_desk.open()),
            ),
          ],
        ),
      );
    }
    final now = _host.now, tutor = _host.tutor, unsent = _desk.unsent;
    final going = _desk.sending == Sending.going;
    final rows = <Widget>[];
    // The newest first: the list begins at its foot.
    if (going) {
      rows.add(
        TutorBubble(
          key: const ValueKey('coming'),
          text: _desk.answer,
          tutor: tutor,
          coming: true,
        ),
      );
    }
    if (unsent != null) {
      rows.add(
        LearnerBubble(
          key: const ValueKey('unsent'),
          text: unsent.text,
          tutor: tutor,
          help: _help,
          foot: going ? null : _notSent(),
        ),
      );
    }
    DateTime? day;
    void dayOf(DateTime at) {
      // (Above the first line of a day, so after it from the foot up.)
      if (day != null && daysAgo(at, now) != daysAgo(day!, now)) {
        rows.add(_Day(day!, now: now, help: _help));
      }
      day = at;
    }

    if (unsent != null) day = unsent.at;
    if (page.opening case final opening?) {
      dayOf(unsent?.at ?? now);
      rows.add(
        TutorBubble(
          key: const ValueKey('opening'),
          text: opening.text,
          tutor: tutor,
        ),
      );
    }
    for (final line in page.lines.reversed) {
      dayOf(line.at);
      rows.add(
        line.mine
            ? LearnerBubble(
                key: ValueKey(line.id),
                text: line.text,
                marks: line.corrections,
                tutor: tutor,
                help: _help,
              )
            : TutorBubble(
                key: ValueKey(line.id),
                text: line.text,
                tutor: tutor,
                help: _help,
                reported: line.reported,
                onReport: (reason) => _desk.report(line, reason),
              ),
      );
    }
    if (day case final day?) rows.add(_Day(day, now: now, help: _help));
    if (page.lines.length >= _shown) {
      rows.add(ChatNote(ChatWords.older, help: _help, centred: true));
    }
    return ListView.builder(
      controller: _scroll,
      reverse: true,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.fromLTRB(
        Space.lg,
        Space.sm,
        Space.lg,
        Space.sm,
      ),
      itemCount: rows.length,
      itemBuilder: (_, i) => rows[i],
    );
  }

  /// So many lines the backend sends; what is older is in the notebook.
  static const _shown = 60;

  Widget _notSent() => Column(
    crossAxisAlignment: CrossAxisAlignment.end,
    children: [
      ChatNote(
        switch (_desk) {
          ChatDesk(sending: Sending.noAnswer) => ChatWords.noAnswer,
          ChatDesk(waits: true) => ChatWords.waits,
          _ => ChatWords.failed,
        },
        help: _help,
        live: true,
      ),
      // (Without a yes there is no field, and nothing may go.)
      if (_allowed)
        Wrap(
          alignment: WrapAlignment.end,
          children: [
            HintButton(
              text: ChatWords.change.de,
              hint: _help ? ChatWords.change.en : null,
              onPressed: () {
                _putBack(_desk.takeBack());
                _focus.requestFocus();
              },
            ),
            HintButton(
              text: ChatWords.again.de,
              hint: _help ? ChatWords.again.en : null,
              primary: true,
              onPressed: _desk.again,
            ),
          ],
        ),
    ],
  );

  Widget _foot(BuildContext context) {
    if (!_allowed) {
      return _Question(
        tutor: _host.tutor.name,
        onAgree: _agree,
        onLater: widget.close,
      );
    }
    if (_desk.dayOver && _desk.sending == Sending.no) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(
          Space.lg,
          Space.sm,
          Space.lg,
          Space.md,
        ),
        child: ChatNote(ChatWords.dayOver, help: _help, centred: true),
      );
    }
    final left = _desk.data?.left;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        Space.md,
        Space.xs,
        Space.md,
        Space.sm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_tooLong)
            ChatNote(ChatWords.tooLong, help: _help, centred: true, live: true)
          else if (left != null && left <= _few)
            ChatNote(ChatWords.left(left), help: _help, centred: true),
          _Field(
            controller: _field,
            focus: _focus,
            hint: ChatWords.field(_host.tutor.name),
            onSend: _canSend ? _send : null,
          ),
        ],
      ),
    );
  }

  /// From so many messages on, the page says how many are left.
  static const _few = 10;
}

/// Beside ×: the tutor's face, their name, and that they are writing.
class _Head extends StatelessWidget {
  const _Head({required this.face, required this.host});

  final ChatFace face;
  final PlaceHost host;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(left: Space.lg, top: Space.xs),
    child: ListenableBuilder(
      listenable: face,
      builder: (context, _) {
        final now = face.writing ? ChatWords.writes : ChatWords.here;
        return Row(
          children: [
            ChatPortrait(tutor: host.tutor, face: face),
            const SizedBox(width: Space.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Semantics(
                    header: true,
                    child: GermanText(
                      host.tutor.name,
                      style: context.text.titleMedium,
                    ),
                  ),
                  Semantics(
                    liveRegion: true,
                    child: GermanText(
                      now.de,
                      style: context.text.bodySmall?.copyWith(
                        color: context.colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                  if (host.help) HelpLine(now.en),
                ],
              ),
            ),
          ],
        );
      },
    ),
  );
}

/// The day the lines under it are from.
class _Day extends StatelessWidget {
  const _Day(this.day, {required this.now, required this.help});

  final DateTime day, now;
  final bool help;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: Space.sm),
    child: ChatNote(
      (
        de: capitalized(germanDay(day, now: now)),
        en: capitalized(englishDay(day, now: now)),
      ),
      help: help,
      centred: true,
    ),
  );
}

/// The field and "Senden". No autocorrect: it would hide what the learner
/// wants to learn, and with a keyboard in another language bend their German.
class _Field extends StatelessWidget {
  const _Field({
    required this.controller,
    required this.focus,
    required this.hint,
    required this.onSend,
  });

  final TextEditingController controller;
  final FocusNode focus;
  final String hint;
  final VoidCallback? onSend;

  @override
  Widget build(BuildContext context) {
    final edge = OutlineInputBorder(
      borderRadius: const BorderRadius.all(Radius.circular(24)),
      borderSide: BorderSide(
        color: context.colors.outlineVariant,
        width: Hairline.state,
      ),
    );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: TextField(
            controller: controller,
            focusNode: focus,
            minLines: 1,
            maxLines: 5,
            autocorrect: false,
            textCapitalization: TextCapitalization.sentences,
            keyboardType: TextInputType.multiline,
            style: context.text.bodyLarge,
            decoration: InputDecoration(
              hintText: hint,
              isDense: true,
              filled: true,
              fillColor: context.colors.surfaceContainerLowest,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: Space.md,
                vertical: 12,
              ),
              border: edge,
              enabledBorder: edge,
              focusedBorder: edge.copyWith(
                borderSide: BorderSide(
                  color: context.colors.primary,
                  width: Hairline.state,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: Space.sm),
        Semantics(
          button: true,
          enabled: onSend != null,
          attributedLabel: german(ChatWords.send),
          onTap: onSend,
          excludeSemantics: true,
          child: IconButton.filled(
            onPressed: onSend,
            style: IconButton.styleFrom(
              backgroundColor: context.colors.primaryContainer,
              foregroundColor: context.colors.onPrimaryContainer,
              disabledBackgroundColor: context.colors.surfaceContainerHigh,
              minimumSize: const Size.square(OrbSize.minTapTarget),
            ),
            icon: const Icon(Icons.arrow_upward_rounded),
          ),
        ),
      ],
    );
  }
}

/// Before the first message: who answers, where the messages go, what is
/// kept. Its English shows at every level: whoever says yes has to have
/// understood it.
class _Question extends StatelessWidget {
  const _Question({
    required this.tutor,
    required this.onAgree,
    required this.onLater,
  });

  final String tutor;
  final VoidCallback onAgree, onLater;

  @override
  Widget build(BuildContext context) {
    final title = ChatWords.isAnAi(tutor);
    // (Large text on a small phone: it scrolls, the buttons stay in view.)
    final most = MediaQuery.sizeOf(context).height * 0.6;
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.md, 0, Space.md, Space.md),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: most),
        child: NotebookCard(
          padding: const EdgeInsets.all(Space.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      GermanText(title.de, style: context.text.titleMedium),
                      HelpLine(title.en),
                      for (final line in ChatWords.goes(tutor)) ...[
                        const SizedBox(height: Space.sm),
                        GermanText(line.de, style: context.text.bodyMedium),
                        HelpLine(line.en),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: Space.md),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: Wrap(
                  alignment: WrapAlignment.end,
                  spacing: Space.xs,
                  runSpacing: Space.xs,
                  children: [
                    HintButton(
                      text: ChatWords.later.de,
                      hint: ChatWords.later.en,
                      onPressed: onLater,
                    ),
                    HintButton(
                      text: ChatWords.agree.de,
                      hint: ChatWords.agree.en,
                      primary: true,
                      onPressed: onAgree,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
