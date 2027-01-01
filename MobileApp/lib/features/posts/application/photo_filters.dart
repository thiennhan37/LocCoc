import 'package:flutter/material.dart';

/// Nhóm filter, hiển thị thành các tab để dễ tìm.
enum PhotoFilterGroup {
  natural('Tự nhiên'),
  film('Film'),
  mood('Cảm xúc'),
  mono('Đơn sắc'),
  art('Sáng tạo');

  const PhotoFilterGroup(this.label);
  final String label;
}

/// Một lớp màu chuyển sắc phủ lên ảnh: ánh nắng, vệt sáng, tối góc...
class PhotoOverlay {
  const PhotoOverlay(this.gradient, this.blend);
  final Gradient gradient;
  final BlendMode blend;
}

/// Công thức của một filter. Các bước được áp dụng đúng theo thứ tự khai báo.
class PhotoLook {
  const PhotoLook({
    this.saturation = 1,
    this.duotone,
    this.contrast = 1,
    this.brightness = 0,
    this.gain = const Color(0xFFFFFFFF),
    this.lift = const Color(0xFF000000),
    this.glow = 0,
    this.overlays = const [],
  });

  /// 0 = đen trắng, 1 = giữ nguyên, lớn hơn 1 = rực hơn.
  final double saturation;

  /// Thay toàn bộ màu bằng dải từ màu thứ nhất (vùng tối) đến màu thứ hai (vùng
  /// sáng). Khi có giá trị này thì [saturation] không còn tác dụng.
  final (Color, Color)? duotone;

  /// 1 = giữ nguyên, lớn hơn 1 = tương phản mạnh hơn.
  final double contrast;

  /// Cộng thêm độ sáng, từ -1 đến 1.
  final double brightness;

  /// Nhuộm vùng sáng; trắng = giữ nguyên.
  final Color gain;

  /// Nhuộm và nâng vùng tối, tạo cảm giác "mờ phim"; đen = giữ nguyên.
  final Color lift;

  /// Độ tỏa sáng mềm (0 đến 1).
  final double glow;

  final List<PhotoOverlay> overlays;

  /// Có hiệu ứng nào ngoài phép đổi màu từng điểm ảnh hay không.
  bool get hasEffects => glow > 0 || overlays.isNotEmpty;

  /// Gộp các bước đổi màu thành một ma trận 4x5 cho [ColorFilter.matrix].
  ///
  /// [strength] từ 0 (ảnh gốc) đến 1 (đủ độ đậm).
  List<double> matrix(double strength) {
    final offset = 127.5 * (1 - contrast) + brightness * 255;
    var result = _colorStep();
    result = _multiply(
      _channels((contrast, contrast, contrast), (offset, offset, offset)),
      result,
    );
    result = _multiply(
      _channels((gain.r, gain.g, gain.b), (0, 0, 0)),
      result,
    );
    result = _multiply(
      _channels(
        (1 - lift.r, 1 - lift.g, 1 - lift.b),
        (lift.r * 255, lift.g * 255, lift.b * 255),
      ),
      result,
    );
    return [
      for (var i = 0; i < 20; i++)
        _identity[i] + (result[i] - _identity[i]) * strength,
    ];
  }

  List<double> _colorStep() {
    // Mắt người nhạy với xanh lá nhất, nên ba kênh có trọng số khác nhau.
    const r = .2126, g = .7152, b = .0722;
    final tones = duotone;
    if (tones != null) {
      final (dark, light) = tones;
      List<double> row(double from, double to) => [
        (to - from) * r,
        (to - from) * g,
        (to - from) * b,
        0,
        from * 255,
      ];
      return [
        ...row(dark.r, light.r),
        ...row(dark.g, light.g),
        ...row(dark.b, light.b),
        ...[0, 0, 0, 1, 0],
      ];
    }
    final s = saturation;
    final gray = 1 - s;
    return [
      ...[r * gray + s, g * gray, b * gray, 0, 0],
      ...[r * gray, g * gray + s, b * gray, 0, 0],
      ...[r * gray, g * gray, b * gray + s, 0, 0],
      ...[0, 0, 0, 1, 0],
    ];
  }

