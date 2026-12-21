import 'scene.dart';
import 'word_change.dart';

/// How a rule moves on its stage (2026-12-21): what its small drawing in the
/// list of rules shows. Read from its scene, so a new card brings its own.
enum RuleMotion {
  /// Words trade places around one that stands still (verb second).
  trade,

  /// A bracket holds two words apart (kann … schwimmen).
  bracket,

  /// A word's ending rolls over (wohne, wohnst).
  ending,

  /// Something docks onto the front of a word (ein, kein).
  docking,

  /// A line runs from the word that decides to the one it decides (mit dem).
  link,

  /// Nouns take their article's colour.
  article,

  /// One word stands for another (am Montag, im Mai).
  swap;

  static RuleMotion of(RuleScene scene) {
    final signs = [for (final f in scene.frames) ?f.show?.sign];
    return switch (_most(signs)) {
      RuleSign.place => trade,
      RuleSign.bracket => bracket,
      RuleSign.link => link,
      RuleSign.article => article,
      RuleSign.light || null => _most(_changes(scene)) ?? swap,
    };
  }

  /// What happens to the words that light, from one state to the next: to
  /// those that stay the same word in part. (Another word in its place, "Ich"
  /// and "Du" before a verb, says nothing of the rule where there are such.)
  static List<RuleMotion> _changes(RuleScene scene) {
    final out = <RuleMotion>[];
    for (var i = 1; i < scene.frames.length; i++) {
      final before = scene.frames[i - 1], now = scene.frames[i];
      for (final shown in now.show?.words ?? const <ShownWord>[]) {
        final parts = now.whole[shown.at];
        for (final (n, part) in parts.indexed) {
          final word = now.words[part];
          final at = before.indexOf(word.id);
          if (at < 0) {
            // A part that comes and is written before another ("ge-macht").
            if (word.joins) out.add(docking);
            continue;
          }
          final was = before.words[at].text;
          if (was == word.text) continue;
          // A part of its own at the word's end ("neue-r").
          if (n > 0) {
            out.add(ending);
            continue;
          }
          final change = WordChange.of(was, word.text);
          final kept = change.kept.fold(0, (sum, k) => sum + k.length);
          if (kept < 2 || 2 * kept < bareWord(word.text).length) continue;
          out.add(
            change.kept.first.to == 0
                ? ending
                : change.gone.isEmpty
                ? docking
                : swap,
          );
        }
      }
    }
    return out;
  }

  /// The one there is most of, the first of them where there are several.
  static T? _most<T>(List<T> all) {
    T? best;
    var most = 0;
    for (final one in all.toSet()) {
      final n = all.where((x) => x == one).length;
      if (n > most) {
        best = one;
        most = n;
      }
    }
    return best;
  }
}
