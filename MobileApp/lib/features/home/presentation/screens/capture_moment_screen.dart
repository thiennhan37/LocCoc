import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../../../../core/theme/lc_tokens.dart';
import '../../../../core/widgets/lc_widgets.dart';
import 'package:mobile_app/core/theme/phosphor_icons.dart';
import 'package:image_picker/image_picker.dart';
import '../../../users/data/user_api_client.dart';
import '../../../users/data/profile_image_picker.dart';
import '../../application/camera_session.dart';
import '../../../posts/presentation/photo_editor_screen.dart';

/// Owns camera resources only while this surface is visible and foregrounded.
class CaptureMomentScreen extends StatefulWidget {
  const CaptureMomentScreen({
    super.key,
    required this.ownerId,
    this.camera,
    this.userApi,
    this.embedded = false,
    this.active = true,
    this.header,
    this.onHistory,
    this.onPublished,
    this.imagePicker,
  });
  final String ownerId;
  final UserApiClient? userApi;
  final CameraSession? camera;
  final ProfileImagePicker? imagePicker;
  final bool embedded;
  final bool active;
  final Widget? header;
  final VoidCallback? onHistory;
  final ValueChanged<PublishedPhoto>? onPublished;
  @override
  State<CaptureMomentScreen> createState() => _CaptureMomentScreenState();
}

