import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';
import '../data/feed_api.dart';

class MomentVideoPlayer extends StatefulWidget {
  const MomentVideoPlayer({
    super.key,
    required this.bytes,
    this.active = true,
    this.autoPlay = true,
    this.tapToTogglePlay = false,
    this.thumbnailOnly = false,
    this.initialMuted = false,
    this.fallbackDurationMs,
    this.caption,
    this.onReady,
    this.onDurationResolved,
  });

  final Uint8List bytes;
  final bool active;
  final bool autoPlay;
  final bool tapToTogglePlay;
  final bool thumbnailOnly;
  final bool initialMuted;
  final int? fallbackDurationMs;
  final String? caption;
  final ValueChanged<bool>? onReady;
  final ValueChanged<Duration>? onDurationResolved;

  static String extensionFor(Uint8List bytes) {
    if (bytes.length >= 12 &&
        bytes[4] == 0x66 &&
        bytes[5] == 0x74 &&
        bytes[6] == 0x79 &&
        bytes[7] == 0x70 &&
        bytes[8] == 0x71 &&
        bytes[9] == 0x74 &&
        bytes[10] == 0x20 &&
        bytes[11] == 0x20) {
      return 'mov';
    }
    return 'mp4';
  }

  @override
  State<MomentVideoPlayer> createState() => _MomentVideoPlayerState();
}

