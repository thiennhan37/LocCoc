import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import '../../../core/network/api_client.dart';
import '../../auth/data/services/auth_api_client.dart';
import '../../users/data/user_api_client.dart';
import '../application/photo_renderer.dart';
import '../data/post_api.dart';
import 'ai_preview_screen.dart';

class PublishedPhoto {
  const PublishedPhoto(this.bytes, this.postId, {this.mediaType = 0});
  final Uint8List bytes;
  final String postId;
  final int mediaType;
}

class PhotoEditorScreen extends StatefulWidget {
  const PhotoEditorScreen({
    super.key,
    required this.photo,
    this.api,
    this.ownerId,
    this.userApi,
  });
  final Uint8List photo;
  final PostApi? api;
  final String? ownerId;
  final UserApiClient? userApi;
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
  }

  Future<void> _openAi() async {
    if (_sending || _preparingAi || _originalImage == null) return;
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
    if (_sending || _preparingAi || _image == null) return;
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
      _exported ??= await PhotoRenderer.render(_image!, _filter, _caption);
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
                    const SizedBox(height: 12),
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
                    const SizedBox(height: 28),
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
                                  ),
                                )
                              else if (_error == null)
                                const Center(
                                  child: CircularProgressIndicator(
                                    color: Colors.white,
                                  ),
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
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    TextButton.icon(
                      onPressed: _sending || _preparingAi || _image == null
                          ? null
                          : _openAi,
                      icon: const Icon(Icons.auto_awesome),
                      label: const Text('Sửa ảnh bằng AI'),
                    ),
                    if (_image != _originalImage)
                      TextButton(
                        onPressed: _sending || _preparingAi
                            ? null
                            : () {
                                final previous = _image;
                                setState(() {
                                  _image = _originalImage;
                                  _invalidate();
                                });
                                previous?.dispose();
                              },
                        child: const Text('Khôi phục ảnh gốc'),
                      ),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: PhotoFilter.values
                            .map(
                              (filter) => Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                ),
                                child: ChoiceChip(
                                  label: Text(filter.label),
                                  selected: _filter == filter,
                                  selectedColor: const Color(0xFFFFC23A),
                                  labelStyle: TextStyle(
                                    color: _filter == filter
                                        ? Colors.black
                                        : Colors.white,
                                  ),
                                  onSelected: _sending
                                      ? null
                                      : (_) {
                                          if (_filter == filter) return;
                                          setState(() {
                                            _filter = filter;
                                            _invalidate();
                                          });
                                        },
                                ),
                              ),
                            )
                            .toList(),
                      ),
                    ),
                    const SizedBox(height: 24),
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
                            onPressed: _sending || _image == null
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
