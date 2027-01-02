import 'package:mobile_app/core/theme/lc_tokens.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../../core/theme/phosphor_icons.dart';
import '../../../../core/widgets/custom_text_field.dart';
import '../../../../core/widgets/lc_widgets.dart';
import '../../data/services/auth_api_client.dart';
import '../../domain/models/registration_challenge.dart';

class VerifyEmailScreen extends StatefulWidget {
  final AuthApiClient api;
  final RegistrationChallenge challenge;
  final DateTime Function()? now;
  const VerifyEmailScreen({
    super.key,
    required this.api,
    required this.challenge,
    this.now,
  });
  @override
  State<VerifyEmailScreen> createState() => _VerifyEmailScreenState();
}

class _VerifyEmailScreenState extends State<VerifyEmailScreen> {
  final _form = GlobalKey<FormState>();
  final _otp = TextEditingController();
  Timer? _timer;
  late DateTime _nextResendAt;
  bool _busy = false;
  String? _error;
  String? _notice;
  String? _otpError;
  final _otpFocus = FocusNode();
  DateTime get _now => widget.now?.call() ?? DateTime.now();
  int get _seconds =>
      ((_nextResendAt.difference(_now).inMilliseconds / 1000).ceil()).clamp(
        0,
        3600,
      );

  @override
  void initState() {
    super.initState();
    _nextResendAt = _now.add(widget.challenge.retryAfter);
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _otp.dispose();
    _otpFocus.dispose();
    super.dispose();
  }

  void _failure(Object error) {
    if (!mounted) return;
    setState(() {
      if (error is AuthApiException && error.statusCode == 429) {
        final wait = error.retryAfter ?? const Duration(seconds: 60);
        _nextResendAt = _now.add(wait);
        _error =
            'Bạn thao tác quá nhanh. Vui lòng thử lại sau ${wait.inSeconds} giây.';
      } else if (error is AuthApiException && error.statusCode == 400) {
        _error =
            'Yêu cầu xác thực không hợp lệ. Hãy quay lại đăng ký nếu yêu cầu đã hết hạn.';
      } else {
        _error = 'Chưa thể kết nối để xác thực. Kiểm tra mạng và thử lại.';
      }
    });
  }

