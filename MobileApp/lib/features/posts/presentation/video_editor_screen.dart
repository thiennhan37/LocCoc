import 'dart:math';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../../../core/network/api_client.dart';
import '../../auth/data/services/auth_api_client.dart';
import '../../home/application/camera_session.dart';
import '../../users/data/user_api_client.dart';
import '../data/post_api.dart';
import 'moment_video_player.dart';
import 'photo_editor_screen.dart';

class VideoEditorScreen extends StatefulWidget {
  const VideoEditorScreen({
    super.key,
    required this.video,
    this.recordedDuration,
    this.audioMuted = false,
    this.api,
    this.ownerId,
    this.userApi,
  });

  final Uint8List video;
  final Duration? recordedDuration;
  final bool audioMuted;
  final PostApi? api;
  final String? ownerId;
  final UserApiClient? userApi;

  @override
  State<VideoEditorScreen> createState() => _VideoEditorScreenState();
}

class _VideoEditorScreenState extends State<VideoEditorScreen> {
  String _caption = '';
  String? _error;
  bool _sending = false;
  String? _requestId;
  Duration? _resolvedDuration;
  final _captionController = TextEditingController();
  late final PostApi _api = widget.api ?? PostApi(session: widget.userApi);

  Duration? get _effectiveDuration =>
      _resolvedDuration ?? widget.recordedDuration;

  bool get _exceedsMaxDuration {
    final d = _effectiveDuration;
    if (d == null) return false;
    return d > const Duration(seconds: 7, milliseconds: 200);
  }

  @override
  void dispose() {
    _captionController.dispose();
    super.dispose();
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
                key: const ValueKey('video-caption'),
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
        _requestId = null;
        _error = null;
      });
    }
  }

  Future<void> _send() async {
    if (_sending) return;
    if (_exceedsMaxDuration) {
      setState(() => _error = 'Video chỉ được tối đa 7 giây. Hãy quay lại.');
      return;
    }
    final ownerId = widget.ownerId ?? widget.userApi?.session.user.id;
    if (ownerId == null || ownerId.isEmpty) {
      setState(() => _error = 'Hãy đăng nhập để gửi video.');
      return;
    }
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      _requestId ??= _newId();
      final post = await _api.publishVideo(
        ownerId: ownerId,
        requestId: _requestId!,
        videoBytes: widget.video,
        duration: _effectiveDuration,
        caption: _caption,
      );
      if (!mounted) return;
      setState(() => _sending = false);
      Navigator.pop(
        context,
        PublishedPhoto(widget.video, post['id'] as String, mediaType: 1),
      );
    } catch (error) {
      if (mounted) {
        setState(
          () => _error = error is ApiException
              ? error.message
              : error is AuthApiException &&
                    (error.statusCode == 401 || error.statusCode == 403)
              ? 'Phiên đăng nhập không hợp lệ. Hãy đăng nhập lại để gửi video.'
              : error is AuthApiException && error.statusCode == 400
              ? 'Video không hợp lệ hoặc vượt quá 7 giây.'
              : error is AuthApiException && error.statusCode == 413
              ? 'Video quá lớn (tối đa 15 MB). Hãy quay ngắn hơn.'
              : 'Chưa gửi được video. Video vẫn ở đây, hãy thử lại.',
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  String _formatDuration(Duration? d) {
    if (d == null || d <= Duration.zero) return 'Tối đa 7.0s';
    final clamped = d > CameraSession.maxVideoDuration && !_exceedsMaxDuration
        ? CameraSession.maxVideoDuration
        : d;
    final secs = (clamped.inMilliseconds / 1000).toStringAsFixed(1);
    return '${secs}s / 7.0s';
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
                      'Khoảnh khắc video',
                      style: TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      widget.audioMuted
                          ? '${_formatDuration(_effectiveDuration)} · Không âm thanh'
                          : '${_formatDuration(_effectiveDuration)} · Tự động phát lặp',
                      style: const TextStyle(
                        color: Colors.white54,
                        fontSize: 13,
                      ),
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
                              MomentVideoPlayer(
                                key: const ValueKey('edited-video'),
                                bytes: widget.video,
                                active: !_sending,
                                initialMuted: widget.audioMuted,
                                caption: _caption,
                                onDurationResolved: (d) {
                                  if (mounted && d > Duration.zero) {
                                    setState(() => _resolvedDuration = d);
                                  }
                                },
                              ),
                              if (_caption.isEmpty)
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
                    const SizedBox(height: 28),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        IconButton(
                          tooltip: 'Quay lại',
                          onPressed: _sending
                              ? null
                              : () => Navigator.pop(context),
                          icon: const Icon(Icons.close_rounded, size: 38),
                        ),
                        SizedBox(
                          width: 96,
                          height: 96,
                          child: FilledButton(
                            key: const ValueKey('send-video'),
                            onPressed: _sending || _exceedsMaxDuration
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
                      _sending ? 'Đang gửi video…' : 'Gửi khoảnh khắc',
                      style: const TextStyle(
                        color: Colors.white70,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (_error != null || _exceedsMaxDuration)
                      Padding(
                        padding: const EdgeInsets.only(top: 18),
                        child: Text(
                          _error ??
                              'Video chỉ được tối đa 7 giây. Hãy quay lại.',
                          key: const ValueKey('video-error'),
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
