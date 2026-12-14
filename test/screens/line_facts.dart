import 'package:german_tutor_mobile/widgets/tutor_character.dart';

/// Where things are in a tutor's onboarding recordings, read off each clip by
/// hand or by the re-timing tools: what onboarding_lines_test.dart holds that
/// tutor's line data against. By the clip's name; times are ms into it.
class LineFacts {
  const LineFacts({
    required this.bridgePause,
    required this.asks,
    required this.hisses,
    required this.sentences,
    required this.gestures,
  });

  /// The pause at the bridge's colon.
  final (int, int) bridgePause;

  /// Each question's last word's stressed vowel: "kennenLERnen" (its k
  /// borrows the e), "DEUTSCH" (eu), "NUTzen" (its n), "LIEBsten" (its l).
  final Map<String, (int, TutorViseme)> asks;

  /// Hisses the mouth shapes, e.g. the v (said f) of "Bevor", the f of
  /// "Perfekt", the sch of "Schritt", the ch of "echten", the ss of "Fluss",
  /// the s of "Detail"'s "ins".
  final Map<String, List<int>> hisses;

  /// Where each line's next sentence starts (its first key): a blink before
  /// it belongs to the sentence before. Lines not here are one sentence.
  final Map<String, List<int>> sentences;

  /// Each reply's one gesture, and the key of the stressed syllable it lands
  /// on. The replies not here are Proud's: Proud nods by itself.
  final Map<String, (TutorGesture, int)> gestures;
}

/// By the tutor's id.
const lineFacts = <String, LineFacts>{
  'nico': LineFacts(
    bridgePause: (1170, 1720),
    asks: {
      'bridge': (2500, TutorViseme.wide),
      'level': (1980, TutorViseme.round),
      'goals': (1950, TutorViseme.tongue),
      'style': (1190, TutorViseme.tongue),
    },
    hisses: {
      'bridge': [140, 760, 1910, 2170, 2450],
      'level': [1200],
      'goals': [1260],
      'style': [690],
      'level_a0': [130, 1030, 1960, 2300],
      'level_a1': [1200, 3490, 4010],
      'level_a2': [230, 1960],
      'level_b1': [2300, 2570, 3180, 3490],
      'level_b2': [2070, 3130, 3810],
      'level_c1': [2200, 2350, 3430],
      'goals_reply_a': [1220, 1930, 2630, 3130],
      'goals_reply_b': [250, 1840, 2510, 3560, 5670],
      'goals_reply_c': [190, 420, 1520, 2130, 3260, 5040],
      'closing': [1200, 1920, 3010, 3960, 6110],
      'closing_a0': [170, 1370, 5110, 5800, 6430],
      'closing_a1': [1370, 2020, 3670, 4200, 6040],
      'closing_a2': [200, 1460, 2350, 4540, 5270],
      'closing_b1': [1310, 1980, 3560, 4840, 5080, 5570],
      'closing_b2': [1540, 2250, 3810, 4720, 6230, 6400],
      'closing_c1': [1670, 3930, 4900, 5830],
    },
    sentences: {
      'goals_reply_a': [1000],
      'goals_reply_b': [1230, 4550],
      'goals_reply_c': [1310, 3860],
      'closing': [5020],
      'closing_a0': [2910],
      'closing_a1': [2790],
      'closing_a2': [2950],
      'closing_b1': [2650],
      'closing_b2': [2990],
      'closing_c1': [3040],
    },
    gestures: {
      'level_a0': (TutorGesture.nod, 2020), // entSPANNT (p)
      'level_a1': (TutorGesture.nod, 2950), // SCHRITT
      'level_a2': (TutorGesture.nod, 1870), // ECHten
      'level_b1': (TutorGesture.nod, 2290), // FLUSS
      'level_b2': (TutorGesture.nod, 2510), // TEMpo
      'goals_reply_a': (TutorGesture.browFlash, 40), // SUper
      'goals_reply_b': (TutorGesture.browFlash, 430), // klAR
      'goals_reply_c': (TutorGesture.browFlash, 50), // GUT
      'closing': (TutorGesture.nod, 5890), // LOSlegen
      'closing_a0': (TutorGesture.nod, 5110), // entSPANNT (s)
      'closing_a1': (TutorGesture.nod, 4200), // SCHRITT
      'closing_a2': (TutorGesture.nod, 4460), // ECHten
      'closing_b1': (TutorGesture.nod, 4850), // FLUSS
      'closing_b2': (TutorGesture.nod, 5240), // TEMpo
    },
  ),
  'emma': LineFacts(
    bridgePause: (1310, 1860),
    asks: {
      'bridge': (2610, TutorViseme.wide),
      'level': (2160, TutorViseme.round),
      'goals': (1880, TutorViseme.tongue),
      'style': (980, TutorViseme.tongue),
    },
    hisses: {
      'bridge': [140, 800, 2000, 2270, 2560],
      'level': [1200],
      'goals': [1320],
      'style': [510],
      'level_a0': [200, 1240, 2150, 2430],
      'level_a1': [1140, 3800, 4430],
      'level_a2': [230, 2390],
      'level_b1': [2530, 2820, 3520, 3860],
      'level_b2': [2300, 3550, 4310],
      'level_c1': [2580, 2800, 4270],
      'goals_reply_a': [1310, 2020, 2770, 3480],
      'goals_reply_b': [260, 1980, 2690, 3970, 6400],
      'goals_reply_c': [230, 550, 1650, 2460, 3820, 5730],
      'closing': [1360, 2190, 3460, 4610, 6900],
      'closing_a0': [200, 1550, 5740, 6440, 7290],
      'closing_a1': [1550, 2420, 4090, 4710, 6780],
      'closing_a2': [250, 1740, 2610, 4860, 5660],
      'closing_b1': [1490, 2390, 4230, 5680, 5910, 6610],
      'closing_b2': [1820, 2580, 4300, 5330, 6770, 6980],
      'closing_c1': [1790, 4340, 5220, 6340],
    },
    sentences: {
      'goals_reply_a': [1110],
      'goals_reply_b': [1270, 5000],
      'goals_reply_c': [1400, 4480],
      'closing': [5780],
      'closing_a0': [3190],
      'closing_a1': [3090],
      'closing_a2': [3340],
      'closing_b1': [3200],
      'closing_b2': [3410],
      'closing_c1': [3460],
    },
    gestures: {
      'level_a0': (TutorGesture.nod, 2210), // entSPANNT (p)
      'level_a1': (TutorGesture.nod, 3060), // SCHRITT
      'level_a2': (TutorGesture.nod, 2310), // ECHten
      'level_b1': (TutorGesture.nod, 2530), // FLUSS
      'level_b2': (TutorGesture.nod, 2710), // TEMpo
      'goals_reply_a': (TutorGesture.browFlash, 50), // SUper
      'goals_reply_b': (TutorGesture.browFlash, 480), // klAR
      'goals_reply_c': (TutorGesture.browFlash, 60), // GUT
      'closing': (TutorGesture.nod, 6700), // LOSlegen
      'closing_a0': (TutorGesture.nod, 5750), // entSPANNT (s)
      'closing_a1': (TutorGesture.nod, 4710), // SCHRITT
      'closing_a2': (TutorGesture.nod, 4760), // ECHten
      'closing_b1': (TutorGesture.nod, 5680), // FLUSS
      'closing_b2': (TutorGesture.nod, 5890), // TEMpo
    },
  ),
};
