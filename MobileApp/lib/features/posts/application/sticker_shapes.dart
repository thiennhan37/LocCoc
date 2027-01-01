import 'package:flutter/material.dart';
import 'cute_stickers.dart';
import 'wearable_stickers.dart';

enum StickerGroup { cute, wearable }

/// Danh sách sticker do app tự vẽ. Muốn thêm hình mới: viết một hàm vẽ rồi khai
/// báo thêm một dòng ở đây, bảng chọn sẽ tự hiển thị.
enum StickerShape {
  heart('Tim', StickerGroup.cute, paintHeart),
  star('Sao', StickerGroup.cute, paintStar),
  sparkle('Lấp lánh', StickerGroup.cute, paintSparkles),
  flower('Hoa', StickerGroup.cute, paintFlower),
  bear('Gấu', StickerGroup.cute, paintBear),
  cloud('Mây', StickerGroup.cute, paintCloud),
  rainbow('Cầu vồng', StickerGroup.cute, paintRainbow),
  sun('Mặt trời', StickerGroup.cute, paintSun),
  moon('Mặt trăng', StickerGroup.cute, paintMoon),
  strawberry('Dâu tây', StickerGroup.cute, paintStrawberry),
  bubbleTea('Trà sữa', StickerGroup.cute, paintBubbleTea),
  cake('Bánh kem', StickerGroup.cute, paintCake),
  gift('Hộp quà', StickerGroup.cute, paintGift),
  balloon('Bóng bay', StickerGroup.cute, paintBalloon),
  ghost('Ma nhỏ', StickerGroup.cute, paintGhost),
  butterfly('Bướm', StickerGroup.cute, paintButterfly),
  paw('Dấu chân', StickerGroup.cute, paintPaw),
  bolt('Tia sét', StickerGroup.cute, paintBolt),
  music('Nốt nhạc', StickerGroup.cute, paintMusic),
  camera('Máy ảnh', StickerGroup.cute, paintCamera),
  crown('Vương miện', StickerGroup.wearable, paintCrown),
  bow('Nơ', StickerGroup.wearable, paintBow),
  glasses('Kính râm', StickerGroup.wearable, paintGlasses),
  heartGlasses('Kính tim', StickerGroup.wearable, paintHeartGlasses),
  roundGlasses('Kính tròn', StickerGroup.wearable, paintRoundGlasses),
  whiskers('Tai mèo', StickerGroup.wearable, paintWhiskers),
  bunnyEars('Tai thỏ', StickerGroup.wearable, paintBunnyEars),
  flowerCrown('Vòng hoa', StickerGroup.wearable, paintFlowerCrown),
  halo('Vòng thiên thần', StickerGroup.wearable, paintHalo),
  devilHorns('Sừng quỷ', StickerGroup.wearable, paintDevilHorns),
  partyHat('Mũ sinh nhật', StickerGroup.wearable, paintPartyHat),
  santaHat('Mũ Noel', StickerGroup.wearable, paintSantaHat),
  gradCap('Mũ cử nhân', StickerGroup.wearable, paintGradCap),
  headphones('Tai nghe', StickerGroup.wearable, paintHeadphones),
  mustache('Ria mép', StickerGroup.wearable, paintMustache),
  blush('Má hồng', StickerGroup.wearable, paintBlush),
  tears('Nước mắt', StickerGroup.wearable, paintTears);

  const StickerShape(this.label, this.group, this.paint);
  final String label;
  final StickerGroup group;

  /// Vẽ hình trong ô vuông từ -1 đến 1.
  final void Function(Canvas canvas) paint;
}
