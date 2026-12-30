import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../appointments/appointment_desk.dart';
import '../course/minutes_reminder.dart';
import '../data/api_client.dart';
import '../places/place.dart';
import '../theme/app_tokens.dart';
import '../theme/theme_context.dart';
import '../widgets/notebook/notebook_parts.dart';
import '../widgets/settings/settings_parts.dart';
import '../widgets/spoken_language.dart';
import 'facts_words.dart';

/// "Was Nico weiß" in the settings: everything the backend keeps about the
/// learner's life (`GET /v1/me/facts`), one line each, and each can be
/// deleted. What is deleted is gone, the appointment behind it as well: also
/// from this phone, with its line in Heute and its notification.
///
/// Nothing of the list is kept on the phone. It is read when the row opens.
class FactsSection extends StatefulWidget {
  const FactsSection({
    super.key,
    required this.host,
    required this.rows,
    this.alerts,
  });

  final PlaceHost host;
  final SettingsRows rows;
  final AppointmentAlerts Function()? alerts;

  static const row = 'facts';
  static const path = '/v1/me/facts';

  @override
  State<FactsSection> createState() => _FactsSectionState();
}

typedef _Fact = ({String id, String text, bool appointment});

class _FactsSectionState extends State<FactsSection> {
  /// Null: not read yet.
  List<_Fact>? _facts;
  bool _loading = false, _failed = false, _notDeleted = false;
  final _going = <String>{};

  bool get _open => widget.rows.isOpen(FactsSection.row);

  void _toggle() {
    widget.rows.toggle(FactsSection.row);
    if (_open) unawaited(_load());
  }

  Future<void> _load() async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _failed = _notDeleted = false;
    });
    List<_Fact>? read;
    try {
      final answer = await widget.host.api.get(
        FactsSection.path,
        guard: widget.host.guard,
      );
      read = [
        for (final f in (answer.json!['facts'] as List).cast<Map>())
          (
            id: f['id'] as String,
            text: FactsWords.withDay(
              f['text_de'] as String,
              DateTime.tryParse('${f['happens_at']}'),
            ),
            appointment: f['kind'] == 'appointment',
          ),
      ];
    } on ApiException {
      // (Said below.)
    }
    if (!mounted) return;
    setState(() {
      _loading = false;
      _failed = read == null;
      _facts = read ?? _facts;
    });
  }

  Future<void> _delete(_Fact fact) async {
    if (!_going.add(fact.id)) return;
    unawaited(HapticFeedback.selectionClick());
    setState(() => _notDeleted = false);
    var gone = true;
    try {
      await widget.host.api.send(
        'DELETE',
        '${FactsSection.path}/${fact.id}',
        guard: widget.host.guard,
      );
    } on ApiException catch (e) {
      gone = e.kind == ApiFailure.notFound;
    }
    if (gone && fact.appointment) {
      // (Also when the page has closed meanwhile.)
      unawaited(
        AppointmentDesk.readAnew(
          widget.host,
          widget.alerts?.call() ?? PhoneAppointmentAlerts(),
        ),
      );
    }
    if (!mounted) return;
    setState(() {
      _going.remove(fact.id);
      _notDeleted = !gone;
      if (gone) {
        _facts = [
          for (final f in _facts!)
            if (f.id != fact.id) f,
        ];
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final help = widget.host.help, tutor = widget.host.tutor.name;
    final facts = _facts;
    return SettingsSection(
      title: FactsWords.title(tutor),
      help: help ? FactsWords.titleEn(tutor) : null,
      children: [
        SettingsCard(
          children: [
            SettingRow(
              label: FactsWords.ask,
              help: help ? FactsWords.askEn : null,
              value: facts == null ? '…' : FactsWords.count(facts.length),
              valueHelp: help && facts != null
                  ? FactsWords.countEn(facts.length)
                  : null,
              open: _open,
              onToggle: _toggle,
              choices: _list(context, help),
            ),
          ],
        ),
      ],
    );
  }

  Widget _list(BuildContext context, bool help) {
    final facts = _facts;
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(
        SettingRow.inset,
        0,
        Space.sm,
        0,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (facts == null && _failed) ...[
            _line(FactsWords.failed, FactsWords.failedEn, help, live: true),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                onPressed: () => unawaited(_load()),
                child: const Text(FactsWords.again),
              ),
            ),
          ] else if (facts == null)
            _line(FactsWords.loading, FactsWords.loadingEn, help)
          else if (facts.isEmpty)
            _line(
              FactsWords.none(widget.host.tutor.name),
              FactsWords.noneEn(widget.host.tutor.name),
              help,
            ),
          for (final fact in facts ?? const <_Fact>[])
            Row(
              children: [
                Expanded(
                  child: GermanText(
                    fact.text,
                    style: context.text.bodyMedium?.copyWith(
                      color: context.colors.onSurface,
                    ),
                  ),
                ),
                Semantics(
                  button: true,
                  attributedLabel: german(FactsWords.delete(fact.text)),
                  onTap: () => unawaited(_delete(fact)),
                  excludeSemantics: true,
                  child: IconButton(
                    onPressed: _going.contains(fact.id)
                        ? null
                        : () => unawaited(_delete(fact)),
                    color: context.colors.onSurfaceVariant,
                    icon: const Icon(Icons.delete_outline_rounded, size: 20),
                  ),
                ),
              ],
            ),
          if (_notDeleted)
            _line(
              FactsWords.notDeleted,
              FactsWords.notDeletedEn,
              help,
              live: true,
            ),
          if (facts != null && facts.isNotEmpty)
            _line(
              FactsWords.gone(widget.host.tutor.name),
              FactsWords.goneEn(widget.host.tutor.name),
              help,
            ),
          _line(FactsWords.never, FactsWords.neverEn, help),
          _line(FactsWords.forgets, FactsWords.forgetsEn, help),
        ],
      ),
    );
  }

  Widget _line(String de, String en, bool help, {bool live = false}) => Padding(
    padding: const EdgeInsetsDirectional.only(end: Space.sm, bottom: Space.sm),
    child: Semantics(
      liveRegion: live,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GermanText(
            de,
            style: context.text.bodySmall?.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
          if (help) HelpLine(en),
        ],
      ),
    ),
  );
}
