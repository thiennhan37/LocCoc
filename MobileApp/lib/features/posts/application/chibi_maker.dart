import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'chibi_painter.dart';
import 'face_finder.dart';
import 'photo_renderer.dart';

/// Tạo một đầu chibi cho mỗi khuôn mặt tìm thấy trong ảnh.
///
/// Kết quả rỗng nghĩa là không thấy mặt nào. [firstId] là id của sticker đầu
/// tiên, các sticker sau tăng dần.
Future<List<PhotoSticker>> makeChibis({
  required ui.Image image,
  required ChibiStyle style,
  required FaceFinder findFaces,
  required int firstId,
}) async {
  final square = await PhotoRenderer.renderImage(
    image,
    PhotoFilter.original,
    '',
  );
  try {
    final png = await square.toByteData(format: ui.ImageByteFormat.png);
    final pixels = await square.toByteData(
      format: ui.ImageByteFormat.rawStraightRgba,
    );
    if (png == null || pixels == null) throw StateError('Cannot read photo');
    final faces = await findFaces(png.buffer.asUint8List());
    return [
      for (final (index, face) in faces.indexed)
        PhotoSticker(
          id: firstId + index,
          art: ChibiArt(_lookFor(face, style, pixels)),
          // Đầu chibi to hơn mặt thật và hơi nhích lên để che cả phần tóc.
          center: _around(face, 0, -.1),
          size: math.max(PhotoSticker.minSize, face.width * 2.3),
          angle: face.angle,
        ),
    ];
  } finally {
    square.dispose();
  }
}

ChibiLook _lookFor(FaceSpot face, ChibiStyle style, ByteData pixels) =>
    ChibiLook(
      style: style,
      // Hai má và sống mũi thường không bị tóc hay kính che.
      skin: _sample(pixels, face, const [(-.22, .14), (.22, .14), (0, .06)]),
      // Ngay phía trên trán.
      hair: _sample(pixels, face, const [(-.14, -.68), (.14, -.68), (0, -.74)]),
      smile: face.smile,
      leftEyeOpen: face.leftEyeOpen,
      rightEyeOpen: face.rightEyeOpen,
    );

/// Điểm lệch khỏi tâm mặt [x], [y] lần bề rộng mặt, có tính độ nghiêng đầu.
ui.Offset _around(FaceSpot face, double x, double y) {
  final cos = math.cos(face.angle);
  final sin = math.sin(face.angle);
  return face.center +
      ui.Offset(x * cos - y * sin, x * sin + y * cos) * face.width;
}

/// Lấy màu có độ sáng trung vị quanh các điểm, để vài điểm bị lóa hay bóng đổ
/// không làm sai màu.
ui.Color _sample(
  ByteData pixels,
  FaceSpot face,
  List<(double, double)> points,
) {
  const side = PhotoRenderer.dimension;
  final colors = <ui.Color>[];
  for (final (x, y) in points) {
    for (final dx in [-.04, 0.0, .04]) {
      for (final dy in [-.04, 0.0, .04]) {
        final point = _around(face, x + dx, y + dy);
        final px = point.dx.round().clamp(0, side - 1).toInt();
        final py = point.dy.round().clamp(0, side - 1).toInt();
        final at = (py * side + px) * 4;
        colors.add(
          ui.Color.fromARGB(
            255,
            pixels.getUint8(at),
            pixels.getUint8(at + 1),
            pixels.getUint8(at + 2),
          ),
        );
      }
    }
  }
  colors.sort((a, b) => a.computeLuminance().compareTo(b.computeLuminance()));
  return colors[colors.length ~/ 2];
}
