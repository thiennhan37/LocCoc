import 'package:flutter/material.dart';
import '../application/chibi_painter.dart';
import '../application/photo_renderer.dart';
import '../application/sticker_shapes.dart';

const _accent = Color(0xFFFFC23A);
const _tileColor = Color(0xFF242424);

/// Dải chọn kiểu chibi. [selected] là null khi ảnh chưa có chibi.
class ChibiPanel extends StatelessWidget {
  const ChibiPanel({
    super.key,
    required this.selected,
    required this.busy,
    required this.enabled,
    required this.onSelected,
  });

  final ChibiStyle? selected;
  final bool busy;
  final bool enabled;
  final ValueChanged<ChibiStyle?> onSelected;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      const SizedBox(height: 12),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            _tile('Không', null),
            for (final style in ChibiStyle.values) _tile(style.label, style),
          ],
        ),
      ),
      const SizedBox(height: 10),
      Text(
        busy ? 'Đang tìm khuôn mặt…' : 'Kéo để di chuyển, chụm để phóng, xoay.',
        style: const TextStyle(color: Colors.white54, fontSize: 12),
      ),
    ],
  );

  Widget _tile(String label, ChibiStyle? style) {
    final active = selected == style;
    return Semantics(
      button: true,
      selected: active,
      child: GestureDetector(
        key: ValueKey('chibi-${style?.name ?? 'none'}'),
        behavior: HitTestBehavior.opaque,
        onTap: enabled && !busy ? () => onSelected(style) : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Column(
            children: [
              Container(
                width: 76,
                height: 76,
                decoration: BoxDecoration(
                  color: _tileColor,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: active ? _accent : Colors.transparent,
                    width: 2,
                  ),
                ),
                child: style == null
                    ? const Icon(Icons.block_rounded, color: Colors.white54)
                    : CustomPaint(
                        painter: _ArtPainter(
                          ChibiArt(ChibiLook(style: style, smile: .8)),
                          // Tai thỏ cao nên phải thu nhỏ và hạ xuống.
                          zoom: style == ChibiStyle.bunny ? .27 : .34,
                          drop: style == ChibiStyle.bunny ? .5 : .06,
                        ),
                      ),
              ),
              const SizedBox(height: 4),
              Text(
                label,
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
    );
  }
}

/// Bảng sticker chia theo nhóm: hình app tự vẽ, nhãn chữ và emoji của máy.
class StickerPanel extends StatefulWidget {
  const StickerPanel({super.key, required this.enabled, required this.onAdd});

  final bool enabled;
  final ValueChanged<StickerArt> onAdd;

  @override
  State<StickerPanel> createState() => _StickerPanelState();
}

class _StickerPanelState extends State<StickerPanel> {
  static const _texts = [
    TextArt('Xinh xỉu', Color(0xFFFF6F9C)),
    TextArt('Yêu quá', Color(0xFFE8455A)),
    TextArt('Hihi', Color(0xFFF08A24)),
    TextArt('Mlem mlem', Color(0xFFD9577E)),
    TextArt('Đỉnh nóc', Color(0xFF6F5BE8)),
    TextArt('Chill', Color(0xFF2F9E8F)),
    TextArt('Cuối tuần rồi', Color(0xFF2F86D6)),
    TextArt('Cà phê không?', Color(0xFF8A5A3C)),
    TextArt('Nhớ bạn', Color(0xFFB0509E)),
    TextArt('Buồn ngủ', Color(0xFF4B5A9A)),
    TextArt('Đói quá', Color(0xFFD9702B)),
    TextArt('Học bài thôi', Color(0xFF3B7D4F)),
    TextArt('Đi trốn', Color(0xFF257F9E)),
    TextArt('Hết nước chấm', Color(0xFFC23B4E)),
    TextArt('LOVE', Color(0xFFFF4F7B)),
    TextArt('OMG!', Color(0xFF7A3FD1)),
    TextArt('WOW', Color(0xFFE59A12)),
    TextArt('Best friend', Color(0xFF3D8BD9)),
    TextArt('Chúc mừng sinh nhật', Color(0xFFE0568A)),
    TextArt('Chúc mừng năm mới', Color(0xFFD63A3A)),
  ];

  static const Map<String, String> _emojis = {
    'Mặt cười':
        '😀 😂 🤣 😊 🥰 😍 😘 😎 🤩 🥳 😜 🤪 😋 🤗 🤭 🤔 😏 🙄 😴 🥱 '
        '🥺 😢 😭 😤 😡 🤯 😱 🥶 🥵 🤧 😷 🤠 👻 💀 🤖 👽 🤡 💩 😇 😈',
    'Tình yêu':
        '💖 💗 💓 💞 💕 💘 💝 💔 🧡 💛 💚 💙 💜 🤍 🖤 💋 💌 💍 💐 🌹 '
        '👍 👎 👏 🙌 👌 ✌️ 🤞 🤟 🤙 👋 💪 🙏 🤝 👀 👑 💯 ✨ 💫 🔥 🎀',
    'Con vật':
        '🐶 🐱 🐭 🐹 🐰 🦊 🐻 🐼 🐨 🐯 🦁 🐮 🐷 🐸 🐵 🐔 🐧 🐥 🦆 🦉 '
        '🦄 🐴 🐝 🦋 🐞 🐢 🐙 🦀 🐬 🐳 🦈 🦖 🦕 🐘 🦒 🐿️ 🦔 🦥 🐾 🐲',
    'Đồ ăn':
        '🍎 🍉 🍓 🍒 🍑 🥭 🍍 🥑 🍌 🍇 🍔 🍟 🍕 🌭 🌮 🍜 🍝 🍣 🍱 🍙 '
        '🍗 🥐 🥖 🥚 🍿 🍦 🍩 🍪 🎂 🍰 🧁 🍫 🍭 🍮 🧋 ☕ 🍵 🥤 🍹 🍻',
    'Đi chơi':
        '⚽ 🏀 🏐 🏸 🎮 🎲 🎯 🎨 🎬 🎤 🎧 🎸 🎹 🎵 📸 🎉 🎊 🎈 🎁 🏆 '
        '✈️ 🚗 🛵 🚲 🚀 ⛺ 🏖️ 🏝️ 🏔️ 🌋 🌈 ☀️ 🌙 ⭐ ⚡ ❄️ ☔ 🌊 🌸 🌻 '
        '🌴 🍀 🍁 🌵 📚 💻 📱 💡 ⏰ 🎓',
  };

  static const _labels = ['Dễ thương', 'Phụ kiện', 'Chữ'];

  final _scroll = ScrollController();
  String _tab = _labels.first;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _showTab(String tab) {
    if (_tab == tab) return;
    setState(() => _tab = tab);
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  List<Widget> _tilesOf(String tab) {
    final emojis = _emojis[tab];
    if (emojis != null) {
      return [
        for (final emoji in emojis.split(' '))
          _tile('sticker-$emoji', emoji, EmojiArt(emoji)),
      ];
    }
    if (tab == 'Chữ') {
      return [
        for (final art in _texts)
          _tile('sticker-${art.text}', art.text, art, width: 104),
      ];
    }
    final group = tab == 'Phụ kiện'
        ? StickerGroup.wearable
        : StickerGroup.cute;
    return [
      for (final shape in StickerShape.values)
        if (shape.group == group)
          _tile('sticker-${shape.name}', shape.label, ShapeArt(shape)),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final tiles = _tilesOf(_tab);
    return Column(
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final label in [..._labels, ..._emojis.keys]) _tabFor(label),
            ],
          ),
        ),
        // Xếp xen kẽ thành hai hàng cùng cuộn ngang.
        SingleChildScrollView(
          controller: _scroll,
          scrollDirection: Axis.horizontal,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final row in [0, 1])
                Row(
                  children: [
                    for (var i = row; i < tiles.length; i += 2) tiles[i],
                  ],
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _tabFor(String label) {
    final active = _tab == label;
    return TextButton(
      key: ValueKey('sticker-tab-$label'),
      onPressed: () => _showTab(label),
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

  Widget _tile(
    String key,
    String label,
    StickerArt art, {
    double width = 56,
  }) => Semantics(
    button: true,
    label: label,
    child: GestureDetector(
      key: ValueKey(key),
      onTap: widget.enabled ? () => widget.onAdd(art) : null,
      child: Container(
        width: width,
        height: 56,
        margin: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: _tileColor,
          borderRadius: BorderRadius.circular(16),
        ),
        child: CustomPaint(painter: _ArtPainter(art, zoom: width == 56 ? .38 : .48)),
      ),
    ),
  );
}

/// Vẽ một sticker vừa trong ô chọn.
class _ArtPainter extends CustomPainter {
  const _ArtPainter(this.art, {required this.zoom, this.drop = 0});
  final StickerArt art;
  final double zoom;
  final double drop;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(size.width * zoom);
    canvas.translate(0, drop);
    art.paint(canvas);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ArtPainter old) => old.art != art;
}
