import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'chibi_painter.dart';
import 'sticker_shapes.dart';
import 'vector_tools.dart';

/// Hình của một sticker. Mọi loại đều vẽ trong hình vuông từ -1 đến 1.
sealed class StickerArt {
  const StickerArt();
  void paint(Canvas canvas);
}

/// Emoji có sẵn trên điện thoại.
class EmojiArt extends StickerArt {
  const EmojiArt(this.emoji);
  final String emoji;

  @override
  void paint(Canvas canvas) {
    // Đo chữ ở cỡ lớn rồi thu lại, vì cỡ chữ nhỏ hơn 1 đơn vị sẽ bị làm tròn.
    const fontSize = 100.0;
    final painter = TextPainter(
      text: TextSpan(
        text: emoji,
        style: const TextStyle(fontSize: fontSize, height: 1),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    canvas.save();
    canvas.scale(1.6 / fontSize);
    painter.paint(canvas, Offset(-painter.width / 2, -painter.height / 2));
    canvas.restore();
    painter.dispose();
  }
}

/// Sticker do app tự vẽ, phóng to không bị vỡ hình.
class ShapeArt extends StickerArt {
  const ShapeArt(this.shape);
  final StickerShape shape;

  @override
  void paint(Canvas canvas) => shape.paint(canvas);
}

/// Nhãn chữ nền màu, viền trắng.
class TextArt extends StickerArt {
  const TextArt(this.text, this.color);
  final String text;
  final Color color;

  @override
  void paint(Canvas canvas) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: const TextStyle(
          fontFamily: 'Roboto',
          fontSize: 100,
          fontWeight: FontWeight.w900,
          color: whiteColor,
          height: 1.2,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final halfWidth = painter.width / 2 + 48;
    final halfHeight = painter.height / 2 + 18;
    final label = boxPath(
      -halfWidth,
      -halfHeight,
      halfWidth,
      halfHeight,
      halfHeight,
    );
    canvas.save();
    // Chữ dài hay ngắn đều vừa khít bề ngang của sticker.
    canvas.scale(.92 / halfWidth);
    strokePath(canvas, label, whiteColor, 28);
    fillPath(canvas, label, color);
    painter.paint(canvas, Offset(-painter.width / 2, -painter.height / 2));
    canvas.restore();
    painter.dispose();
  }
}

/// Đầu chibi thay cho khuôn mặt trong ảnh.
class ChibiArt extends StickerArt {
  const ChibiArt(this.look);
  final ChibiLook look;

  @override
  void paint(Canvas canvas) => paintChibi(canvas, look);
}

/// Một sticker đã đặt lên ảnh. Tọa độ tính theo ảnh xuất ra 1080x1080, nên bản
/// xem trước và ảnh gửi đi luôn khớp nhau.
class PhotoSticker {
  const PhotoSticker({
    required this.id,
    required this.art,
    required this.center,
    required this.size,
    this.angle = 0,
  });

  static const minSize = 70.0;
  static const maxSize = 1600.0;

  final int id;
  final StickerArt art;
  final Offset center;

  /// Cạnh hình vuông bao quanh sticker.
  final double size;

  /// Góc xoay theo chiều kim đồng hồ, tính bằng radian.
  final double angle;

  PhotoSticker copyWith({
    StickerArt? art,
    Offset? center,
    double? size,
    double? angle,
  }) => PhotoSticker(
    id: id,
    art: art ?? this.art,
    center: center ?? this.center,
    size: (size ?? this.size).clamp(minSize, maxSize).toDouble(),
    angle: angle ?? this.angle,
  );

  /// Điểm [point] có nằm trên sticker không (đã tính cả góc xoay).
  bool contains(Offset point) {
    final delta = point - center;
    final x = delta.dx * math.cos(-angle) - delta.dy * math.sin(-angle);
    final y = delta.dx * math.sin(-angle) + delta.dy * math.cos(-angle);
    // Sticker nhỏ vẫn có vùng chạm đủ rộng cho ngón tay.
    final reach = math.max(size * .45, 70);
    return x.abs() <= reach && y.abs() <= reach;
  }

  void paint(Canvas canvas) {
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(angle);
    canvas.scale(size / 2);
    art.paint(canvas);
    canvas.restore();
  }
}