  static const List<double> _identity = [
    ...[1, 0, 0, 0, 0],
    ...[0, 1, 0, 0, 0],
    ...[0, 0, 1, 0, 0],
    ...[0, 0, 0, 1, 0],
  ];

  /// Nhân rồi cộng riêng từng kênh đỏ, lục, lam.
  static List<double> _channels(
    (double, double, double) scale,
    (double, double, double) offset,
  ) => [
    ...[scale.$1, 0, 0, 0, offset.$1],
    ...[0, scale.$2, 0, 0, offset.$2],
    ...[0, 0, scale.$3, 0, offset.$3],
    ...[0, 0, 0, 1, 0],
  ];

  /// Ma trận tương đương với việc áp dụng [first] rồi tới [second].
  static List<double> _multiply(List<double> second, List<double> first) => [
    for (var row = 0; row < 4; row++)
      for (var col = 0; col < 5; col++)
        [
          for (var k = 0; k < 4; k++)
            second[row * 5 + k] * first[k * 5 + col],
          if (col == 4) second[row * 5 + 4],
        ].reduce((a, b) => a + b),
  ];
}

/// Tối dần về bốn góc, kéo mắt nhìn vào giữa ảnh.
const _softVignette = PhotoOverlay(
  RadialGradient(
    radius: .78,
    colors: [Color(0x00000000), Color(0x14000000), Color(0x59000000)],
    stops: [.35, .7, 1],
  ),
  BlendMode.srcOver,
);

const _deepVignette = PhotoOverlay(
  RadialGradient(
    radius: .76,
    colors: [Color(0x00000000), Color(0x30000000), Color(0xA6000000)],
    stops: [.25, .62, 1],
  ),
  BlendMode.srcOver,
);

