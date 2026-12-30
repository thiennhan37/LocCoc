import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import '../../../core/network/api_client.dart';
import '../../auth/data/services/auth_api_client.dart';
import '../../users/data/user_api_client.dart';
import '../application/chibi_maker.dart';
import '../application/chibi_painter.dart';
import '../application/face_finder.dart';
import '../application/photo_renderer.dart';
import '../data/post_api.dart';
import 'ai_preview_screen.dart';
import 'photo_filter_picker.dart';
import 'sticker_layer.dart';
import 'sticker_panels.dart';

class PublishedPhoto {
  const PublishedPhoto(this.bytes, this.postId, {this.mediaType = 0});
  final Uint8List bytes;
  final String postId;
  final int mediaType;
}

enum _EditorTool {
  filter('Bộ lọc'),
  chibi('Chibi'),
  sticker('Sticker');

  const _EditorTool(this.label);
  final String label;
}

class PhotoEditorScreen extends StatefulWidget {
  const PhotoEditorScreen({
    super.key,
    required this.photo,
    this.api,
    this.ownerId,
    this.userApi,
    this.findFaces = findFacesOnDevice,
  });
  final Uint8List photo;
  final PostApi? api;
  final String? ownerId;
  final UserApiClient? userApi;

  /// Cách tìm khuôn mặt cho chibi; test thay bằng bản giả lập.
  final FaceFinder findFaces;
  @override
  State<PhotoEditorScreen> createState() => _PhotoEditorScreenState();
}

class _PhotoEditorScreenState extends State<PhotoEditorScreen> {
  ui.Image? _image;
  ui.Image? _originalImage;
  bool _preparingAi = false;
  String? _error;
  String _caption = '';
  final _captionController = TextEditingController();
  PhotoFilter _filter = PhotoFilter.original;
  double _strength = 1;
  _EditorTool _tool = _EditorTool.filter;

