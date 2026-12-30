import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'vector_tools.dart';

/// Phụ kiện để đội, đeo lên người trong ảnh hoặc lên chibi.

void paintCrown(Canvas canvas) {
  final crown = polygonPath([
    ...[-.7, .5, -.84, -.38, -.4, -.02, 0, -.62],
    ...[.4, -.02, .84, -.38, .7, .5],
  ]);
  strokePath(canvas, crown, whiteColor, .26);
  strokePath(canvas, crown, const Color(0xFFFFC43A), .1);
  fillPath(canvas, crown, const Color(0xFFFFC43A));
  fillPath(
    canvas,
    polygonPath([-.7, .5, -.74, .24, .74, .24, .7, .5]),
    const Color(0xFFF29A2E),
  );
  fillPath(canvas, ovalPath(0, .37, .09, .09), const Color(0xFFFF5C7A));
  for (final side in [-1.0, 1.0]) {
    fillPath(
      canvas,
      ovalPath(side * .38, .37, .07, .07),
      const Color(0xFF6FD3FF),
    );
    fillPath(
      canvas,
      ovalPath(side * .84, -.42, .1, .1),
      const Color(0xFFFFE48A),
    );
  }
  fillPath(canvas, ovalPath(0, -.66, .12, .12), const Color(0xFFFFE48A));
}

void paintBow(Canvas canvas) {
  for (final side in [-1.0, 1.0]) {
    final wing = curvePath(side * .08, 0, [
      [side * .3, -.4, side * .7, -.62, side * .86, -.46],
      [side * .96, -.2, side * .96, .2, side * .86, .46],
      [side * .7, .62, side * .3, .4, side * .08, 0],
    ]);
    stickerPath(canvas, wing, const Color(0xFFFF7DA0));
    final fold = curvePath(side * .2, 0, [
      [side * .34, -.08, side * .46, -.14, side * .6, -.16],
    ]);
    strokePath(canvas, fold, const Color(0xFFE05580), .05);
  }
  stickerPath(canvas, ovalPath(0, 0, .2, .24), const Color(0xFFF2608A));
}

void paintGlasses(Canvas canvas) {
  for (final side in [-1.0, 1.0]) {
    final lens = curvePath(side * .08, -.24, [
      [side * .3, -.32, side * .7, -.32, side * .92, -.26],
      [side * .96, .06, side * .82, .32, side * .52, .32],
      [side * .22, .32, side * .08, .1, side * .08, -.24],
    ]);
    fillPath(canvas, lens, const Color(0xF0201A28));
    strokePath(canvas, lens, const Color(0xFF15101A), .07);
    final shine = curvePath(side * .5 - .2, .06, [
      [side * .5 - .14, -.04, side * .5 - .06, -.12, side * .5 + .04, -.16],
    ]);
    strokePath(canvas, shine, const Color(0x88FFFFFF), .06);
  }
  final bridge = curvePath(-.1, -.2, [
    [-.04, -.28, .04, -.28, .1, -.2],
  ]);
  strokePath(canvas, bridge, const Color(0xFF15101A), .08);
}

void paintWhiskers(Canvas canvas) {
  for (final side in [-1.0, 1.0]) {
    final ear = curvePath(side * .86, -.42, [
      [side * .94, -.66, side * .92, -.88, side * .84, -1],
      [side * .64, -.96, side * .42, -.84, side * .3, -.7],
      [side * .48, -.58, side * .7, -.46, side * .86, -.42],
    ]);
    stickerPath(canvas, ear, const Color(0xFF4A3A44));
    final inner = curvePath(side * .78, -.56, [
      [side * .82, -.7, side * .81, -.8, side * .78, -.86],
      [side * .68, -.83, side * .58, -.77, side * .5, -.7],
      [side * .6, -.62, side * .7, -.58, side * .78, -.56],
    ]);
    fillPath(canvas, inner, const Color(0xFFFFA6B8));
    for (final y in [.24, .38, .52]) {
      final hair = curvePath(side * .42, y, [
        [side * .6, y - .05, side * .76, y - .04, side * .94, y + (y - .38)],
      ]);
      strokePath(canvas, hair, whiteColor, .07);
      strokePath(canvas, hair, inkColor, .035);
    }
  }
  final nose = curvePath(-.12, .2, [
    [-.06, .14, .06, .14, .12, .2],
    [.1, .3, .04, .34, 0, .34],
    [-.04, .34, -.1, .3, -.12, .2],
  ]);
  stickerPath(canvas, nose, const Color(0xFFFF8FA6));
}

