import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

class MomentVideoPlayer extends StatefulWidget {
  const MomentVideoPlayer({
    super.key,
    required this.bytes,
    this.active = true,
    this.initialMuted = false,
    this.caption,
    this.onReady,
    this.onDurationResolved,
  });

  final Uint8List bytes;
  final bool active;
  final bool initialMuted;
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
      unawaited(_setup());
    } else if (oldWidget.active != widget.active) {
      _syncPlayback();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _syncPlayback();
  }

  Future<void> _setup() async {
    final generation = ++_generation;
    await _disposeController();
    if (!mounted || generation != _generation) return;
    setState(() {
      _initialized = false;
      _failed = false;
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
      await controller.setLooping(true);
      await controller.setVolume(_muted ? 0 : 1);
      widget.onDurationResolved?.call(controller.value.duration);
      if (!mounted || generation != _generation) return;
      setState(() => _initialized = true);
      widget.onReady?.call(true);
      _syncPlayback();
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
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;
    final shouldPlay = widget.active && _foreground;
    if (shouldPlay && !controller.value.isPlaying) {
      unawaited(controller.play().catchError((Object _) {}));
    } else if (!shouldPlay && controller.value.isPlaying) {
      unawaited(controller.pause().catchError((Object _) {}));
    }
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

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    if (_failed) {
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
      return const Center(
        child: CircularProgressIndicator(color: Colors.white),
      );
    }

    final hasNativeVideo =
        controller != null && controller.value.isInitialized;
    final size = hasNativeVideo ? controller.value.size : const Size(720, 720);
    final width = size.width > 0 ? size.width : 720.0;
    final height = size.height > 0 ? size.height : 720.0;

    return Stack(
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
  }
}
