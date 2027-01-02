import 'package:mobile_app/core/theme/lc_tokens.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import '../../../../core/theme/phosphor_icons.dart';
import '../../../../core/widgets/lc_widgets.dart';
import '../../../../core/widgets/custom_text_field.dart';
import '../../data/services/auth_api_client.dart';
import '../../domain/password_policy.dart';
import 'verify_email_screen.dart';

class RegistrationScreen extends StatefulWidget {
  final AuthApiClient api;
  final String initialEmail;
  const RegistrationScreen({
    super.key,
    required this.api,
    this.initialEmail = '',
  });
  @override
  State<RegistrationScreen> createState() => _RegistrationScreenState();
}

class _RegistrationScreenState extends State<RegistrationScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirmation = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _email.text = widget.initialEmail;
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  Future<void> _register() async {
    if (_busy || !(_form.currentState?.validate() ?? false)) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final challenge = await widget.api.registerWithEmail(
        email: _email.text,
        password: _password.text,
      );
      if (!mounted) return;
      _password.clear();
      _confirmation.clear();
      final verified = await Navigator.of(context).push<bool>(
        MaterialPageRoute(
          builder: (_) =>
              VerifyEmailScreen(api: widget.api, challenge: challenge),
        ),
      );
      if (!mounted) return;
      if (verified == true) Navigator.of(context).pop(challenge.email);
    } on AuthApiException catch (error) {
      if (!mounted) return;
      setState(
        () => _error = switch (error.statusCode) {
          400 ||
          422 => 'Thông tin đăng ký không hợp lệ. Vui lòng kiểm tra lại.',
          409 =>
            'Mật khẩu chưa đáp ứng yêu cầu bảo mật. Hãy chọn mật khẩu khác.',
          429 =>
            'Bạn yêu cầu quá nhanh. Vui lòng thử lại sau ${error.retryAfter?.inSeconds ?? 60} giây.',
          _ => 'Chưa thể gửi yêu cầu đăng ký. Vui lòng thử lại.',
        },
      );
    } on TimeoutException {
      if (mounted) {
        setState(
          () => _error = 'Kết nối hết thời gian chờ. Vui lòng thử đăng ký lại.',
        );
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'Chưa thể kết nối máy chủ. Kiểm tra mạng và thử lại.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.lc;
    return Form(
      key: _form,
      child: AbsorbPointer(
        absorbing: _busy,
        child: LcFormScaffold(
          title: 'Đăng ký',
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Tạo tài khoản LocCoc',
                style: LcType.contentTitle.copyWith(color: t.text),
              ),
              const SizedBox(height: 6),
              Text(
                'Chúng tôi sẽ gửi mã OTP đến email để xác thực.',
                style: LcType.body.copyWith(color: t.text2, fontSize: 14),
              ),
              const SizedBox(height: 24),
              CustomTextField(
                label: 'Email',
                hint: 'Nhập email của bạn',
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                prefixIcon: PhosphorIconsRegular.at,
                validator: (value) =>
                    RegExp(
                      r'^[^\s@]+@[^\s@]+\.[^\s@]+$',
                    ).hasMatch(value?.trim() ?? '')
                    ? null
                    : 'Vui lòng nhập email hợp lệ.',
              ),
              const SizedBox(height: 16),
              CustomTextField(
                label: 'Mật khẩu',
                hint: 'Từ 6 đến 128 ký tự',
                controller: _password,
                isPassword: true,
                autofillHints: const [AutofillHints.newPassword],
                prefixIcon: PhosphorIconsRegular.lockSimple,
                validator: (value) => newPasswordError(
                  value ?? '',
                  _email.text,
                  minimumLength: 6,
                )?.replaceFirst('Mật khẩu mới', 'Mật khẩu'),
              ),
              const SizedBox(height: 16),
              CustomTextField(
                label: 'Xác nhận mật khẩu',
                hint: 'Nhập lại mật khẩu',
                controller: _confirmation,
                isPassword: true,
                prefixIcon: PhosphorIconsRegular.lockSimple,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _register(),
                validator: (value) =>
                    value == _password.text && (value?.isNotEmpty ?? false)
                    ? null
                    : 'Mật khẩu xác nhận chưa khớp.',
              ),
              if (_error != null) ...[
                const SizedBox(height: 20),
                LcNotice(
                  tone: LcTone.danger,
                  icon: PhosphorIconsFill.warningCircle,
                  message: _error!,
                ),
              ],
            ],
          ),
          footer: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              LcButton(
                label: 'Tạo tài khoản',
                loading: _busy,
                onPressed: _busy ? null : _register,
              ),
              const SizedBox(height: 4),
              LcPromptLink(
                prompt: 'Đã có tài khoản?',
                action: 'Đăng nhập',
                onPressed: _busy ? null : () => Navigator.of(context).pop(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