void paintPartyHat(Canvas canvas) {
  final hat = curvePath(0, -.72, [
    [.1, -.5, .46, .4, .6, .74],
    [.3, .9, -.3, .9, -.6, .74],
    [-.46, .4, -.1, -.5, 0, -.72],
  ]);
  outlinePath(canvas, ovalPath(0, -.76, .18, .18));
  stickerPath(canvas, hat, const Color(0xFF8F7BFF));
  canvas.save();
  canvas.clipPath(hat);
  for (final y in [-.3, .16, .62]) {
    final stripe = curvePath(-.8, y + .2, [
      [-.3, y + .3, .3, y, .8, y - .2],
    ]);
    strokePath(canvas, stripe, const Color(0xFFFFD75E), .13);
  }
  canvas.restore();
  fillPath(canvas, ovalPath(0, -.76, .18, .18), const Color(0xFFFF7DA0));
}

void paintFlowerCrown(Canvas canvas) {
  final colors = [
    const Color(0xFFFFA9C6),
    const Color(0xFFFFF3E0),
    const Color(0xFFFF8E8E),
    const Color(0xFFFFF3E0),
    const Color(0xFFC9B3FF),
  ];
  final band = curvePath(-.8, .3, [
    [-.5, -.16, .5, -.16, .8, .3],
  ]);
  strokePath(canvas, band, whiteColor, .2);
  strokePath(canvas, band, const Color(0xFF6FBF73), .09);
  for (var i = 0; i < 5; i++) {
    final x = (i - 2) * .38;
    final y = x * x * .56 - .1;
    final size = i.isEven ? .2 : .16;
    for (final pass in [0, 1]) {
      for (var petal = 0; petal < 5; petal++) {
        final turn = petal * math.pi * .4;
        final path = ovalPath(
          x + math.sin(turn) * size * .7,
          y - math.cos(turn) * size * .7,
          size * .52,
          size * .52,
        );
        if (pass == 0) {
          strokePath(canvas, path, whiteColor, .09);
        } else {
          fillPath(canvas, path, colors[i]);
        }
      }
    }
    fillPath(
      canvas,
      ovalPath(x, y, size * .4, size * .4),
      const Color(0xFFFFC94A),
    );
  }
}

void paintHalo(Canvas canvas) {
  final ring = ovalPath(0, 0, .74, .24);
  strokePath(canvas, ring, const Color(0x66FFE98A), .38);
  strokePath(canvas, ring, whiteColor, .24);
  strokePath(canvas, ring, const Color(0xFFFFD75E), .13);
}

void paintDevilHorns(Canvas canvas) {
  for (final side in [-1.0, 1.0]) {
    final horn = curvePath(side * .28, .38, [
      [side * .3, .02, side * .42, -.3, side * .84, -.62],
      [side * .92, -.18, side * .84, .22, side * .62, .5],
      [side * .5, .5, side * .38, .46, side * .28, .38],
    ]);
    stickerPath(canvas, horn, const Color(0xFFE8455A));
    final shine = curvePath(side * .48, .16, [
      [side * .52, 0, side * .58, -.12, side * .68, -.24],
    ]);
    strokePath(canvas, shine, const Color(0x88FFFFFF), .06);
  }
}

