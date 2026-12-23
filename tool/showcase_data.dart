// Writes what the showcase of each grammar rule does
// (lib/grammar/showcase_table.g.dart) and the line drawings it shows
// (lib/widgets/grammar/showcase/drawings.g.dart), from the playable model of
// the grammar pages:
//
//     dart run tool/showcase_data.dart <path to grammar-motion-model.html>
//
// The model isn't in the repo. Its table was read through state by state on
// 23 December 2026; what was changed then stands in [_approve]. A scene that
// has changed since keeps its entry as long as the words the entry names
// stand where it says (lib/grammar/showcase.dart), and
// test/grammar/showcase_test.dart holds that all of them do.
import 'dart:convert';
import 'dart:io';

const tableFile = 'lib/grammar/showcase_table.g.dart';
const drawingsFile = 'lib/widgets/grammar/showcase/drawings.g.dart';

typedef Json = Map<String, dynamic>;

/// What was changed from the model's table as the list of all 169 states was
/// approved.
void _approve(Map<String, Json> rules) {
  List<Json> frames(String rule) =>
      (rules[rule]!['frames'] as List).cast<Json>();

  // "gestern: sein": both words fly, and "sein" becomes "war" there.
  frames('tense.choice')[2]
    ..['give'] = [
      [
        'gestern',
        [0],
      ],
      [
        'sein',
        [1],
      ],
    ]
    ..['turn'] = 'slot';

  // Two people: the line starts in their middle, and only "Sie" lights.
  for (final f in frames('pronoun.subject').sublist(2, 4)) {
    f['line'] = [
      [1, 5, '', 0],
    ];
    final form = (f['form'] as List).cast<String>();
    f['form'] = [for (final (i, w) in form.indexed) i < 3 ? _plain(w) : w];
  }

  // The noun stays only between one and two of the same thing.
  for (final (i, f) in frames('plural.noun').indexed) {
    f['keepFrom'] = {
      i.isEven ? i + 1 : i - 1: [3],
    };
  }

  // Wohin or wo: the verb that is pressed decides, not the preposition.
  for (final f in frames('case.two_way_preposition')) {
    final line = (f['line'] as List).single as List;
    f['line'] = [
      [1, line[1], line[2], 0],
    ];
  }

  // A verb takes its preposition with a case, and the line to it ends by that
  // one, as it does in this rule's exercises.
  for (final f in frames('preposition.verb')) {
    final [from, to, _, back] = (f['line'] as List).single as List;
    f['line'] = [
      [from, to, '${f['why']}'.contains('Akkusativ') ? 'arrow' : 'point', back],
    ];
  }
}

/// Whose colour the light takes where the key doesn't say it.
const _light = {
  'article.dieser': ['der', 'der', 'die', 'die', 'das', 'das'],
};

/// Whose tiles have no mark on them: there a person or a thing is put in, and
/// what lights is only the word that takes its place.
const _plainTiles = {'pronoun.subject'};

String _plain(String word) => word.replaceAll('[', '').replaceAll(']', '');

/// As `bareWord` in lib/grammar/scene.dart (which needs Flutter).
String _bare(String word) =>
    word.replaceAll(RegExp('^[„“"\'(]+|[.,!?;:…“"\')]+\$'), '');

String _str(String text) =>
    "'${text.replaceAll(r'\', r'\\').replaceAll("'", r"\'").replaceAll(r'$', r'\$')}'";

String _strs(Iterable<String> texts) => '[${texts.map(_str).join(', ')}]';

/// The sentence's words as it is read: parts written together are one.
List<String> _wordsOf(Json frame) {
  final out = <String>[];
  var open = false;
  for (final part in (frame['a'] as List).cast<List<dynamic>>()) {
    final text = part[1] as String;
    open ? out.last += text : out.add(text);
    open = part[2] == 1 || part[2] == true;
  }
  return out;
}

