import 'package:flutter/material.dart';

/// Vài hàm vẽ ngắn gọn dùng chung cho chibi và sticker.

const inkColor = Color(0xFF3A2730);
const whiteColor = Color(0xFFFFFFFF);

void fillPath(Canvas canvas, Path path, Color color) {
  canvas.drawPath(path, Paint()..color = color);
}

void strokePath(Canvas canvas, Path path, Color color, double width) {
  canvas.drawPath(
    path,
    Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round,
  );
}

Path ovalPath(double x, double y, double radiusX, double radiusY) =>
    Path()..addOval(
      Rect.fromLTRB(x - radiusX, y - radiusY, x + radiusX, y + radiusY),
    );

/// Đường cong bắt đầu ở (x, y). Mỗi dòng của [curves] gồm 6 số của một lần
/// `cubicTo`: hai điểm điều khiển rồi tới điểm cuối.
Path curvePath(double x, double y, List<List<double>> curves) {
  final path = Path()..moveTo(x, y);
  for (final c in curves) {
    path.cubicTo(c[0], c[1], c[2], c[3], c[4], c[5]);
  }
  return path;
}

/// Đa giác khép kín từ danh sách tọa độ x, y xen kẽ.
Path polygonPath(List<double> points) {
  final path = Path()..moveTo(points[0], points[1]);
  for (var i = 2; i < points.length; i += 2) {
    path.lineTo(points[i], points[i + 1]);
  }
  return path..close();
}

Color mixColors(Color a, Color b, double amount) => Color.lerp(a, b, amount)!;

/// Viền trắng bên ngoài, giống sticker dán thật. Hình gồm nhiều mảnh thì viền
/// hết các mảnh trước rồi mới tô, để viền không đè lên mảnh bên cạnh.
void outlinePath(Canvas canvas, Path path) =>
    strokePath(canvas, path, whiteColor, .16);

void stickerPath(Canvas canvas, Path path, Color color) {
  outlinePath(canvas, path);
  fillPath(canvas, path, color);
}

/// Hình chữ nhật bo góc.
Path boxPath(double left, double top, double right, double bottom, double r) =>
    Path()..addRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTRB(left, top, right, bottom),
        Radius.circular(r),
      ),
    );

/// Mặt cười nhỏ với má hồng, đặt giữa tại (x, y).
void paintCuteFace(Canvas canvas, double x, double y, double size) {
  for (final side in [-1.0, 1.0]) {
    fillPath(
      canvas,
      ovalPath(x + side * size * .5, y, size * .15, size * .21),
      inkColor,
    );
    fillPath(
      canvas,
      ovalPath(x + side * size, y + size * .38, size * .22, size * .13),
      const Color(0x99FF7F93),
    );
  }
  final smile = curvePath(x - size * .22, y + size * .32, [
    [
      ...[x - size * .12, y + size * .54],
      ...[x + size * .12, y + size * .54],
      ...[x + size * .22, y + size * .32],
    ],
  ]);
  strokePath(canvas, smile, inkColor, size * .12);
}