void paintBunnyEars(Canvas canvas) {
  for (final side in [-1.0, 1.0]) {
    final ear = curvePath(side * .16, .78, [
      [side * .02, .2, side * .14, -.8, side * .46, -.84],
      [side * .82, -.8, side * .74, .2, side * .56, .78],
      [side * .44, .86, side * .28, .86, side * .16, .78],
    ]);
    strokePath(canvas, ear, const Color(0xFFE9C9D3), .1);
    fillPath(canvas, ear, whiteColor);
    final inner = curvePath(side * .28, .6, [
      [side * .2, .14, side * .28, -.58, side * .46, -.62],
      [side * .66, -.58, side * .6, .14, side * .48, .6],
      [side * .42, .66, side * .34, .66, side * .28, .6],
    ]);
    fillPath(canvas, inner, const Color(0xFFFFB3C5));
  }
}

void paintHeartGlasses(Canvas canvas) {
  final bridge = curvePath(-.16, -.08, [
    [-.06, -.18, .06, -.18, .16, -.08],
  ]);
  strokePath(canvas, bridge, whiteColor, .2);
  for (final pass in [0, 1]) {
    for (final side in [-1.0, 1.0]) {
      final x = side * .48;
      final lens = curvePath(x, .42, [
        [x - .28, .22, x - .44, .02, x - .42, -.16],
        [x - .38, -.42, x - .1, -.4, x, -.18],
        [x + .1, -.4, x + .38, -.42, x + .42, -.16],
        [x + .44, .02, x + .28, .22, x, .42],
      ]);
      if (pass == 0) {
        strokePath(canvas, lens, whiteColor, .22);
      } else {
        fillPath(canvas, lens, const Color(0xD9FF5C8A));
        strokePath(canvas, lens, const Color(0xFFE23A6E), .08);
        final shine = curvePath(x - .24, -.04, [
          [x - .24, -.14, x - .2, -.2, x - .14, -.22],
        ]);
        strokePath(canvas, shine, const Color(0xCCFFFFFF), .06);
      }
    }
  }
  strokePath(canvas, bridge, const Color(0xFFE23A6E), .08);
}

void paintRoundGlasses(Canvas canvas) {
  final bridge = curvePath(-.12, -.04, [
    [-.06, -.14, .06, -.14, .12, -.04],
  ]);
  strokePath(canvas, bridge, inkColor, .08);
  for (final side in [-1.0, 1.0]) {
    final lens = ovalPath(side * .5, 0, .38, .36);
    fillPath(canvas, lens, const Color(0x33CFEFFF));
    strokePath(canvas, lens, inkColor, .09);
    final shine = curvePath(side * .5 - .2, -.02, [
      [side * .5 - .18, -.12, side * .5 - .12, -.18, side * .5 - .04, -.2],
    ]);
    strokePath(canvas, shine, const Color(0xCCFFFFFF), .05);
  }
}

void paintMustache(Canvas canvas) {
  final path = curvePath(0, -.08, [
    [.16, -.3, .4, -.26, .52, -.04],
    [.62, .1, .8, .08, .88, -.12],
    [.94, .2, .7, .36, .44, .32],
    [.22, .3, .06, .2, 0, .08],
    [-.06, .2, -.22, .3, -.44, .32],
    [-.7, .36, -.94, .2, -.88, -.12],
    [-.8, .08, -.62, .1, -.52, -.04],
    [-.4, -.26, -.16, -.3, 0, -.08],
  ]);
  stickerPath(canvas, path, const Color(0xFF4A3230));
}

