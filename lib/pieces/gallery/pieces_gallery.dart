/// The pieces gallery: a developer page (lib/main_pieces_gallery.dart)
/// that shows every type and version of the piece catalog with each of its
/// examples, drawn by the app's own widgets through the registry: what you
/// see here is what a learner would see. Light and dark, reduce motion on
/// and off, large text; and a preview for a piece you paste or name.
///
/// Reached only from the gallery's own entry point, so neither this page nor
/// the examples are part of a release build.
library;

import 'dart:convert';

import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../../topics/topic_models.dart';
import '../../widgets/ambient_backdrop.dart';
import '../../widgets/topics/step_cues.dart';
import '../piece_source_line.dart';
import '../piece_views.dart';
import '../pieces.dart';

/// Asks the backend what a piece's check says
/// (`POST /v1/admin/pieces/validate`): the request's body in, the answer's
/// out. Throws when it can't be asked (not signed in, not an admin, no
/// network).
typedef PieceValidator = Future<Json> Function(Json request);

/// The topic an example stands in: its `context` (the topic's id and the
/// pieces it points at: its words, its dialogue), then the example itself
/// as the last step.
Json exampleTopic(String type, int v, Json example) {
  final context = (example['context'] as Json?) ?? const {};
  return {
    'id': context['topic_id'] ?? example['topic_id'] ?? 'example',
    'steps': [
      for (final piece in (context['pieces'] as List?) ?? const [])
        {...(piece as Json)['data'] as Json, 'kind': piece['type']},
      exampleStep(type, v, example),
    ],
  };
}

/// An example's data as the step the backend would send.
Json exampleStep(String type, int v, Json example) => {
  ...example['data'] as Json,
  'kind': type,
  'type': type,
  'v': v,
};

/// How a piece is looked at.
@immutable
class GalleryLook {
  const GalleryLook({
    this.dark = false,
    this.reduceMotion = false,
    this.largeText = false,
    this.help = true,
  });

  final bool dark;
  final bool reduceMotion;
  final bool largeText;

  /// English help lines, as A0 and A1 get them.
  final bool help;

  GalleryLook copyWith({
    bool? dark,
    bool? reduceMotion,
    bool? largeText,
    bool? help,
  }) => GalleryLook(
    dark: dark ?? this.dark,
    reduceMotion: reduceMotion ?? this.reduceMotion,
    largeText: largeText ?? this.largeText,
    help: help ?? this.help,
  );
}

/// One piece, drawn as a learner would see it, or the reason it isn't.
class PieceStage extends StatelessWidget {
  const PieceStage({
    super.key,
    required this.type,
    required this.v,
    required this.example,
    required this.look,
    this.tutor = 'emma',
  });

  final String type;
  final int v;

  /// `{"data", "context"?, "topic_id"?, "source"?}`.
  final Json example;
  final GalleryLook look;
  final String tutor;

