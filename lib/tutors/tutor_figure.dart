import 'package:flutter/widgets.dart';

/// How a tutor is drawn: their Rive file, and how big and where their face
/// sits in the box every tutor shares (`TutorStage`).
///
/// Every file keeps the same contract (the artboard `Character `, its state
/// machine, the view model's properties and triggers), so `TutorCharacter`
/// drives them all the same way and knows nothing else about who it draws.
///
/// [scale] and [offset] bring a face that was drawn bigger, smaller or off
/// the middle to the size and eye line of the others: going from one tutor
/// to the next then reads as turning to another person, never as a jump.
@immutable
class TutorFigure {
  const TutorFigure(this.asset, {this.scale = 1, this.offset = Offset.zero});

  /// The face every page shows unless it's told otherwise.
  static const nico = TutorFigure('assets/rive/tutor_character.riv');

  /// The Rive file.
  final String asset;

  /// This much bigger than drawn, about the middle of the artboard.
  final double scale;

  /// Moved this far, in artboard units, once scaled.
  final Offset offset;

  /// Drawn in its box as it is in the file.
  bool get asDrawn => scale == 1 && offset == Offset.zero;

  @override
  bool operator ==(Object other) =>
      other is TutorFigure &&
      other.asset == asset &&
      other.scale == scale &&
      other.offset == offset;

  @override
  int get hashCode => Object.hash(asset, scale, offset);
}
