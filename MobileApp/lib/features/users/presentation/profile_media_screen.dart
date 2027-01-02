import 'package:flutter/material.dart';
import 'dart:async';
import 'package:http/http.dart' as http;
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import '../../../core/theme/lc_tokens.dart';
import '../../../core/theme/phosphor_icons.dart';
import '../../../core/widgets/lc_widgets.dart';
import '../../../core/widgets/user_avatar.dart';
import '../../../core/widgets/user_cover.dart';
import '../data/profile_image_picker.dart';
import '../data/user_api_client.dart';

class ProfileMediaScreen extends StatefulWidget {
  final UserApiClient api;
  final Map<String, dynamic> profile;
  final String kind;
  final ProfileImagePicker? picker;
  const ProfileMediaScreen({
    super.key,
    required this.api,
    required this.profile,
    required this.kind,
    this.picker,
  }) : assert(kind == 'avatar' || kind == 'cover');
  @override
  State<ProfileMediaScreen> createState() => _ProfileMediaScreenState();
}

class _ProfileMediaScreenState extends State<ProfileMediaScreen> {
  late final picker = widget.picker ?? ProfileImagePicker();
  PickedProfileImage? selected;
  bool busy = false;
  String? error;
  String get title => widget.kind == 'avatar' ? 'Ảnh đại diện' : 'Ảnh bìa';
  String? get current =>
      widget.profile[widget.kind == 'avatar' ? 'avatarUrl' : 'coverUrl']
          as String?;
  bool get currentSession => mounted && widget.api.isCurrent;

