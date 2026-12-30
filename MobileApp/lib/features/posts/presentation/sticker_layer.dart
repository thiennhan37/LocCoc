import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import '../application/photo_renderer.dart';

/// Lớp trong suốt nằm trên ảnh để di chuyển, phóng to và xoay sticker.
///
/// Lớp này chỉ nhận thao tác và vẽ khung chọn; bản thân sticker do
/// [PhotoRenderer] vẽ nên ảnh gửi đi không bao giờ dính khung chọn.
class StickerLayer extends StatefulWidget {
  const StickerLayer({
    super.key,
    required this.stickers,
    required this.selectedId,
    required this.enabled,
    required this.onSelected,
    required this.onChanged,
  });

  final List<PhotoSticker> stickers;
  final int? selectedId;
  final bool enabled;
  final ValueChanged<int?> onSelected;
  final ValueChanged<PhotoSticker> onChanged;

  @override
  State<StickerLayer> createState() => _StickerLayerState();
}

class _StickerLayerState extends State<StickerLayer> {
  /// Sticker đang được giữ. Lưu bản mới nhất tại đây vì có thể có nhiều lần di
  /// chuyển trong một khung hình, trước khi widget kịp nhận danh sách mới.
  PhotoSticker? _grabbed;
  bool _dragging = false;
  double _startSize = 0;
  double _startAngle = 0;

  /// Chỉ giữ thao tác khi ngón đầu tiên chạm trúng sticker; chạm chỗ khác thì
  /// trang vẫn cuộn bình thường. Ngón thứ hai được đặt ở bất cứ đâu.
  bool _grab(Offset point) {
    if (!widget.enabled) return false;
    if (_dragging) return true;
    // Duyệt ngược vì sticker thêm sau nằm trên cùng.
    for (final sticker in widget.stickers.reversed) {
      if (sticker.contains(point)) {
        _grabbed = sticker;
        return true;
      }
    }
    return false;
  }

  void _start() {
    final sticker = _grabbed;
    if (sticker == null) return;
    _dragging = true;
    _startSize = sticker.size;
    _startAngle = sticker.angle;
    if (widget.selectedId != sticker.id) widget.onSelected(sticker.id);
  }

  void _update(ScaleUpdateDetails details, double unit) {
    final sticker = _grabbed;
    if (sticker == null || !widget.enabled) return;
    final moved = sticker.center + details.focalPointDelta * unit;
    final changed = sticker.copyWith(
      // Tâm luôn nằm trong ảnh để không làm mất sticker.
      center: Offset(
        moved.dx.clamp(0, PhotoRenderer.dimension).toDouble(),
        moved.dy.clamp(0, PhotoRenderer.dimension).toDouble(),
      ),
      size: _startSize * details.scale,
      angle: _startAngle + details.rotation,
    );
    _grabbed = changed;
    widget.onChanged(changed);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      // Số đơn vị của ảnh 1080 ứng với một điểm trên màn hình.
      final unit = PhotoRenderer.dimension / constraints.maxWidth;
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => widget.onSelected(null),
        child: RawGestureDetector(
          behavior: HitTestBehavior.opaque,
          gestures: {
            _StickerGesture:
                GestureRecognizerFactoryWithHandlers<_StickerGesture>(
                  _StickerGesture.new,
                  (gesture) => gesture
                    ..canGrab = ((point) => _grab(point * unit))
                    ..onStart = ((_) => _start())
                    ..onUpdate = ((details) => _update(details, unit))
                    ..onEnd = ((details) {
                      if (details.pointerCount == 0) _dragging = false;
                    }),
                ),
          },
          child: CustomPaint(
            size: Size.infinite,
            painter: _SelectionPainter(_selected),
          ),
        ),
      );
    },
  );

  PhotoSticker? get _selected {
    for (final sticker in widget.stickers) {
      if (sticker.id == widget.selectedId) return sticker;
    }
    return null;
  }
}

/// Giành quyền ngay khi chạm trúng sticker, nếu không trang sẽ cuộn theo ngón
/// tay thay vì kéo sticker.
class _StickerGesture extends ScaleGestureRecognizer {
  bool Function(Offset localPosition)? canGrab;

  @override
  bool isPointerAllowed(PointerDownEvent event) =>
      super.isPointerAllowed(event) &&
      (canGrab?.call(event.localPosition) ?? false);

  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    resolve(GestureDisposition.accepted);
  }
}

class _SelectionPainter extends CustomPainter {
  const _SelectionPainter(this.sticker);
  final PhotoSticker? sticker;

  @override
  void paint(Canvas canvas, Size size) {
    final selected = sticker;
    if (selected == null) return;
    final unit = size.width / PhotoRenderer.dimension;
    canvas.save();
    canvas.translate(selected.center.dx * unit, selected.center.dy * unit);
    canvas.rotate(selected.angle);
    final side = selected.size * unit;
    final frame = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset.zero, width: side, height: side),
      const Radius.circular(12),
    );
    // Hai nét chồng nhau để nhìn rõ trên cả nền sáng lẫn nền tối.
    for (final (color, width) in [
      (const Color(0x66000000), 4.0),
      (const Color(0xFFFFFFFF), 1.5),
    ]) {
      canvas.drawRRect(
        frame,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = width,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SelectionPainter old) => old.sticker != sticker;
}
