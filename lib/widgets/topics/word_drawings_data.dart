/// The topic words' drawings (round 2, 2026-12-16), as data: each word's
/// strokes in the order a hand draws them, as SVG path data in the 64 × 64
/// box of `WordDrawings` (`SvgPath` reads them; `O cx cy r` is a circle,
/// `E cx cy rx ry` an ellipse, `R x y w h r` a box with round corners).
/// content.json names them by id; one missing here draws nothing.
library;

const wordStrokes = <String, List<String>>{};
