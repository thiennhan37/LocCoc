import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'vector_tools.dart';

/// Sticker trang trí. Mỗi hình vẽ trong ô vuông từ -1 đến 1.

void paintHeart(Canvas canvas) {
  final heart = curvePath(0, .74, [
    [-.5, .4, -.86, .08, -.86, -.3],
    [-.86, -.66, -.58, -.82, -.36, -.8],
    [-.18, -.78, -.06, -.66, 0, -.5],
    [.06, -.66, .18, -.78, .36, -.8],
    [.58, -.82, .86, -.66, .86, -.3],
    [.86, .08, .5, .4, 0, .74],
  ]);
  stickerPath(canvas, heart, const Color(0xFFFF5C7A));
  final shine = curvePath(-.62, -.26, [
    [-.62, -.46, -.5, -.58, -.38, -.58],
  ]);
  strokePath(canvas, shine, const Color(0xCCFFFFFF), .1);
}

void paintStar(Canvas canvas) {
  final star = polygonPath([
    ...[0, -.84, .24, -.32, .82, -.26, .39, .13],
    ...[.51, .7, 0, .41, -.51, .7, -.39, .13],
    ...[-.82, -.26, -.24, -.32],
  ]);
  strokePath(canvas, star, whiteColor, .34);
  strokePath(canvas, star, const Color(0xFFFFCB3D), .16);
  fillPath(canvas, star, const Color(0xFFFFCB3D));
  for (final side in [-1.0, 1.0]) {
    fillPath(canvas, ovalPath(side * .17, -.02, .05, .08), inkColor);
    fillPath(
      canvas,
      ovalPath(side * .32, .12, .07, .045),
      const Color(0x99FF7F6B),
    );
  }
  final smile = curvePath(-.07, .12, [
    [-.04, .19, .04, .19, .07, .12],
  ]);
  strokePath(canvas, smile, inkColor, .04);
}

void paintSparkles(Canvas canvas) {
  _paintSparkle(canvas, -.12, .1, .68);
  _paintSparkle(canvas, .6, -.56, .32);
  _paintSparkle(canvas, .58, .66, .24);
}

void _paintSparkle(Canvas canvas, double x, double y, double r) {
  final k = r * .14;
  final path = curvePath(x, y - r, [
    [x + k, y - k * 2, x + k * 2, y - k, x + r, y],
    [x + k * 2, y + k, x + k, y + k * 2, x, y + r],
    [x - k, y + k * 2, x - k * 2, y + k, x - r, y],
    [x - k * 2, y - k, x - k, y - k * 2, x, y - r],
  ]);
  strokePath(canvas, path, whiteColor, r * .2);
  fillPath(canvas, path, const Color(0xFFFFD84F));
}

void paintCloud(Canvas canvas) {
  final cloud = curvePath(-.6, .4, [
    [-.98, .4, -.98, -.08, -.62, -.1],
    [-.62, -.44, -.2, -.6, .04, -.34],
    [.34, -.56, .68, -.3, .62, 0],
    [.98, .02, .96, .4, .6, .4],
    [.3, .4, -.3, .4, -.6, .4],
  ]);
  stickerPath(canvas, cloud, const Color(0xFFBFE6FF));
  for (final side in [-1.0, 1.0]) {
    fillPath(canvas, ovalPath(side * .18, .06, .045, .065), inkColor);
    fillPath(
      canvas,
      ovalPath(side * .34, .17, .07, .04),
      const Color(0x99FF8FA6),
    );
  }
  final smile = curvePath(-.07, .15, [
    [-.04, .22, .04, .22, .07, .15],
  ]);
  strokePath(canvas, smile, inkColor, .035);
}

void paintFlower(Canvas canvas) {
  for (final pass in [0, 1]) {
    for (var i = 0; i < 6; i++) {
      final turn = i * math.pi / 3;
      final petal = ovalPath(math.sin(turn) * .5, math.cos(turn) * .5, .3, .3);
      if (pass == 0) {
        outlinePath(canvas, petal);
      } else {
        fillPath(canvas, petal, const Color(0xFFFFA9C6));
      }
    }
  }
  fillPath(canvas, ovalPath(0, 0, .4, .4), const Color(0xFFFFD75E));
  paintCuteFace(canvas, 0, -.04, .22);
}

