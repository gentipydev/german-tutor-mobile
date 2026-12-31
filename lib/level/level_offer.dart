import 'package:flutter/foundation.dart';

import '../learner/learner_profile.dart';

/// Which way a suggested level lies.
enum LevelStep {
  up,
  down,

  /// Down again, to where they were before they tried a higher one.
  back,
}

/// Another level, suggested to the learner after several conversations that
/// were too easy or too hard: the backend works it out (`app/level_offer/`),
/// the tutor's page asks (`LevelCard`). It never changes by itself.
@immutable
class LevelOffer {
  const LevelOffer({
    required this.kind,
    required this.level,
    required this.to,
    required this.name,
  });

  /// Null for one this app can't show: the backend knows a level more (C2),
  /// and may know another way some day.
  static LevelOffer? fromJson(Object? json) {
    if (json is! Map) return null;
    final kind = LevelStep.values.asNameMap()[json['kind']];
    final level = CefrLevel.fromWire(json['level']);
    final to = CefrLevel.fromWire(json['to']);
    final name = json['name'];
    if (kind == null || level == null || to == null || name is! String) {
      return null;
    }
    return _of(kind, level, to, name);
  }

  /// One that no conversation led to, to look at the card and try it out
  /// (`Env.levelOffer`): "up", "down" or "back" for the next level that way,
  /// or a level of one's choice behind it ("up B1").
  static LevelOffer? tryOut(String wish, CefrLevel level) {
    final [way, ...where] = wish.trim().split(RegExp(r'\s+'));
    final kind = LevelStep.values.asNameMap()[way.toLowerCase()];
    if (kind == null) return null;
    final next = level.index + (kind == LevelStep.up ? 1 : -1);
    final to = switch (where) {
      [final named, ...] => CefrLevel.fromWire(named.toUpperCase()),
      _ when next < 0 => null,
      _ => CefrLevel.values.elementAtOrNull(next),
    };
    return to == null ? null : _of(kind, level, to, '');
  }

  /// (Up has to be up: a card must never say what isn't so.)
  static LevelOffer? _of(
    LevelStep kind,
    CefrLevel level,
    CefrLevel to,
    String name,
  ) => (kind == LevelStep.up ? to.index > level.index : to.index < level.index)
      ? LevelOffer(kind: kind, level: level, to: to, name: name)
      : null;

  final LevelStep kind;

  /// The level they have, and the suggested one.
  final CefrLevel level, to;

  /// The backend's name for it: the same as long as it is the same one. Their
  /// answer says it.
  final String name;

  bool get isTryOut => name.isEmpty;

  /// Whether it still stands for the learner ([me], as `/v1/me` has them):
  /// they are at the level it speaks of, and haven't answered it.
  bool standsFor(Map<String, dynamic>? me) {
    if (me == null || CefrLevel.fromWire(me['level']) != level) return false;
    final preferences = me['preferences'];
    final said = preferences is Map ? preferences['level_offer'] : null;
    return isTryOut || !(said is Map && said['offer'] == name);
  }

  /// What they said, as a `PATCH /v1/me` body; with a yes the level goes in the
  /// same one. Null: nothing to save. (One to try out is no suggestion of the
  /// backend's: its yes is a level set by hand.)
  Map<String, Object?>? answer({required bool taken}) => isTryOut
      ? (taken ? {'level': to.wire} : null)
      : {
          if (taken) ...{'level': to.wire, 'level_source': 'tutor'},
          'preferences': {
            'level_offer': {'offer': name, 'taken': taken},
          },
        };
}
