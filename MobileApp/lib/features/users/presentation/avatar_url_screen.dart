import 'package:flutter/foundation.dart';
import 'profile_media_screen.dart';
import 'package:flutter/material.dart';
import '../../../core/theme/lc_tokens.dart';
import '../../../core/theme/phosphor_icons.dart';
import '../../../core/utils/avatar_url.dart';
import '../../../core/widgets/lc_widgets.dart';
import '../../../core/widgets/user_avatar.dart';
import '../data/user_api_client.dart';

/// The backend accepts a URL. It does not provide an image-upload endpoint.
class AvatarUrlScreen extends StatefulWidget {
  final UserApiClient api;
  final Map<String, dynamic> profile;
  const AvatarUrlScreen({super.key, required this.api, required this.profile});
  @override
  State<AvatarUrlScreen> createState() => _AvatarUrlScreenState();
}

class _AvatarUrlScreenState extends State<AvatarUrlScreen> {
  late final input = TextEditingController(
    text: widget.profile['avatarUrl'] as String? ?? '',
  );
  final form = GlobalKey<FormState>();
  bool busy = false;
  String? error;
  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (busy || !(form.currentState?.validate() ?? false)) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final profile = await widget.api.request(
        'PATCH',
        'me',
        body: {'avatarUrl': input.text.trim()},
      );
      if (mounted && widget.api.isCurrent) Navigator.pop(context, profile);
    } catch (e) {
      if (mounted) setState(() => error = userError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _openUpload() async {
    final updated = await Navigator.of(context).push<Map<String, dynamic>>(
      MaterialPageRoute(
        builder: (_) => ProfileMediaScreen(
          api: widget.api,
          profile: widget.profile,
          kind: 'avatar',
        ),
      ),
    );
    if (!mounted || !widget.api.isCurrent || updated == null) return;
    Navigator.of(context).pop(updated);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.lc;
    return PopScope(
      canPop: !busy,
      child: Scaffold(
        backgroundColor: t.bg,
        appBar: const LcTopBar(title: 'Ảnh đại diện'),
        body: Form(
          key: form,
          child: LcPinnedFooterScroll(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
            body: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: UserAvatar(
                    avatarUrl: input.text,
                    displayName:
                        widget.profile['displayName'] as String? ??
                        widget.profile['username'] as String?,
                    size: 120,
                  ),
                ),
                const SizedBox(height: 18),
                Center(
                  child: LcButton(
                    key: const Key('open_avatar_upload'),
                    label: 'Chọn từ máy hoặc chụp ảnh',
                    icon: PhosphorIconsRegular.image,
                    kind: LcButtonKind.tonal,
                    expand: false,
                    height: 48,
                    onPressed: busy ? null : _openUpload,
                  ),
                ),
                const SizedBox(height: 22),
                Text(
                  'Liên kết ảnh',
                  style: LcType.label.copyWith(
                    color: t.text,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                TextFormField(
                  key: const Key('avatar_url_input'),
                  controller: input,
                  enabled: !busy,
                  keyboardType: TextInputType.url,
                  maxLength: 1024,
                  maxLines: 3,
                  minLines: 1,
                  autocorrect: false,
                  style: LcType.body.copyWith(color: t.text),
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    hintText: 'https://example.com/avatar.jpg',
                    counterText: '',
                    prefixIcon: const Icon(PhosphorIconsRegular.link),
                    suffixIcon: input.text.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Xóa liên kết',
                            icon: const Icon(PhosphorIconsFill.xCircle),
                            onPressed: busy
                                ? null
                                : () => setState(input.clear),
                          ),
                    errorMaxLines: 3,
                    helperText: 'Để trống nếu muốn dùng chữ cái đầu của tên',
                    helperMaxLines: 2,
                  ),
                  validator: (value) =>
                      (value ?? '').trim().isEmpty ||
                          avatarUri(value, allowHttp: kDebugMode) != null
                      ? null
                      : 'Liên kết phải bắt đầu bằng https:// và tối đa 1024 ký tự.',
                ),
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
            footer: Padding(
              padding: const EdgeInsets.only(top: 16),
              child: LcButton(
                key: const Key('save_avatar_url'),
                label: busy ? 'Đang lưu…' : 'Lưu liên kết ảnh',
                loading: busy,
                onPressed: busy ? null : save,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