void paintSun(Canvas canvas) {
  for (final pass in [0, 1]) {
    for (var i = 0; i < 8; i++) {
      final turn = i * math.pi / 4;
      final x = math.sin(turn);
      final y = math.cos(turn);
      final ray = curvePath(x * .66, y * .66, [
        [x * .72, y * .72, x * .76, y * .76, x * .84, y * .84],
      ]);
      strokePath(
        canvas,
        ray,
        pass == 0 ? whiteColor : const Color(0xFFFFA92E),
        pass == 0 ? .32 : .17,
      );
    }
  }
  stickerPath(canvas, ovalPath(0, 0, .54, .54), const Color(0xFFFFC83D));
  paintCuteFace(canvas, 0, -.04, .28);
}

void paintMoon(Canvas canvas) {
  final moon = curvePath(.3, -.78, [
    [-.3, -.92, -.84, -.5, -.82, .04],
    [-.8, .6, -.3, .88, .16, .8],
    [.44, .75, .66, .6, .78, .38],
    [.3, .5, -.12, .24, -.16, -.16],
    [-.18, -.42, .02, -.66, .3, -.78],
  ]);
  stickerPath(canvas, moon, const Color(0xFFFFDD75));
  paintCuteFace(canvas, -.42, .16, .18);
  _paintSparkle(canvas, .46, -.24, .26);
  _paintSparkle(canvas, .78, -.62, .16);
}

void paintRainbow(Canvas canvas) {
  final colors = [
    const Color(0xFFFF7A8A),
    const Color(0xFFFFB45E),
    const Color(0xFFFFE27A),
    const Color(0xFF8EDC9A),
    const Color(0xFF7CC4FF),
  ];
  strokePath(canvas, _archPath(.52), whiteColor, .72);
  for (var i = 0; i < 5; i++) {
    strokePath(canvas, _archPath(.74 - i * .11), colors[i], .12);
  }
  for (final side in [-1.0, 1.0]) {
    for (final pass in [0, 1]) {
      for (final x in [-.2, .0, .2]) {
        final puff = ovalPath(
          side * .54 + x,
          x == 0 ? .4 : .48,
          x == 0 ? .2 : .15,
          x == 0 ? .2 : .14,
        );
        if (pass == 0) {
          strokePath(canvas, puff, const Color(0xFFD5E6F5), .08);
        } else {
          fillPath(canvas, puff, whiteColor);
        }
      }
    }
  }
}

/// Nửa vòng tròn phía trên với bán kính [r].
Path _archPath(double r) => curvePath(-r, .4, [
  [-r, .4 - r * 1.33, r, .4 - r * 1.33, r, .4],
]);

void paintBolt(Canvas canvas) {
  final bolt = polygonPath([
    ...[.2, -.86, -.56, .12, -.08, .12],
    ...[-.24, .86, .56, -.2, .08, -.2],
  ]);
  strokePath(canvas, bolt, whiteColor, .28);
  strokePath(canvas, bolt, const Color(0xFFFFC93A), .1);
  fillPath(canvas, bolt, const Color(0xFFFFC93A));
}

