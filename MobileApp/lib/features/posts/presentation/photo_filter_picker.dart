import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import '../application/photo_renderer.dart';

/// Thanh chọn filter: tab nhóm, dải ảnh xem trước và thanh chỉnh độ đậm.
class PhotoFilterPicker extends StatefulWidget {
  const PhotoFilterPicker({
    super.key,
    required this.image,
    required this.selected,
    required this.strength,
    required this.enabled,
    required this.onSelected,
    required this.onStrengthChanged,
  });

  final ui.Image image;
  final PhotoFilter selected;
  final double strength;
  final bool enabled;
  final ValueChanged<PhotoFilter> onSelected;
  final ValueChanged<double> onStrengthChanged;

  @override
  State<PhotoFilterPicker> createState() => _PhotoFilterPickerState();
}

class _PhotoFilterPickerState extends State<PhotoFilterPicker> {
  static const _accent = Color(0xFFFFC23A);

  final _scroll = ScrollController();

  /// Nhóm đang xem, null = tất cả.
  PhotoFilterGroup? _group;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _showGroup(PhotoFilterGroup? group) {
    if (_group == group) return;
    setState(() => _group = group);
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  @override
  Widget build(BuildContext context) {
    final group = _group;
    // "Gốc" có mặt ở mọi nhóm để luôn bỏ filter được ngay.
    final filters = PhotoFilter.values.where(
      (filter) =>
          group == null ||
          filter == PhotoFilter.original ||
          filter.group == group,
    );
    final canAdjust = widget.selected != PhotoFilter.original;
    return Column(
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _groupTab('Tất cả', null),
              for (final item in PhotoFilterGroup.values)
                _groupTab(item.label, item),
            ],
          ),
        ),
        const SizedBox(height: 4),
        SingleChildScrollView(
          key: const ValueKey('photo-filters'),
          controller: _scroll,
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [for (final filter in filters) _thumbnail(filter)],
          ),
        ),
        // Luôn giữ chỗ cho thanh trượt để nút gửi không bị nhảy vị trí.
        SizedBox(
          height: 40,
          child: canAdjust
              ? Row(
                  children: [
                    const Text(
                      'Độ đậm',
                      style: TextStyle(color: Colors.white70, fontSize: 12),
                    ),
                    Expanded(
                      child: Slider(
                        key: const ValueKey('filter-strength'),
                        value: widget.strength,
                        activeColor: _accent,
                        onChanged: widget.enabled
                            ? widget.onStrengthChanged
                            : null,
                      ),
                    ),
                    SizedBox(
                      width: 40,
                      child: Text(
                        '${(widget.strength * 100).round()}%',
                        textAlign: TextAlign.end,
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                )
              : null,
        ),
      ],
    );
  }

  Widget _groupTab(String label, PhotoFilterGroup? group) {
    final active = _group == group;
    return TextButton(
      onPressed: () => _showGroup(group),
      style: TextButton.styleFrom(
        foregroundColor: active ? _accent : Colors.white60,
        minimumSize: const Size(48, 40),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        textStyle: TextStyle(
          fontSize: 13,
          fontWeight: active ? FontWeight.w800 : FontWeight.w500,
        ),
      ),
      child: Text(label),
    );
  }

  Widget _thumbnail(PhotoFilter filter) {
    final active = widget.selected == filter;
    return Semantics(
      button: true,
      selected: active,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.enabled ? () => widget.onSelected(filter) : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: SizedBox(
            width: 68,
            child: Column(
              children: [
                Container(
                  width: 68,
                  height: 68,
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: active ? _accent : Colors.transparent,
                      width: 2,
                    ),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(13),
                    // Ảnh nhỏ chỉ vẽ lại khi đổi ảnh, không vẽ lại khi kéo thanh trượt.
                    child: RepaintBoundary(
                      child: CustomPaint(
                        size: Size.infinite,
                        painter: PhotoPainter(
                          widget.image,
                          filter,
                          '',
                          quality: FilterQuality.medium,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  filter.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                    color: active ? _accent : Colors.white70,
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
