import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../course/unit_clips.dart';
import '../course/unit_sound.dart';
import '../widgets/topics/hear_views.dart';
import 'appointment.dart';

/// The recording of one sentence, in the voice of whichever tutor says it:
/// `assets/audio/appointments/<name>.m4a`. Nobody's face follows it.
class AppointmentClip extends UnitClip {
  const AppointmentClip(String name, Duration length)
    : super(tutor: '', key: name, length: length);

  @override
  String get asset => 'audio/appointments/$key.m4a';
}

/// Which sentences of "Termin üben" the app can say. The backend sends with each
/// what its recording is called, and makes that name of the sentence itself
/// (app/appointments/sound.py); what there is, only the app knows, from the index
/// beside the recordings (tools/audio/build_clips.py). So a sentence that was
/// changed has no sound, never the wrong one.
class AppointmentClips {
  const AppointmentClips(this._clips);

  final Map<String, AppointmentClip> _clips;

  /// The app's, read as it starts.
  static AppointmentClips current = none;
  static const none = AppointmentClips({});
  static const index = 'assets/audio/appointments/index.json';

  static Future<AppointmentClips> load({AssetBundle? bundle}) async {
    try {
      final text = await (bundle ?? rootBundle).loadString(index, cache: false);
      return AppointmentClips(parse(jsonDecode(text)));
    } catch (e) {
      debugPrint('AppointmentClips: no index: $e');
      return none;
    }
  }

  static Map<String, AppointmentClip> parse(Object? json) {
    final clips = json is Map ? json['clips'] : null;
    return {
      if (clips is Map)
        for (final MapEntry(:key, :value) in clips.entries)
          if (key is String && value is Map && value['ms'] is int)
            key: AppointmentClip(
              key,
              Duration(milliseconds: value['ms'] as int),
            ),
    };
  }

  int get count => _clips.length;

  /// The recording of [said]; null: there is none.
  AppointmentClip? of(Said said) => _clips[said.sound];
}

/// The speaker beside a sentence: a tap says it, a second one stops it. Nothing
/// where it has no recording.
class SayIt extends StatelessWidget {
  const SayIt(this.said, {super.key});

  final Said said;

  /// Beside a line, not under it as in an exercise.
  static const side = 40.0;

  /// A tap on [said] itself does the same as one on its speaker; null where it has
  /// no recording.
  static VoidCallback? onTap(Said said) =>
      switch (AppointmentClips.current.of(said)) {
        final clip? => () => _tap(clip),
        null => null,
      };

  static void _tap(AppointmentClip clip) {
    final sound = UnitSound.current;
    unawaited(sound.playing.value == clip ? sound.stop() : sound.play(clip));
  }

  @override
  Widget build(BuildContext context) {
    final clip = AppointmentClips.current.of(said);
    if (clip == null) return const SizedBox.shrink();
    return ValueListenableBuilder(
      valueListenable: UnitSound.current.playing,
      builder: (context, playing, _) => HearButton(
        size: side,
        playing: playing == clip,
        onTap: () => _tap(clip),
      ),
    );
  }
}