  @override
  Widget build(BuildContext context) {
    final theme = look.dark ? AppTheme.dark : AppTheme.light;
    final piece = Pieces.of(type, v);
    Widget child;
    if (piece == null) {
      child = _Note(
        'Not drawn by this app',
        '$type@$v isn\'t in the registry (lib/pieces/pieces.dart): the '
            'backend never sends it to this app.',
      );
    } else {
      final topic = exampleTopic(type, v, example);
      final json = exampleStep(type, v, example);
      try {
        if (!piece.isStep) {
          // A part of a grammar card: at its own height, as its card
          // holds it.
          child = SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(Space.lg),
              child: Column(
                children: [
                  PieceViews.part(
                    type,
                    Pieces.part<Object>(json, type: type),
                    PartScene(help: look.help),
                    v: v,
                  ),
                ],
              ),
            ),
          );
        } else if (!piece.onCards && !Pieces.shows(json, topic)) {
          child = const _Note(
            'Left out on this phone',
            'It needs something that isn\'t here: its recording (the topic\'s '
                'words and lines in this tutor\'s voice) or its grammar card.',
          );
        } else {
          final step = Pieces.parse(json, topic);
          final source = PieceInfo.maybe({
            'id': 'preview',
            'type': type,
            'v': v,
            'rev': 1,
            'source': example['source'],
          })?.source;
          final page = PieceViews.build(
            PieceScene(
              step: step,
              help: look.help,
              seed: 7,
              cues: StepCues.alone(onNext: () {}),
              topic: topic['id'] as String,
              tutor: tutor,
              onAnswer: (_, _) {},
              onDone: () {},
            ),
          );
          child = SafeArea(
            child: source == null
                ? page
                : Column(
                    children: [
                      Expanded(child: page),
                      PieceSourceLine(source: source),
                    ],
                  ),
          );
        }
      } on FormatException catch (e) {
        child = _Note(
          'Left out',
          'The app can\'t read it, so a learner never sees it: ${e.message}',
        );
      }
    }
    return Theme(
      data: theme,
      child: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(look.largeText ? 1.4 : 1),
            disableAnimations: look.reduceMotion,
          ),
          child: AmbientWash(child: child),
        ),
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note(this.title, this.text);

  final String title, text;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(Space.lg),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(title, style: context.text.titleMedium),
          const SizedBox(height: Space.sm),
          Text(
            text,
            textAlign: TextAlign.center,
            style: context.text.bodyMedium?.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    ),
  );
}

/// The gallery's page.
class PiecesGallery extends StatefulWidget {
  const PiecesGallery({
    super.key,
    required this.catalog,
    this.validate,
    this.onSignIn,
  });

  /// The catalog's types with their examples (`galleryCatalogJson`, parsed).
  final Json catalog;

  /// The backend's check, for the preview; null: no backend to ask.
  final PieceValidator? validate;

  /// Signs in (the preview's check needs an admin).
  final Future<bool> Function()? onSignIn;

  @override
  State<PiecesGallery> createState() => _PiecesGalleryState();
}

class _PiecesGalleryState extends State<PiecesGallery> {
  var _type = 0;
  var _valid = true;
  var _example = 0;
  var _look = const GalleryLook();
  var _again = 0;

  List<Json> get _types => (widget.catalog['types'] as List).cast<Json>();
  Json get _current => _types[_type];
  List<Json> get _examples =>
      (_current[_valid ? 'valid' : 'invalid'] as List).cast<Json>();

  void _set(VoidCallback change) => setState(() {
    change();
    if (_example >= _examples.length) _example = 0;
    _again++;
  });

