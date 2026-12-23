// The drawings of Wohin oder wo? (2026-12-23): every part of every place has
// an edge that can be crossed and a room that can be filled, every thing fits
// into every one of them, and the two lines say what they are for.
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/grammar/place.dart';
import 'package:german_tutor_mobile/widgets/grammar/place/place_picture.dart';
import 'package:german_tutor_mobile/widgets/grammar/place/place_scene.dart';

/// Every picture there is: a place, one of its parts.
final scenes = [
  for (final place in PlaceSite.values)
    for (final relation in PlaceRelation.values)
      if (PlaceScene.of(place, relation) case final scene?)
        (place: place, relation: relation, scene: scene),
];

/// The middle of [thing] at [x] of its way in [scene].
Offset middleOf(PlaceScene scene, PlaceThing thing, double x) =>
    scene.footOf(thing, x).translate(0, -ThingDrawing.of(thing).height / 2);

void main() {
  test('twelve pictures: one for every part a place has, and for no other', () {
    expect(scenes, hasLength(12));
    for (final place in PlaceSite.values) {
      for (final relation in PlaceRelation.values) {
        expect(
          PlaceScene.of(place, relation) != null,
          place.parts.contains(relation),
          reason: '${place.name} ${relation.wire}',
        );
      }
    }
  });

  test('the five things are drawn from their foot up, and only the ball '
      'rolls', () {
    for (final thing in PlaceThing.values) {
      final drawing = ThingDrawing.of(thing);
      expect(drawing.still, isNotEmpty, reason: thing.name);
      // On its foot: nothing under it, and about as far to both sides.
      expect(drawing.bounds.bottom, closeTo(0, 1), reason: thing.name);
      expect(drawing.height, inInclusiveRange(12, 40), reason: thing.name);
      expect(drawing.bounds.width, inInclusiveRange(14, 40));
      expect(drawing.bounds.center.dx.abs(), lessThan(6), reason: thing.name);
      expect(drawing.rolls, thing == PlaceThing.ball);
    }
    // Once round is its own girth along the way.
    expect(PlaceScene.turnAt(14 * 2 * 3.14159), closeTo(2 * 3.14159, 0.001));
  });

  for (final (:place, :relation, :scene) in scenes) {
    group('${place.name}, ${relation.wire}', () {
      test('the way goes from left to right, begins outside and ends '
          'inside or beyond', () {
        for (var i = 1; i < scene.rail.length; i++) {
          expect(scene.rail[i].dx, greaterThanOrEqualTo(scene.rail[i - 1].dx));
        }
        expect(scene.least, lessThanOrEqualTo(24));
        final walk = scene.walk();
        expect(walk.at, PlaceScene.start);
        expect(walk.inside, isFalse);
        expect(walk.isInside(scene.near), isFalse);
        expect(scene.near, greaterThan(PlaceScene.start));
        // Its place inside, and to and fro about it.
        for (final x in [scene.rest - scene.sway, scene.rest + scene.sway]) {
          expect(walk.isInside(x), isTrue, reason: '$x');
          expect(x, lessThanOrEqualTo(scene.most));
        }
        // A whole to and fro makes it the dative, also after a rest.
        expect(2 * scene.sway, greaterThan(PlaceWalk.again));
        switch (scene.to) {
          case final to?:
            expect(scene.most, greaterThan(to + 20));
          case null:
            expect(walk.isInside(scene.most), isTrue);
        }
        expect(scene.most, lessThanOrEqualTo(PlaceScene.box.width - 20));
      });

      test('the edge is where the room begins: a thing\'s middle is in it '
          'just after, and not just before', () {
        final room = scene.zone;
        for (final thing in PlaceThing.values) {
          final why = thing.name;
          expect(
            room.contains(middleOf(scene, thing, scene.from + 6)),
            isTrue,
            reason: '$why, in',
          );
          expect(
            room.contains(middleOf(scene, thing, scene.from - 16)),
            isFalse,
            reason: '$why, out',
          );
          for (final x in [
            scene.rest - scene.sway,
            scene.rest,
            scene.rest + scene.sway,
          ]) {
            expect(
              room.contains(middleOf(scene, thing, x)),
              isTrue,
              reason: '$why at $x',
            );
          }
          expect(
            room.contains(middleOf(scene, thing, PlaceScene.start)),
            isFalse,
          );
          expect(room.contains(middleOf(scene, thing, scene.near)), isFalse);
          // All of it has room there: nothing sticks out at the top.
          final top =
              scene.footOf(thing, scene.rest).dy -
              ThingDrawing.of(thing).height;
          expect(
            top,
            greaterThanOrEqualTo(room.getBounds().top - 1),
            reason: why,
          );
          expect(top, greaterThanOrEqualTo(0), reason: why);
        }
      });

      test('one line goes over the edge and ends inside, the other stays '
          'inside all the way', () {
        final room = scene.zone.getBounds();
        for (final thing in PlaceThing.values) {
          Offset at(Path path, double t) {
            final metric = path.computeMetrics().single;
            return metric.getTangentForOffset(metric.length * t)!.position;
          }

          final into = scene.signOf(PlaceCase.accusative, thing);
          expect(at(into, 0).dx, lessThan(room.left), reason: thing.name);
          expect(at(into, 1).dx, greaterThan(room.left + 20));
          expect(at(into, 1).dx, lessThan(room.right));
          final inside = scene.signOf(PlaceCase.dative, thing);
          for (final t in [0.0, 0.5, 1.0]) {
            expect(
              at(inside, t).dx,
              inInclusiveRange(room.left, room.right),
              reason: thing.name,
            );
          }
          // Over the thing, and on the picture.
          final box = Offset.zero & PlaceScene.box;
          for (final sign in [into, inside]) {
            final bounds = sign.getBounds();
            expect(box.contains(bounds.topLeft), isTrue, reason: thing.name);
            expect(box.contains(bounds.bottomRight), isTrue);
            expect(
              at(sign, 1).dy,
              lessThan(middleOf(scene, thing, at(sign, 1).dx).dy),
            );
          }
          // From the far side, where it can come in there.
          if (scene.to case final to?) {
            final back = scene.signOf(
              PlaceCase.accusative,
              thing,
              fromLeft: false,
            );
            expect(at(back, 0).dx, greaterThan(to));
            expect(at(back, 1).dx, lessThan(to - 20));
          }
        }
      });

      test('a small picture shows the place, the last steps to it and both '
          'lines; the one to play with all of the way', () {
        for (final thing in PlaceThing.values) {
          final drawing = ThingDrawing.of(thing);
          for (final aspect in [
            PlacePictureView.small,
            PlacePictureView.wide,
          ]) {
            final window = scene.windowOf(thing, aspect);
            expect(window.width / window.height, closeTo(aspect, 0.001));
            for (final part in [
              scene.bounds,
              drawing.bounds.shift(scene.footOf(thing, scene.near)),
              drawing.bounds.shift(
                scene.footOf(thing, scene.rest + scene.sway),
              ),
              scene.signOf(PlaceCase.accusative, thing).getBounds(),
              scene.signOf(PlaceCase.dative, thing).getBounds(),
            ]) {
              expect(
                window.inflate(1).contains(part.topLeft) &&
                    window.inflate(1).contains(part.bottomRight),
                isTrue,
                reason: '${thing.name} $aspect: $part in $window',
              );
            }
          }
          final whole = scene.wholeOf(thing);
          expect(whole.left, 0);
          expect(whole.width, PlaceScene.box.width);
          expect(whole.bottom, greaterThan(PlaceScene.floor));
          for (final x in [
            scene.least,
            PlaceScene.start,
            scene.rest,
            scene.most,
          ]) {
            final at = drawing.bounds.shift(scene.footOf(thing, x));
            expect(at.top, greaterThanOrEqualTo(whole.top), reason: thing.name);
            expect(
              at.left,
              greaterThanOrEqualTo(0),
              reason: '${thing.name} $x',
            );
            expect(at.right, lessThanOrEqualTo(whole.right));
          }
          expect(scene.bounds.top, greaterThanOrEqualTo(whole.top));
        }
      });
    });
  }

  test('a bird flies low where the others walk, and sits down where they '
      'stand on something', () {
    final under = PlaceScene.of(PlaceSite.table, PlaceRelation.under)!;
    expect(
      under.footOf(PlaceThing.bird, 100).dy,
      lessThan(under.footOf(PlaceThing.mouse, 100).dy - 10),
    );
    final on = PlaceScene.of(PlaceSite.table, PlaceRelation.on)!;
    expect(
      on.footOf(PlaceThing.bird, on.rest),
      on.footOf(PlaceThing.cat, on.rest),
    );
    // Through the air everything has its middle on the line.
    final over = PlaceScene.of(PlaceSite.house, PlaceRelation.over)!;
    expect(
      middleOf(over, PlaceThing.bird, 100).dy,
      closeTo(middleOf(over, PlaceThing.ball, 100).dy, 0.001),
    );
  });

  test('behind a place a thing is still there: that place stands in front of '
      'it', () {
    expect(
      {
        for (final (:place, :relation, :scene) in scenes)
          if (scene.hides) (place, relation),
      },
      {
        (PlaceSite.cupboard, PlaceRelation.behind),
        (PlaceSite.house, PlaceRelation.behind),
      },
    );
  });

  test('how far the place has a thing: half as its middle is over the edge, '
      'nothing just before, all of it just after', () {
    for (final (place: _, relation: _, :scene) in scenes) {
      expect(PlacePose.insideAt(scene, scene.from - 6), 0);
      expect(PlacePose.insideAt(scene, scene.from), 0.5);
      expect(PlacePose.insideAt(scene, scene.from + 6), 1);
      expect(PlacePose.insideAt(scene, scene.rest), 1);
      expect(PlacePose.insideAt(scene, scene.from - 2), inExclusiveRange(0, 0.5));
      if (scene.to case final to?) {
        expect(PlacePose.insideAt(scene, to + 12), 0);
      }
      // Standing still, each says what happened in it.
      final into = PlacePose.said(scene, PlaceWay.into);
      final inside = PlacePose.said(scene, PlaceWay.inside);
      expect(into.sign, PlaceCase.accusative);
      expect(inside.sign, PlaceCase.dative);
      expect([
        into.drawn,
        inside.drawn,
        into.inside,
        inside.inside,
      ], everyElement(1));
    }
  });
}
