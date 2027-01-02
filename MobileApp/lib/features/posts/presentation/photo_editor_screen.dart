import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import '../../../core/theme/lc_tokens.dart';
import '../../../core/theme/phosphor_icons.dart';
import '../../../core/widgets/lc_widgets.dart';
import '../../../core/network/api_client.dart';
import '../../auth/data/services/auth_api_client.dart';
import '../../users/data/user_api_client.dart';
import '../application/photo_renderer.dart';
import '../data/post_api.dart';
import 'ai_preview_screen.dart';

class PublishedPhoto {
  const PublishedPhoto(this.bytes, this.postId);
  final Uint8List bytes;
  final String postId;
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
      showDragHandle: true,
      builder: (context) {
        final t = context.lc;
        return Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            0,
            20,
            MediaQuery.viewInsetsOf(context).bottom + 16,
          ),
          child: SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Lời nhắn trên ảnh',
                  style: LcType.barTitle.copyWith(
                    color: t.text,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  key: const ValueKey('photo-caption'),
                  controller: controller,
                  autofocus: true,
                  maxLength: 200,
                  maxLines: 3,
                  minLines: 1,
                  style: LcType.body.copyWith(color: t.text, fontSize: 17),
                  cursorColor: t.accent,
                  decoration: InputDecoration(
                    filled: true,
                    fillColor: t.surface2,
                    hintText: 'Thêm một lời nhắn',
                    counterStyle: LcType.caption.copyWith(color: t.text2),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: LcButton(
                        label: 'Hủy',
                        kind: LcButtonKind.neutral,
                        onPressed: () => Navigator.pop(context),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: LcButton(
                        label: 'Xong',
                        onPressed: () =>
                            Navigator.pop(context, controller.text.trim()),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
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

  Widget _filterTile(LcTokens t, PhotoFilter filter) {
    final selected = _filter == filter;
    return Padding(
      padding: const EdgeInsets.only(right: 10),
      child: Semantics(
        selected: selected,
        button: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _sending
              ? null
              : () {
                  if (_filter == filter) return;
                  setState(() {
                    _filter = filter;
                    _invalidate();
                  });
                },
          child: Column(
            children: [
              Container(
                width: 60,
                height: 60,
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: selected ? t.accent : Colors.transparent,
                    width: 2,
                  ),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(13),
                  child: ColoredBox(
                    color: t.surface2,
                    child: _image == null
                        ? null
                        : ColorFiltered(
                            colorFilter: ColorFilter.matrix(filter.matrix),
                            child: RawImage(image: _image, fit: BoxFit.cover),
                          ),
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                filter.label,
                style: LcType.caption.copyWith(
                  color: selected ? t.accent : t.text2,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.lc;
    final busy = _sending || _preparingAi;
    return PopScope(
      canPop: !_sending,
      child: Scaffold(
        backgroundColor: t.bg,
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 540),
              child: Column(
                children: [
                  SizedBox(
                    height: 56,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Row(
                        children: [
                          LcCircleButton(
                            tooltip: 'Chụp lại',
                            icon: PhosphorIconsBold.x,
                            onPressed: _sending
                                ? null
                                : () => Navigator.pop(context),
                          ),
                          Expanded(
                            child: Text(
                              'Khoảnh khắc của bạn',
                              textAlign: TextAlign.center,
                              style: LcType.barTitle.copyWith(color: t.text),
                            ),
                          ),
                          const SizedBox(width: 44),
                        ],
                      ),
                    ),
                  ),
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          AspectRatio(
                            aspectRatio: 1,
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(
                                LcTokens.rPhoto,
                              ),
                              child: ColoredBox(
                                color: t.photo,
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
                                    if (_image != null && _caption.isEmpty)
                                      Align(
                                        alignment: const Alignment(0, .84),
                                        child: Tooltip(
                                          message: 'Thêm chữ',
                                          child: TextButton.icon(
                                            onPressed: _sending
                                                ? null
                                                : _editText,
                                            style: TextButton.styleFrom(
                                              backgroundColor: Colors.black
                                                  .withValues(alpha: .45),
                                              foregroundColor: Colors.white,
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 16,
                                                  ),
                                              textStyle: LcType.label,
                                            ),
                                            icon: const Icon(
                                              PhosphorIconsBold.textT,
                                              size: 16,
                                            ),
                                            label: const Text('Thêm lời nhắn'),
                                          ),
                                        ),
                                      ),
                                    if (_image != null && _caption.isNotEmpty)
                                      Positioned(
                                        top: 14,
                                        right: 14,
                                        child: LcCircleButton(
                                          tooltip: 'Thêm chữ',
                                          icon: PhosphorIconsBold.textT,
                                          background: Colors.black.withValues(
                                            alpha: .45,
                                          ),
                                          foreground: Colors.white,
                                          onPressed: _sending
                                              ? null
                                              : _editText,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                for (final filter in PhotoFilter.values)
                                  _filterTile(t, filter),
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),
                          LcButton(
                            label: 'Sửa ảnh bằng AI',
                            icon: PhosphorIconsRegular.magicWand,
                            kind: LcButtonKind.tonal,
                            loading: _preparingAi,
                            onPressed: busy || _image == null ? null : _openAi,
                          ),
                          if (_image != _originalImage)
                            LcButton(
                              label: 'Khôi phục ảnh gốc',
                              icon: PhosphorIconsRegular.arrowCounterClockwise,
                              kind: LcButtonKind.ghost,
                              height: 44,
                              onPressed: busy
                                  ? null
                                  : () {
                                      final previous = _image;
                                      setState(() {
                                        _image = _originalImage;
                                        _invalidate();
                                      });
                                      previous?.dispose();
                                    },
                            ),
                          if (_error != null) ...[
                            const SizedBox(height: 12),
                            LcNotice(
                              key: const ValueKey('photo-error'),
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
                    child: LcButton(
                      key: const ValueKey('send-photo'),
                      label: _sending ? 'Đang gửi ảnh…' : 'Gửi khoảnh khắc',
                      icon: PhosphorIconsFill.paperPlaneTilt,
                      loading: _sending,
                      onPressed: _sending || _image == null ? null : _send,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
