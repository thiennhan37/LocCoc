import 'package:flutter/foundation.dart';
import '../../../core/utils/avatar_url.dart';
import '../../../core/widgets/user_avatar.dart';
import '../../../core/widgets/full_screen_image_viewer.dart';
import 'package:flutter/material.dart';
import '../../../core/widgets/lc_widgets.dart';
import '../../../core/theme/phosphor_icons.dart';
import '../../../core/theme/lc_tokens.dart';
import '../../auth/data/services/auth_api_client.dart';
import '../data/user_api_client.dart';
import 'profile_media_screen.dart';
import '../../../core/widgets/user_cover.dart';

class EditProfileScreen extends StatefulWidget {
  final UserApiClient api;
  const EditProfileScreen({super.key, required this.api});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final _name = TextEditingController();
  final _avatar = TextEditingController();
  String _originalName = '', _originalAvatar = '';
  String? _phone;
  final _form = GlobalKey<FormState>();
  bool _loading = true;
  bool _saving = false;
  bool _loaded = false;
  String? _error;
  DateTime? _nextChange;
  Map<String, dynamic> _profile = {};
  bool _showAvatarUrl = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _name.dispose();
    _avatar.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final profile = await widget.api.me();
      if (!mounted || !widget.api.isCurrent) return;
      _profile = profile;
      _name.text = profile['displayName'] as String? ?? '';
      _avatar.text = profile['avatarUrl'] as String? ?? '';
      _originalName = _name.text.trim();
      _originalAvatar = _avatar.text.trim();
      _phone = profile['phone'] as String?;
      setState(() {
        _loaded = true;
        _nextChange = DateTime.tryParse(
          profile['nextDisplayNameChangeAt'] as String? ?? '',
        );
      });
    } catch (e) {
      if (mounted) setState(() => _error = userError(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _save() async {
    if (_saving || !(_form.currentState?.validate() ?? false)) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final avatarChanged = _avatar.text.trim() != _originalAvatar;
      final nameChanged = _name.text.trim() != _originalName;
      final profile = await widget.api.updateProfile(
        displayName: nameChanged || !avatarChanged ? _name.text : null,
        avatarUrl: avatarChanged ? _avatar.text : null,
      );
      if (!mounted || !widget.api.isCurrent) return;
      Navigator.of(context).pop(profile);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = userError(e);
        if (e is AuthApiException && e.nextDisplayNameChangeAt != null) {
          _nextChange = e.nextDisplayNameChangeAt;
        }
      });
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _editMedia(String kind) async {
    if (_saving || !widget.api.isCurrent) return;
    final result = await Navigator.of(context).push<Map<String, dynamic>>(
      MaterialPageRoute(
        builder: (_) =>
            ProfileMediaScreen(api: widget.api, profile: _profile, kind: kind),
      ),
    );
    if (!mounted || !widget.api.isCurrent || result == null) return;
    setState(() {
      _profile = result;
      _avatar.text = result['avatarUrl'] as String? ?? '';
      _originalAvatar = _avatar.text.trim();
    });
  }

  String _dateLabel(DateTime date) {
    final local = date.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(local.day)}/${two(local.month)}/${local.year} '
        '${two(local.hour)}:${two(local.minute)}';
  }

  Widget _fieldLabel(LcTokens t, String text) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(
      text,
      style: LcType.label.copyWith(color: t.text, fontWeight: FontWeight.w700),
    ),
  );

  Widget _hint(LcTokens t, IconData icon, String text) => Padding(
    padding: const EdgeInsets.only(top: 6),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 14, color: t.text2),
        const SizedBox(width: 6),
        Expanded(
          child: Text(text, style: LcType.caption.copyWith(color: t.text2)),
        ),
      ],
    ),
  );

  Widget _header(LcTokens t) => Stack(
    clipBehavior: Clip.none,
    children: [
      Padding(
        padding: const EdgeInsets.only(bottom: 52),
        child: UserCover(
          coverUrl: _profile['coverUrl'] as String?,
          onTap: () => FullScreenImageViewer.open(
            context,
            imageUrl: _profile['coverUrl'] as String?,
            title: 'Ảnh bìa',
            subtitle: _name.text,
            emptyMessage: 'Chưa có ảnh bìa để xem.',
          ),
        ),
      ),
      Positioned(
        right: 12,
        top: 12,
        child: LcCircleButton(
          key: const Key('edit_cover_media'),
          tooltip: 'Đổi hoặc gỡ ảnh bìa',
          icon: PhosphorIconsRegular.camera,
          size: 38,
          background: Colors.black.withValues(alpha: .4),
          foreground: Colors.white,
          onPressed: _saving || !_loaded ? null : () => _editMedia('cover'),
        ),
      ),
      Positioned(
        left: 0,
        right: 0,
        bottom: 0,
        child: Center(
          child: SizedBox(
            width: 104,
            height: 104,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: t.bg, width: 4),
                  ),
                  child: UserAvatar(
                    avatarUrl: _avatar.text,
                    displayName: _name.text,
                    size: 96,
                    onTap: () => FullScreenImageViewer.open(
                      context,
                      imageUrl: _avatar.text,
                      title: 'Ảnh đại diện',
                      subtitle: _name.text,
                      emptyMessage: 'Chưa có ảnh đại diện để xem.',
                    ),
                  ),
                ),
                Positioned(
                  right: -2,
                  bottom: 2,
                  child: LcCircleButton(
                    key: const Key('edit_avatar_media'),
                    tooltip: 'Đổi hoặc gỡ ảnh đại diện',
                    icon: PhosphorIconsFill.camera,
                    size: 34,
                    background: t.accent,
                    foreground: t.onAccent,
                    onPressed: _saving || !_loaded
                        ? null
                        : () => _editMedia('avatar'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final t = context.lc;
    final username = _profile['username'] as String?;
    final phone = _phone?.trim().isNotEmpty == true ? _phone! : 'Chưa có';
    return PopScope(
      canPop: !_saving,
      child: Scaffold(
        backgroundColor: t.bg,
        appBar: const LcTopBar(title: 'Chỉnh sửa hồ sơ'),
        body: _loading
            ? Center(child: CircularProgressIndicator(color: t.accent))
            : Form(
                key: _form,
                child: LcPinnedFooterScroll(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  body: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _header(t),
                      const SizedBox(height: 20),
                      _fieldLabel(t, 'Tên hiển thị'),
                      TextFormField(
                        key: const Key('edit_display_name'),
                        controller: _name,
                        enabled: !_saving,
                        maxLength: 255,
                        style: LcType.body.copyWith(color: t.text),
                        onChanged: (_) => setState(() {}),
                        decoration: const InputDecoration(
                          hintText: 'Tên bạn bè sẽ thấy',
                          counterText: '',
                        ),
                        validator: (value) =>
                            (value == null || value.trim().isEmpty) &&
                                !(_originalName.isEmpty &&
                                    _avatar.text.trim() != _originalAvatar)
                            ? 'Vui lòng nhập tên hiển thị.'
                            : null,
                      ),
                      _hint(
                        t,
                        PhosphorIconsRegular.info,
                        _nextChange == null
                            ? 'Đổi được một lần mỗi 30 ngày. Đặt tên lần đầu không tính lượt.'
                            : 'Thời điểm được đổi tên tiếp theo: ${_dateLabel(_nextChange!)}',
                      ),
                      if (username != null && username.isNotEmpty) ...[
                        const SizedBox(height: 18),
                        _fieldLabel(t, 'Username'),
                        TextFormField(
                          key: ValueKey('username-$username'),
                          initialValue: '@$username',
                          enabled: false,
                          style: LcType.body.copyWith(color: t.text2),
                          decoration: InputDecoration(
                            suffixIcon: Icon(
                              PhosphorIconsRegular.lock,
                              size: 18,
                              color: t.text3,
                            ),
                          ),
                        ),
                        _hint(
                          t,
                          PhosphorIconsRegular.info,
                          'Username không thể thay đổi',
                        ),
                      ],
                      const SizedBox(height: 18),
                      LcListCard(
                        children: [
                          LcListRow(
                            icon: PhosphorIconsRegular.link,
                            title: 'Dùng liên kết ảnh đại diện',
                            subtitle: 'Dán địa chỉ HTTPS',
                            trailing: Icon(
                              _showAvatarUrl
                                  ? PhosphorIconsBold.caretUp
                                  : PhosphorIconsBold.caretDown,
                              size: 18,
                              color: t.text3,
                            ),
                            onTap: () => setState(
                              () => _showAvatarUrl = !_showAvatarUrl,
                            ),
                          ),
                          LcListRow(
                            icon: PhosphorIconsRegular.phone,
                            title: 'Số điện thoại',
                            subtitle: phone,
                            trailing: const LcStatusPill(
                              label: 'Sắp có',
                              tone: LcTone.neutral,
                            ),
                          ),
                        ],
                      ),
                      if (_showAvatarUrl) ...[
                        const SizedBox(height: 12),
                        TextFormField(
                          key: const Key('edit_profile_avatar_url'),
                          controller: _avatar,
                          enabled: !_saving,
                          maxLength: 1024,
                          keyboardType: TextInputType.url,
                          autocorrect: false,
                          style: LcType.body.copyWith(color: t.text),
                          onChanged: (_) => setState(() {}),
                          decoration: const InputDecoration(
                            hintText: 'https://…',
                            prefixIcon: Icon(PhosphorIconsRegular.link),
                            counterText: '',
                            helperText: 'Để trống để dùng chữ cái đầu của tên.',
                          ),
                          validator: (value) =>
                              (value ?? '').trim() == _originalAvatar ||
                                  (value ?? '').trim().isEmpty ||
                                  avatarUri(value, allowHttp: kDebugMode) !=
                                      null
                              ? null
                              : 'Hãy nhập URL ảnh HTTPS hợp lệ.',
                        ),
                      ],
                      const SizedBox(height: 12),
                      Text(
                        'Ảnh được lưu ngay khi bạn xác nhận ảnh mới.',
                        textAlign: TextAlign.center,
                        style: LcType.caption.copyWith(color: t.text2),
                      ),
                      if (_error != null) ...[
                        const SizedBox(height: 12),
                        LcNotice(
                          tone: LcTone.danger,
                          icon: PhosphorIconsFill.warningCircle,
                          message: _error!,
                          actions: [
                            TextButton(
                              onPressed: _saving ? null : _load,
                              child: const Text('Tải lại hồ sơ'),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                  footer: Padding(
                    padding: const EdgeInsets.only(top: 16),
                    child: LcButton(
                      key: const Key('save_display_name'),
                      label: _saving ? 'Đang lưu…' : 'Lưu hồ sơ',
                      loading: _saving,
                      onPressed: _saving || !_loaded ? null : _save,
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}
