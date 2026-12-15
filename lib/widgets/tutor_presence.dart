import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../tutors/tutor.dart';
import '../tutors/tutors.dart';
import 'tutor_character.dart';
import 'tutor_placement.dart';

/// Nico as he goes from page to page: one face, one gaze, one mouth and one
/// glow, shared by the pages that show him, so a page can hand him to the
/// next exactly as he is.
///
/// Or Emma: [tutor] says who it is, and every page takes what differs from
/// there (the face it draws, the recordings and what's timed to them, the
/// name in its texts). The pages' code and comments go on calling the tutor
/// Nico and "he", after the first one.
///
/// A page puts [face] on its [TutorCharacter] and drives him through
/// [look] and [lipSync]. When the next page builds its own
/// `TutorCharacter(key: face)` in the same frame the first one leaves
/// (`PageSwitch`), Flutter moves the face itself across: the same Rive
/// instance, mid-expression, mid-blink and mid-breath. [look] keeps where
/// he's looking, [glowDrift] keeps his glow leaning the same way, and
/// [handedOverMood] tells the next page the mood he arrives in, so nothing on
/// his face changes as the pages swap.
///
/// Only one page may show [face] at a time: two `TutorCharacter`s with the
/// same key would be two Nicos, which Flutter refuses.
class TutorPresence {
  TutorPresence({Tutor? tutor}) : tutor = tutor ?? Tutors.nico {
    look.addListener(_lean);
  }

  /// Who it is: the same one for the presence's whole life.
  final Tutor tutor;

  /// His glow leans at most this share of its size toward where he looks.
  static const driftShare = 0.06;

  /// Goes on the page's [TutorCharacter].
  late final face = GlobalKey(debugLabel: tutor.name);

  /// Where he looks. Each page sets it up as it needs (idle glances, tilt).
  final look = TutorLook(autoGlances: false);

  /// His mouth, for the voices he speaks with.
  final lipSync = TutorLipSync();

  /// How far his glow leans toward his look, for `AmbientGlow.drift`.
  ValueListenable<Offset> get glowDrift => _glowDrift;
  final _glowDrift = ValueNotifier(Offset.zero);

  /// How much his voice lights his glow, 0–1, for `AmbientGlow.level`: kept
  /// by the page showing him (`VoiceGlowFollower`), shared so that it
  /// carries on unchanged from page to page.
  final voiceGlow = ValueNotifier<double>(0);

  /// The mood the page handing him over left him in, for the next page to
  /// start from; null when no page has. The next page takes it (and clears
  /// it) as it opens.
  TutorMood? handedOverMood;

  /// Where the page handing him over left him: in the portrait (the menu,
  /// the settings, the notebook keep him there from one to the next), or on
  /// the stage (null, as every other page has him). The next page takes it
  /// (and clears it) as it opens.
  TutorPlace? handedOverPlace;

  void _lean() => _glowDrift.value = Offset(look.x, -look.y) * driftShare;

  void dispose() {
    look
      ..removeListener(_lean)
      ..dispose();
    lipSync.dispose();
    _glowDrift.dispose();
    voiceGlow.dispose();
  }
}
