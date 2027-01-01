import 'dart:async';
import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

enum CameraStatus { loading, ready, denied, unavailable, failed, suspended }

/// Owns native camera resources. Operations are serialized across lifecycle changes.
class CameraSession extends ChangeNotifier {
  static const Duration maxVideoDuration = Duration(seconds: 7);

  CameraSession({
    this.operationTimeout = const Duration(seconds: 10),
    this.maxDuration = maxVideoDuration,
    ImagePicker? imagePicker,
  }) : imagePicker = imagePicker ?? ImagePicker();
  final Duration operationTimeout;
  final Duration maxDuration;
  final ImagePicker imagePicker;
  CameraController? _controller;
  Future<void>? _retiring;
  List<CameraDescription> _cameras = [];
  Future<void> _pending = Future.value();
  bool _closed = false;
  bool _active = false;
  bool _picking = false;
  int _generation = 0;
  int _pickGeneration = 0;
  int _index = 0;
  String _statusMessage = '';
  CameraStatus status = CameraStatus.loading;
  String message = '';
  bool busy = false;
  bool flash = false;
  bool audioMuted = false;
  bool recording = false;
  Duration recordedDuration = Duration.zero;
  Uint8List? photo;
  Uint8List? video;

  Timer? _recordTimer;
  Timer? _recordTick;
  VoidCallback? _onAutoStopped;

  bool get canFlip => _cameras.length > 1;
  bool get ready =>
      status == CameraStatus.ready && !busy && _active && !_closed;
  double get recordingProgress {
    final total = maxDuration.inMilliseconds;
    if (total <= 0) return 0;
    return (recordedDuration.inMilliseconds / total).clamp(0.0, 1.0);
  }

  void _notify() {
    if (!_closed) notifyListeners();
  }

  void _cancelRecordTimers() {
    _recordTimer?.cancel();
    _recordTimer = null;
    _recordTick?.cancel();
    _recordTick = null;
  }

  Future<void> _enqueue(Future<void> Function() action) {
    final next = _pending.then((_) async {
      if (!_closed) await action();
    });
    _pending = next.catchError((Object _) {});
    return next;
  }

  Future<void> start() {
    if (_closed) return Future.value();
    if (_active &&
        (status == CameraStatus.ready || status == CameraStatus.loading)) {
      return _pending;
    }
    _active = true;
    final generation = ++_generation;
    return _enqueue(() async {
      if (_active && generation == _generation) await _open(generation);
    });
  }

  Future<CameraController?> _initializeController(
    CameraDescription description, {
    required bool enableAudio,
  }) async {
    final controller = CameraController(
      description,
      ResolutionPreset.high,
      enableAudio: enableAudio,
    );
    _controller = controller;
    await controller.initialize().timeout(operationTimeout);
    return controller;
  }

  Future<void> _open(int generation) async {
    if (!_active || _closed) return;
    if (_controller?.value.isInitialized == true) {
      status = CameraStatus.ready;
      _notify();
      return;
    }
    status = CameraStatus.loading;
    message = '';
    _notify();
    try {
      if (!await _release()) {
        _recoveryRequired();
        return;
      }
      if (!_active || _closed || generation != _generation) return;
      _cameras = await availableCameras().timeout(operationTimeout);
      if (_cameras.isEmpty) {
        status = CameraStatus.unavailable;
        message = _statusMessage = 'Thiết bị này chưa có camera khả dụng.';
        return;
      }
      if (!_active || _closed || generation != _generation) return;
      _index %= _cameras.length;
      try {
        await _initializeController(
          _cameras[_index],
          enableAudio: !audioMuted,
        );
      } on CameraException catch (audioError) {
        final isAudioError = audioError.code.toLowerCase().contains('audio');
        if (!isAudioError || audioMuted) rethrow;
        if (!await _release()) {
          _recoveryRequired();
          return;
        }
        if (!_active || _closed || generation != _generation) return;
        audioMuted = true;
        await _initializeController(_cameras[_index], enableAudio: false);
      }
      if (!_active || _closed || generation != _generation) {
        await _release();
        return;
      }
      flash = false;
      _statusMessage = '';
      status = CameraStatus.ready;
    } on TimeoutException {
      _recoveryRequired();
      await _release();
    } on CameraException catch (error) {
      final denied = error.code.startsWith('CameraAccess');
      status = denied ? CameraStatus.denied : CameraStatus.failed;
      message = _statusMessage = denied
          ? 'Cho phép Camera trong Cài đặt của thiết bị để chụp khoảnh khắc. '
                'Nếu quyền bị hạn chế, hãy kiểm tra giới hạn của thiết bị.'
          : 'Chưa thể mở camera. Hãy đóng ứng dụng khác đang dùng camera và thử lại.';
      await _release();
    } catch (_) {
      status = CameraStatus.unavailable;
      message = _statusMessage =
          'Camera chưa được hỗ trợ ở đây. Hãy mở LocCoc trên Android hoặc iPhone.';
      await _release();
    } finally {
      _notify();
    }
  }

