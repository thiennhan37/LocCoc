import 'package:flutter/material.dart';
import 'vector_tools.dart';

enum ChibiStyle {
  face('Giữ tóc'),
  short('Tóc ngắn'),
  long('Tóc dài'),
  twin('Hai bím'),
  cat('Tai mèo'),
  bunny('Tai thỏ');

  const ChibiStyle(this.label);
  final String label;
}

/// Ngoại hình chibi: màu lấy từ ảnh, biểu cảm lấy từ khuôn mặt thật.
class ChibiLook {
  const ChibiLook({
    required this.style,
    this.skin = const Color(0xFFFFDCC4),
    this.hair = const Color(0xFF4A3230),
    this.smile = .5,
    this.leftEyeOpen = true,
    this.rightEyeOpen = true,
  });

  final ChibiStyle style;
  final Color skin;
  final Color hair;

  /// Mức độ cười, từ 0 đến 1.
  final double smile;

  /// Trái/phải tính theo hướng nhìn vào ảnh.
  final bool leftEyeOpen;
  final bool rightEyeOpen;

  ChibiLook withStyle(ChibiStyle style) => ChibiLook(
    style: style,
    skin: skin,
    hair: hair,
    smile: smile,
    leftEyeOpen: leftEyeOpen,
    rightEyeOpen: rightEyeOpen,
  );
}

const _pink = Color(0xFFFF9DB0);
const _line = .03;

/// Vẽ đầu chibi quanh gốc tọa độ; phần đầu rộng khoảng 1,5 đơn vị.
void paintChibi(Canvas canvas, ChibiLook look) {
  final hasHair = look.style != ChibiStyle.face;
  canvas.save();
  if (!hasHair) {
    // Chỉ che khuôn mặt: nhỏ hơn và thấp hơn so với khi vẽ cả mái tóc. Nhờ chỉnh
    // ở đây nên đổi kiểu qua lại không cần đặt lại vị trí sticker.
    canvas.translate(0, .087);
    canvas.scale(.7);
  }
  if (hasHair) {
    _paintBackHair(canvas, look);
    _paintAnimalEars(canvas, look);
  }
  _paintHead(canvas, look, hasHair);
  _paintEye(canvas, -.3, look.leftEyeOpen, look.hair);
  _paintEye(canvas, .3, look.rightEyeOpen, look.hair);
  _paintMouth(canvas, look.smile);
  if (hasHair) {
    _paintBangs(canvas, look.hair);
  }
  canvas.restore();
}

/// Tô màu rồi viền nét mực.
void _inked(Canvas canvas, Path path, Color color) {
  fillPath(canvas, path, color);
  strokePath(canvas, path, inkColor, _line);
}

void _paintBackHair(Canvas canvas, ChibiLook look) {
  final shade = mixColors(look.hair, inkColor, .28);
  if (look.style == ChibiStyle.long) {
    final path = curvePath(0, -.9, [
      [.6, -.92, .9, -.5, .86, .1],
      [.84, .5, .98, .8, .8, 1],
      [.6, 1.08, .3, .98, 0, .98],
      [-.3, .98, -.6, 1.08, -.8, 1],
      [-.98, .8, -.84, .5, -.86, .1],
      [-.9, -.5, -.6, -.92, 0, -.9],
    ]);
    _inked(canvas, path, shade);
    return;
  }
  if (look.style == ChibiStyle.twin) {
    for (final side in [-1.0, 1.0]) {
      final tail = curvePath(side * .72, -.42, [
        [side * 1.1, -.62, side * 1.36, -.2, side * 1.26, .2],
        [side * 1.22, .44, side * 1.12, .62, side * .98, .74],
        [side * .98, .5, side * .82, .3, side * .74, .1],
        [side * .68, -.1, side * .66, -.3, side * .72, -.42],
      ]);
      _inked(canvas, tail, look.hair);
      _inked(canvas, ovalPath(side * .76, -.4, .1, .1), _pink);
    }
  }
  _inked(canvas, ovalPath(0, -.06, .8, .8), shade);
}

void _paintAnimalEars(Canvas canvas, ChibiLook look) {
  if (look.style == ChibiStyle.cat) {
    for (final side in [-1.0, 1.0]) {
      final ear = curvePath(side * .76, -.36, [
        [side * .84, -.7, side * .84, -.98, side * .74, -1.16],
        [side * .52, -1.1, side * .3, -.96, side * .16, -.8],
        [side * .3, -.5, side * .6, -.36, side * .76, -.36],
      ]);
      _inked(canvas, ear, look.hair);
      final inner = curvePath(side * .68, -.6, [
        [side * .73, -.76, side * .73, -.9, side * .69, -1],
        [side * .56, -.95, side * .44, -.88, side * .36, -.8],
        [side * .46, -.66, side * .58, -.6, side * .68, -.6],
      ]);
      fillPath(canvas, inner, _pink);
    }
  }
  if (look.style == ChibiStyle.bunny) {
    for (final side in [-1.0, 1.0]) {
      final ear = curvePath(side * .18, -.72, [
        [side * .04, -1.2, side * .12, -1.72, side * .38, -1.74],
        [side * .66, -1.72, side * .66, -1.2, side * .54, -.66],
        [side * .42, -.6, side * .28, -.62, side * .18, -.72],
      ]);
      _inked(canvas, ear, const Color(0xFFFFF8F4));
      final inner = curvePath(side * .28, -.84, [
        [side * .2, -1.2, side * .24, -1.56, side * .38, -1.58],
        [side * .54, -1.56, side * .54, -1.2, side * .46, -.84],
        [side * .4, -.8, side * .34, -.8, side * .28, -.84],
      ]);
      fillPath(canvas, inner, _pink);
    }
  }
}