void paintSantaHat(Canvas canvas) {
  final hat = curvePath(-.66, .4, [
    [-.6, -.3, -.16, -.76, .3, -.68],
    [.62, -.62, .82, -.3, .8, .06],
    [.7, -.06, .6, -.12, .5, -.12],
    [.62, .1, .66, .26, .66, .4],
    [.3, .5, -.3, .5, -.66, .4],
  ]);
  final brim = boxPath(-.8, .3, .78, .64, .17);
  final pom = ovalPath(.78, .14, .17, .17);
  strokePath(canvas, brim, const Color(0xFFDCE6F0), .1);
  strokePath(canvas, pom, const Color(0xFFDCE6F0), .1);
  stickerPath(canvas, hat, const Color(0xFFE8455A));
  strokePath(canvas, brim, const Color(0xFFDCE6F0), .06);
  fillPath(canvas, brim, whiteColor);
  strokePath(canvas, pom, const Color(0xFFDCE6F0), .06);
  fillPath(canvas, pom, whiteColor);
}

void paintGradCap(Canvas canvas) {
  final board = polygonPath([0, -.62, .92, -.2, 0, .22, -.92, -.2]);
  final cap = curvePath(-.52, -.1, [
    [-.52, .1, -.52, .3, -.52, .42],
    [-.3, .64, .3, .64, .52, .42],
    [.52, .3, .52, .1, .52, -.1],
  ]);
  outlinePath(canvas, cap);
  outlinePath(canvas, board);
  fillPath(canvas, cap, const Color(0xFF2E3550));
  fillPath(canvas, board, const Color(0xFF434C70));
  final tassel = curvePath(0, -.2, [
    [.3, -.16, .7, -.1, .72, .06],
    [.73, .2, .73, .3, .72, .44],
  ]);
  strokePath(canvas, tassel, const Color(0xFFFFC94A), .06);
  fillPath(canvas, ovalPath(.72, .52, .08, .14), const Color(0xFFFFC94A));
  fillPath(canvas, ovalPath(0, -.2, .07, .045), const Color(0xFFFFC94A));
}

void paintBlush(Canvas canvas) {
  for (final side in [-1.0, 1.0]) {
    fillPath(
      canvas,
      ovalPath(side * .6, 0, .32, .2),
      const Color(0x80FF7F93),
    );
    for (final x in [-.12, .0, .12]) {
      final line = curvePath(side * .6 + x + .04, -.09, [
        [
          ...[side * .6 + x + .02, -.03],
          ...[side * .6 + x - .02, .03],
          ...[side * .6 + x - .04, .09],
        ],
      ]);
      strokePath(canvas, line, const Color(0xCCE2506C), .035);
    }
  }
}

void paintHeadphones(Canvas canvas) {
  final band = curvePath(-.7, .22, [
    [-.78, -.96, .78, -.96, .7, .22],
  ]);
  strokePath(canvas, band, whiteColor, .3);
  for (final side in [-1.0, 1.0]) {
    outlinePath(canvas, _earCup(side));
  }
  strokePath(canvas, band, const Color(0xFF7FD6C8), .15);
  for (final side in [-1.0, 1.0]) {
    fillPath(canvas, _earCup(side), const Color(0xFFFF9DB9));
    fillPath(
      canvas,
      ovalPath(side * .72, .3, .08, .2),
      const Color(0xFFFFD3E0),
    );
  }
}

Path _earCup(double side) => ovalPath(side * .7, .3, .2, .34);

void paintTears(Canvas canvas) {
  for (final side in [-1.0, 1.0]) {
    final stream = curvePath(side * .3, -.7, [
      [side * .28, -.2, side * .26, .3, side * .24, .66],
      [side * .3, .86, side * .7, .86, side * .72, .66],
      [side * .68, .3, side * .64, -.2, side * .62, -.7],
      [side * .54, -.78, side * .38, -.78, side * .3, -.7],
    ]);
    stickerPath(canvas, stream, const Color(0xE68CD3FF));
    final shine = curvePath(side * .44, -.46, [
      [side * .43, -.1, side * .42, .2, side * .42, .5],
    ]);
    strokePath(canvas, shine, const Color(0xB3FFFFFF), .06);
  }
}