class _CaptureMomentScreenState extends State<CaptureMomentScreen>
    with WidgetsBindingObserver {
  late final CameraSession _camera = widget.camera ?? CameraSession();
  late final ProfileImagePicker _picker =
      widget.imagePicker ?? ProfileImagePicker(picker: _camera.imagePicker);
  bool _editing = false;
  bool _mediaSuspended = false;
  bool _visible = false;
  bool _running = false;
  Future<void> _cameraTransition = Future.value();
  bool _foreground = true;
  double _edgeDrag = 0;
  bool _advancedFromEdge = false;

  bool _onCameraScroll(ScrollNotification notification) {
    if (!widget.embedded ||
        !widget.active ||
        _editing ||
        widget.onHistory == null) {
      return false;
    }
    if (notification is ScrollStartNotification) {
      _edgeDrag = 0;
      _advancedFromEdge = false;
    }
    // On short screens the camera has its own scrollable content. Once it
    // reaches the bottom, continue the same upward gesture into the feed.
    if (notification is OverscrollNotification &&
        notification.dragDetails != null &&
        notification.overscroll > 0 &&
        !_advancedFromEdge) {
      _edgeDrag += notification.overscroll;
      if (_edgeDrag >= 40) {
        _advancedFromEdge = true;
        widget.onHistory!();
      }
    }
    return false;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final state = WidgetsBinding.instance.lifecycleState;
    _foreground = state == null || state == AppLifecycleState.resumed;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _visible = ModalRoute.isCurrentOf(context) ?? true;
    _syncCamera();
  }

  @override
  void didUpdateWidget(CaptureMomentScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncCamera();
  }

  Future<void> _syncCamera() {
    final run = widget.active && _visible && _foreground && !_mediaSuspended;
    if (_running == run) return _cameraTransition;
    _running = run;
    return _cameraTransition = run ? _camera.start() : _camera.stop();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _syncCamera();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (widget.camera == null) {
      _camera.dispose();
    } else {
      unawaited(_camera.stop());
    }
    super.dispose();
  }

  Future<void> _takePhoto({bool gallery = false}) async {
    if (_editing) return;
    setState(() => _editing = true);
    try {
      Uint8List? photo;
      if (gallery) {
        _mediaSuspended = true;
        await _syncCamera();
        final picked = await _picker.pick(ImageSource.gallery, 'post');
        photo = picked?.bytes;
        if (photo != null) _camera.photo = photo;
      } else {
        await _camera.capture();
        photo = _camera.photo;
        if (photo == null) return;
        _mediaSuspended = true;
        await _syncCamera();
      }
      if (!mounted || photo == null) return;
      final result = await Navigator.of(context).push<PublishedPhoto>(
        MaterialPageRoute(
          builder: (_) => PhotoEditorScreen(
            photo: photo!,
            ownerId: widget.ownerId,
            userApi: widget.userApi,
          ),
        ),
      );
      if (!mounted) return;
      if (result != null) {
        if (widget.embedded) {
          widget.onPublished?.call(result);
        } else {
          Navigator.pop(context, result);
        }
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              error is FormatException
                  ? error.message
                  : 'Chưa thể mở ảnh. Bạn thử lại nhé.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) {
        _camera.retake();
        _mediaSuspended = false;
        setState(() => _editing = false);
        _syncCamera();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.lc;
    return Scaffold(
      backgroundColor: t.bg,
      appBar: widget.embedded
          ? null
          : const LcTopBar(title: 'Khoảnh khắc của bạn'),
      body: SafeArea(
        top: false,
        bottom: !widget.embedded,
        child: AnimatedBuilder(
          animation: _camera,
          builder: (context, _) => LayoutBuilder(
            builder: (context, constraints) =>
                NotificationListener<ScrollNotification>(
                  onNotification: _onCameraScroll,
                  child: SingleChildScrollView(
                    physics: widget.embedded
                        ? const ClampingScrollPhysics()
                        : null,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: constraints.maxHeight,
                      ),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 540),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                              children: [
                                if (widget.header != null) widget.header!,
                                const SizedBox(height: 16),
                                _viewfinder(t),
                                if (_camera.message.isNotEmpty &&
                                    _camera.status == CameraStatus.ready)
                                  Padding(
                                    padding: const EdgeInsets.all(8),
                                    child: Text(
                                      _camera.message,
                                      style: LcType.caption.copyWith(
                                        color: t.text2,
                                      ),
                                    ),
                                  ),
                                const SizedBox(height: 24),
                                _controls(t),
                                const SizedBox(height: 20),
                                if (widget.onHistory != null)
                                  TextButton(
                                    onPressed: _editing
                                        ? null
                                        : widget.onHistory,
                                    style: TextButton.styleFrom(
                                      foregroundColor: t.text,
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          'Lịch sử',
                                          style: LcType.barTitle.copyWith(
                                            color: t.text,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Icon(
                                          PhosphorIconsBold.caretDown,
                                          size: 14,
                                          color: t.text2,
                                        ),
                                      ],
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
          ),
        ),
      ),
    );
  }

  Widget _viewfinder(LcTokens t) {
    final ready = _camera.status == CameraStatus.ready;
    return ClipRRect(
      borderRadius: BorderRadius.circular(LcTokens.rPhoto),
      child: AspectRatio(
        aspectRatio: ready ? 0.85 : 0.9,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(color: ready ? t.photo : t.surface2),
            if (ready)
              _camera.preview()
            else if (_camera.status == CameraStatus.loading && _running)
              Center(child: CircularProgressIndicator(color: t.accent))
            else
              Center(
                child: SingleChildScrollView(
                  primary: false,
                  child: LcEmptyState(
                    framed: true,
                    tileColor: t.surface,
                    icon: PhosphorIconsRegular.cameraSlash,
                    title: _camera.status == CameraStatus.unavailable
                        ? 'Chưa mở được camera'
                        : 'Camera đang tạm dừng',
                    message: _camera.message.isEmpty
                        ? 'Camera đang tạm dừng.'
                        : _camera.message,
                    actions: [
                      if (_camera.status == CameraStatus.unavailable)
                        LcButton(
                          key: const ValueKey('unavailable-gallery-fallback'),
                          expand: false,
                          height: 44,
                          icon: PhosphorIconsRegular.image,
                          label: 'Chọn ảnh từ thư viện',
                          onPressed: widget.active && !_editing
                              ? () => _takePhoto(gallery: true)
                              : null,
                        ),
                      LcButton(
                        expand: false,
                        height: 44,
                        kind: LcButtonKind.ghost,
                        label: 'Thử lại',
                        onPressed: widget.active && !_editing
                            ? _camera.start
                            : null,
                      ),
                    ],
                  ),
                ),
              ),
            if (ready)
              Positioned(
                top: 16,
                left: 16,
                child: LcCircleButton(
                  tooltip: 'Flash',
                  background: Colors.black38,
                  foreground: Colors.white,
                  icon: _camera.flash
                      ? PhosphorIconsFill.lightning
                      : PhosphorIconsRegular.lightningSlash,
                  onPressed: _camera.ready && !_editing
                      ? _camera.toggleFlash
                      : null,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _controls(LcTokens t) {
    final canShoot = _camera.ready && !_editing;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 12),
          child: Tooltip(
            message: 'Chọn ảnh từ thư viện',
            child: Material(
              color: t.surface2,
              borderRadius: BorderRadius.circular(LcTokens.rControl),
              child: InkWell(
                borderRadius: BorderRadius.circular(LcTokens.rControl),
                onTap: _editing ? null : () => _takePhoto(gallery: true),
                child: SizedBox.square(
                  dimension: 56,
                  child: Icon(PhosphorIconsRegular.image, color: t.text),
                ),
              ),
            ),
          ),
        ),
        Semantics(
          label: 'Chụp ảnh',
          button: true,
          child: SizedBox.square(
            dimension: 88,
            child: OutlinedButton(
              key: const ValueKey('capture-moment'),
              onPressed: canShoot ? _takePhoto : null,
              style: OutlinedButton.styleFrom(
                backgroundColor: Colors.transparent,
                padding: const EdgeInsets.all(7),
                shape: const CircleBorder(),
                side: BorderSide(
                  color: canShoot ? t.accent : t.text3,
                  width: 5,
                ),
              ),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: canShoot ? t.accent : t.surface2,
                ),
                child: const SizedBox.expand(),
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(right: 12),
          child: LcCircleButton(
            tooltip: 'Đổi camera',
            size: 56,
            icon: PhosphorIconsRegular.cameraRotate,
            onPressed: _camera.ready && _camera.canFlip && !_editing
                ? _camera.flip
                : null,
          ),
        ),
      ],
    );
  }
}