class _MomentVideoPlayerState extends State<MomentVideoPlayer>
    with WidgetsBindingObserver {
  static int _counter = 0;
  VideoPlayerController? _controller;
  File? _tempFile;
  bool _initialized = false;
  bool _failed = false;
  late bool _muted = widget.initialMuted;
  late bool _userWantsPlay = widget.autoPlay && !widget.thumbnailOnly;
  bool _lastPlaying = false;
  bool _foreground = true;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final state = WidgetsBinding.instance.lifecycleState;
    _foreground = state == null || state == AppLifecycleState.resumed;
    unawaited(_setup());
  }

  @override
  void didUpdateWidget(covariant MomentVideoPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.bytes, widget.bytes)) {
      _userWantsPlay = widget.autoPlay && !widget.thumbnailOnly;
      unawaited(_setup());
    } else if (oldWidget.active != widget.active ||
        oldWidget.autoPlay != widget.autoPlay ||
        oldWidget.thumbnailOnly != widget.thumbnailOnly) {
      if (!widget.active || widget.thumbnailOnly) {
        _userWantsPlay = widget.autoPlay && !widget.thumbnailOnly;
      }
      _syncPlayback();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _syncPlayback();
  }

  void _onControllerChanged() {
    final controller = _controller;
    if (!mounted || controller == null) return;
    final playing = controller.value.isPlaying;
    if (playing != _lastPlaying) {
      setState(() => _lastPlaying = playing);
    }
  }

  Future<void> _primeFirstFrame(
    VideoPlayerController controller,
    int generation,
  ) async {
    // Hardware decoders on Android (ExoPlayer/MediaCodec) & iOS may leave the
    // SurfaceTexture black until at least one video frame is decoded.
    try {
      await controller.setVolume(0);
    } catch (_) {}
    try {
      await controller.play();
    } catch (_) {}
    try {
      for (var i = 0; i < 4; i++) {
        if (!mounted || generation != _generation) return;
        if (controller.value.position > Duration.zero) break;
        await Future<void>.delayed(const Duration(milliseconds: 25));
      }
    } finally {
      if (mounted && generation == _generation) {
        try {
          await controller.pause();
        } catch (_) {}
        try {
          await controller.seekTo(Duration.zero);
        } catch (_) {}
      }
    }
  }

  Future<void> _setup() async {
    final generation = ++_generation;
    await _disposeController();
    if (!mounted || generation != _generation) return;
    setState(() {
      _initialized = false;
      _failed = false;
      _lastPlaying = false;
    });
    widget.onReady?.call(false);

    try {
      final ext = MomentVideoPlayer.extensionFor(widget.bytes);
      final id = '${DateTime.now().microsecondsSinceEpoch}_${++_counter}';
      final file = File('${Directory.systemTemp.path}/loccoc_moment_$id.$ext');
      await file.writeAsBytes(widget.bytes, flush: true);
      if (!mounted || generation != _generation) {
        await _deleteSilently(file);
        return;
      }
      _tempFile = file;
      final controller = VideoPlayerController.file(file);
      _controller = controller;
      await controller.initialize();
      if (!mounted || generation != _generation) {
        await _disposeController();
        return;
      }
      await controller.setLooping(!widget.thumbnailOnly);
      widget.onDurationResolved?.call(controller.value.duration);

      final shouldPlayImmediately =
          _userWantsPlay && !widget.thumbnailOnly && widget.active && _foreground;
      if (!shouldPlayImmediately) {
        await _primeFirstFrame(controller, generation);
        if (!mounted || generation != _generation) {
          await _disposeController();
          return;
        }
      }
      if (!widget.thumbnailOnly) {
        await controller.setVolume(_muted ? 0 : 1);
      }
      controller.addListener(_onControllerChanged);
      _lastPlaying = controller.value.isPlaying;
      setState(() => _initialized = true);
      widget.onReady?.call(true);
      if (shouldPlayImmediately) {
        _syncPlayback();
      }
    } on MissingPluginException {
      _markUnavailable(generation);
    } on UnimplementedError {
      _markUnavailable(generation);
    } catch (_) {
      if (mounted && generation == _generation) {
        setState(() => _failed = true);
        widget.onReady?.call(false);
      }
    }
  }

  void _markUnavailable(int generation) {
    if (!mounted || generation != _generation) return;
    // Allow headless widget tests without native VideoPlayerPlatform to render cleanly.
    setState(() {
      _initialized = true;
      _failed = false;
    });
    widget.onReady?.call(true);
  }

  void _syncPlayback() {
    if (widget.thumbnailOnly) return;
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;
    final shouldPlay = _userWantsPlay && widget.active && _foreground;
    if (shouldPlay && !controller.value.isPlaying) {
      unawaited(controller.play().catchError((Object _) {}));
    } else if (!shouldPlay && controller.value.isPlaying) {
      unawaited(controller.pause().catchError((Object _) {}));
    }
  }

  Future<void> _togglePlay() async {
    if (widget.thumbnailOnly || !widget.tapToTogglePlay) return;
    final controller = _controller;
    final next = !_userWantsPlay;
    setState(() => _userWantsPlay = next);
    if (controller == null || !controller.value.isInitialized) return;
    try {
      if (next && widget.active && _foreground) {
        await controller.setVolume(_muted ? 0 : 1);
        await controller.play();
      } else {
        await controller.pause();
      }
      if (mounted) {
        setState(() => _lastPlaying = controller.value.isPlaying);
      }
    } catch (_) {}
  }

  Future<void> _toggleMute() async {
    final next = !_muted;
    setState(() => _muted = next);
    final controller = _controller;
    if (controller != null && controller.value.isInitialized) {
      try {
        await controller.setVolume(next ? 0 : 1);
      } catch (_) {}
    }
  }

  Future<void> _deleteSilently(File? file) async {
    if (file == null) return;
    try {
      if (await file.exists()) await file.delete();
    } catch (_) {}
  }

  Future<void> _disposeController() async {
    final oldController = _controller;
    final oldFile = _tempFile;
    _controller = null;
    _tempFile = null;
    if (oldController != null) {
      oldController.removeListener(_onControllerChanged);
      try {
        await oldController.dispose();
      } catch (_) {}
    }
    await _deleteSilently(oldFile);
  }

  @override
  void dispose() {
    _generation++;
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_disposeController());
    super.dispose();
  }

  String? _durationLabel(VideoPlayerController? controller) {
    Duration? d =
        controller != null &&
            controller.value.isInitialized &&
            controller.value.duration > Duration.zero
        ? controller.value.duration
        : (widget.fallbackDurationMs != null && widget.fallbackDurationMs! > 0
              ? Duration(milliseconds: widget.fallbackDurationMs!)
              : null);
    if (d == null) return null;
    final totalSecs = ((d.inMilliseconds + 500) ~/ 1000).clamp(1, 3599);
    final mins = totalSecs ~/ 60;
    final secs = (totalSecs % 60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    if (_failed) {
      if (widget.thumbnailOnly) {
        return const Center(
          child: Icon(Icons.videocam_off_outlined, color: Colors.white54, size: 18),
        );
      }
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.videocam_off_outlined,
              color: Colors.white70,
              size: 36,
            ),
            const SizedBox(height: 8),
            const Text(
              'Không phát được video',
              style: TextStyle(color: Colors.white70),
            ),
            TextButton(
              onPressed: _setup,
              child: const Text('Thử lại'),
            ),
          ],
        ),
      );
    }
    if (!_initialized) {
      return ColoredBox(
        color: const Color(0xFF232327),
        child: Center(
          child: SizedBox(
            width: widget.thumbnailOnly ? 16 : 28,
            height: widget.thumbnailOnly ? 16 : 28,
            child: CircularProgressIndicator(
              strokeWidth: widget.thumbnailOnly ? 2 : 2.6,
              color: Colors.white70,
            ),
          ),
        ),
      );
    }

    final hasNativeVideo =
        controller != null && controller.value.isInitialized;
    final size = hasNativeVideo ? controller.value.size : const Size(720, 720);
    final width = size.width > 0 ? size.width : 720.0;
    final height = size.height > 0 ? size.height : 720.0;

    if (widget.thumbnailOnly) {
      final durationText = _durationLabel(controller);
      return Stack(
        fit: StackFit.expand,
        children: [
          const ColoredBox(color: Color(0xFF232327)),
          if (hasNativeVideo)
            ClipRect(
              child: SizedBox.expand(
                child: FittedBox(
                  fit: BoxFit.cover,
                  child: SizedBox(
                    width: width,
                    height: height,
                    child: VideoPlayer(controller),
                  ),
                ),
              ),
            )
          else
            const Center(
              child: Icon(
                Icons.videocam_rounded,
                size: 18,
                color: Colors.white70,
              ),
            ),
          Positioned(
            right: 5,
            top: 5,
            child: Container(
              padding: EdgeInsets.symmetric(
                horizontal: durationText != null ? 6 : 3,
                vertical: 2.5,
              ),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.play_arrow_rounded,
                    size: 12,
                    color: Colors.white,
                  ),
                  if (durationText != null) ...[
                    const SizedBox(width: 2),
                    Text(
                      durationText,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      );
    }

    final isPlaying = hasNativeVideo ? _lastPlaying : _userWantsPlay;
    final durationText = _durationLabel(controller);

    Widget content = Stack(
      fit: StackFit.expand,
      children: [
        const ColoredBox(color: Color(0xFF18181A)),
        if (hasNativeVideo)
          ClipRect(
            child: SizedBox.expand(
              child: FittedBox(
                fit: BoxFit.cover,
                child: SizedBox(
                  width: width,
                  height: height,
                  child: VideoPlayer(controller),
                ),
              ),
            ),
          )
        else
          const Center(
            child: Icon(
              Icons.play_circle_fill_rounded,
              size: 64,
              color: Color(0xFFFFC928),
            ),
          ),
        if (widget.tapToTogglePlay && !isPlaying)
          Center(
            child: Container(
              key: const ValueKey('video-first-frame-play-overlay'),
              width: 62,
              height: 62,
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.44),
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white54, width: 1.4),
              ),
              child: const Icon(
                Icons.play_arrow_rounded,
                color: Colors.white,
                size: 38,
              ),
            ),
          ),
        if (widget.tapToTogglePlay && !isPlaying && durationText != null)
          Positioned(
            left: 14,
            bottom: 14,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.58),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.videocam_rounded,
                    size: 14,
                    color: Colors.white,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    durationText,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
        Positioned(
          top: 14,
          right: 14,
          child: IconButton.filledTonal(
            key: const ValueKey('toggle-video-mute'),
            tooltip: _muted ? 'Bật âm thanh' : 'Tắt âm thanh',
            style: IconButton.styleFrom(backgroundColor: Colors.black45),
            onPressed: _toggleMute,
            icon: Icon(
              _muted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
              color: Colors.white,
              size: 20,
            ),
          ),
        ),
        if (widget.caption != null && widget.caption!.trim().isNotEmpty)
          Align(
            alignment: const Alignment(0, 0.82),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.62),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  widget.caption!.trim(),
                  textAlign: TextAlign.center,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),
      ],
    );

    if (widget.tapToTogglePlay) {
      content = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _togglePlay,
        child: content,
      );
    }
    return content;
  }
}