void paintStrawberry(Canvas canvas) {
  final fruit = curvePath(0, .84, [
    [-.34, .8, -.78, .22, -.72, -.18],
    [-.66, -.52, -.26, -.54, 0, -.42],
    [.26, -.54, .66, -.52, .72, -.18],
    [.78, .22, .34, .8, 0, .84],
  ]);
  final leaf = polygonPath([
    ...[-.5, -.56, -.2, -.6, 0, -.86, .2, -.6, .5, -.56],
    ...[.3, -.34, .16, -.42, 0, -.2, -.16, -.42, -.3, -.34],
  ]);
  outlinePath(canvas, fruit);
  outlinePath(canvas, leaf);
  fillPath(canvas, fruit, const Color(0xFFFF5B6B));
  strokePath(canvas, leaf, const Color(0xFF62C370), .06);
  fillPath(canvas, leaf, const Color(0xFF62C370));
  final seeds = <double>[
    ...[-.46, -.08, .46, -.08, -.42, .3, .42, .3],
    ...[-.16, .6, .16, .6, 0, -.08],
  ];
  for (var i = 0; i < seeds.length; i += 2) {
    fillPath(
      canvas,
      ovalPath(seeds[i], seeds[i + 1], .03, .05),
      const Color(0xFFFFE7A0),
    );
  }
  paintCuteFace(canvas, 0, .18, .24);
}

void paintBubbleTea(Canvas canvas) {
  final straw = polygonPath([.06, -.4, .22, -.96, .38, -.92, .24, -.4]);
  final lid = boxPath(-.6, -.5, .6, -.3, .1);
  final cup = polygonPath([-.52, -.32, .52, -.32, .38, .84, -.38, .84]);
  outlinePath(canvas, straw);
  outlinePath(canvas, lid);
  outlinePath(canvas, cup);
  fillPath(canvas, straw, const Color(0xFFFF8FB0));
  fillPath(canvas, cup, const Color(0xFFEBC39A));
  fillPath(
    canvas,
    polygonPath([-.52, -.32, .52, -.32, .5, -.12, -.5, -.12]),
    const Color(0xFFFFF1DE),
  );
  fillPath(canvas, lid, const Color(0xFFBCE4F5));
  final pearls = <double>[
    ...[-.26, .7, -.04, .74, .2, .7, -.16, .54, .1, .56, .28, .5, -.3, .48],
  ];
  for (var i = 0; i < pearls.length; i += 2) {
    fillPath(
      canvas,
      ovalPath(pearls[i], pearls[i + 1], .08, .08),
      const Color(0xFF5A3A32),
    );
  }
  paintCuteFace(canvas, 0, .1, .24);
}

void paintBear(Canvas canvas) {
  const fur = Color(0xFFC98F62);
  final head = ovalPath(0, .1, .76, .68);
  for (final side in [-1.0, 1.0]) {
    outlinePath(canvas, ovalPath(side * .54, -.5, .25, .25));
  }
  outlinePath(canvas, head);
  for (final side in [-1.0, 1.0]) {
    fillPath(canvas, ovalPath(side * .54, -.5, .25, .25), fur);
    fillPath(
      canvas,
      ovalPath(side * .54, -.48, .14, .14),
      const Color(0xFFF3C9A5),
    );
  }
  fillPath(canvas, head, fur);
  fillPath(canvas, ovalPath(0, .32, .32, .25), const Color(0xFFFBE6D2));
  fillPath(canvas, ovalPath(0, .22, .1, .07), inkColor);
  for (final side in [-1.0, 1.0]) {
    fillPath(canvas, ovalPath(side * .34, .02, .07, .09), inkColor);
    fillPath(
      canvas,
      ovalPath(side * .52, .24, .11, .07),
      const Color(0x99FF7F93),
    );
  }
  final mouth = curvePath(-.13, .36, [
    [-.11, .46, -.01, .46, 0, .36],
    [.01, .46, .11, .46, .13, .36],
  ]);
  strokePath(canvas, mouth, inkColor, .04);
}

void paintGhost(Canvas canvas) {
  final body = curvePath(-.6, .74, [
    [-.62, .4, -.64, 0, -.6, -.2],
    [-.54, -.66, -.28, -.84, 0, -.84],
    [.28, -.84, .54, -.66, .6, -.2],
    [.64, 0, .62, .4, .6, .74],
    [.52, .86, .4, .84, .3, .66],
    [.22, .84, .08, .86, 0, .68],
    [-.08, .86, -.22, .84, -.3, .66],
    [-.4, .84, -.52, .86, -.6, .74],
  ]);
  strokePath(canvas, body, const Color(0xFFB9AEEA), .14);
  fillPath(canvas, body, whiteColor);
  paintCuteFace(canvas, 0, -.2, .3);
}