  Future<void> _verify() async {
    if (_busy) return;
    if (!RegExp(r'^\d{6}$').hasMatch(_otp.text)) {
      setState(() => _otpError = 'Nhập đủ 6 chữ số OTP.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _notice = null;
    });
    try {
      final verified = await widget.api.verifyRegistrationOtp(
        widget.challenge,
        _otp.text,
      );
      if (!mounted) return;
      if (verified) {
        Navigator.of(context).pop(true);
      } else {
        setState(
          () => _error =
              'Mã OTP không đúng, đã hết hạn hoặc đã được sử dụng. Kiểm tra mã yêu cầu hoặc gửi lại mã.',
        );
      }
    } catch (error) {
      _failure(error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resend() async {
    if (_busy || _seconds > 0) return;
    setState(() {
      _busy = true;
      _error = null;
      _notice = null;
    });
    try {
      final wait = await widget.api.resendRegistrationOtp(widget.challenge);
      if (!mounted) return;
      _otp.clear();
      setState(() {
        _nextResendAt = _now.add(wait);
        _notice =
            'Đã yêu cầu mã mới. Nếu đăng ký còn hiệu lực, email sẽ sớm được gửi. Mã cũ sẽ không còn dùng được.';
      });
    } catch (error) {
      _failure(error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _otpBoxes(LcTokens t) {
    final code = _otp.text;
    final focused = _otpFocus.hasFocus;
    return Stack(
      children: [
        Row(
          children: [
            for (var i = 0; i < 6; i++) ...[
              if (i > 0) const SizedBox(width: 8),
              Expanded(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 120),
                  height: 58,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: t.surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: _otpError != null
                          ? t.danger
                          : focused &&
                                (i == code.length ||
                                    (i == 5 && code.length == 6))
                          ? t.accent
                          : t.line,
                      width: focused && i == code.length ? 1.5 : 1,
                    ),
                  ),
                  child: Text(
                    i < code.length ? code[i] : '',
                    style: LcType.contentTitle.copyWith(color: t.text),
                  ),
                ),
              ),
            ],
          ],
        ),
        Positioned.fill(
          child: Opacity(
            opacity: 0,
            child: TextFormField(
              key: const Key('registration_otp'),
              controller: _otp,
              focusNode: _otpFocus,
              enabled: !_busy,
              autofocus: true,
              showCursor: false,
              keyboardType: TextInputType.number,
              textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.oneTimeCode],
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(6),
              ],
              onChanged: (_) => setState(() => _otpError = null),
              onFieldSubmitted: (_) => _verify(),
              decoration: const InputDecoration(
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
              ),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.lc;
    final minutes = widget.challenge.expiresIn.inMinutes;
    return Form(
      key: _form,
      child: LcFormScaffold(
        title: 'Xác thực email',
        body: ListenableBuilder(
          listenable: _otpFocus,
          builder: (context, _) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 8),
              Center(
                child: LcViewfinder(
                  size: 132,
                  child: Container(
                    width: 76,
                    height: 76,
                    decoration: BoxDecoration(
                      color: t.accentSoft,
                      borderRadius: BorderRadius.circular(24),
                    ),
                    child: Icon(
                      PhosphorIconsRegular.envelopeOpen,
                      size: 34,
                      color: t.accent,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Text(
                'Kiểm tra hộp thư của bạn',
                textAlign: TextAlign.center,
                style: LcType.contentTitle.copyWith(
                  color: t.text,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Mã 6 chữ số đã gửi đến ${widget.challenge.email}. Hãy xem cả mục Spam.',
                textAlign: TextAlign.center,
                style: LcType.body.copyWith(color: t.text2, fontSize: 14),
              ),
              const SizedBox(height: 28),
              _otpBoxes(t),
              if (_otpError != null) ...[
                const SizedBox(height: 10),
                Center(
                  child: IntrinsicWidth(
                    child: LcFieldMessage(_otpError!, error: true),
                  ),
                ),
              ],
              const SizedBox(height: 14),
              Wrap(
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Icon(PhosphorIconsRegular.clock, size: 15, color: t.text2),
                  const SizedBox(width: 6),
                  Text(
                    'Mã có hiệu lực $minutes phút · ',
                    style: LcType.caption.copyWith(color: t.text2),
                  ),
                  TextButton(
                    onPressed: _busy || _seconds > 0 ? null : _resend,
                    style: TextButton.styleFrom(
                      padding: EdgeInsets.zero,
                      minimumSize: const Size(0, 32),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      disabledForegroundColor: t.text2,
                      textStyle: LcType.caption.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    child: Text(
                      _seconds > 0
                          ? 'Gửi lại sau $_seconds giây'
                          : 'Gửi lại mã',
                    ),
                  ),
                ],
              ),
              if (_error != null) ...[
                const SizedBox(height: 16),
                LcNotice(
                  tone: LcTone.danger,
                  icon: PhosphorIconsFill.warningCircle,
                  message: _error!,
                ),
              ],
              if (_notice != null) ...[
                const SizedBox(height: 16),
                LcNotice(
                  tone: LcTone.success,
                  icon: PhosphorIconsFill.checkCircle,
                  message: _notice!,
                ),
              ],
            ],
          ),
        ),
        footer: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            LcButton(
              label: 'Xác thực',
              loading: _busy,
              onPressed: _busy ? null : _verify,
            ),
            const SizedBox(height: 4),
            LcButton(
              label: 'Đổi email hoặc đăng ký lại',
              kind: LcButtonKind.ghost,
              height: 44,
              onPressed: _busy ? null : () => Navigator.of(context).pop(false),
            ),
          ],
        ),
      ),
    );
  }
}