class ProtectedVideoView extends StatefulWidget {
  const ProtectedVideoView({
    super.key,
    required this.api,
    required this.post,
    required this.interactive,
    this.autoPlay = false,
  });

  final ProtectedFeedVideos api;
  final FeedPost post;
  final bool interactive;
  final bool autoPlay;

  @override
  State<ProtectedVideoView> createState() => _ProtectedVideoViewState();
}

class _ProtectedVideoViewState extends State<ProtectedVideoView> {
  Future<Uint8List>? _future;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant ProtectedVideoView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.post.mediaKey != widget.post.mediaKey ||
        !identical(oldWidget.api, widget.api)) {
      _load();
    }
  }

  void _load() {
    _future = widget.api.video(widget.post.mediaKey);
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Uint8List>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.hasData) {
          return MomentVideoPlayer(
            key: ValueKey(
              'memory-video-${widget.post.id}-${widget.interactive ? 'detail' : 'thumb'}',
            ),
            bytes: snapshot.data!,
            active: widget.interactive,
            autoPlay: widget.interactive && widget.autoPlay,
            tapToTogglePlay: widget.interactive,
            thumbnailOnly: !widget.interactive,
            fallbackDurationMs: widget.post.durationMs,
          );
        }
        if (snapshot.hasError) {
          if (!widget.interactive) {
            return const Center(
              child: Icon(
                Icons.videocam_off_outlined,
                color: Colors.white54,
                size: 18,
              ),
            );
          }
          return ColoredBox(
            color: const Color(0xFF232327),
            child: Center(
              child: TextButton.icon(
                onPressed: () => setState(_load),
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Tải lại video'),
              ),
            ),
          );
        }
        return ColoredBox(
          color: const Color(0xFF232327),
          child: Center(
            child: SizedBox(
              width: widget.interactive ? 28 : 16,
              height: widget.interactive ? 28 : 16,
              child: CircularProgressIndicator(
                strokeWidth: widget.interactive ? 2.6 : 2,
                color: Colors.white70,
              ),
            ),
          ),
        );
      },
    );
  }
}