void paintBalloon(Canvas canvas) {
  final string = curvePath(0, .4, [
    [.2, .56, -.2, .7, .02, .94],
  ]);
  strokePath(canvas, string, whiteColor, .12);
  strokePath(canvas, string, const Color(0xFF8C7A86), .04);
  final knot = polygonPath([0, .32, .12, .48, -.12, .48]);
  final balloon = ovalPath(0, -.28, .54, .62);
  outlinePath(canvas, knot);
  outlinePath(canvas, balloon);
  fillPath(canvas, knot, const Color(0xFFE64B63));
  fillPath(canvas, balloon, const Color(0xFFFF6B81));
  final shine = curvePath(-.34, -.38, [
    [-.32, -.58, -.22, -.68, -.1, -.72],
  ]);
  strokePath(canvas, shine, const Color(0xCCFFFFFF), .09);
}

void paintGift(Canvas canvas) {
  final box = boxPath(-.62, -.14, .62, .8, .08);
  final lid = boxPath(-.72, -.36, .72, -.06, .07);
  outlinePath(canvas, box);
  outlinePath(canvas, lid);
  for (final side in [-1.0, 1.0]) {
    outlinePath(canvas, _giftLoop(side));
  }
  fillPath(canvas, box, const Color(0xFF8FC7FF));
  fillPath(canvas, boxPath(-.12, -.1, .12, .8, .01), const Color(0xFFFF7DA0));
  fillPath(canvas, lid, const Color(0xFF6DB1F5));
  fillPath(canvas, boxPath(-.14, -.36, .14, -.06, .01), const Color(0xFFFF7DA0));
  for (final side in [-1.0, 1.0]) {
    fillPath(canvas, _giftLoop(side), const Color(0xFFFF7DA0));
    fillPath(
      canvas,
      ovalPath(side * .26, -.54, .1, .07),
      const Color(0xFFD94F7A),
    );
  }
}

Path _giftLoop(double side) => curvePath(0, -.36, [
  [side * .06, -.7, side * .34, -.88, side * .48, -.72],
  [side * .6, -.54, side * .34, -.38, 0, -.36],
]);

void paintButterfly(Canvas canvas) {
  for (final pass in [0, 1]) {
    for (final side in [-1.0, 1.0]) {
      final upper = curvePath(side * .04, -.06, [
        [side * .2, -.6, side * .66, -.84, side * .84, -.62],
        [side * .98, -.3, side * .6, .08, side * .04, .06],
      ]);
      final lower = curvePath(side * .04, .04, [
        [side * .4, .06, side * .74, .2, side * .66, .5],
        [side * .54, .8, side * .16, .6, side * .04, .16],
      ]);
      if (pass == 0) {
        outlinePath(canvas, upper);
        outlinePath(canvas, lower);
      } else {
        fillPath(canvas, upper, const Color(0xFF9C8CFF));
        fillPath(canvas, lower, const Color(0xFFC3A6FF));
        fillPath(
          canvas,
          ovalPath(side * .58, -.42, .15, .13),
          const Color(0xFFE6DDFF),
        );
        fillPath(
          canvas,
          ovalPath(side * .44, .4, .1, .1),
          const Color(0xFFF2EAFF),
        );
        final feeler = curvePath(side * .02, -.24, [
          [side * .06, -.44, side * .14, -.56, side * .26, -.62],
        ]);
        strokePath(canvas, feeler, inkColor, .045);
      }
    }
  }
  fillPath(canvas, ovalPath(0, .06, .07, .34), inkColor);
}