String _state(Json frame, String? light) {
  final words = _wordsOf(frame);
  final give = (frame['give'] as List).cast<List<dynamic>>();
  final lines = (frame['line'] as List).cast<List<dynamic>>();
  final form = (frame['form'] as List).cast<String>();
  final keep = (frame['keepFrom'] as Map<int, List<int>>?) ?? const {};
  // Every place it names: what flies, where the lines run, what comes back.
  final named = <int>{
    for (final g in give) ...(g[1] as List).cast<int>(),
    for (final l in lines) ...[l[0] as int, l[1] as int],
  };
  var from = 0;
  for (final w in form) {
    if (w == '…') continue;
    final at = words.indexWhere((s) => _bare(s) == _bare(_plain(w)), from);
    if (at < 0) throw StateError('"$w" is not in "${words.join(' ')}"');
    named.add(at);
    from = at + 1;
  }
  final places = named.toList()..sort();
  final fields = [
    'words: {${places.map((p) => '$p: ${_str(_bare(words[p]))}').join(', ')}}',
    if (give.isNotEmpty)
      'give: [${give.map((g) => '(word: ${_str(g[0] as String)}, '
          'at: ${g[1]})').join(', ')}]',
    if (frame['turn'] == 'slot') 'turnsThere: true',
    if (keep.isNotEmpty)
      'keep: {${keep.entries.map((e) => '${e.key}: ${e.value}').join(', ')}}',
    if (lines.isNotEmpty)
      'lines: [${lines.map((l) => 'CastLine(${['${l[0]}', '${l[1]}', if (l[2] == 'arrow' || l[2] == 'point') 'end: LineEnd.${l[2]}', if (l[2] == 'bracket') 'bracket: true', if (l[3] == 1) 'back: true'].join(', ')})').join(', ')}]',
    'form: ${_strs(form)}',
    if (light != null) 'light: ${_str(light)}',
  ];
  return '      // ${frame['chip']}: ${words.join(' ')}\n'
      '      StateCast(${fields.join(', ')}),\n';
}

String _picture(String kind, List<dynamic> v, List<String>? says, Json rule) {
  final frames = (rule['frames'] as List).cast<Json>();
  switch (kind) {
    case 'who':
      // The first word of the key ("die Schwester" is said of ours).
      final words =
          says ??
          [
            for (final f in frames)
              switch (_bare('${f['chip']}'.split(RegExp('[ ,]')).first)) {
                'die' => 'wir',
                final w => w,
              },
          ];
      return 'WhoPicture($v, ${_strs(words)})';
    case 'cast':
      return 'CastPicture($v)';
    case 'gift':
      return 'GiftPicture($v)';
    case 'day':
      return 'DayPicture($v)';
    case 'clock':
      return 'ClockPicture($v)';
    case 'size':
      return 'SizePicture($v)';
    case 'count':
      return 'CountPicture([${v.map((s) {
        final [what, count] = (s as List).cast<int>();
        return '(what: $what, count: $count)';
      }).join(', ')}])';
    case 'face':
      return 'FacePicture($v)';
    case 'place':
      return 'PlacePicture([${v.map((s) {
        final [place, goes] = (s as List).cast<int>();
        return '(place: $place, goes: ${goes == 1})';
      }).join(', ')}])';
    case 'pair':
      const arrows = {1: 'follows', 2: 'not', 0: 'none', -1: 'reason'};
      return 'PairPicture([${v.map((s) {
        final [a, b, arrow] = s as List;
        return '(a: ${_str('$a')}, b: ${_str('$b')}, '
            'arrow: PairArrow.${arrows[arrow]})';
      }).join(', ')}])';
    case 'icon':
      return 'ThingPicture([${v.map((s) {
        final m = _marked.firstMatch('$s')!;
        final marks = m[2]!;
        return 'ThingState(${[_str(m[1]!), if (marks.contains('/')) 'struck: true', if (marks.contains('*')) 'isNew: true', if (marks.contains('>')) 'meant: true', if (marks.contains('2')) 'two: true'].join(', ')})';
      }).join(', ')}])';
  }
  throw StateError('a picture of an unknown kind: $kind');
}

/// A drawing's name ("clock-8", "building-2"), then / struck out, * new,
/// > this one, 2 two of them.
final _marked = RegExp(r'^([a-z-]+?(?:-8|-2(?=$))?)([/*>2]*)$');