/// Muốn thêm filter mới chỉ cần thêm một dòng ở đây; màn hình tự hiển thị.
enum PhotoFilter {
  original('Gốc', PhotoFilterGroup.natural, PhotoLook()),
  clear(
    'Trong trẻo',
    PhotoFilterGroup.natural,
    PhotoLook(
      saturation: 1.12,
      contrast: 1.06,
      brightness: .045,
      gain: Color(0xFFFAFDFF),
      lift: Color(0xFF05080C),
    ),
  ),
  golden(
    'Nắng vàng',
    PhotoFilterGroup.natural,
    PhotoLook(
      saturation: 1.12,
      contrast: 1.04,
      brightness: .05,
      gain: Color(0xFFFFF4DE),
      lift: Color(0xFF140A00),
      overlays: [
        PhotoOverlay(
          LinearGradient(
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
            colors: [Color(0x80FFC35A), Color(0x00FFC35A)],
          ),
          BlendMode.softLight,
        ),
      ],
    ),
  ),
  mono(
    'Đen trắng',
    PhotoFilterGroup.mono,
    PhotoLook(saturation: 0, contrast: 1.1, brightness: .01),
  ),
  fresh(
    'Tươi tắn',
    PhotoFilterGroup.natural,
    PhotoLook(saturation: 1.38, contrast: 1.08, brightness: .03),
  ),
  warm(
    'Ấm',
    PhotoFilterGroup.natural,
    PhotoLook(
      saturation: 1.05,
      brightness: .035,
      gain: Color(0xFFFFF4E0),
      lift: Color(0xFF120800),
    ),
  ),
  cool(
    'Lạnh',
    PhotoFilterGroup.natural,
    PhotoLook(
      saturation: .95,
      contrast: 1.04,
      brightness: .04,
      gain: Color(0xFFE6F3FF),
      lift: Color(0xFF000812),
    ),
  ),
  peach(
    'Má đào',
    PhotoFilterGroup.natural,
    PhotoLook(
      saturation: 1.04,
      contrast: .95,
      brightness: .06,
      gain: Color(0xFFFFF1EC),
      lift: Color(0xFF1A0C0E),
      glow: .14,
    ),
  ),
  milk(
    'Sữa',
    PhotoFilterGroup.natural,
    PhotoLook(
      saturation: .82,
      contrast: .9,
      brightness: .08,
      gain: Color(0xFFFFFBF2),
      lift: Color(0xFF1E1A16),
    ),
  ),
  vintage(
    'Vintage',
    PhotoFilterGroup.film,
    PhotoLook(
      saturation: .72,
      contrast: 1.02,
      brightness: .04,
      gain: Color(0xFFFFEBC4),
      lift: Color(0xFF2A1A12),
      overlays: [_softVignette],
    ),
  ),
  filmWarm(
    'Film nắng',
    PhotoFilterGroup.film,
    PhotoLook(
      saturation: 1.1,
      contrast: 1.08,
      brightness: .035,
      gain: Color(0xFFFFF0D2),
      lift: Color(0xFF1C1210),
      overlays: [_softVignette],
    ),
  ),
  filmGreen(
    'Film xanh',
    PhotoFilterGroup.film,
    PhotoLook(
      saturation: .9,
      contrast: 1.03,
      brightness: .04,
      gain: Color(0xFFF1FBE4),
      lift: Color(0xFF0A2018),
      overlays: [_softVignette],
    ),
  ),
  cinema(
    'Điện ảnh',
    PhotoFilterGroup.film,
    PhotoLook(
      saturation: 1.02,
      contrast: 1.14,
      brightness: .01,
      gain: Color(0xFFFFE8CC),
      lift: Color(0xFF00202A),
      overlays: [_softVignette],
    ),
  ),
  faded(
    'Phai màu',
    PhotoFilterGroup.film,
    PhotoLook(
      saturation: .62,
      contrast: .88,
      brightness: .03,
      gain: Color(0xFFFFF8EE),
      lift: Color(0xFF302A30),
    ),
  ),
  retro(
    'Retro 90',
    PhotoFilterGroup.film,
    PhotoLook(
      saturation: 1.18,
      contrast: 1.06,
      brightness: .02,
      gain: Color(0xFFFFEFD9),
      lift: Color(0xFF26102A),
      overlays: [
        PhotoOverlay(
          LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0x66FF7A59), Color(0x005B4BFF), Color(0x665B4BFF)],
            stops: [0, .5, 1],
          ),
          BlendMode.softLight,
        ),
      ],
    ),
  ),
  sunset(
    'Hoàng hôn',
    PhotoFilterGroup.mood,
    PhotoLook(
      saturation: 1.15,
      contrast: 1.05,
      brightness: .02,
      gain: Color(0xFFFFE9D2),
      lift: Color(0xFF1C0A1E),
      overlays: [
        PhotoOverlay(
          LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0x99FF8A3D), Color(0x66FF4F7B), Color(0x804A2A8C)],
          ),
          BlendMode.softLight,
        ),
      ],
    ),
  ),
  blossom(
    'Anh đào',
    PhotoFilterGroup.mood,
    PhotoLook(
      saturation: 1.02,
      contrast: .96,
      brightness: .06,
      gain: Color(0xFFFFEDF4),
      lift: Color(0xFF220F1C),
      glow: .16,
      overlays: [
        PhotoOverlay(
          RadialGradient(
            center: Alignment.topLeft,
            radius: 1.3,
            colors: [Color(0x59FF9CC4), Color(0x00FF9CC4)],
          ),
          BlendMode.screen,
        ),
      ],
    ),
  ),
  forest(
    'Rừng sâu',
    PhotoFilterGroup.mood,
    PhotoLook(
      saturation: .86,
      contrast: 1.1,
      gain: Color(0xFFF4F8E2),
      lift: Color(0xFF041A12),
      overlays: [_deepVignette],
    ),
  ),
  ocean(
    'Biển xanh',
    PhotoFilterGroup.mood,
    PhotoLook(
      saturation: 1.12,
      contrast: 1.05,
      brightness: .04,
      gain: Color(0xFFE4F8FF),
      lift: Color(0xFF001826),
      overlays: [
        PhotoOverlay(
          LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0x0000B4D8), Color(0x7300B4D8)],
          ),
          BlendMode.softLight,
        ),
      ],
    ),
  ),
  night(
    'Đêm phố',
    PhotoFilterGroup.mood,
    PhotoLook(
      saturation: 1.15,
      contrast: 1.2,
      brightness: -.04,
      gain: Color(0xFFE8E4FF),
      lift: Color(0xFF0E0A2C),
      overlays: [_deepVignette],
    ),
  ),
  dreamy(
    'Mộng mơ',
    PhotoFilterGroup.mood,
    PhotoLook(
      saturation: 1.08,
      contrast: .94,
      brightness: .01,
      gain: Color(0xFFFFF4FA),
      lift: Color(0xFF14101E),
      glow: .42,
    ),
  ),
  noir(
    'Noir',
    PhotoFilterGroup.mono,
    PhotoLook(
      saturation: 0,
      contrast: 1.42,
      brightness: -.02,
      overlays: [_deepVignette],
    ),
  ),
  silver(
    'Bạc',
    PhotoFilterGroup.mono,
    PhotoLook(
      saturation: 0,
      contrast: .92,
      brightness: .05,
      gain: Color(0xFFF6F9FF),
      lift: Color(0xFF26282E),
    ),
  ),
  sepia(
    'Nâu cổ',
    PhotoFilterGroup.mono,
    PhotoLook(
      duotone: (Color(0xFF24150C), Color(0xFFFFF0D4)),
      contrast: 1.08,
      overlays: [_softVignette],
    ),
  ),
  indigo(
    'Xanh chàm',
    PhotoFilterGroup.mono,
    PhotoLook(
      duotone: (Color(0xFF0B1836), Color(0xFFEAF4FF)),
      contrast: 1.12,
    ),
  ),
  lightLeak(
    'Lọt sáng',
    PhotoFilterGroup.art,
    PhotoLook(
      saturation: 1.05,
      brightness: .02,
      gain: Color(0xFFFFF3E0),
      lift: Color(0xFF1A0E0A),
      overlays: [
        PhotoOverlay(
          RadialGradient(
            center: Alignment(1.1, -.5),
            radius: .8,
            colors: [Color(0xE6FF7A2F), Color(0x73FF3D5A), Color(0x00FF3D5A)],
            stops: [0, .45, 1],
          ),
          BlendMode.screen,
        ),
        PhotoOverlay(
          RadialGradient(
            center: Alignment(-1.1, 1),
            radius: .6,
            colors: [Color(0x80FFC24D), Color(0x00FFC24D)],
          ),
          BlendMode.screen,
        ),
      ],
    ),
  ),
  rainbow(
    'Cầu vồng',
    PhotoFilterGroup.art,
    PhotoLook(
      saturation: 1.05,
      brightness: .03,
      overlays: [
        PhotoOverlay(
          LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xB3FF5E7E),
              Color(0xB3FFC94D),
              Color(0xB35BE3A0),
              Color(0xB34DB5FF),
              Color(0xB3A56BFF),
            ],
          ),
          BlendMode.softLight,
        ),
      ],
    ),
  ),
  neon(
    'Neon',
    PhotoFilterGroup.art,
    PhotoLook(
      saturation: 1.25,
      contrast: 1.15,
      lift: Color(0xFF14062E),
      overlays: [
        PhotoOverlay(
          LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            colors: [Color(0xCCFF1F8F), Color(0xCC1FD8FF)],
          ),
          BlendMode.softLight,
        ),
      ],
    ),
  ),
  berry(
    'Tím hồng',
    PhotoFilterGroup.art,
    PhotoLook(
      duotone: (Color(0xFF2B0F54), Color(0xFFFFDCE4)),
      contrast: 1.15,
    ),
  ),
  citrus(
    'Cam lam',
    PhotoFilterGroup.art,
    PhotoLook(
      duotone: (Color(0xFF083B4C), Color(0xFFFFE6BE)),
      contrast: 1.18,
    ),
  );

  const PhotoFilter(this.label, this.group, this.look);
  final String label;
  final PhotoFilterGroup group;
  final PhotoLook look;
}
