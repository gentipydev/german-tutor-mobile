/// The topic words' drawings (round 2, 2026-12-16), as data: each word's
/// strokes in the order a hand draws them, as SVG path data in the 64 × 64
/// box of `WordDrawings` (`SvgPath` reads them; `O cx cy r` is a circle,
/// `E cx cy rx ry` an ellipse, `R x y w h r` a box with round corners).
/// content.json names them by id; one missing here draws nothing.
///
/// Written by ~/tools/topics2_session/tools/drawings/to_dart.py from the
/// drawings' drafts; checked by test/topics/drawings_test.dart.
library;

const wordStrokes = <String, List<String>>{
  'appointment': [
    'M38 30 L38 15 C38 12.8 36.2 11 34 11 L9 11 C6.8 11 5 12.8 5 15 L5 43 C5 45.2 6.8 47 9 47 L30 47',
    'M13 7 L13 15',
    'M30 7 L30 15',
    'M5 20 L38 20',
    'M11 27 L15 27',
    'M19 27 L23 27',
    'M27 27 L31 27',
    'M11 34 L15 34',
    'M19 34 L23 34',
    'O 44 44 13',
    'M44 44 L44 36',
    'M44 44 L50 47',
  ],
  'change_trains': [
    'R 5 27 20 25 5',
    'R 8 31 14 8 2',
    'R 39 27 20 25 5',
    'R 42 31 14 8 2',
    'M4 57 L26 57',
    'M38 57 L60 57',
    'M15 21 C18 10 40 8 48 19',
    'M42 18 L48 19 L49 13',
  ],
  'coffee': [
    'M16 28 L18 45 C19 50 23 53 28 53 L36 53 C41 53 45 50 46 45 L48 28 Z',
    'M47.5 32 C54 31 56 39 50 43 C49 44 47 44 46 44',
    'M9 57 C20 60 44 60 55 57',
    'M26 22 C23 18 29 15 26 10',
    'M36 22 C33 18 39 15 36 10',
  ],
  'delay': [
    'O 26 37 18',
    'M26 37 L26 25',
    'M26 37 L34 41',
    'M43 12 L50 12',
    'M46.5 8.5 L46.5 15.5',
    'M53.5 10.5 L56 8 L56 17',
    'E 60.8 12.5 2.4 4.5',
  ],
  'house': [
    'M10 31 L32 12 L54 31',
    'M15 27 L15 52 L49 52 L49 27',
    'M28 52 L28 39 L36 39 L36 52',
    'R 19 31 6 6 1',
    'R 39 31 6 6 1',
  ],
  'pay': [
    'O 42 13 7',
    'O 42 13 3.5',
    'M42 24 L42 28',
    'M6 41 L16 41 C18.5 41 20.5 39.5 22.5 36.5 C24 34 27.5 34.5 27.3 38 L27 41 L49.5 41 C53.5 41 54 46.5 50 46.8 L37 48 C31 50 24 52.5 16.5 52.5 L6 52.5',
  ],
  'pretzel': [
    'M32 54 C14 54 8 42 12 30 C16 18 27 15 32 25 C37 15 48 18 52 30 C56 42 50 54 32 54',
    'M26 22 C29 33 36 42 47 51',
    'M38 22 C35 33 28 42 17 51',
  ],
  'train': [
    'R 16 8 32 40 9',
    'R 21 13 22 12 3',
    'O 23 39 2.2',
    'O 41 39 2.2',
    'M24 48 L19 57',
    'M40 48 L45 57',
    'M21 54 L43 54',
  ],
};
