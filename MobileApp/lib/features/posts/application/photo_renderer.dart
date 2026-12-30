import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'photo_filters.dart';
import 'photo_stickers.dart';

export 'photo_filters.dart';
export 'photo_stickers.dart';

class PhotoRenderer {
  static const dimension = 1080;
  static void paint(
    Canvas canvas,
    Size size,
    ui.Image image,
    PhotoFilter filter,
    String text, {
    double strength = 1,
    List<PhotoSticker> stickers = const [],
    FilterQuality quality = FilterQuality.high,
  }) {
    canvas.save();
    canvas.scale(size.width / dimension, size.height / dimension);
    const target = Rect.fromLTWH(0, 0, 1080, 1080);
    canvas.clipRect(target);
    // Keep the alpha channel of AI stickers when exporting PNG.
    final side = image.width < image.height
        ? image.width.toDouble()
        : image.height.toDouble();
    final crop = Rect.fromLTWH(
      (image.width - side) / 2,
      (image.height - side) / 2,
      side,
      side,
    );
    _paintPhoto(canvas, image, crop, target, filter.look, strength, quality);
    for (final sticker in stickers) {
      // Chibi thay cho người trong ảnh nên đổi màu theo filter; sticker thường
      // thì giữ màu gốc cho nổi bật.
      final tinted =
          sticker.art is ChibiArt && filter != PhotoFilter.original;
      if (tinted) {
        canvas.saveLayer(
          target,
          Paint()
            ..colorFilter = ColorFilter.matrix(filter.look.matrix(strength)),
        );
      }
      sticker.paint(canvas);
      if (tinted) canvas.restore();
    }
    if (text.trim().isNotEmpty) {
      final painter = TextPainter(
        text: TextSpan(
          text: text.trim(),
          style: const TextStyle(
            fontFamily: 'Roboto',
            color: Colors.white,
            fontSize: 48,
            fontWeight: FontWeight.w700,
            height: 1.2,
          ),
        ),
        textDirection: TextDirection.ltr,
        textAlign: TextAlign.center,
        maxLines: 5,
        ellipsis: '…',
      )..layout(maxWidth: 900);
      final box = Rect.fromLTWH(
        (1080 - painter.width - 64) / 2,
        1080 - painter.height - 112,
        painter.width + 64,
        painter.height + 48,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(box, const Radius.circular(36)),
        Paint()..color = const Color(0x99000000),
      );
      painter.paint(canvas, Offset((1080 - painter.width) / 2, box.top + 24));
      painter.dispose();
    }
    canvas.restore();
  }

  /// Vẽ ảnh đã đổi màu, sau đó tới lớp tỏa sáng và các lớp phủ của filter.
  static void _paintPhoto(
    Canvas canvas,
    ui.Image image,
    Rect crop,
    Rect target,
    PhotoLook look,
    double strength,
    FilterQuality quality,
  ) {
    final photo = Paint()
      ..filterQuality = quality
      ..colorFilter = ColorFilter.matrix(look.matrix(strength));
    if (!look.hasEffects) {
      canvas.drawImageRect(image, crop, target, photo);
      return;
    }
    // Trộn mọi hiệu ứng trên một lớp riêng để không ảnh hưởng tới nền phía sau.
    canvas.saveLayer(target, Paint());
    canvas.drawImageRect(image, crop, target, photo);
    if (look.glow > 0) {
      // Chồng thêm bản mờ của chính ảnh: vùng sáng loang ra nhẹ nhàng.
      canvas.saveLayer(
        target,
        Paint()
          ..color = Color.fromRGBO(255, 255, 255, look.glow * strength)
          ..blendMode = BlendMode.screen
          ..imageFilter = ui.ImageFilter.blur(
            sigmaX: 28,
            sigmaY: 28,
            tileMode: TileMode.decal,
          ),
      );
      canvas.drawImageRect(image, crop, target, photo);
      canvas.restore();
    }
    for (final overlay in look.overlays) {
      canvas.drawRect(
        target,
        Paint()
          ..blendMode = overlay.blend
          ..shader = overlay.gradient.scale(strength).createShader(target),
      );
    }
    // Cắt lại theo ảnh gốc, để nền trong suốt của sticker AI không bị nhuộm màu.
    canvas.drawImageRect(
      image,
      crop,
      target,
      Paint()
        ..filterQuality = quality
        ..blendMode = BlendMode.dstIn,
    );
    canvas.restore();
  }

  /// Ảnh vuông hoàn chỉnh; nơi gọi phải tự `dispose` sau khi dùng.
  static Future<ui.Image> renderImage(
    ui.Image image,
    PhotoFilter filter,
    String text, {
    double strength = 1,
    List<PhotoSticker> stickers = const [],
  }) async {
    final recorder = ui.PictureRecorder();
    paint(
      Canvas(recorder),
      const Size(1080, 1080),
      image,
      filter,
      text,
      strength: strength,
      stickers: stickers,
    );
    final picture = recorder.endRecording();
    try {
      return await picture.toImage(dimension, dimension);
    } finally {
      picture.dispose();
    }
  }

  /// Ảnh PNG để gửi đi.
  static Future<Uint8List> render(
    ui.Image image,
    PhotoFilter filter,
    String text, {
    double strength = 1,
    List<PhotoSticker> stickers = const [],
  }) async {
    final rendered = await renderImage(
      image,
      filter,
      text,
      strength: strength,
      stickers: stickers,
    );
    try {
      final bytes = await rendered.toByteData(format: ui.ImageByteFormat.png);
      if (bytes == null) throw StateError('PNG export failed');
      return bytes.buffer.asUint8List();
    } finally {
      rendered.dispose();
    }
  }
}

class PhotoPainter extends CustomPainter {
  const PhotoPainter(
    this.image,
    this.filter,
    this.text, {
    this.strength = 1,
    this.stickers = const [],
    this.quality = FilterQuality.high,
  });
  final ui.Image image;
  final PhotoFilter filter;
  final String text;
  final double strength;
  final List<PhotoSticker> stickers;
  final FilterQuality quality;
  @override
  void paint(Canvas canvas, Size size) => PhotoRenderer.paint(
    canvas,
    size,
    image,
    filter,
    text,
    strength: strength,
    stickers: stickers,
    quality: quality,
  );
  @override
  bool shouldRepaint(PhotoPainter old) =>
      old.image != image ||
      old.filter != filter ||
      old.text != text ||
      old.strength != strength ||
      old.stickers != stickers ||
      old.quality != quality;
}