  Future<void> stop() {
    if (_closed) return _pending;
    _active = false;
    _generation++;
    _cancelRecordTimers();
    _onAutoStopped = null;
    recording = false;
    return _enqueue(() async {
      // A later resume may supersede an open, but never this teardown: native
      // interruption can invalidate a controller that still says initialized.
      status = CameraStatus.suspended;
      _notify();
      if (_controller?.value.isRecordingVideo == true) {
        try {
          await _controller!
              .stopVideoRecording()
              .timeout(const Duration(seconds: 2));
        } catch (_) {}
      }
      if (!await _release()) {
        _recoveryRequired();
        _notify();
      }
    });
  }

  Future<void> flip() => _enqueue(() async {
    if (!ready || !canFlip || photo != null || video != null || recording) {
      return;
    }
    final generation = ++_generation;
    _index = (_index + 1) % _cameras.length;
    status = CameraStatus.loading;
    _notify();
    if (!await _release()) {
      _recoveryRequired();
      _notify();
      return;
    }
    if (generation == _generation) await _open(generation);
  });

  Future<void> toggleFlash() => _enqueue(() async {
    if (!ready || photo != null || video != null || recording) return;
    try {
      await _controller!
          .setFlashMode(flash ? FlashMode.off : FlashMode.auto)
          .timeout(operationTimeout);
      flash = !flash;
      message = '';
    } on CameraException {
      message = 'Camera này chưa hỗ trợ chế độ flash.';
    } on UnsupportedError {
      message = 'Camera này chưa hỗ trợ chế độ flash.';
    } on TimeoutException {
      _recoveryRequired();
      _notify();
      await _release();
    }
    _notify();
  });

  Future<void> capture() {
    final generation = _generation;
    return _enqueue(() async {
      if (generation != _generation) return;
      if (!ready || photo != null || video != null || recording || !_active) {
        return;
      }
      busy = true;
      _notify();
      try {
        final file = await _controller!.takePicture().timeout(operationTimeout);
        final bytes = await file.readAsBytes().timeout(operationTimeout);
        if (!_closed && _active && generation == _generation) photo = bytes;
        message = '';
      } on TimeoutException {
        _recoveryRequired();
        _notify();
        await _release();
      } on CameraException {
        message = 'Chưa chụp được ảnh. Bạn thử lại nhé.';
      } catch (_) {
        message = 'Không thể đọc ảnh vừa chụp. Bạn thử lại nhé.';
      } finally {
        busy = false;
        _notify();
      }
    });
  }

  Future<bool> startVideoRecording({VoidCallback? onMaxDurationReached}) {
    final generation = _generation;
    var started = false;
    return _enqueue(() async {
      if (generation != _generation) return;
      if (!ready || photo != null || video != null || recording || !_active) {
        return;
      }
      busy = true;
      _notify();
      try {
        await _controller!.startVideoRecording().timeout(operationTimeout);
        if (_closed || !_active || generation != _generation) {
          try {
            await _controller!.stopVideoRecording().timeout(operationTimeout);
          } catch (_) {}
          return;
        }
        recording = true;
        recordedDuration = Duration.zero;
        _onAutoStopped = onMaxDurationReached;
        message = '';
        started = true;
        _recordTick = Timer.periodic(const Duration(milliseconds: 100), (_) {
          if (!recording || _closed || !_active) return;
          final next = recordedDuration + const Duration(milliseconds: 100);
          recordedDuration = next > maxDuration ? maxDuration : next;
          _notify();
        });
        _recordTimer = Timer(maxDuration, () {
          if (!recording || _closed || !_active || generation != _generation) {
            return;
          }
          recordedDuration = maxDuration;
          final callback = _onAutoStopped;
          _onAutoStopped = null;
          unawaited(
            stopVideoRecording().then((_) {
              if (!_closed) callback?.call();
            }),
          );
        });
      } on TimeoutException {
        _recoveryRequired();
        _notify();
        await _release();
      } on CameraException {
        message = 'Chưa quay được video. Bạn thử lại nhé.';
      } catch (_) {
        message = 'Chưa thể bắt đầu quay video. Bạn thử lại nhé.';
      } finally {
        busy = false;
        _notify();
      }
    }).then((_) => started);
  }

