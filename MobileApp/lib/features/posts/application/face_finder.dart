import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';

/// Vị trí và biểu cảm của một khuôn mặt trong ảnh vuông 1080x1080.
class FaceSpot {
  const FaceSpot({
    required this.center,
    required this.width,
    this.angle = 0,
    this.smile = .5,
    this.leftEyeOpen = true,
    this.rightEyeOpen = true,
  });

  final Offset center;
  final double width;

  /// Độ nghiêng đầu theo chiều kim đồng hồ, tính bằng radian.
  final double angle;

  /// Mức độ cười, từ 0 đến 1.
  final double smile;

  /// Trái/phải tính theo hướng nhìn vào ảnh.
  final bool leftEyeOpen;
  final bool rightEyeOpen;
}

typedef FaceFinder = Future<List<FaceSpot>> Function(Uint8List png);

/// Tìm khuôn mặt bằng ML Kit chạy ngay trên điện thoại: không tốn phí, không
/// gửi ảnh lên server và dùng được khi mất mạng.
Future<List<FaceSpot>> findFacesOnDevice(Uint8List png) async {
  final detector = FaceDetector(
    options: FaceDetectorOptions(
      enableClassification: true,
      enableLandmarks: true,
      performanceMode: FaceDetectorMode.accurate,
    ),
  );
  // ML Kit đọc ảnh từ file, nên cần một file tạm và xóa ngay sau khi dùng.
  final folder = await Directory.systemTemp.createTemp('chibi');
  try {
    final file = File('${folder.path}/photo.png');
    await file.writeAsBytes(png, flush: true);
    final faces = await detector.processImage(
      InputImage.fromFilePath(file.path),
    );
    return faces.map(_toSpot).toList();
  } finally {
    await detector.close();
    await folder.delete(recursive: true);
  }
}

FaceSpot _toSpot(Face face) {
  // ML Kit đặt tên mắt theo người trong ảnh: mắt trái của họ nằm bên phải ảnh.
  final imageRight = face.landmarks[FaceLandmarkType.leftEye]?.position;
  final imageLeft = face.landmarks[FaceLandmarkType.rightEye]?.position;
  final angle = imageRight == null || imageLeft == null
      ? 0.0
      : math.atan2(
          (imageRight.y - imageLeft.y).toDouble(),
          (imageRight.x - imageLeft.x).toDouble(),
        );
  return FaceSpot(
    center: face.boundingBox.center,
    width: face.boundingBox.width,
    angle: angle,
    smile: face.smilingProbability ?? .5,
    leftEyeOpen: (face.rightEyeOpenProbability ?? 1) > .3,
    rightEyeOpen: (face.leftEyeOpenProbability ?? 1) > .3,
  );
}