void paintPaw(Canvas canvas) {
  final pad = curvePath(0, -.06, [
    [.3, -.06, .58, .3, .54, .54],
    [.48, .8, .2, .66, 0, .66],
    [-.2, .66, -.48, .8, -.54, .54],
    [-.58, .3, -.3, -.06, 0, -.06],
  ]);
  for (final pass in [0, 1]) {
    for (final side in [-1.0, 1.0]) {
      final outer = ovalPath(side * .66, -.14, .16, .22);
      final inner = ovalPath(side * .25, -.52, .18, .24);
      if (pass == 0) {
        outlinePath(canvas, outer);
        outlinePath(canvas, inner);
        outlinePath(canvas, pad);
      } else {
        fillPath(canvas, outer, const Color(0xFFFF9EB5));
        fillPath(canvas, inner, const Color(0xFFFF9EB5));
      }
    }
  }
  fillPath(canvas, pad, const Color(0xFFFF9EB5));
}

void paintMusic(Canvas canvas) {
  const color = Color(0xFF7A6BFF);
  final beam = polygonPath([-.38, -.58, .6, -.8, .6, -.52, -.38, -.3]);
  for (final pass in [0, 1]) {
    for (final x in [-.38, .6]) {
      final top = x < 0 ? -.44 : -.66;
      final bottom = x < 0 ? .6 : .38;
      final stem = curvePath(x, top, [
        [x, top, x, bottom, x, bottom],
      ]);
      final head = ovalPath(x - .18, bottom, .25, .19);
      if (pass == 0) {
        strokePath(canvas, stem, whiteColor, .3);
        outlinePath(canvas, head);
        outlinePath(canvas, beam);
      } else {
        strokePath(canvas, stem, color, .13);
        fillPath(canvas, head, color);
      }
    }
  }
  strokePath(canvas, beam, color, .06);
  fillPath(canvas, beam, color);
}

void paintCamera(Canvas canvas) {
  final body = boxPath(-.8, -.4, .8, .62, .2);
  final top = boxPath(-.34, -.64, .34, -.2, .12);
  outlinePath(canvas, top);
  outlinePath(canvas, body);
  fillPath(canvas, top, const Color(0xFFFFB3C7));
  fillPath(canvas, body, const Color(0xFFFFC9D8));
  fillPath(canvas, boxPath(-.8, -.02, .8, .28, .01), const Color(0xFFFF9DB9));
  fillPath(canvas, ovalPath(0, .12, .4, .4), whiteColor);
  fillPath(canvas, ovalPath(0, .12, .3, .3), const Color(0xFF4B5A7A));
  fillPath(canvas, ovalPath(0, .12, .18, .18), const Color(0xFF2C3650));
  fillPath(canvas, ovalPath(-.1, .02, .07, .07), whiteColor);
  fillPath(canvas, ovalPath(.58, -.2, .08, .08), const Color(0xFFFFE07A));
}

void paintCake(Canvas canvas) {
  final plate = ovalPath(0, .68, .88, .14);
  final base = boxPath(-.68, -.06, .68, .7, .14);
  final candle = boxPath(-.06, -.62, .06, -.1, .04);
  final flame = curvePath(0, -.96, [
    [.16, -.78, .14, -.62, 0, -.62],
    [-.14, -.62, -.16, -.78, 0, -.96],
  ]);
  for (final part in [plate, base, candle, flame]) {
    outlinePath(canvas, part);
  }
  fillPath(canvas, plate, const Color(0xFFBFDDF2));
  fillPath(canvas, base, const Color(0xFFFFE2B8));
  final cream = curvePath(-.7, .1, [
    [-.74, -.26, -.4, -.22, 0, -.22],
    [.4, -.22, .74, -.26, .7, .1],
    [.68, .32, .46, .32, .42, .14],
    [.38, .36, .16, .36, .12, .14],
    [.08, .34, -.14, .34, -.18, .14],
    [-.22, .38, -.44, .38, -.46, .14],
    [-.5, .32, -.68, .3, -.7, .1],
  ]);
  fillPath(canvas, cream, const Color(0xFFFF9DB9));
  fillPath(canvas, candle, const Color(0xFF8FC7FF));
  fillPath(canvas, flame, const Color(0xFFFFB03A));
  paintCuteFace(canvas, 0, .44, .18);
}