void main(List<String> args) {
  if (args.length != 1) {
    stderr.writeln('dart run tool/showcase_data.dart <the model\'s file>');
    exit(64);
  }
  final model = File(args.single).readAsLinesSync();
  String after(String start) => model
      .firstWhere((l) => l.startsWith(start))
      .substring(start.length)
      .trim()
      .replaceFirst(RegExp(r';$'), '');

  final groups = (jsonDecode(after('const GRAMMAR=')) as List).cast<Json>();
  final rules = {
    for (final g in groups)
      for (final r in (g['rules'] as List).cast<Json>()) r['key'] as String: r,
  };
  final drawings = (jsonDecode(after('const ICON=')) as Json).map(
    (name, paths) => MapEntry(name, (paths as List).cast<String>()),
  );

  // The pictures stand there as JavaScript.
  final person = after('const PERSON=');
  final first = model.indexWhere((l) => l.startsWith('const PICS='));
  final last = model.indexWhere((l) => l.trimRight().endsWith('};'), first);
  final pictures = jsonDecode(
    model
        .sublist(first, last + 1)
        .where((l) => !l.trimLeft().startsWith('//'))
        .join()
        .replaceFirst('const PICS=', '')
        .replaceFirst(RegExp(r';\s*$'), '')
        .replaceAll(
          'PERSON.slice(0,4)',
          jsonEncode((jsonDecode(person) as List).sublist(0, 4)),
        )
        .replaceAll('PERSON', person)
        .replaceAll("'", '"')
        .replaceAllMapped(RegExp(r'([\[,-])\.(\d)'), (m) => '${m[1]}0.${m[2]}'),
  ) as Json;

  _approve(rules);

  final table = StringBuffer(
    '// GENERATED by tool/showcase_data.dart. Do not edit.\n'
    '// dart format off\n'
    "import 'scene.dart';\n"
    "import 'showcase.dart';\n"
    '\n'
    '/// What the showcase of each rule does, state by state; its rule: one\n'
    '/// entry for each state of the live scene, in their order.\n'
    'const showcaseTable = <String, RuleCast>{\n',
  );
  for (final MapEntry(:key, value: rule) in rules.entries) {
    final frames = (rule['frames'] as List).cast<Json>();
    table.write('  ${_str(key)}: RuleCast(\n');
    if (rule['by'] == 'col') table.write('    byColumn: true,\n');
    if (_plainTiles.contains(key)) table.write('    plainTiles: true,\n');
    if (pictures[key] case final List<dynamic> p) {
      final values = p[1] as List;
      if (values.length != frames.length) {
        throw StateError(
          '$key has ${frames.length} states, its picture '
          '${values.length}',
        );
      }
      final says = p.length > 2 ? (p[2] as List).cast<String>() : null;
      table.write(
        '    picture: ${_picture(p[0] as String, values, says, rule)},\n',
      );
    }
    table.write('    states: [\n');
    for (final (i, f) in frames.indexed) {
      table.write(_state(f, _light[key]?[i]));
    }
    table.write('    ],\n  ),\n');
  }
  table.write('};\n');
  File(tableFile).writeAsStringSync('$table');

  final paths = StringBuffer(
    '// GENERATED by tool/showcase_data.dart. Do not edit.\n'
    '// dart format off\n'
    '\n'
    '/// The line drawings of the showcase, on a grid of 24: each its strokes, as\n'
    '/// SVG path data (`SvgPath` reads them). "table" and "child" are our own; the\n'
    '/// others are from Lucide (ISC), some of them from Feather (MIT):\n'
    '/// lib/licenses.dart.\n'
    'const showcaseDrawings = <String, List<String>>{\n',
  );
  for (final MapEntry(:key, :value) in drawings.entries) {
    paths.write('  ${_str(key)}: ${_strs(value)},\n');
  }
  paths.write('};\n');
  File(drawingsFile)
    ..createSync(recursive: true)
    ..writeAsStringSync('$paths');

  final states = rules.values.fold(
    0,
    (n, r) => n + (r['frames'] as List).length,
  );
  stdout.writeln(
    '${rules.length} rules, $states states, ${pictures.length} pictures, '
    '${drawings.length} drawings',
  );
}