void _paintHead(Canvas canvas, ChibiLook look, bool withEars) {
  if (withEars) {
    for (final side in [-1.0, 1.0]) {
      _inked(canvas, ovalPath(side * .67, .17, .1, .13), look.skin);
    }
  }
  // Khi giữ tóc thật thì hạ trán xuống để không che mất phần mái.
  final top = withEars ? -.68 : -.36;
  final head = curvePath(-.68, .12, [
    [-.7, .48, -.4, .74, 0, .74],
    [.4, .74, .7, .48, .68, .12],
    [.66, top * .6, .4, top, 0, top],
    [-.4, top, -.66, top * .6, -.68, .12],
  ]);
  _inked(canvas, head, look.skin);
  // Má hồng
  for (final side in [-1.0, 1.0]) {
    fillPath(
      canvas,
      ovalPath(side * .45, .4, .115, .065),
      const Color(0x99FF7F93),
    );
  }
}

void _paintEye(Canvas canvas, double x, bool open, Color hair) {
  if (!open) {
    // Mắt nhắm: cong lên như đang cười
    final smile = curvePath(x - .14, .24, [
      [x - .09, .1, x + .09, .1, x + .14, .24],
    ]);
    strokePath(canvas, smile, inkColor, .05);
    return;
  }
  final iris = mixColors(hair, const Color(0xFFB9703F), .55);
  fillPath(canvas, ovalPath(x, .19, .15, .205), inkColor);
  fillPath(canvas, ovalPath(x, .26, .115, .125), iris);
  fillPath(
    canvas,
    ovalPath(x, .31, .075, .06),
    mixColors(iris, const Color(0xFFFFE2B0), .55),
  );
  // Đốm sáng làm mắt long lanh
  fillPath(canvas, ovalPath(x - .045, .1, .058, .07), whiteColor);
  fillPath(canvas, ovalPath(x + .06, .28, .028, .032), whiteColor);
  // Mi trên
  final lash = curvePath(x - .17, .08, [
    [x - .1, -.06, x + .1, -.06, x + .17, .08],
  ]);
  strokePath(canvas, lash, inkColor, .05);
}

void _paintMouth(Canvas canvas, double smile) {
  if (smile >= .6) {
    final mouth = curvePath(-.13, .46, [
      [-.05, .48, .05, .48, .13, .46],
      [.13, .6, .06, .65, 0, .65],
      [-.06, .65, -.13, .6, -.13, .46],
    ]);
    fillPath(canvas, mouth, const Color(0xFF9E3A48));
    fillPath(canvas, ovalPath(0, .595, .065, .04), const Color(0xFFFF8E98));
    strokePath(canvas, mouth, inkColor, .025);
    return;
  }
  if (smile >= .2) {
    final mouth = curvePath(-.09, .48, [
      [-.05, .56, .05, .56, .09, .48],
    ]);
    strokePath(canvas, mouth, inkColor, .032);
    return;
  }
  // Ít cười: miệng mèo nhỏ
  final mouth = curvePath(-.09, .49, [
    [-.08, .55, -.01, .55, 0, .49],
    [.01, .55, .08, .55, .09, .49],
  ]);
  strokePath(canvas, mouth, inkColor, .03);
}

void _paintBangs(Canvas canvas, Color hair) {
  final bangs = curvePath(-.74, .2, [
    [-.94, -.44, -.5, -.92, 0, -.92],
    [.5, -.92, .94, -.44, .74, .2],
    [.7, .04, .64, -.1, .56, -.24],
    [.52, -.12, .44, -.05, .34, -.01],
    [.36, -.12, .34, -.22, .28, -.32],
    [.2, -.16, .06, -.05, -.1, -.01],
    [-.04, -.12, -.02, -.22, -.04, -.32],
    [-.14, -.18, -.28, -.07, -.44, -.03],
    [-.4, -.12, -.4, -.22, -.44, -.3],
    [-.56, -.16, -.68, .02, -.74, .2],
  ]);
  _inked(canvas, bangs, hair);
  // Vệt bóng trên tóc
  final shine = curvePath(-.46, -.5, [
    [-.26, -.7, .16, -.72, .4, -.58],
  ]);
  strokePath(canvas, shine, mixColors(hair, whiteColor, .38), .075);
}
