import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/features/posts/application/chibi_painter.dart';
import 'package:mobile_app/features/posts/application/photo_renderer.dart';
import 'package:mobile_app/features/posts/application/sticker_shapes.dart';

void main() {
  testWidgets('export preserves transparent AI sticker background', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final recorder = ui.PictureRecorder();
      Canvas(
        recorder,
      ).drawCircle(const Offset(16, 16), 4, Paint()..color = Colors.red);
      final picture = recorder.endRecording();
      final source = await picture.toImage(32, 32);
      final png = await PhotoRenderer.render(source, PhotoFilter.original, '');
      final codec = await ui.instantiateImageCodec(png);
      final image = (await codec.getNextFrame()).image;
      final data = (await image.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      ))!;
      expect(data.getUint8(3), 0);
      image.dispose();
      codec.dispose();
      source.dispose();
      picture.dispose();
    });
  });
  testWidgets('export applies filter and visible text to square PNG', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      canvas.drawRect(
        const Rect.fromLTWH(0, 0, 32, 64),
        Paint()..color = Colors.red,
      );
      final picture = recorder.endRecording();
      final source = await picture.toImage(32, 64);
      final original = await PhotoRenderer.render(
        source,
        PhotoFilter.original,
        '',
      );
      final edited = await PhotoRenderer.render(
        source,
        PhotoFilter.mono,
        'Xin chào',
      );
      expect(edited, isNot(original));
      final codec = await ui.instantiateImageCodec(edited);
      final image = (await codec.getNextFrame()).image;
      expect(image.width, 1080);
      expect(image.height, 1080);
      final pixels = (await image.toByteData())!.buffer.asUint8List();
      expect(pixels[0], pixels[1]);
      expect(pixels[1], pixels[2]);
      image.dispose();
      codec.dispose();
      source.dispose();
      picture.dispose();
    });
  });
  test('filters are varied, labelled uniquely and every group is used', () {
    final labels = PhotoFilter.values.map((filter) => filter.label).toSet();
    expect(labels.length, PhotoFilter.values.length);
    for (final group in PhotoFilterGroup.values) {
      expect(
        PhotoFilter.values.where((filter) => filter.group == group),
        hasLength(greaterThanOrEqualTo(4)),
      );
    }
  });
  test('zero strength keeps the original colors', () {
    final identity = PhotoFilter.original.look.matrix(1);
    for (final filter in PhotoFilter.values) {
      final matrix = filter.look.matrix(0);
      for (var i = 0; i < 20; i++) {
        expect(matrix[i], closeTo(identity[i], 1e-9), reason: filter.name);
      }
    }
  });
  testWidgets('filters with overlays keep AI sticker background transparent', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final recorder = ui.PictureRecorder();
      Canvas(
        recorder,
      ).drawCircle(const Offset(16, 16), 4, Paint()..color = Colors.red);
      final picture = recorder.endRecording();
      final source = await picture.toImage(32, 32);
      for (final filter in PhotoFilter.values.where(
        (filter) => filter.look.hasEffects,
      )) {
        final png = await PhotoRenderer.render(source, filter, '');
        final codec = await ui.instantiateImageCodec(png);
        final image = (await codec.getNextFrame()).image;
        final data = (await image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        ))!;
        expect(data.getUint8(3), 0, reason: filter.name);
        image.dispose();
        codec.dispose();
      }
      source.dispose();
      picture.dispose();
    });
  });
  testWidgets('stickers are exported and every chibi style can be drawn', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final recorder = ui.PictureRecorder();
      Canvas(recorder).drawRect(
        const Rect.fromLTWH(0, 0, 32, 32),
        Paint()..color = Colors.white,
      );
      final picture = recorder.endRecording();
      final source = await picture.toImage(32, 32);
      final arts = <StickerArt>[
        for (final style in ChibiStyle.values)
          ChibiArt(ChibiLook(style: style)),
        for (final shape in StickerShape.values) ShapeArt(shape),
        const TextArt('Xin chào', Colors.pink),
      ];
      final plain = await PhotoRenderer.render(source, PhotoFilter.original, '');
      for (final art in arts) {
        final edited = await PhotoRenderer.render(
          source,
          PhotoFilter.original,
          '',
          stickers: [
            PhotoSticker(
              id: 1,
              art: art,
              center: const Offset(540, 540),
              size: 500,
            ),
          ],
        );
        expect(edited, isNot(plain));
      }
      source.dispose();
      picture.dispose();
    });
  });
  test('sticker hit area follows its rotation', () {
    const sticker = PhotoSticker(
      id: 1,
      art: ShapeArt(StickerShape.heart),
      center: Offset(500, 500),
      size: 400,
      angle: 3.14159265 / 4,
    );
    expect(sticker.contains(const Offset(500, 740)), isTrue);
    expect(sticker.contains(const Offset(620, 620)), isTrue);
    expect(sticker.contains(const Offset(690, 690)), isFalse);
  });
}
