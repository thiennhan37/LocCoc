import 'package:mobile_app/core/theme/lc_tokens.dart';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import '../../../core/theme/phosphor_icons.dart';
import '../../../core/widgets/lc_widgets.dart';
import '../../../core/network/api_client.dart';
import '../../auth/data/services/auth_api_client.dart';
import '../data/post_api.dart';

/// Paid generation is explicit and independent of publishing.
class AiPreviewScreen extends StatefulWidget {
  const AiPreviewScreen({super.key, required this.source, required this.api});
  final Uint8List source;
  final PostApi api;
  @override
  State<AiPreviewScreen> createState() => _AiPreviewScreenState();
}

class _AiPreviewScreenState extends State<AiPreviewScreen> {
  String _filter = 'handwritten_diary';
  Uint8List? _result;
  bool _busy = false;
  bool _original = false;
  String? _error;

  String _attemptId() {
    final random = Random.secure();
    final bytes = List.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 15) | 64;
    bytes[8] = (bytes[8] & 63) | 128;
    final h = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
  }

  Future<void> _generate() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await widget.api.enhancePhoto(
        requestId: _attemptId(),
        png: widget.source,
        filterId: _filter,
      );
      if (!mounted) return;
      // Verify decoding before enabling accept; no provider request here.
      final codec = await ui.instantiateImageCodec(
        result,
        targetWidth: 1600,
        allowUpscaling: false,
      );
      try {
        (await codec.getNextFrame()).image.dispose();
      } finally {
        codec.dispose();
      }
      if (mounted) setState(() => _result = result);
    } catch (error) {
      if (mounted) {
        final throttled =
            (error is AuthApiException && error.statusCode == 429) ||
            (error is ApiException && error.statusCode == 429);
        setState(
          () => _error = throttled
              ? 'Bạn đang thao tác quá nhanh (chạm giới hạn lượt mỗi phút). Hãy đợi khoảng 1 phút rồi thử lại.'
              : 'Chưa sửa được ảnh. Ảnh gốc vẫn còn. Tạo lại có thể phát sinh thêm phí.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  static const _styles = <(String, String, List<double>)>[
    ('handwritten_diary', 'Nhật ký viết tay', _warmPaper),
    ('subject_sticker', 'Sticker chủ thể', _identity),
    ('film_vintage', 'Phim cổ điển', _sepia),
    ('anime_illustration', 'Minh họa anime', _vivid),
    ('watercolor_painting', 'Tranh màu nước', _soft),
    ('cinematic_night', 'Đêm điện ảnh', _night),
  ];
  static const _identity = <double>[
    1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 1, 0, //
  ];
  static const _warmPaper = <double>[
    1.05, .05, 0, 0, 12, .02, 1, 0, 0, 8, 0, 0, .9, 0, 0, 0, 0, 0, 1, 0, //
  ];
  static const _sepia = <double>[
    .39,
    .77,
    .19,
    0,
    0,
    .35,
    .69,
    .17,
    0,
    0,
    .27,
    .53,
    .13,
    0,
    0,
    0,
    0,
    0,
    1, //
    0,
  ];
  static const _vivid = <double>[
    1.3,
    -.15,
    -.15,
    0,
    0,
    -.15,
    1.3,
    -.15,
    0,
    0,
    -.15,
    -.15,
    1.3,
    0,
    0,
    0,
    0, //
    0, 1, 0,
  ];
  static const _soft = <double>[
    .8, .1, .1, 0, 30, .1, .8, .1, 0, 30, .1, .1, .8, 0, 30, 0, 0, 0, 1, 0, //
  ];
  static const _night = <double>[
    .6, 0, 0, 0, -10, 0, .7, 0, 0, 0, 0, .1, 1.1, 0, 20, 0, 0, 0, 1, 0, //
  ];

  void _select(String id) {
    if (_busy || _filter == id) return;
    setState(() {
      _filter = id;
      _result = null;
      _error = null;
    });
  }

  Widget _styleTile(LcTokens t, (String, String, List<double>) style) {
    final (id, label, matrix) = style;
    final selected = _filter == id;
    return Semantics(
      selected: selected,
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _select(id),
        child: Column(
          children: [
            AspectRatio(
              aspectRatio: 1.25,
              child: Container(
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: selected ? t.accent : Colors.transparent,
                    width: 2,
                  ),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(15),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ColorFiltered(
                        colorFilter: ColorFilter.matrix(matrix),
                        child: Image.memory(
                          widget.source,
                          fit: BoxFit.cover,
                          gaplessPlayback: true,
                        ),
                      ),
                      if (id == 'subject_sticker')
                        Center(
                          child: Icon(
                            PhosphorIconsRegular.scissors,
                            color: Colors.white,
                            size: 22,
                            shadows: const [
                              Shadow(blurRadius: 6, color: Colors.black54),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: LcType.caption.copyWith(
                color: selected ? t.accent : t.text,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.lc;
    final sticker = _filter == 'subject_sticker';
    final showCheckerboard = _result != null && sticker && !_original;
    return Scaffold(
      backgroundColor: t.bg,
      appBar: const LcTopBar(title: 'Sửa ảnh bằng AI'),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 540),
            child: Column(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        AspectRatio(
                          aspectRatio: 1.5,
                          child: GestureDetector(
                            onLongPressStart: (_) =>
                                setState(() => _original = true),
                            onLongPressEnd: (_) =>
                                setState(() => _original = false),
                            onLongPressCancel: () =>
                                setState(() => _original = false),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(
                                LcTokens.rPhoto,
                              ),
                              child: ColoredBox(
                                color: t.photo,
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    CustomPaint(
                                      painter: showCheckerboard
                                          ? const _DarkCheckerboardPainter()
                                          : null,
                                      child: Image.memory(
                                        _original
                                            ? widget.source
                                            : (_result ?? widget.source),
                                        fit: BoxFit.cover,
                                        gaplessPlayback: true,
                                      ),
                                    ),
                                    Align(
                                      alignment: const Alignment(0, .8),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 14,
                                          vertical: 7,
                                        ),
                                        decoration: BoxDecoration(
                                          color: Colors.black.withValues(
                                            alpha: .45,
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            999,
                                          ),
                                        ),
                                        child: Text(
                                          'Nhấn giữ để xem ảnh gốc',
                                          style: LcType.caption.copyWith(
                                            color: Colors.white,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                    ),
                                    if (_busy)
                                      ColoredBox(
                                        color: Colors.black38,
                                        child: Center(
                                          child: Column(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              const CircularProgressIndicator(
                                                color: Colors.white,
                                              ),
                                              const SizedBox(height: 10),
                                              Text(
                                                'AI đang sửa ảnh…',
                                                style: LcType.label.copyWith(
                                                  color: Colors.white,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 20),
                        Text(
                          'Chọn phong cách',
                          style: LcType.barTitle.copyWith(
                            color: t.text,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 12),
                        GridView.count(
                          crossAxisCount: 3,
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          mainAxisSpacing: 12,
                          crossAxisSpacing: 10,
                          childAspectRatio: .92,
                          children: [
                            for (final style in _styles) _styleTile(t, style),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              sticker
                                  ? PhosphorIconsRegular.scissors
                                  : PhosphorIconsRegular.info,
                              size: 16,
                              color: t.text2,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                sticker
                                    ? 'Ảnh sẽ được tách nền, chỉ giữ lại chủ thể. '
                                          'Mỗi lần tạo hoặc tạo lại tốn 2.000đ.'
                                    : 'Mỗi lần tạo hoặc tạo lại tốn 2.000đ. '
                                          'Đăng ảnh đã tạo không mất thêm phí.',
                                style: LcType.caption.copyWith(color: t.text2),
                              ),
                            ),
                          ],
                        ),
                        if (_error != null) ...[
                          const SizedBox(height: 12),
                          LcNotice(
                            tone: LcTone.danger,
                            icon: PhosphorIconsFill.warningCircle,
                            message: _error!,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_result != null) ...[
                        LcButton(
                          label: 'Dùng ảnh này',
                          icon: PhosphorIconsBold.check,
                          onPressed: _busy
                              ? null
                              : () => Navigator.pop(context, _result),
                        ),
                        const SizedBox(height: 10),
                      ],
                      LcButton(
                        key: const ValueKey('generate-ai'),
                        label: _busy
                            ? 'AI đang sửa ảnh…'
                            : _result == null
                            ? 'Tạo với AI · 2.000đ'
                            : 'Tạo lại · 2.000đ',
                        icon: PhosphorIconsRegular.magicWand,
                        kind: _result == null
                            ? LcButtonKind.primary
                            : LcButtonKind.tonal,
                        onPressed: _busy ? null : _generate,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DarkCheckerboardPainter extends CustomPainter {
  const _DarkCheckerboardPainter();

  @override
  void paint(Canvas canvas, Size size) {
    const cell = 16.0;
    final dark = Paint()..color = const Color(0xFF141414);
    final light = Paint()..color = const Color(0xFF222222);
    for (var y = 0.0, row = 0; y < size.height; y += cell, row++) {
      for (var x = 0.0, col = 0; x < size.width; x += cell, col++) {
        canvas.drawRect(
          Rect.fromLTWH(
            x,
            y,
            min(cell, size.width - x),
            min(cell, size.height - y),
          ),
          (row + col).isEven ? dark : light,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