  Future<void> choose(ImageSource? source) async {
    if (busy || !widget.api.isCurrent) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final image = source == null
          ? await picker.recover(widget.kind)
          : await picker.pick(source, widget.kind);
      if (!currentSession) return;
      if (image != null) setState(() => selected = image);
      if (source == null && image == null) {
        setState(() => error = 'Không có ảnh đang chờ khôi phục.');
      }
    } on PlatformException {
      if (currentSession) {
        setState(
          () => error =
              'Chưa thể mở ảnh hoặc camera. Hãy kiểm tra quyền trong Cài đặt và thử lại.',
        );
      }
    } on FormatException catch (e) {
      if (currentSession) setState(() => error = e.message);
    } catch (_) {
      if (currentSession) {
        setState(() => error = 'Chưa thể chọn ảnh. Vui lòng thử lại.');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> save({bool remove = false}) async {
    if (busy || !widget.api.isCurrent || (!remove && selected == null)) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final profile = remove
          ? await widget.api.clearMedia(widget.kind)
          : await widget.api.uploadMedia(
              widget.kind,
              selected!.bytes,
              selected!.contentType,
            );
      if (!mounted || !widget.api.isCurrent) return;
      Navigator.of(context).pop(profile);
    } catch (e) {
      if (currentSession) {
        setState(
          () => error = e is TimeoutException || e is http.ClientException
              ? 'Kết nối bị gián đoạn. Hãy tải lại hồ sơ để kiểm tra ảnh trước khi thử lại.'
              : userError(e),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget _selectedImage({required double cacheHeight}) => Image.memory(
    selected!.bytes,
    fit: BoxFit.cover,
    cacheWidth: 1024,
    cacheHeight: cacheHeight.round(),
    errorBuilder: (_, _, _) => const Center(
      child: Padding(
        padding: EdgeInsets.all(16),
        child: Text(
          'Không thể xem trước ảnh. Hãy chọn ảnh khác.',
          textAlign: TextAlign.center,
        ),
      ),
    ),
  );

  Widget _avatarPreview(LcTokens t) {
    if (selected == null) {
      return Center(
        child: UserAvatar(
          avatarUrl: current,
          displayName: widget.profile['displayName'] as String?,
          size: 168,
        ),
      );
    }
    // Square photo with the circular crop the profile will show.
    return AspectRatio(
      aspectRatio: 1,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(LcTokens.rCard),
        child: Stack(
          fit: StackFit.expand,
          children: [
            _selectedImage(cacheHeight: 1024),
            IgnorePointer(child: CustomPaint(painter: _CircleCropPainter())),
          ],
        ),
      ),
    );
  }

  Widget _coverPreview(LcTokens t) {
    final name = widget.profile['displayName'] as String? ?? '';
    final Widget cover = selected != null
        ? AspectRatio(
            aspectRatio: 3,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(LcTokens.rCard),
              child: _selectedImage(cacheHeight: 342),
            ),
          )
        : current?.isNotEmpty == true
        ? UserCover(coverUrl: current)
        : AspectRatio(
            aspectRatio: 3,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: t.accentSoft,
                borderRadius: BorderRadius.circular(LcTokens.rCard),
                border: Border.all(color: t.accent.withValues(alpha: .5)),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(PhosphorIconsRegular.mountains, color: t.accent),
                  const SizedBox(height: 4),
                  Text(
                    'Chưa có ảnh bìa',
                    style: LcType.label.copyWith(color: t.accent),
                  ),
                ],
              ),
            ),
          );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        cover,
        const SizedBox(height: 16),
        Text(
          'Trên hồ sơ của bạn',
          style: LcType.label.copyWith(
            color: t.text,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: t.surface,
            borderRadius: BorderRadius.circular(LcTokens.rCard),
            border: Border.all(color: t.line),
          ),
          child: Column(
            children: [
              Stack(
                clipBehavior: Clip.none,
                alignment: Alignment.bottomCenter,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(bottom: 30),
                    child: selected != null
                        ? AspectRatio(
                            aspectRatio: 3,
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(18),
                              child: _selectedImage(cacheHeight: 342),
                            ),
                          )
                        : current?.isNotEmpty == true
                        ? UserCover(coverUrl: current)
                        : AspectRatio(
                            aspectRatio: 3,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: t.surface2,
                                borderRadius: BorderRadius.circular(18),
                              ),
                            ),
                          ),
                  ),
                  Container(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: t.surface, width: 3),
                    ),
                    child: UserAvatar(
                      avatarUrl: widget.profile['avatarUrl'] as String?,
                      displayName: name,
                      size: 60,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(name, style: LcType.bodyStrong.copyWith(color: t.text)),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.lc;
    final avatar = widget.kind == 'avatar';
    return PopScope(
      canPop: !busy,
      child: Scaffold(
        backgroundColor: t.bg,
        appBar: LcTopBar(title: title),
        body: LcPinnedFooterScroll(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (avatar) _avatarPreview(t) else _coverPreview(t),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: LcButton(
                      key: const Key('pick_gallery'),
                      label: 'Thư viện',
                      icon: PhosphorIconsRegular.image,
                      kind: selected == null
                          ? LcButtonKind.tonal
                          : LcButtonKind.neutral,
                      height: 48,
                      onPressed: busy
                          ? null
                          : () => choose(ImageSource.gallery),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: LcButton(
                      key: const Key('pick_camera'),
                      label: 'Chụp ảnh',
                      icon: PhosphorIconsRegular.camera,
                      kind: selected == null
                          ? LcButtonKind.tonal
                          : LcButtonKind.neutral,
                      height: 48,
                      onPressed: busy ? null : () => choose(ImageSource.camera),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(PhosphorIconsRegular.info, size: 16, color: t.text2),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      avatar
                          ? 'JPEG, PNG hoặc WebP, tối đa 5 MB. '
                                'Người khác có thể xem và lưu ảnh này.'
                          : 'JPEG, PNG hoặc WebP, tối đa 10 MB. Ảnh được cắt '
                                'theo tỷ lệ 3:1. Người khác có thể xem và lưu ảnh này.',
                      style: LcType.caption.copyWith(color: t.text2),
                    ),
                  ),
                ],
              ),
              if (selected == null) ...[
                const SizedBox(height: 14),
                LcListCard(
                  children: [
                    LcListRow(
                      icon: PhosphorIconsRegular.clockCounterClockwise,
                      title: 'Khôi phục ảnh chọn dở',
                      subtitle: 'Nếu ứng dụng bị đóng giữa chừng',
                      onTap: busy ? null : () => choose(null),
                    ),
                    if (current?.isNotEmpty == true)
                      LcListRow(
                        key: const Key('remove_media'),
                        icon: PhosphorIconsRegular.trash,
                        title: 'Gỡ ảnh hiện tại',
                        danger: true,
                        trailing: const SizedBox.shrink(),
                        onTap: busy ? null : () => save(remove: true),
                      ),
                  ],
                ),
              ],
              if (error != null) ...[
                const SizedBox(height: 12),
                LcNotice(
                  tone: LcTone.danger,
                  icon: PhosphorIconsFill.warningCircle,
                  message: error!,
                ),
              ],
            ],
          ),
          footer: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 16),
              LcButton(
                key: const Key('save_media'),
                label: busy ? 'Đang xử lý…' : 'Lưu ảnh',
                loading: busy,
                onPressed: busy || selected == null ? null : save,
              ),
              if (selected != null)
                LcButton(
                  label: 'Bỏ ảnh đã chọn',
                  kind: LcButtonKind.ghost,
                  height: 44,
                  onPressed: busy
                      ? null
                      : () => setState(() => selected = null),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CircleCropPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final circle = Rect.fromCircle(
      center: rect.center,
      radius: size.shortestSide * .42,
    );
    canvas.drawPath(
      Path.combine(
        PathOperation.difference,
        Path()..addRect(rect),
        Path()..addOval(circle),
      ),
      Paint()..color = Colors.black.withValues(alpha: .35),
    );
    canvas.drawOval(
      circle,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = Colors.white,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