  Future<Uint8List?> stopVideoRecording() {
    final generation = _generation;
    _cancelRecordTimers();
    _onAutoStopped = null;
    return _enqueue(() async {
      if (!recording) return;
      recording = false;
      if (_closed || !_active || generation != _generation) {
        _notify();
        return;
      }
      busy = true;
      _notify();
      try {
        final file = await _controller!
            .stopVideoRecording()
            .timeout(operationTimeout);
        final bytes = await file.readAsBytes().timeout(operationTimeout);
        if (!_closed && _active && generation == _generation) {
          video = bytes;
        }
        message = '';
      } on TimeoutException {
        _recoveryRequired();
        _notify();
        await _release();
      } on CameraException {
        message = 'Chưa lưu được video vừa quay. Bạn thử lại nhé.';
      } catch (_) {
        message = 'Không thể đọc video vừa quay. Bạn thử lại nhé.';
      } finally {
        busy = false;
        _notify();
      }
    }).then((_) => video);
  }

  Future<void> pickFromGallery() {
    if (_closed || _picking || busy || recording) return _pending;
    if (photo != null || video != null) return _pending;
    _picking = true;
    final pickGeneration = ++_pickGeneration;
    return _enqueue(() async {
      try {
        if (_closed ||
            recording ||
            photo != null ||
            video != null ||
            pickGeneration != _pickGeneration) {
          return;
        }
        busy = true;
        _notify();
        final file = await imagePicker.pickImage(
          source: ImageSource.gallery,
          maxWidth: 4096,
          maxHeight: 4096,
          imageQuality: 85,
          requestFullMetadata: false,
        );
        if (file == null || _closed || pickGeneration != _pickGeneration) {
          return;
        }
        final bytes = await file.readAsBytes().timeout(operationTimeout);
        if (bytes.isEmpty) {
          message = 'Không thể đọc ảnh đã chọn. Bạn thử lại nhé.';
          return;
        }
        if (!_closed && pickGeneration == _pickGeneration) {
          photo = bytes;
          if (status == CameraStatus.ready) {
            message = '';
          } else if (_statusMessage.isNotEmpty) {
            message = _statusMessage;
          } else if (status == CameraStatus.unavailable) {
            message = 'Thiết bị này chưa có camera khả dụng.';
          }
        }
      } on TimeoutException {
        message = 'Đọc ảnh từ thư viện quá lâu. Bạn thử lại nhé.';
      } catch (_) {
        message = 'Không thể chọn ảnh từ thư viện. Bạn thử lại nhé.';
      } finally {
        _picking = false;
        busy = false;
        _notify();
      }
    });
  }

  void retake() {
    _pickGeneration++;
    _cancelRecordTimers();
    _onAutoStopped = null;
    recording = false;
    recordedDuration = Duration.zero;
    photo = null;
    video = null;
    _notify();
  }

  Widget preview() {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) {
      return const SizedBox.shrink();
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final portrait =
            MediaQuery.orientationOf(context) == Orientation.portrait;
        final size = controller.value.previewSize!;
        return ClipRect(
          child: SizedBox.expand(
            child: FittedBox(
              fit: BoxFit.cover,
              child: SizedBox(
                width: portrait ? size.height : size.width,
                height: portrait ? size.width : size.height,
                child: CameraPreview(controller),
              ),
            ),
          ),
        );
      },
    );
  }

  void _recoveryRequired() {
    status = CameraStatus.failed;
    message = _statusMessage = 'Camera phản hồi quá lâu. Hãy thử mở lại camera.';
  }

  Future<bool> _release() async {
    final old = _controller;
    _controller = null;
    if (old != null) {
      _retiring = old.dispose();
    }
    final retiring = _retiring;
    if (retiring == null) return true;
    try {
      await retiring.timeout(operationTimeout);
      if (identical(_retiring, retiring)) _retiring = null;
      return true;
    } on TimeoutException {
      // Keep the real disposal future as a barrier. Timeout is not cancellation:
      // opening another native camera now would race the old camera's teardown.
      return false;
    } catch (_) {
      if (identical(_retiring, retiring)) _retiring = null;
      return false;
    }
  }

  @override
  void dispose() {
    _closed = true;
    _active = false;
    _generation++;
    _cancelRecordTimers();
    _onAutoStopped = null;
    recording = false;
    _pickGeneration++;
    unawaited(
      _pending.then<void>((_) async {
        await _release();
      }),
    );
    super.dispose();
  }
}
