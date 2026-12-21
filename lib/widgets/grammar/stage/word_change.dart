import 'dart:math' as math;

/// Letters that stay as a word turns into another: [length] of them, from
/// [from] in the old word, [to] in the new one.
typedef KeptLetters = ({int from, int to, int length});

/// Letters that go, or come: a range of the word they are in.
typedef LetterRange = ({int from, int to});

/// How one word turns into another, letter by letter, so that only what
/// changes moves: "wohne" → "wohnst" keeps "wohn", and "e" rolls over into
/// "st"; "machen" → "gemacht" keeps "mach", with "ge" and "t" docking on;
/// "ein" → "kein" keeps it all. Two words with little in common ("gut" →
/// "besser") roll over whole. A letter that only turns into its capital, or
/// back ("heute" → "Heute"), stays too: it changes where it stands.
///
/// Pure, and the same for the same two words: nobody has to write down what
/// rolls.
class WordChange {
  const WordChange._(this.kept, this.gone, this.come);

  factory WordChange.of(String before, String after) {
    if (before == after) {
      return WordChange._(
        [(from: 0, to: 0, length: before.length)],
        const [],
        const [],
      );
    }
    final kept = _keptOf(before, after);
    return WordChange._(
      kept,
      _between(before.length, [for (final k in kept) (k.from, k.length)]),
      _between(after.length, [for (final k in kept) (k.to, k.length)]),
    );
  }

  /// What stays, in order.
  final List<KeptLetters> kept;

  /// What goes (of the old word) and what comes (of the new one).
  final List<LetterRange> gone, come;

  /// Under this share of letters in common a word rolls over whole.
  static const alike = 0.5;

  static List<KeptLetters> _keptOf(String before, String after) {
    if (before.isEmpty || after.isEmpty) return const [];
    final a = before.toLowerCase(), b = after.toLowerCase();
    // The longest common subsequence, as runs of neighbours.
    final n = a.length, m = b.length;
    final best = List.generate(n + 1, (_) => List.filled(m + 1, 0));
    for (var i = n - 1; i >= 0; i--) {
      for (var j = m - 1; j >= 0; j--) {
        best[i][j] = a[i] == b[j]
            ? best[i + 1][j + 1] + 1
            : math.max(best[i + 1][j], best[i][j + 1]);
      }
    }
    if (2 * best[0][0] / (n + m) < alike) return const [];
    final runs = <KeptLetters>[];
    var i = 0, j = 0;
    while (i < n && j < m) {
      if (a[i] == b[j] && best[i][j] == best[i + 1][j + 1] + 1) {
        final last = runs.isEmpty ? null : runs.last;
        if (last != null &&
            last.from + last.length == i &&
            last.to + last.length == j) {
          runs.last = (from: last.from, to: last.to, length: last.length + 1);
        } else {
          runs.add((from: i, to: j, length: 1));
        }
        i++;
        j++;
      } else if (best[i + 1][j] >= best[i][j + 1]) {
        i++;
      } else {
        j++;
      }
    }
    // A single letter in the middle isn't worth holding on to: it would only
    // drift. At the start of both words or at their end it is.
    return [
      for (final run in runs)
        if (run.length > 1 ||
            (run.from == 0 && run.to == 0) ||
            (run.from == n - 1 && run.to == m - 1))
          run,
    ];
  }

  static List<LetterRange> _between(int length, List<(int, int)> kept) {
    final out = <LetterRange>[];
    var at = 0;
    for (final (from, count) in kept) {
      if (from > at) out.add((from: at, to: from));
      at = from + count;
    }
    if (at < length) out.add((from: at, to: length));
    return out;
  }
}
