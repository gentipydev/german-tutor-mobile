import 'dart:math' as math;
import 'dart:ui';

/// Turns a stroke of the drawings' data into a [Path]: SVG path data (M, L,
/// H, V, C, S, Q, T, A and Z, upper case absolute and lower case relative,
/// as SVG reads them; numbers after a command repeat it, after M as L), or
/// one of three whole-stroke shorthands of the drawings' own:
///
/// - `O cx cy r`: a circle;
/// - `E cx cy rx ry`: an ellipse;
/// - `R x y w h r`: a box with round corners.
///
/// Arc flags are written as numbers of their own (`A 4 4 0 0 1 10 10`).
/// Anything it can't read throws a [FormatException]: the drawings' test
/// reads every stroke.
abstract final class SvgPath {
  static final _token = RegExp(
    r'[MmLlHhVvCcSsQqTtAaZzOER]|[-+]?(?:\d*\.\d+|\d+\.?)(?:[eE][-+]?\d+)?',
  );

  static Path parse(String data) {
    final tokens = [for (final m in _token.allMatches(data)) m.group(0)!];
    if (tokens.isEmpty) throw FormatException('an empty stroke', data);
    switch (tokens.first) {
      case 'O':
        final n = _numbers(tokens, 3, data);
        return Path()
          ..addOval(Rect.fromCircle(center: Offset(n[0], n[1]), radius: n[2]));
      case 'E':
        final n = _numbers(tokens, 4, data);
        return Path()..addOval(
          Rect.fromCenter(
            center: Offset(n[0], n[1]),
            width: 2 * n[2],
            height: 2 * n[3],
          ),
        );
      case 'R':
        final n = _numbers(tokens, 5, data);
        return Path()..addRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(n[0], n[1], n[2], n[3]),
            Radius.circular(n[4]),
          ),
        );
    }
    return _Reader(tokens, data).read();
  }

  static List<double> _numbers(List<String> tokens, int count, String data) {
    final numbers = [for (final t in tokens.skip(1)) double.tryParse(t)];
    if (numbers.length != count || numbers.contains(null)) {
      throw FormatException('"${tokens.first}" takes $count numbers', data);
    }
    return [for (final n in numbers) n!];
  }
}

class _Reader {
  _Reader(this.tokens, this.data);

  final List<String> tokens;
  final String data;
  final path = Path();
  var _i = 0;
  var _at = Offset.zero, _start = Offset.zero;

  /// The last curve's second control point (for S and T).
  Offset? _cubic, _quad;

  static const _counts = {
    'M': 2, 'L': 2, 'H': 1, 'V': 1, 'C': 6, 'S': 4, 'Q': 4, 'T': 2, //
    'A': 7, 'Z': 0,
  };

  bool get _number =>
      _i < tokens.length && !_counts.containsKey(tokens[_i].toUpperCase());

  double _next() {
    if (_i >= tokens.length) throw FormatException('a number missing', data);
    final n = double.tryParse(tokens[_i++]);
    if (n == null) throw FormatException('a number missing', data);
    return n;
  }

  Path read() {
    String? command;
    while (_i < tokens.length) {
      if (!_number) {
        command = tokens[_i++];
      } else if (command == null) {
        throw FormatException('numbers before a command', data);
      } else if (command == 'M') {
        command = 'L'; // numbers after M draw lines
      } else if (command == 'm') {
        command = 'l';
      }
      _one(command);
      if (command.toUpperCase() == 'Z' && _number) {
        throw FormatException('numbers after Z', data);
      }
    }
    return path;
  }

  void _one(String command) {
    final rel = command == command.toLowerCase();
    Offset point() {
      final p = Offset(_next(), _next());
      return rel ? _at + p : p;
    }

    switch (command.toUpperCase()) {
      case 'M':
        _at = _start = point();
        path.moveTo(_at.dx, _at.dy);
        _cubic = _quad = null;
      case 'L':
        _at = point();
        path.lineTo(_at.dx, _at.dy);
        _cubic = _quad = null;
      case 'H':
        final x = _next();
        _at = Offset(rel ? _at.dx + x : x, _at.dy);
        path.lineTo(_at.dx, _at.dy);
        _cubic = _quad = null;
      case 'V':
        final y = _next();
        _at = Offset(_at.dx, rel ? _at.dy + y : y);
        path.lineTo(_at.dx, _at.dy);
        _cubic = _quad = null;
      case 'C':
        final c1 = point(), c2 = point(), to = point();
        path.cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, to.dx, to.dy);
        _cubic = c2;
        _quad = null;
        _at = to;
      case 'S':
        final c1 = _cubic == null ? _at : _at * 2 - _cubic!;
        final c2 = point(), to = point();
        path.cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, to.dx, to.dy);
        _cubic = c2;
        _quad = null;
        _at = to;
      case 'Q':
        final c = point(), to = point();
        path.quadraticBezierTo(c.dx, c.dy, to.dx, to.dy);
        _quad = c;
        _cubic = null;
        _at = to;
      case 'T':
        final c = _quad == null ? _at : _at * 2 - _quad!;
        final to = point();
        path.quadraticBezierTo(c.dx, c.dy, to.dx, to.dy);
        _quad = c;
        _cubic = null;
        _at = to;
      case 'A':
        final rx = _next(), ry = _next(), rotation = _next();
        final large = _next() != 0, sweep = _next() != 0;
        final to = point();
        path.arcToPoint(
          to,
          radius: Radius.elliptical(rx.abs(), ry.abs()),
          rotation: rotation,
          largeArc: large,
          clockwise: sweep,
        );
        _at = to;
        _cubic = _quad = null;
      case 'Z':
        path.close();
        _at = _start;
        _cubic = _quad = null;
      default:
        throw FormatException('a command the drawings don\'t use: $command');
    }
  }
}

/// The lengths of [strokes], each and all together.
({List<double> each, double total}) strokeLengths(List<Path> strokes) {
  final each = [
    for (final path in strokes)
      path.computeMetrics().fold(0.0, (sum, m) => sum + m.length),
  ];
  return (each: each, total: each.fold(0.0, (a, b) => a + b));
}

/// When each of [lengths]' strokes is drawn, as parts of 0–1 of the whole
/// drawing's time, the way a hand draws: each stroke takes time by its
/// length (a short one never too little), and the pen lifts between strokes
/// for a moment.
List<({double start, double end})> handTimes(List<double> lengths) {
  final n = lengths.length;
  if (n == 0) return const [];
  final total = lengths.fold(0.0, (a, b) => a + b);
  // The pen's lifts: a little between strokes, never over a fifth of the
  // whole.
  final lifts = n == 1 ? 0.0 : math.min(0.2, 0.035 * (n - 1));
  final shares = [
    for (final l in lengths) math.max(total == 0 ? 1 / n : l / total, 0.03),
  ];
  final sum = shares.fold(0.0, (a, b) => a + b);
  final pause = n == 1 ? 0.0 : lifts / (n - 1);
  final out = <({double start, double end})>[];
  var t = 0.0;
  for (final (i, share) in shares.indexed) {
    final span = share / sum * (1 - lifts);
    out.add((start: t, end: i == n - 1 ? 1.0 : t + span));
    t += span + pause;
  }
  return out;
}