  /// Theo thứ tự từ dưới lên trên. Luôn thay bằng danh sách mới khi có thay đổi.
  List<PhotoSticker> _stickers = const [];
  int? _selectedSticker;
  int _nextStickerId = 1;
  bool _findingFaces = false;
  String? _notice;
  bool _sending = false;
  Uint8List? _exported;
  String? _requestId;
  late final PostApi _api = widget.api ?? PostApi(session: widget.userApi);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final codec = await ui.instantiateImageCodec(
        widget.photo,
        targetWidth: 1600,
        allowUpscaling: false,
      );
      final ui.Image image;
      try {
        image = (await codec.getNextFrame()).image;
      } finally {
        codec.dispose();
      }
      if (!mounted) {
        image.dispose();
        return;
      }
      setState(() {
        _image = image;
        _originalImage = image;
      });
    } catch (_) {
      if (mounted) setState(() => _error = 'Không đọc được ảnh. Hãy chụp lại.');
    }
  }

  @override
  void dispose() {
    _captionController.dispose();
    _image?.dispose();
    if (!identical(_originalImage, _image)) _originalImage?.dispose();
    super.dispose();
  }

  void _invalidate() {
    _exported = null;
    _requestId = null;
    _error = null;
    _notice = null;
  }

  ChibiStyle? get _chibiStyle {
    for (final sticker in _stickers) {
      if (sticker.art case ChibiArt(:final look)) return look.style;
    }
    return null;
  }

  /// Chibi gắn với khuôn mặt trong ảnh hiện tại, nên phải bỏ đi khi đổi ảnh.
  void _removeChibis() {
    _stickers = [
      for (final sticker in _stickers)
        if (sticker.art is! ChibiArt) sticker,
    ];
    _selectedSticker = null;
  }

  Future<void> _selectChibi(ChibiStyle? style) async {
    final image = _image;
    if (_sending || _preparingAi || _findingFaces || image == null) return;
    final current = _chibiStyle;
    if (style == current) return;
    if (style == null) {
      setState(() {
        _removeChibis();
        _invalidate();
      });
      return;
    }
    if (current != null) {
      // Đã có chibi: chỉ thay kiểu, giữ nguyên vị trí người dùng đã chỉnh.
      setState(() {
        _stickers = [
          for (final sticker in _stickers)
            if (sticker.art case ChibiArt(:final look))
              sticker.copyWith(art: ChibiArt(look.withStyle(style)))
            else
              sticker,
        ];
        _invalidate();
      });
      return;
    }
    setState(() {
      _findingFaces = true;
      _notice = null;
    });
    var chibis = const <PhotoSticker>[];
    try {
      chibis = await makeChibis(
        image: image,
        style: style,
        findFaces: widget.findFaces,
        firstId: _nextStickerId,
      );
    } catch (_) {
      // Máy không hỗ trợ nhận diện: vẫn cho đặt chibi bằng tay như bên dưới.
    }
    if (!mounted) return;
    final found = chibis.isNotEmpty;
    if (!found) {
      chibis = [
        PhotoSticker(
          id: _nextStickerId,
          art: ChibiArt(ChibiLook(style: style, smile: .8)),
          center: const Offset(540, 500),
          size: 600,
        ),
      ];
    }
    setState(() {
      _findingFaces = false;
      _nextStickerId += chibis.length;
      // Chibi nằm dưới cùng để có thể đội vương miện, đeo kính cho nó.
      _stickers = [...chibis, ..._stickers];
      _selectedSticker = found ? null : chibis.first.id;
      _invalidate();
      if (!found) {
        _notice = 'Không thấy khuôn mặt nào. Hãy kéo chibi vào đúng chỗ nhé.';
      }
    });
  }

  void _addSticker(StickerArt art) {
    setState(() {
      final id = _nextStickerId++;
      // Lệch nhau một chút để các sticker thêm liên tiếp không đè khít lên nhau.
      final shift = (id % 5 - 2) * 60.0;
      _stickers = [
        ..._stickers,
        PhotoSticker(
          id: id,
          art: art,
          center: Offset(540 + shift, 420 + shift),
          // Nhãn chữ dẹt nên cần rộng hơn mới dễ đọc.
          size: art is TextArt ? 460 : 300,
        ),
      ];
      _selectedSticker = id;
      _invalidate();
    });
  }

  void _changeSticker(PhotoSticker changed) {
    setState(() {
      _stickers = [
        for (final sticker in _stickers)
          sticker.id == changed.id ? changed : sticker,
      ];
      _invalidate();
    });
  }

  void _deleteSticker(int id) {
    setState(() {
      _stickers = [
        for (final sticker in _stickers)
          if (sticker.id != id) sticker,
      ];
      _selectedSticker = null;
      _invalidate();
    });
  }

  void _selectFilter(PhotoFilter filter) {
    // Chọn lại filter cũ thì giữ nguyên ảnh đã xuất, để lần gửi lại không bị trùng.
    if (_filter == filter) return;
    setState(() {
      _filter = filter;
      _strength = 1;
      _invalidate();
    });
  }

  Future<void> _openAi() async {
    if (_sending || _preparingAi || _findingFaces || _originalImage == null) {
      return;
    }
    setState(() => _preparingAi = true);
    try {
      final source = await PhotoRenderer.render(
        _originalImage!,
        PhotoFilter.original,
        '',
      );
      if (!mounted) return;
      final accepted = await Navigator.push<Uint8List>(
        context,
        MaterialPageRoute(
          builder: (_) => AiPreviewScreen(source: source, api: _api),
        ),
      );
      if (!mounted || accepted == null) return;
      final codec = await ui.instantiateImageCodec(
        accepted,
        targetWidth: 1600,
        allowUpscaling: false,
      );
      late final ui.Image next;
      try {
        next = (await codec.getNextFrame()).image;
      } finally {
        codec.dispose();
      }
      if (!mounted) {
        next.dispose();
        return;
      }
      final previous = _image;
      setState(() {
        _image = next;
        _filter = PhotoFilter.original;
        _strength = 1;
        _removeChibis();
        _invalidate();
      });
      if (!identical(previous, _originalImage)) previous?.dispose();
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'Không mở được ảnh AI. Ảnh hiện tại vẫn được giữ.',
        );
      }
    } finally {
      if (mounted) setState(() => _preparingAi = false);
    }
  }

  String _newId() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 15) | 64;
    bytes[8] = (bytes[8] & 63) | 128;
    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
  }

  Future<void> _editText() async {
    if (_sending) return;
    final controller = _captionController..text = _caption;
    final result = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF202020),
      builder: (context) => Padding(
        padding: EdgeInsets.fromLTRB(
          24,
          24,
          24,
          MediaQuery.viewInsetsOf(context).bottom + 24,
        ),
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                key: const ValueKey('photo-caption'),
                controller: controller,
                autofocus: true,
                maxLength: 200,
                maxLines: 3,
                style: const TextStyle(color: Colors.white),
                cursorColor: Colors.white,
                decoration: const InputDecoration(
                  filled: true,
                  fillColor: Color(0xFF303030),
                  hintText: 'Thêm một tin nhắn',
                  hintStyle: TextStyle(color: Colors.white54),
                  counterStyle: TextStyle(color: Colors.white54),
                ),
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: () => Navigator.pop(context, controller.text.trim()),
                child: const Text('Xong'),
              ),
            ],
          ),
        ),
      ),
    );
    if (mounted && result != null && result != _caption) {
      setState(() {
        _caption = result;
        _invalidate();
      });
    }
  }

  Future<void> _send() async {
    if (_sending || _preparingAi || _findingFaces || _image == null) return;
    final ownerId = widget.ownerId ?? widget.userApi?.session.user.id;
    if (ownerId == null || ownerId.isEmpty) {
      setState(() => _error = 'Hãy đăng nhập để gửi ảnh.');
      return;
    }
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      _exported ??= await PhotoRenderer.render(
        _image!,
        _filter,
        _caption,
        strength: _strength,
        stickers: _stickers,
      );
      _requestId ??= _newId();
      final post = await _api.publishPhoto(
        ownerId: ownerId,
        requestId: _requestId!,
        png: _exported!,
        caption: _caption,
      );
      if (!mounted) return;
      setState(() => _sending = false);
      Navigator.pop(context, PublishedPhoto(_exported!, post['id'] as String));
    } catch (error) {
      if (mounted) {
        setState(
          () => _error = error is ApiException
              ? error.message
              : error is AuthApiException &&
                    (error.statusCode == 401 || error.statusCode == 403)
              ? 'Phiên đăng nhập không hợp lệ. Hãy đăng nhập lại để gửi ảnh.'
              : 'Chưa gửi được ảnh. Ảnh vẫn ở đây, hãy thử lại.',
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Widget _toolTab(_EditorTool tool) {
    final active = _tool == tool;
    return TextButton(
      key: ValueKey('tool-${tool.name}'),
      onPressed: active ? null : () => setState(() => _tool = tool),
      style: TextButton.styleFrom(
        foregroundColor: Colors.white60,
        disabledForegroundColor: Colors.white,
        textStyle: TextStyle(
          fontSize: 16,
          fontWeight: active ? FontWeight.w800 : FontWeight.w600,
        ),
      ),
      child: Text(tool.label),
    );
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_sending,
    child: Theme(
      data: ThemeData.dark(useMaterial3: true),
      child: Scaffold(
        backgroundColor: Colors.black,
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 540),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 18, 16, 30),
                child: Column(
                  children: [
                    const Text(
                      'Khoảnh khắc của bạn',
                      style: TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Một chút màu. Một lời nhắn.',
                      style: TextStyle(color: Colors.white54, fontSize: 13),
                    ),
                    const SizedBox(height: 16),
                    AspectRatio(
                      aspectRatio: 1,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(48),
                        child: ColoredBox(
                          color: const Color(0xFF1B1B1B),
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              if (_image != null)
                                CustomPaint(
                                  key: const ValueKey('edited-photo'),
                                  painter: PhotoPainter(
                                    _image!,
                                    _filter,
                                    _caption,
                                    strength: _strength,
                                    stickers: _stickers,
                                  ),
                                )
                              else if (_error == null)
                                const Center(
                                  child: CircularProgressIndicator(
                                    color: Colors.white,
                                  ),
                                ),
                              if (_stickers.isNotEmpty)
                                StickerLayer(
                                  key: const ValueKey('sticker-layer'),
                                  stickers: _stickers,
                                  selectedId: _selectedSticker,
                                  enabled: !_sending,
                                  onSelected: (id) =>
                                      setState(() => _selectedSticker = id),
                                  onChanged: _changeSticker,
                                ),
                              if (_caption.isEmpty && _image != null)
                                Align(
                                  alignment: const Alignment(0, .82),
                                  child: TextButton(
                                    onPressed: _sending ? null : _editText,
                                    style: TextButton.styleFrom(
                                      backgroundColor: Colors.black54,
                                      foregroundColor: Colors.white,
                                    ),
                                    child: const Text(
                                      'Thêm một tin nhắn',
                                      style: TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ),
                              if (_selectedSticker case final id?)
                                Positioned(
                                  top: 20,
                                  right: 20,
                                  child: IconButton.filled(
                                    tooltip: 'Xóa sticker',
                                    onPressed: _sending
                                        ? null
                                        : () => _deleteSticker(id),
                                    style: IconButton.styleFrom(
                                      backgroundColor: Colors.black54,
                                      foregroundColor: Colors.white,
                                    ),
                                    icon: const Icon(
                                      Icons.delete_outline_rounded,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextButton.icon(
                      onPressed:
                          _sending ||
                              _preparingAi ||
                              _findingFaces ||
                              _image == null
                          ? null
                          : _openAi,
                      icon: const Icon(Icons.auto_awesome),
                      label: const Text('Sửa ảnh bằng AI'),
                    ),
                    if (_image != _originalImage)
                      TextButton(
                        onPressed: _sending || _preparingAi || _findingFaces
                            ? null
                            : () {
                                final previous = _image;
                                setState(() {
                                  _image = _originalImage;
                                  _removeChibis();
                                  _invalidate();
                                });
                                previous?.dispose();
                              },
                        child: const Text('Khôi phục ảnh gốc'),
                      ),
                    // Tự thu nhỏ khi màn hình hẹp hoặc cỡ chữ hệ thống lớn.
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        children: [
                          for (final tool in _EditorTool.values) _toolTab(tool),
                        ],
                      ),
                    ),
                    if (_image != null && _tool == _EditorTool.chibi)
                      ChibiPanel(
                        selected: _chibiStyle,
                        busy: _findingFaces,
                        enabled: !_sending && !_preparingAi,
                        onSelected: _selectChibi,
                      ),
                    if (_image != null && _tool == _EditorTool.sticker)
                      StickerPanel(
                        enabled: !_sending && !_findingFaces,
                        onAdd: _addSticker,
                      ),
                    if (_notice != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          _notice!,
                          key: const ValueKey('photo-notice'),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Color(0xFFFFC23A),
                            fontSize: 12,
                          ),
                        ),
                      ),
                    if (_image != null && _tool == _EditorTool.filter)
                      PhotoFilterPicker(
                        image: _image!,
                        selected: _filter,
                        strength: _strength,
                        enabled: !_sending,
                        onSelected: _selectFilter,
                        onStrengthChanged: (value) => setState(() {
                          _strength = value;
                          _invalidate();
                        }),
                      ),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        IconButton(
                          tooltip: 'Chụp lại',
                          onPressed: _sending
                              ? null
                              : () => Navigator.pop(context),
                          icon: const Icon(Icons.close_rounded, size: 38),
                        ),
                        SizedBox(
                          width: 96,
                          height: 96,
                          child: FilledButton(
                            key: const ValueKey('send-photo'),
                            onPressed:
                                _sending || _findingFaces || _image == null
                                ? null
                                : _send,
                            style: FilledButton.styleFrom(
                              shape: const CircleBorder(),
                              backgroundColor: const Color(0xFFFFC23A),
                              foregroundColor: Colors.black,
                            ),
                            child: _sending
                                ? const SizedBox(
                                    width: 28,
                                    height: 28,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 3,
                                    ),
                                  )
                                : const Icon(Icons.send_rounded, size: 40),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Thêm chữ',
                          onPressed: _sending ? null : _editText,
                          icon: const Icon(Icons.text_fields_rounded, size: 36),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      _sending ? 'Đang gửi ảnh…' : 'Gửi khoảnh khắc',
                      style: const TextStyle(
                        color: Colors.white70,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (_error != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 18),
                        child: Text(
                          _error!,
                          key: const ValueKey('photo-error'),
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Color(0xFFFFA998)),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