  @override
  Widget build(BuildContext context) {
    final type = _current;
    final examples = _examples;
    final example = examples.isEmpty ? null : examples[_example];
    final drawn = Pieces.of(type['type'], type['v']) != null;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Pieces'),
        actions: [
          IconButton(
            tooltip: 'What this type is',
            icon: const Icon(Icons.info_outline_rounded),
            onPressed: () => _about(type, example),
          ),
          IconButton(
            tooltip: 'Preview a piece',
            icon: const Icon(Icons.edit_note_rounded),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => PiecePreview(
                  types: _types,
                  look: _look,
                  validate: widget.validate,
                  onSignIn: widget.onSignIn,
                ),
              ),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.md, 0, Space.md, Space.xs),
            child: Row(
              children: [
                Expanded(
                  child: DropdownButton<int>(
                    key: const Key('gallery-type'),
                    isExpanded: true,
                    value: _type,
                    items: [
                      for (final (i, t) in _types.indexed)
                        DropdownMenuItem(
                          value: i,
                          child: Text('${t['type']}@${t['v']} · ${t['title']}'),
                        ),
                    ],
                    onChanged: (i) => _set(() {
                      _type = i!;
                      _example = 0;
                    }),
                  ),
                ),
                const SizedBox(width: Space.sm),
                SegmentedButton<bool>(
                  showSelectedIcon: false,
                  segments: [
                    ButtonSegment(
                      value: true,
                      label: Text('valid ${(type['valid'] as List).length}'),
                    ),
                    ButtonSegment(
                      value: false,
                      label: Text(
                        'invalid ${(type['invalid'] as List).length}',
                      ),
                    ),
                  ],
                  selected: {_valid},
                  onSelectionChanged: (s) => _set(() {
                    _valid = s.first;
                    _example = 0;
                  }),
                ),
              ],
            ),
          ),
          if (examples.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.md),
              child: DropdownButton<int>(
                key: const Key('gallery-example'),
                isExpanded: true,
                value: _example,
                items: [
                  for (final (i, e) in examples.indexed)
                    DropdownMenuItem(
                      value: i,
                      child: Text(
                        '${e['title'] ?? e['name']}',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (i) => _set(() => _example = i!),
              ),
            ),
          LookBar(look: _look, onChanged: (look) => _set(() => _look = look)),
          if (!drawn)
            const Padding(
              padding: EdgeInsets.all(Space.sm),
              child: Text('Not drawn by this app (Pieces.notDrawn).'),
            ),
          if (example?['error'] case final Json error)
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: Space.md,
                vertical: Space.xs,
              ),
              child: Text(
                'The check refuses it: ${error['by']}'
                '${error['rule'] == null ? '' : ' ${error['rule']}'}'
                '${error['path'] == null ? '' : ' at ${error['path']}'}. '
                'Below: what the app would do with it if it came anyway.',
                style: context.text.bodySmall,
              ),
            ),
          Expanded(
            child: example == null
                ? const Center(child: Text('No examples.'))
                : ClipRect(
                    child: PieceStage(
                      key: ValueKey((_type, _valid, _example, _again)),
                      type: type['type'] as String,
                      v: type['v'] as int,
                      example: example,
                      look: _look.copyWith(
                        help:
                            _look.help &&
                            (example['level'] == null ||
                                example['level'] == 'A0' ||
                                example['level'] == 'A1'),
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  void _about(Json type, Json? example) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.7,
        builder: (context, scroll) => ListView(
          controller: scroll,
          padding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.xl),
          children: [
            Text(
              '${type['type']}@${type['v']} · ${type['title']}',
              style: context.text.titleLarge,
            ),
            const SizedBox(height: Space.sm),
            Text('${type['description']}'),
            const SizedBox(height: Space.sm),
            Text(
              '${type['category']} · ${type['binding']} · '
              '${(type['levels'] as List).join(', ')} · ${type['status']}',
              style: context.text.bodySmall,
            ),
            const SizedBox(height: Space.md),
            Text('Reduce motion', style: context.text.titleSmall),
            Text('${type['reduce_motion']}'),
            const SizedBox(height: Space.sm),
            Text('Screen reader', style: context.text.titleSmall),
            Text('${type['screen_reader']}'),
            if ((type['rules'] as List).isNotEmpty) ...[
              const SizedBox(height: Space.sm),
              Text('Rules', style: context.text.titleSmall),
              for (final rule in (type['rules'] as List).cast<Json>())
                Text('${rule['severity']}: ${rule['text']}'),
            ],
            if (example != null) ...[
              const SizedBox(height: Space.md),
              Text('This example\'s data', style: context.text.titleSmall),
              SelectableText(
                const JsonEncoder.withIndent('  ').convert(example['data']),
                style: context.text.bodySmall?.copyWith(
                  fontFamily: 'monospace',
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Light or dark, motion, text size, help: the same row on both pages.
class LookBar extends StatelessWidget {
  const LookBar({super.key, required this.look, required this.onChanged});

  final GalleryLook look;
  final ValueChanged<GalleryLook> onChanged;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    padding: const EdgeInsets.symmetric(horizontal: Space.md),
    child: Row(
      spacing: Space.sm,
      children: [
        FilterChip(
          label: const Text('Dark'),
          selected: look.dark,
          onSelected: (v) => onChanged(look.copyWith(dark: v)),
        ),
        FilterChip(
          label: const Text('Reduce motion'),
          selected: look.reduceMotion,
          onSelected: (v) => onChanged(look.copyWith(reduceMotion: v)),
        ),
        FilterChip(
          label: const Text('Large text'),
          selected: look.largeText,
          onSelected: (v) => onChanged(look.copyWith(largeText: v)),
        ),
        FilterChip(
          label: const Text('English help'),
          selected: look.help,
          onSelected: (v) => onChanged(look.copyWith(help: v)),
        ),
      ],
    ),
  );
}

/// The preview: a piece you paste (its JSON) or name (a draft's id, as an
/// admin), drawn, with the backend's report on it.
class PiecePreview extends StatefulWidget {
  const PiecePreview({
    super.key,
    required this.types,
    required this.look,
    this.validate,
    this.onSignIn,
  });

  final List<Json> types;
  final GalleryLook look;
  final PieceValidator? validate;
  final Future<bool> Function()? onSignIn;

  /// What a pasted text is: a piece's id, or a piece
  /// (`{"type", "v"?, "data", "level"?, "topic_id"?, "context"?}`), an old
  /// step (`{"kind", …}`), or bare data of [type]. Null: neither.
  static Json? read(String text, {required String type}) {
    final trimmed = text.trim();
    if (RegExp(r'^[a-z0-9][a-z0-9._-]{2,80}$').hasMatch(trimmed)) {
      return {'id': trimmed};
    }
    final Object? parsed;
    try {
      parsed = jsonDecode(trimmed);
    } on FormatException {
      return null;
    }
    if (parsed is! Json) return null;
    if (parsed['data'] is Json && parsed['type'] is String) {
      return {...parsed, 'v': parsed['v'] ?? 1};
    }
    if (parsed['kind'] case final String kind) {
      return {
        'type': kind,
        'v': 1,
        'data': {...parsed}..remove('kind'),
      };
    }
    return {'type': type, 'v': 1, 'data': parsed};
  }

  @override
  State<PiecePreview> createState() => _PiecePreviewState();
}

class _PiecePreviewState extends State<PiecePreview> {
  final _text = TextEditingController();
  late var _type = widget.types.first['type'] as String;
  late var _look = widget.look;
  Json? _piece; // what is drawn: {"type", "v", "data", …}
  Json? _report;
  String? _said;
  var _busy = false;
  var _again = 0;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _template() {
    final type = widget.types.firstWhere((t) => t['type'] == _type);
    if (type['template'] case final Object template) {
      _text.text = const JsonEncoder.withIndent('  ')
          .convert({'type': _type, 'v': type['v'], 'data': template});
    }
  }

  /// Draws what was pasted; [check]: asks the backend for its report too
  /// (always, for an id: the piece itself comes from there).
  Future<void> _show({required bool check}) async {
    final read = PiecePreview.read(_text.text, type: _type);
    if (read == null) {
      setState(() {
        _piece = _report = null;
        _said = 'Not JSON, and not a piece\'s id.';
      });
      return;
    }
    final byId = read.containsKey('id');
    setState(() {
      _piece = byId ? null : read;
      _report = null;
      _said = null;
      _again++;
    });
    if (!check && !byId) return;
    final validate = widget.validate;
    if (validate == null) {
      setState(() => _said = 'No backend to ask for the report.');
      return;
    }
    setState(() => _busy = true);
    try {
      final request = {
        for (final key in const [
          'id',
          'type',
          'v',
          'data',
          'level',
          'topic_id',
          'origin',
          'licence',
          'attribution',
        ])
          if (read[key] != null) key: read[key],
      };
      final answer = await validate(request);
      if (!mounted) return;
      setState(() {
        _report = answer['report'] as Json?;
        if (byId) {
          _piece = {
            'type': answer['type'],
            'v': answer['v'],
            'data': answer['data'],
            'level': answer['level'],
            'topic_id': answer['topic_id'],
          };
          _again++;
        }
      });
    } catch (e) {
      if (mounted) {
        setState(
          () => _said =
              'The backend\'s report couldn\'t be had ($e). It needs a '
              'signed-in admin (ADMIN_USER_IDS).',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final piece = _piece;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Preview a piece'),
        actions: [
          if (widget.onSignIn case final signIn?)
            TextButton(
              onPressed: () async {
                final ok = await signIn();
                if (mounted) {
                  setState(() => _said = ok ? 'Signed in.' : 'Not signed in.');
                }
              },
              child: const Text('Sign in'),
            ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.md, 0, Space.md, Space.xs),
            child: Row(
              spacing: Space.sm,
              children: [
                Expanded(
                  child: DropdownButton<String>(
                    key: const Key('preview-type'),
                    isExpanded: true,
                    value: _type,
                    items: [
                      for (final t in widget.types)
                        DropdownMenuItem(
                          value: t['type'] as String,
                          child: Text('${t['type']}'),
                        ),
                    ],
                    onChanged: (t) => setState(() => _type = t!),
                  ),
                ),
                TextButton(onPressed: _template, child: const Text('Template')),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.md),
            child: TextField(
              key: const Key('preview-text'),
              controller: _text,
              minLines: 3,
              maxLines: 6,
              autocorrect: false,
              enableSuggestions: false,
              style: context.text.bodySmall?.copyWith(fontFamily: 'monospace'),
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                hintText:
                    'A piece\'s JSON ({"type": "gap", "data": {…}}), its data '
                    'alone, or a piece\'s id',
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: Space.md,
              vertical: Space.xs,
            ),
            child: Row(
              spacing: Space.sm,
              children: [
                FilledButton.tonal(
                  onPressed: _busy ? null : () => _show(check: false),
                  child: const Text('Show'),
                ),
                FilledButton(
                  onPressed: _busy ? null : () => _show(check: true),
                  child: const Text('Show and check'),
                ),
                if (_busy)
                  const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
              ],
            ),
          ),
          LookBar(look: _look, onChanged: (l) => setState(() => _look = l)),
          if (_said case final said?)
            Padding(
              padding: const EdgeInsets.all(Space.sm),
              child: Text(said, style: context.text.bodySmall),
            ),
          if (_report case final report?) ReportView(report: report),
          Expanded(
            child: piece == null
                ? const SizedBox()
                : ClipRect(
                    child: PieceStage(
                      key: ValueKey((_again, _look.dark, _look.largeText)),
                      type: piece['type'] as String,
                      v: (piece['v'] as int?) ?? 1,
                      example: piece,
                      look: _look,
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

/// A check's report, in the backend's own words.
class ReportView extends StatelessWidget {
  const ReportView({super.key, required this.report});

  final Json report;

  @override
  Widget build(BuildContext context) {
    final errors = (report['errors'] as List? ?? const []).cast<Json>();
    final warnings = (report['warnings'] as List? ?? const []).cast<Json>();
    final ok = report['ok'] == true;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(
        horizontal: Space.md,
        vertical: Space.xs,
      ),
      padding: const EdgeInsets.all(Space.sm),
      decoration: BoxDecoration(
        borderRadius: const BorderRadius.all(Radii.md),
        border: Border.all(color: context.colors.outlineVariant),
      ),
      constraints: const BoxConstraints(maxHeight: 150),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              ok
                  ? 'The check passes${warnings.isEmpty ? '.' : ', with warnings.'}'
                  : 'The check refuses it: it would not be served.',
              style: context.text.titleSmall,
            ),
            for (final e in errors)
              Text(
                'Error${_at(e)}: ${e['message']}',
                style: context.text.bodySmall?.copyWith(
                  color: context.colors.error,
                ),
              ),
            for (final w in warnings)
              Text(
                'Warning${_at(w)}: ${w['message']}',
                style: context.text.bodySmall,
              ),
          ],
        ),
      ),
    );
  }

  static String _at(Json issue) => switch (issue['path']) {
    final String path when path.isNotEmpty => ' at $path',
    _ => '',
  };
}
