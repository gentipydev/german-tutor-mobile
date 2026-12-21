// How pictures are compared where they weren't made (GitHub's Linux
// runners): letters with other edges are the same picture; a word that moved,
// a colour that changed or a picture of another size is not.
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'elsewhere.dart';

/// A word of ten letters on a page, [at] so many points from the left, its
/// edges [soft] or not.
Future<Uint8List> page({
  double at = 40,
  Color ink = const Color(0xFF1B1B1F),
  double soft = 0,
  double width = 390,
}) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)..scale(3);
  canvas.drawColor(const Color(0xFFF7F5F2), BlendMode.src);
  final paint = Paint()..color = ink;
  if (soft > 0) paint.maskFilter = MaskFilter.blur(BlurStyle.normal, soft);
  for (var i = 0; i < 10; i++) {
    canvas.drawRect(Rect.fromLTWH(at + 9.0 * i, 60, 4, 14), paint);
  }
  final image = await recorder.endRecording().toImage((width * 3).round(), 600);
  final png = await image.toByteData(format: ui.ImageByteFormat.png);
  return png!.buffer.asUint8List();
}

void main() {
  testWidgets('the same page, its letters drawn with softer edges', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final kept = await page();
      expect(await AlikePictures.alike(await page(), kept), isTrue);
      expect(await AlikePictures.alike(await page(soft: 0.4), kept), isTrue);
    });
  });

  testWidgets('a word that moved, another colour, another size', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final kept = await page();
      expect(await AlikePictures.alike(await page(at: 52), kept), isFalse);
      expect(
        await AlikePictures.alike(
          await page(ink: const Color(0xFFC94F4F)),
          kept,
        ),
        isFalse,
      );
      expect(await AlikePictures.alike(await page(width: 360), kept), isFalse);
    });
  });
}
