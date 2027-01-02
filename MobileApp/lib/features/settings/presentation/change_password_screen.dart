import 'package:flutter/material.dart';
import '../../../core/theme/lc_tokens.dart';
import '../../../core/theme/phosphor_icons.dart';
import '../../../core/widgets/custom_text_field.dart';
import '../../../core/widgets/lc_widgets.dart';
import '../../auth/data/services/auth_api_client.dart';
import '../../auth/domain/models/account_security.dart';
import '../../auth/domain/password_policy.dart';
import '../../users/data/user_api_client.dart';

class ChangePasswordScreen extends StatefulWidget {
  final UserApiClient account;
  const ChangePasswordScreen({super.key, required this.account});
  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  final form = GlobalKey<FormState>();
  final current = TextEditingController(),
      next = TextEditingController(),
      confirm = TextEditingController();
  bool busy = false, uncertain = false, completed = false;
  String? error;
  @override
  void dispose() {
    current.dispose();
    next.dispose();
    confirm.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (busy ||
        uncertain ||
        completed ||
        !(form.currentState?.validate() ?? false)) {
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final result = await widget.account.changePassword(
        current.text,
        next.text,
      );
      if (!mounted ||
          widget.account.coordinator?.generation != result.generation) {
        return;
      }
      current.clear();
      next.clear();
      confirm.clear();
      setState(() {
        completed = true;
        error = result.notice;
      });
    } catch (e) {
      if (!mounted || !widget.account.isCurrent) return;
      setState(() {
        uncertain = e is PasswordChangeUncertainException;
        error = switch (e) {
          PasswordChangeUncertainException() =>
            'Chưa xác định được kết quả đổi mật khẩu. Đừng gửi lại yêu cầu này. Hãy đăng nhập lại để kiểm tra mật khẩu mới.',
          SessionProbeUnavailableException() =>
            'Chưa kiểm tra được trạng thái phiên. Hãy kiểm tra kết nối và thử lại.',
          AccountSecurityBusyException() =>
            'Một thao tác bảo mật khác đang chạy. Hãy chờ rồi thử lại.',
          AuthApiException(statusCode: 401) =>
            'Mật khẩu hiện tại chưa đúng. Nếu chỉ đăng nhập Google và chưa có mật khẩu, bạn chưa thể dùng thao tác này.',
          AuthApiException(statusCode: 409) =>
            'Mật khẩu chưa đáp ứng chính sách máy chủ. Hãy chọn mật khẩu ít phổ biến hơn, không trùng email.',
          AuthApiException(statusCode: 403) =>
            'Tài khoản hiện không được phép đổi mật khẩu.',
          AuthApiException(statusCode: 400 || 422) =>
            'Thông tin mật khẩu chưa hợp lệ. Hãy kiểm tra lại các trường.',
          _ => userError(e),
        };
      });
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget _rule(LcTokens t, bool? ok, String text) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      children: [
        Icon(
          ok == true
              ? PhosphorIconsFill.checkCircle
              : PhosphorIconsRegular.circle,
          size: 18,
          color: ok == true ? t.success : t.text3,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style: LcType.label.copyWith(color: ok == true ? t.text : t.text2),
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final t = context.lc;
    final locked = busy || uncertain || completed;
    final value = next.text;
    final email = widget.account.session.user.email;
    final policy = value.isEmpty
        ? null
        : newPasswordError(value, email, minimumLength: 0);
    final lengthOk = value.isEmpty
        ? null
        : value.length >= 10 && value.length <= 128;
    final commonOk = value.isEmpty
        ? null
        : policy != 'Mật khẩu này quá phổ biến. Hãy chọn mật khẩu khác.';
    final emailOk = value.isEmpty
        ? null
        : policy != 'Mật khẩu không được trùng email hoặc phần tên trước @.';
    return PopScope(
      canPop: !busy,
      child: Scaffold(
        backgroundColor: t.bg,
        appBar: const LcTopBar(title: 'Đổi mật khẩu'),
        body: Form(
          key: form,
          child: LcPinnedFooterScroll(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            body: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                CustomTextField(
                  key: const Key('current_password'),
                  label: 'Mật khẩu hiện tại',
                  hint: 'Nhập mật khẩu hiện tại',
                  controller: current,
                  isPassword: true,
                  prefixIcon: PhosphorIconsRegular.lockSimple,
                  enabled: !locked,
                  validator: (v) => v == null || v.isEmpty
                      ? 'Hãy nhập mật khẩu hiện tại'
                      : v.length > 128
                      ? 'Mật khẩu hiện tại tối đa 128 ký tự'
                      : null,
                ),
                const SizedBox(height: 16),
                CustomTextField(
                  key: const Key('new_password'),
                  label: 'Mật khẩu mới',
                  hint: 'Từ 10 đến 128 ký tự',
                  controller: next,
                  isPassword: true,
                  prefixIcon: PhosphorIconsRegular.lockSimple,
                  enabled: !locked,
                  onChanged: (_) => setState(() {}),
                  validator: (v) {
                    final text = v ?? '';
                    if (text.length < 10 || text.length > 128) {
                      return 'Cần từ 10 đến 128 ký tự, hiện có ${text.length}';
                    }
                    return newPasswordError(text, email);
                  },
                ),
                const SizedBox(height: 16),
                CustomTextField(
                  key: const Key('confirm_new_password'),
                  label: 'Nhập lại mật khẩu mới',
                  hint: 'Nhập lại mật khẩu mới',
                  controller: confirm,
                  isPassword: true,
                  prefixIcon: PhosphorIconsRegular.lockSimple,
                  enabled: !locked,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => save(),
                  validator: (v) => v != next.text || (v ?? '').isEmpty
                      ? 'Mật khẩu nhập lại chưa khớp.'
                      : null,
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: t.surface2,
                    borderRadius: BorderRadius.circular(LcTokens.rControl),
                  ),
                  child: Column(
                    children: [
                      _rule(t, lengthOk, 'Dài 10–128 ký tự'),
                      _rule(t, emailOk, 'Không trùng email hoặc tên trước @'),
                      _rule(t, commonOk, 'Không dùng mật khẩu phổ biến'),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Đổi mật khẩu sẽ đăng xuất các thiết bị khác. Nếu chỉ dùng '
                  'Google, bạn chưa thể đặt mật khẩu đầu tiên tại đây.',
                  style: LcType.caption.copyWith(color: t.text2),
                ),
                if (error != null) ...[
                  const SizedBox(height: 12),
                  LcNotice(
                    tone: completed ? LcTone.success : LcTone.danger,
                    icon: completed
                        ? PhosphorIconsFill.checkCircle
                        : PhosphorIconsFill.warningCircle,
                    message: error!,
                  ),
                ],
              ],
            ),
            footer: Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  LcButton(
                    key: const Key('submit_change_password'),
                    label: busy ? 'Đang đổi mật khẩu…' : 'Đổi mật khẩu',
                    loading: busy && !uncertain,
                    onPressed: locked ? null : save,
                  ),
                  if (uncertain) ...[
                    const SizedBox(height: 10),
                    LcButton(
                      key: const Key('password_reauthenticate'),
                      label: 'Đăng nhập lại',
                      kind: LcButtonKind.neutral,
                      onPressed: busy
                          ? null
                          : () async {
                              setState(() => busy = true);
                              try {
                                await widget.account.reauthenticate();
                              } catch (_) {
                              } finally {
                                if (mounted) setState(() => busy = false);
                              }
                            },
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
